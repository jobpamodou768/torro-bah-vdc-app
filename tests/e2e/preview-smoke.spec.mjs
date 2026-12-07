import { test, expect } from "@playwright/test";

test("active preview entrypoint displays the VDC sign-in screen and branding", async ({ page }) => {
  await page.goto("/preview/", { waitUntil: "domcontentloaded" });

  await expect(page.locator("#loginScreen")).toBeVisible();
  await expect(page.locator("#loginForm")).toBeVisible();
  await expect(page.locator("#loginEmail")).toHaveAttribute("type", "email");
  await expect(page.locator("#loginPassword")).toHaveAttribute("type", "password");
  await expect(page.locator("#loginForm button[type='submit']")).toContainText("Sign in");

  const logo = page.locator("img.brandmark-image").first();
  await expect(logo).toBeVisible();
  await expect.poll(() => logo.evaluate(image => image.complete && image.naturalWidth > 0)).toBe(true);

  const loadedScripts = await page.locator("script[src]").evaluateAll(nodes =>
    nodes.map(node => node.getAttribute("src"))
  );
  expect(loadedScripts).toContain("app-v80.js");
  expect(loadedScripts).toContain("config-v51.js");
});

for (const width of [360, 390, 412]) {
  test(`preview sign-in screen fits a ${width}px mobile viewport without horizontal scrolling`, async ({ page }) => {
    await page.setViewportSize({ width, height: 800 });
    await page.goto("/preview/", { waitUntil: "domcontentloaded" });
    await expect(page.locator("#loginForm")).toBeVisible();

    const dimensions = await page.evaluate(() => ({
      viewport: document.documentElement.clientWidth,
      document: document.documentElement.scrollWidth,
      body: document.body.scrollWidth
    }));

    expect(dimensions.document, JSON.stringify(dimensions)).toBeLessThanOrEqual(dimensions.viewport + 1);
    expect(dimensions.body, JSON.stringify(dimensions)).toBeLessThanOrEqual(dimensions.viewport + 1);
  });
}
