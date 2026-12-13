import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const source = await readFile(new URL("../preview/research-calculation-receipts.js", import.meta.url), "utf8");

test("calculation receipt workspace uses permission-checked backend reads", () => {
  assert.match(source, /get_my_vdc_permissions/);
  assert.match(source, /research_list_calculation_drafts/);
  assert.match(source, /research_get_calculation_draft_quality/);
  assert.match(source, /research_get_calculation_draft_source_evidence_review/);
  assert.doesNotMatch(source, /from\(["']research_calculation_draft_quality_receipts["']\)/);
  assert.doesNotMatch(source, /from\(["']research_calculation_source_evidence_reviews["']\)/);
});

test("receipt workspace clears previous VDC/session content before permission checks", () => {
  const reset = source.indexOf('existingWorkspace.hidden = true');
  const clear = source.indexOf('existingWorkspace.querySelector("#researchCalculationDraftList")?.replaceChildren()');
  const permissionRead = source.indexOf('client.rpc("get_my_vdc_permissions"');
  assert.ok(reset >= 0 && clear > reset && permissionRead > clear);
  assert.match(source, /activeController\?\.abort\(\)/);
  assert.match(source, /receiptWorkspace\.hidden = true/);
});

test("receipt presentation keeps manual aggregates explicitly unverified and unpublished", () => {
  assert.match(source, /manually entered aggregates/);
  assert.match(source, /not verified/);
  assert.match(source, /publication eligible/);
  assert.match(source, /respondent provenance/);
  assert.match(source, /research-receipt-json/);
});
