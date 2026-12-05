import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const registry = JSON.parse(await readFile(new URL("docs/questionnaires/questionnaire-catalogue-registry-v0.1.json", root), "utf8"));
const schema = JSON.parse(await readFile(new URL("docs/questionnaires/normalised/HLT-WEL-08-v0.1.schema.json", root), "utf8"));

test("HLT-WEL-08 preserves all source section IDs and exact labels", () => {
  const source = registry.instruments.find(x => x.instrument_id === "HLT-WEL-08");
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

test("HLT-WEL-08 is locked to service access and excludes personal health data", () => {
  assert.equal(schema.sensitivity, "high");
  assert.equal(schema.default_policy, "locked_until_necessity_privacy_legal_ethics_security_and_formal_vdc_approval");
  assert.equal(schema.respondent_eligibility.no_direct_minor_interviews, true);
  assert.equal(schema.privacy_controls.no_personal_health_data, true);
  assert.equal(schema.privacy_controls.no_patient_or_welfare_case_register, true);
  assert.equal(schema.reporting_controls.no_disease_or_mortality_rates, true);
  assert.equal(schema.release_gates.fieldwork_authorised, false);
});

test("HLT-WEL-08 requires consent and separately authorises provider schedule", () => {
  const actions = new Set(schema.logic_rules.map(x => x.action));
  assert.ok(actions.has("stop_without_substantive_payload"));
  assert.ok(actions.has("keep_provider_schedule_disabled_until_separate_authorisation"));
  assert.ok(actions.has("flag_restricted_supervisor_safeguarding_review_without_copying_disclosure"));
  const provider = schema.items.find(x => x.id === "HLT-12");
  assert.equal(provider.sub_items[0].enabled, false);
  assert.equal(schema.privacy_controls.offline_collection_enabled, false);
  assert.equal(schema.privacy_controls.plaintext_local_storage, false);
});
