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

test("session lock clears protected UI while preserving local drafts", async ({ page }) => {
  await page.goto("/preview/", { waitUntil: "load" });
  await page.waitForFunction(() => typeof window.lockProtectedSession === "function");

  const state = await page.evaluate(() => {
    const shell = document.querySelector("#appShell");
    shell.hidden = false;
    const list = document.querySelector("#membersList");
    list.textContent = "SYNTHETIC-PRIVATE-RECORD";

    const form = document.createElement("form");
    const input = document.createElement("input");
    input.type = "text";
    input.defaultValue = "";
    input.value = "SYNTHETIC-UNSAVED-INPUT";
    form.append(input);
    shell.append(form);

    localStorage.setItem("session-lock-test-draft", "preserve-this-draft");
    window.lockProtectedSession("Synthetic session-lock test");

    return {
      shellHidden: shell.hidden,
      loginVisible: !document.querySelector("#loginScreen").hidden,
      listText: list.textContent,
      formInput: input.value,
      draft: localStorage.getItem("session-lock-test-draft"),
      protectedTabsHidden: [
        "#membershipTab", "#approvalsTab", "#financeTab",
        "#reportsTab", "#documentsTab", "#membershipCardsTab"
      ].every(selector => document.querySelector(selector)?.hidden === true)
    };
  });

  expect(state.shellHidden).toBe(true);
  expect(state.loginVisible).toBe(true);
  expect(state.listText).toBe("");
  expect(state.formInput).toBe("");
  expect(state.draft).toBe("preserve-this-draft");
  expect(state.protectedTabsHidden).toBe(true);
});

test("research prototype is visible only inside the authenticated shell and fieldwork remains non-collecting", async ({ page }) => {
  await page.goto("/preview/", { waitUntil: "load" });
  const researchTab = page.locator("#researchTab");

  // The real sign-in gate must hide all protected navigation before authentication.
  await expect(page.locator("#loginScreen")).toBeVisible();
  await expect(page.locator("#appShell")).toBeHidden();
  await expect(researchTab).toBeHidden();

  // Reveal the shell only for UI regression testing. This is not an authentication
  // bypass in the application and no credentials or backend session are fabricated.
  await page.evaluate(() => {
    document.querySelector("#loginScreen").hidden = true;
    document.querySelector("#appShell").hidden = false;
  });

  await page.locator(".app-navigation .nav-group").filter({ hasText: "Research & intelligence" }).locator("summary").click();
  await expect(researchTab).toBeVisible();
  await researchTab.click();
  await expect(page.locator("#research")).toBeVisible();
  await expect(page.getByText("Development preview — data collection is not enabled")).toBeVisible();
  await expect(page.locator("#researchCatalogue .research-catalogue-card")).toHaveCount(20);
  await page.locator("[data-research-page='studies']").click();
  await expect(page.locator("#researchStudyPreviewForm")).toBeVisible();
  await expect(page.locator("#researchStudyPreviewForm button[type='submit']")).toContainText("Check draft fields");
  await expect(page.locator("[data-research-panel='review'] .research-lock")).toContainText("Live approvals are locked");

  await page.locator("[data-research-page='fieldwork']").click();
  await page.locator("#researchRespondentType").selectOption("individual");
  await page.locator("#researchRole").selectOption("mason");
  await expect(page.locator("#researchAdaptiveResult")).toContainText("Construction work and trade skills");
});
