# ---- Build stage ----
FROM node:26.14.0-alpine AS node
FROM golang:1.27.4-alpine AS builder

COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s /usr/local/lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
    && ln -s /usr/local/lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx \
    && apk add --no-cache git make curl libstdc++

# For restricted networks (Go proxy blocked):
#   make docker-build-direct
# For open networks (default):
#   make docker-build
ARG GOPROXY_OVERRIDE
RUN if [ -n "$GOPROXY_OVERRIDE" ]; then \
      go env -w GOPROXY=$GOPROXY_OVERRIDE GONOSUMDB=*; \
    fi
ENV GOTOOLCHAIN=auto

WORKDIR /app

# Cache Go modules
COPY go.mod go.sum ./
RUN go mod download

# Cache npm modules
COPY package.json package-lock.json ./
RUN npm ci --ignore-scripts

# Copy source
COPY . .

# Generate templ
RUN go run github.com/a-h/templ/cmd/templ generate

# Build CSS and JS
RUN npx @tailwindcss/cli -i static/css/input.css -o static/css/app.css --minify
RUN npx esbuild static/js/app.js --bundle --outfile=static/js/bundle.js --minify
RUN make vendor-js

# Build static Go binary
RUN CGO_ENABLED=0 GOOS=linux go build -ldflags="-s -w" -o /bin/markd ./cmd/server

# ---- Runtime stage: distroless (non-root, CA certs, ~2MB base) ----
FROM gcr.io/distroless/static-debian13:nonroot

COPY --from=builder /bin/markd /bin/markd
COPY --from=builder /app/static/css/app.css /static/css/app.css
COPY --from=builder /app/static/js/bundle.js /static/js/bundle.js
COPY --from=builder /app/static/vendor/ /static/vendor/

EXPOSE 3000
ENTRYPOINT ["/bin/markd"]
