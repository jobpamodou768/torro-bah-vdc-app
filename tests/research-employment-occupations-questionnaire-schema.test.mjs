import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const registry = JSON.parse(await readFile(new URL("docs/questionnaires/questionnaire-catalogue-registry-v0.1.json", root), "utf8"));
const schema = JSON.parse(await readFile(new URL("docs/questionnaires/normalised/EMP-OCC-06-v0.1.schema.json", root), "utf8"));

test("EMP-OCC-06 preserves source section identifiers and exact labels", () => {
  const source = registry.instruments.find(x => x.instrument_id === "EMP-OCC-06");
  assert.ok(source);
  assert.equal(schema.collection_authorised, false);
  assert.equal(schema.vdc_approval_status, "not_approved");
  const sourceMap = new Map(source.items.map(x => [x.id, x]));
  const schemaMap = new Map(schema.items.map(x => [x.id, x]));
  assert.equal(schemaMap.size, source.items.length);
  assert.deepEqual([...schemaMap.keys()].sort(), [...sourceMap.keys()].sort());
  for (const item of schema.items) {
    assert.equal(item.label, sourceMap.get(item.id).label, `source section label mismatch: ${item.id}`);
    assert.ok(Array.isArray(item.sub_items));
    for (const child of item.sub_items) {
      assert.ok(child.id.startsWith(item.id + "."), `child ID does not map to source section: ${child.id}`);
      assert.equal(child.source_item_id, item.id);
    }
  }
});

test("EMP-OCC-06 keeps income and optional hours disabled", () => {
  const hours = schema.items.find(x => x.id === "EMP-12");
  const income = schema.items.find(x => x.id === "EMP-13");
  assert.equal(hours.normalisation_status, "disabled_or_unconfigured");
  assert.equal(income.normalisation_status, "disabled_or_unconfigured");
  assert.equal(income.sub_items[0].enabled, false);
  assert.equal(schema.privacy_controls.no_income_collection_v01, true);
  assert.equal(schema.privacy_controls.no_hours_collection_by_default, true);
  assert.equal(schema.release_gates.fieldwork_authorised, false);
});

test("EMP-OCC-06 protects adults, proxy mode, categories and statistics", () => {
  assert.equal(schema.respondent_eligibility.no_direct_minor_interviews, true);
  assert.equal(schema.respondent_eligibility.no_proxy_individual_work_history, true);
  assert.equal(schema.respondent_eligibility.household_proxy_only_for_approved_aggregate_adult_counts, true);
  for (const id of ["EMP-04","EMP-05"]) {
    const child = schema.items.find(x => x.id === id).sub_items[0];
    assert.equal(child.unconfigured_state, "non_renderable");
    assert.ok(child.options_source);
  }
  assert.ok(schema.validation_rules.some(x => x.id === "EMP-VAL-005"));
  assert.equal(schema.reporting_controls.self_report_and_proxy_separate, true);
  assert.equal(schema.privacy_controls.offline_collection_enabled, false);
});
