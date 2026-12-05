import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const registry = JSON.parse(await readFile(new URL("docs/questionnaires/questionnaire-catalogue-registry-v0.1.json", root), "utf8"));
const schema = JSON.parse(await readFile(new URL("docs/questionnaires/normalised/AGR-LIV-07-v0.1.schema.json", root), "utf8"));

test("AGR-LIV-07 preserves all source section IDs and exact labels", () => {
  const source = registry.instruments.find(x => x.instrument_id === "AGR-LIV-07");
  assert.ok(source);
  assert.equal(schema.collection_authorised, false);
  assert.equal(schema.vdc_approval_status, "not_approved");
  const a = new Map(source.items.map(x => [x.id, x]));
  const b = new Map(schema.items.map(x => [x.id, x]));
  assert.equal(b.size, source.items.length);
  assert.deepEqual([...b.keys()].sort(), [...a.keys()].sort());
  for (const item of schema.items) {
    assert.equal(item.label, a.get(item.id).label, `source label mismatch: ${item.id}`);
    assert.ok(Array.isArray(item.sub_items));
    for (const child of item.sub_items) {
      assert.ok(child.id.startsWith(item.id + "."), `child ID mapping invalid: ${child.id}`);
      assert.equal(child.source_item_id, item.id);
      if (child.options_source) assert.equal(child.unconfigured_state, "non_renderable");
    }
  }
});

test("AGR-LIV-07 keeps crop and livestock branches independent", () => {
  const rules = new Map(schema.logic_rules.map(x => [x.id, x.action]));
  assert.equal(rules.get("AGR-LOG-001"), "skip_AGR_03_to_AGR_09_but_continue_livestock_branch");
  assert.equal(rules.get("AGR-LOG-003"), "skip_AGR_11_to_AGR_14");
  assert.equal(schema.respondent_eligibility.no_direct_minor_interviews, true);
  assert.equal(schema.respondent_eligibility.no_member_rosters, true);
});

test("AGR-LIV-07 protects land, production and animal-health information", () => {
  assert.equal(schema.privacy_controls.no_exact_plot_boundaries_or_gps, true);
  assert.equal(schema.privacy_controls.no_land_title_or_agreement_documents, true);
  assert.equal(schema.privacy_controls.no_detailed_business_accounts, true);
  assert.equal(schema.reporting_controls.no_land_ownership_or_title_inference, true);
  assert.equal(schema.reporting_controls.no_yield_from_qualitative_categories, true);
  assert.equal(schema.release_gates.fieldwork_authorised, false);
  for (const id of ["AGR-03","AGR-05","AGR-07","AGR-08","AGR-11","AGR-14","AGR-15","AGR-16","AGR-17"]) {
    const item = schema.items.find(x => x.id === id);
    if (item.response_type === "unresolved") {
      assert.equal(item.normalisation_status, "requires_content_review");
      assert.equal(item.unconfigured_state, "non_renderable");
    }
    for (const child of item.sub_items) {
      if (child.options_source) assert.equal(child.unconfigured_state, "non_renderable");
    }
  }
});
