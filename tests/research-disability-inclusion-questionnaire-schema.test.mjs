import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const registry = JSON.parse(await readFile(new URL("docs/questionnaires/questionnaire-catalogue-registry-v0.1.json", root), "utf8"));
const schema = JSON.parse(await readFile(new URL("docs/questionnaires/normalised/DIS-INC-09-v0.1.schema.json", root), "utf8"));

test("DIS-INC-09 preserves all source section IDs and exact labels", () => {
  const source = registry.instruments.find(x => x.instrument_id === "DIS-INC-09");
  assert.ok(source);
  assert.equal(schema.collection_authorised, false);
  assert.equal(schema.vdc_approval_status, "not_approved");
  const a = new Map(source.items.map(x => [x.id, x]));
  const b = new Map(schema.items.map(x => [x.id, x]));
  assert.equal(b.size, source.items.length);
  assert.deepEqual([...b.keys()].sort(), [...a.keys()].sort());
  for (const item of schema.items) {
    assert.equal(item.label, a.get(item.id).label, `source section label mismatch: ${item.id}`);
    for (const child of item.sub_items) {
      assert.ok(child.id.startsWith(item.id + "."));
      assert.equal(child.source_item_id, item.id);
      if (child.options_source) assert.equal(child.unconfigured_state, "non_renderable");
    }
  }
});

test("DIS-INC-09 separately locks sensitive functional self-report", () => {
  const item = schema.items.find(x => x.id === "DIS-08");
  assert.equal(item.normalisation_status, "separately_disabled_high_sensitivity");
  assert.equal(item.sub_items[0].enabled, false);
  assert.equal(item.sub_items[0].non_renderable, true);
  assert.equal(schema.respondent_eligibility.no_direct_minor_interviews, true);
  assert.equal(schema.respondent_eligibility.no_proxy_child_disability_information, true);
});

test("DIS-INC-09 prevents identification, inference and unsafe collection", () => {
  assert.equal(schema.privacy_controls.no_household_member_or_named_disabled_person_register, true);
  assert.equal(schema.privacy_controls.no_diagnosis_or_medical_history, true);
  assert.equal(schema.privacy_controls.no_photos_audio_video_or_biometrics, true);
  assert.equal(schema.privacy_controls.offline_collection_enabled, false);
  assert.equal(schema.privacy_controls.plaintext_local_storage, false);
  assert.equal(schema.reporting_controls.no_disability_prevalence_claims_from_convenience_samples, true);
  assert.equal(schema.release_gates.fieldwork_authorised, false);
});
