import { expect, test } from '@playwright/test'

test.describe('Keyboard shortcuts', () => {
	test('Ctrl+K focuses search', async ({ page }) => {
		await page.goto('/')
		await page.keyboard.press('Control+k')
		await expect(page.locator('input[name="q"]')).toBeFocused()
	})

	test('Escape blurs search', async ({ page }) => {
		await page.goto('/')
		await page.locator('input[name="q"]').focus()
		await expect(page.locator('input[name="q"]')).toBeFocused()
		await page.keyboard.press('Escape')
		await expect(page.locator('input[name="q"]')).not.toBeFocused()
	})
})

test.describe('Add bookmark dialog', () => {
	test('opens on button click', async ({ page }) => {
		await page.goto('/')
		await page.click('text=+ Add Bookmark')
		await expect(page.locator('#add-bookmark-dialog')).toHaveAttribute(
			'open',
			'',
		)
	})

	test('closes on Cancel', async ({ page }) => {
		await page.goto('/')
		await page.click('text=+ Add Bookmark')
		await expect(page.locator('#add-bookmark-dialog')).toHaveAttribute(
			'open',
			'',
		)
		await page
			.locator('#add-bookmark-dialog')
			.locator('button:has-text("Cancel")')
			.click({ force: true })
		await expect(page.locator('#add-bookmark-dialog')).not.toHaveAttribute(
			'open',
			'',
		)
	})

	test('resets form on close', async ({ page }) => {
		await page.goto('/')
		await page.click('text=+ Add Bookmark')
		await page.fill('#bookmark-title', 'test title')
		await page.fill('#bookmark-url', 'https://test.com')
		await page
			.locator('#add-bookmark-dialog')
			.locator('button:has-text("Cancel")')
			.click({ force: true })
		await page.click('text=+ Add Bookmark')
		await expect(page.locator('#bookmark-title')).toHaveValue('')
		await expect(page.locator('#bookmark-url')).toHaveValue('')
	})

	test('creates bookmark and closes dialog', async ({ page }) => {
		await page.goto('/')
		await page.click('text=+ Add Bookmark')
		await page.fill('#bookmark-title', 'Playwright Test')
		await page.fill('#bookmark-url', 'https://playwright.dev')
		await page.fill('#bookmark-tags', 'test, e2e')
		await page
			.locator('#add-bookmark-dialog')
			.locator('button:has-text("Save")')
			.click({ force: true })
		await expect(page.locator('#add-bookmark-dialog')).not.toHaveAttribute(
			'open',
			'',
		)
		await expect(page.locator('#bookmark-list')).toContainText(
			'Playwright Test',
		)
	})

	test('shows server validation errors inside the dialog', async ({ page }) => {
		await page.goto('/')
		await page.getByRole('button', { name: '+ Add Bookmark' }).click()
		await page.getByRole('button', { name: 'Save', exact: true }).click()
		await expect(page.locator('#form-errors')).toContainText(
			'Title is required',
		)
		await expect(page.locator('#form-errors')).toContainText('URL is required')
		await expect(page.locator('#add-bookmark-dialog')).toBeVisible()
	})
})

test('searches, edits and deletes a bookmark through HTMX', async ({
	page,
	request,
}) => {
	const title = `Upgrade check ${Date.now()}`
	const response = await request.post('/api/bookmarks', {
		data: { title, url: 'https://example.com' },
	})
	expect(response.ok()).toBeTruthy()
	const bookmark = await response.json()
	try {
		await page.goto('/')
		await page.locator('input[name="q"]').fill(title)
		const card = page.locator(`#bookmark-${bookmark.id}`)
		await expect(card).toContainText(title)
		await card.locator('[data-hx-get$="/edit"]').click()
		await card.locator('input[name="title"]').fill(`${title} edited`)
		await card.getByRole('button', { name: 'Save', exact: true }).click()
		await expect(card).toContainText(`${title} edited`)
		page.once('dialog', (dialog) => dialog.accept())
		await card.locator('[data-hx-delete]').click()
		await expect(card).toHaveCount(0)
	} finally {
		await request.delete(`/api/bookmarks/${bookmark.id}`)
	}
})

test('preloads inherited navigation on hover', async ({ page }) => {
	await page.goto('/')
	const preload = page.waitForRequest(
		(request) =>
			new URL(request.url()).pathname === '/' &&
			request.headers()['hx-request'] === 'true',
	)
	await page.getByRole('link', { name: 'All Bookmarks', exact: true }).hover()
	await preload
})

test.describe('Theme toggle', () => {
	test('toggles between dark and light', async ({ page }) => {
		await page.goto('/')
		// Get initial state (may be light or dark depending on prefers-color-scheme)
		const initialTheme = await page.locator('html').getAttribute('data-theme')
		await page.click('button[aria-label="Toggle dark mode"]')
		const afterToggle = await page.locator('html').getAttribute('data-theme')
		expect(afterToggle).not.toBe(initialTheme)
		await page.click('button[aria-label="Toggle dark mode"]')
		const afterSecondToggle = await page
			.locator('html')
			.getAttribute('data-theme')
		expect(afterSecondToggle).toBe(initialTheme)
	})
})
