import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const base = new URL("../docs/questionnaires/", import.meta.url);
const registry = JSON.parse(await readFile(new URL("questionnaire-catalogue-registry-v0.1.json", base), "utf8"));
const schema = JSON.parse(await readFile(new URL("normalised/POP-DEM-01-v0.1.schema.json", base), "utf8"));
const source = await readFile(new URL("01-population-demographics-v0.1.md", base), "utf8");

test("POP-DEM-01 schema maps every source identifier and label exactly once", () => {
  const catalogue = registry.instruments.find(x => x.instrument_id === "POP-DEM-01");
  assert.equal(catalogue.response_schema_path, "docs/questionnaires/normalised/POP-DEM-01-v0.1.schema.json");
  assert.equal(catalogue.response_schema_status, "draft_schema_for_technical_review");
  assert.equal(schema.status, "draft_schema_for_technical_review");
  assert.equal(schema.vdc_approval_status, "not_approved");
  assert.equal(schema.collection_authorised, false);
  assert.equal(schema.items.length, 36);
  const schemaIds = schema.items.map(x => x.id);
  assert.equal(new Set(schemaIds).size, 36);
  assert.deepEqual(schemaIds.sort(), catalogue.items.map(x => x.id).sort());
  for (const item of schema.items) {
    const sourceItem = catalogue.items.find(x => x.id === item.id);
    assert.equal(item.label, sourceItem.label, item.id + " registry label");
    assert.ok(source.includes(item.id), item.id + " source ID");
    assert.ok(source.includes(item.label), item.id + " source label");
  }
});

test("POP-DEM-01 schema preserves consent, sensitive section gates and distinct answer states", () => {
  const consent = schema.items.find(x => x.id === "POP-A05");
  assert.equal(consent.consent_gate, true);
  assert.equal(consent.if_no, "stop_and_do_not_save_answer_payload");
  for (const id of ["POP-E01", "POP-E02", "POP-E03", "POP-E04"]) {
    assert.equal(schema.items.find(x => x.id === id).section_gate, "vital_events_approved");
  }
  assert.ok(schema.answer_states.includes("not_known"));
  assert.ok(schema.answer_states.includes("prefer_not_to_answer"));
  assert.ok(schema.answer_states.includes("not_applicable"));
  assert.ok(schema.answer_states.includes("answered"));
  assert.equal(schema.implementation_constraints.no_plaintext_localstorage, true);
  assert.equal(schema.implementation_constraints.offline_collection_enabled, false);
});

test("POP-DEM-01 conditional and cross-field rules are explicit and reference known questions", () => {
  const ids = new Set(schema.items.map(x => x.id));
  for (const item of schema.items) {
    if (item.visible_when) assert.ok(ids.has(item.visible_when.question_id), item.id + " parent");
  }
  for (const rule of schema.cross_field_validations) {
    for (const id of rule.sources || [rule.source]) assert.ok(ids.has(id), rule.id + " source " + id);
    assert.ok(ids.has(rule.target), rule.id + " target");
  }
  assert.equal(schema.cross_field_validations.find(x => x.id === "POP-AGE-RECONCILIATION").on_failure, "show_difference_and_request_review; never_auto_adjust");
});
