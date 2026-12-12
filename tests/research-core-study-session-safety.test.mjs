import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const source = await readFile(new URL("../preview/research-module.js", import.meta.url), "utf8");
const start = source.indexOf("  async function approveStudy");
const end = source.indexOf("  // Resilient main-navigation fallback", start);
assert.ok(start >= 0 && end > start, "core Research study workspace boundaries must remain identifiable");
const core = source.slice(start, end);

test("core Research initialization invalidates stale sessions and fails closed on permission lookup errors", () => {
  assert.match(core, /const generation = \+\+researchInitializationGeneration/);
  assert.match(core, /activeResearchAbortController\?\.abort\(\)/);
  assert.match(core, /const isCurrent = \(\) => generation === researchInitializationGeneration && !controller\.signal\.aborted/);
  assert.match(core, /if \(!isCurrent\(\)\) return/);
  assert.match(core, /Research permissions could not be verified\. The workspace remains locked/);
});

test("study creation, approval and rejection actions are session-bound", () => {
  assert.match(core, /form\.addEventListener\("submit",[\s\S]*?\{ signal: controller\.signal \}\)/);
  assert.match(core, /approve\.addEventListener\("click", \(\) => approveStudy\(study\.id, approve, isCurrent\)\)/);
  assert.match(core, /reject\.addEventListener\("click", \(\) => rejectStudy\(study\.id, reject, isCurrent\)\)/);
  assert.match(core, /if \(!isCurrent\(\)\) return;/);
});

test("core Research actions require successful register refresh before success receipts", () => {
  assert.match(core, /const refreshed = await loadStudies\(isCurrent\)/);
  assert.match(core, /The project may have been submitted, but the register could not be refreshed/);
  assert.match(core, /Approval may have been recorded, but the project register could not be refreshed/);
  assert.match(core, /Rejection may have been recorded, but the project register could not be refreshed/);
  assert.match(core, /Research project services could not be reached/);
});
