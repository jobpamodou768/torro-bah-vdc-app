import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const registry = JSON.parse(await readFile(new URL("docs/questionnaires/questionnaire-catalogue-registry-v0.1.json", root), "utf8"));
const schema = JSON.parse(await readFile(new URL("docs/questionnaires/normalised/ETH-CULT-03-v0.1.schema.json", root), "utf8"));

test("ETH-CULT-03 preserves all source identifiers and exact labels", () => {
  const source = registry.instruments.find(x => x.instrument_id === "ETH-CULT-03");
  assert.ok(source);
  assert.equal(schema.instrument_id, source.instrument_id);
  assert.equal(schema.source_document, source.source_document);
  assert.equal(schema.collection_authorised, false);
  assert.equal(schema.vdc_approval_status, "not_approved");
  const sourceById = new Map(source.items.map(x => [x.id, x]));
  const schemaById = new Map(schema.items.map(x => [x.id, x]));
  assert.equal(schema.items.length, source.items.length);
  assert.equal(schemaById.size, schema.items.length);
  assert.deepEqual([...schemaById.keys()].sort(), [...sourceById.keys()].sort());
  for (const item of schema.items) {
    assert.equal(item.label, sourceById.get(item.id).label, `source wording changed: ${item.id}`);
    assert.ok(item.response_type);
    if (["single_choice", "multiple_choice"].includes(item.response_type)) {
      const configured = item.options.length > 0;
      const safelyUnconfigured = item.options.length === 0 && item.options_source && item.unconfigured_state === "non_renderable";
      assert.ok(configured || safelyUnconfigured, `choice options missing without fail-closed state: ${item.id}`);
      assert.equal(new Set(item.options.map(x => x.value)).size, item.options.length);
    }
    if (item.response_type === "none") assert.equal(item.persisted_as_answer, false);
  }
});

test("ETH-CULT-03 sensitive sections and category lists remain disabled by default", () => {
  assert.equal(schema.collection_authorised, false);
  for (const code of ["B", "C", "D"]) {
    const section = schema.sections.find(x => x.code === code);
    assert.equal(section.enabled_by_default, false);
    assert.ok(section.gate);
  }
  for (const id of ["ETH-B01", "ETH-C02", "ETH-C04", "ETH-D02"]) {
    const item = schema.items.find(x => x.id === id);
    assert.equal(item.unconfigured_state, "non_renderable");
    assert.equal(item.options.length, 0);
  }
  assert.equal(schema.privacy_controls.offline_collection_enabled, false);
  assert.equal(schema.privacy_controls.plaintext_local_storage, false);
  assert.equal(schema.release_gates.fieldwork_authorised, false);
});

test("ETH-CULT-03 consent, eligibility and withdrawal protections are present", () => {
  const actions = new Set(schema.logic_rules.map(x => x.action));
  assert.ok(actions.has("block_instrument_before_render"));
  assert.ok(actions.has("stop_without_substantive_payload"));
  assert.ok(actions.has("consent_declined_stop_and_do_not_persist_substantive_payload"));
  assert.ok(actions.has("remove_unsent_identity_payload_before_submission"));
  assert.ok(actions.has("block_submission"));
  const ids = new Set(schema.items.map(x => x.id));
  for (const item of schema.items) {
    if (item.visible_when?.question_id) assert.ok(ids.has(item.visible_when.question_id), `unknown condition reference in ${item.id}`);
    if (item.required_when?.question_id) assert.ok(ids.has(item.required_when.question_id), `unknown requiredness reference in ${item.id}`);
  }
  assert.equal(schema.respondent_eligibility.adult_only, true);
  assert.equal(schema.respondent_eligibility.self_report_only, true);
  assert.equal(schema.privacy_controls.no_identity_inference, true);
});
