export PATH := $(HOME)/go/bin:$(PATH)

TEMPL := go run github.com/a-h/templ/cmd/templ

.PHONY: setup vendor-js generate swagger css js build build-lambda run dev dev-server dev-templ dev-css dev-js test test-v test-e2e lint lint-js lint-js-fix fmt clean help \
       docker-build docker-build-direct docker-up docker-down docker-logs docs lambda-deploy lambda-teardown

HTMX_VERSION := 4.0.2

setup: ## Install dependencies and required Go tools (templ, air, golangci-lint)
	npm ci
	npx playwright install
	GOBIN=$(HOME)/go/bin go install github.com/a-h/templ/cmd/templ@$$(go list -m -f '{{.Version}}' github.com/a-h/templ)
	GOBIN=$(HOME)/go/bin go install github.com/air-verse/air@latest
	GOBIN=$(HOME)/go/bin go install github.com/golangci/golangci-lint/v2/cmd/golangci-lint@latest
	@make vendor-js

vendor-js: ## Download vendored JS (HTMX, preload extension)
	@mkdir -p static/vendor
	curl -fsSL "https://cdn.jsdelivr.net/npm/htmx.org@$(HTMX_VERSION)/dist/htmx.min.js" -o static/vendor/htmx.min.js
	curl -fsSL "https://cdn.jsdelivr.net/npm/htmx.org@$(HTMX_VERSION)/dist/ext/hx-preload.js" -o static/vendor/hx-preload.js
	@echo "Downloaded HTMX $(HTMX_VERSION) + preload extension"

generate: ## Generate templ Go code
	$(TEMPL) generate

swagger: ## Generate Swagger API docs
	swag init -g internal/app/router.go -o docs/swagger --parseDependency --parseInternal --useStructName

css: ## Build Tailwind CSS
	npx @tailwindcss/cli -i static/css/input.css -o static/css/app.css --minify

js: ## Bundle Stimulus controllers
	npx esbuild static/js/app.js --bundle --outfile=static/js/bundle.js --minify

build: generate lint lint-js css js vendor-js ## Build the server binary
	go build -o bin/markd ./cmd/server

build-lambda: generate css js vendor-js ## Build the Lambda binary
	CGO_ENABLED=0 GOOS=linux GOARCH=arm64 go build -ldflags="-s -w" -o bin/bootstrap ./cmd/lambda

run: build ## Build and run the server
	./bin/markd

dev: ## Run all watchers (server + templ + css)
	@echo "Starting dev mode — 4 processes..."
	@make -j4 dev-server dev-templ dev-css dev-js

dev-server: ## Live-reload Go server
	ENABLE_API_DOCS=true air

dev-templ: ## Watch and regenerate templ files
	$(TEMPL) generate --watch

dev-css: ## Watch and rebuild Tailwind CSS
	npx @tailwindcss/cli -i static/css/input.css -o static/css/app.css --watch

dev-js: ## Watch and rebuild JS bundle
	npx esbuild static/js/app.js --bundle --outfile=static/js/bundle.js --watch

test: generate ## Run Go tests
	go test ./...

test-v: generate ## Run Go tests (verbose)
	go test -v ./...

test-e2e: build ## Run Playwright E2E tests
	npx playwright test

lint: ## Run Go linter
	$(HOME)/go/bin/golangci-lint run

lint-js: ## Run JS linter and formatter (Biome)
	npx biome check

lint-js-fix: ## Fix JS lint and format issues
	npx biome check --write

fmt: ## Format Go code
	go fmt ./...

clean: ## Remove build artifacts
	rm -rf bin/ tmp/ static/css/app.css static/js/bundle.js

docs: ## Generate documentation images from drawio files
	/Applications/draw.io.app/Contents/MacOS/draw.io --export --format png --scale 2 --border 20 --output docs/request-walkthrough.png docs/request-walkthrough.drawio

# Docker
docker-build: ## Build docker images
	docker compose build

docker-build-direct: ## Build docker images (bypass Go proxy)
	docker compose build --build-arg GOPROXY_OVERRIDE=direct

docker-up: docker-build ## Start docker containers
	docker compose up -d

docker-down: ## Stop docker containers
	docker compose down

docker-logs: ## Tail docker logs
	docker compose logs -f

# Lambda
lambda-deploy: ## Deploy to AWS Lambda with function URL
	./scripts/lambda-deploy.sh deploy

lambda-teardown: ## Teardown Lambda deployment
	./scripts/lambda-deploy.sh teardown

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*?## .*$$' $(MAKEFILE_LIST) | sort | awk 'BEGIN {FS = ":.*?## "}; {printf "\033[36m%-15s\033[0m %s\n", $$1, $$2}'
