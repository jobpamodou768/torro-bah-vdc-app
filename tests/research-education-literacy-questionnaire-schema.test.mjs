import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const registry = JSON.parse(await readFile(new URL("docs/questionnaires/questionnaire-catalogue-registry-v0.1.json", root), "utf8"));
const schema = JSON.parse(await readFile(new URL("docs/questionnaires/normalised/EDU-LIT-05-v0.1.schema.json", root), "utf8"));

test("EDU-LIT-05 preserves every source identifier and exact label", () => {
  const source = registry.instruments.find(x => x.instrument_id === "EDU-LIT-05");
  assert.ok(source);
  assert.equal(schema.collection_authorised, false);
  assert.equal(schema.vdc_approval_status, "not_approved");
  const a = new Map(source.items.map(x => [x.id, x]));
  const b = new Map(schema.items.map(x => [x.id, x]));
  assert.equal(b.size, source.items.length);
  assert.deepEqual([...b.keys()].sort(), [...a.keys()].sort());
  for (const item of schema.items) {
    assert.equal(item.label, a.get(item.id).label, `label mismatch: ${item.id}`);
    if (item.response_type === "unresolved") assert.equal(item.non_renderable, true);
    if (["single_choice","multiple_choice"].includes(item.response_type)) {
      assert.ok(item.options.length || (item.options_source && item.unconfigured_state === "non_renderable"), `choice options not configured safely: ${item.id}`);
    }
    if (item.response_type === "none") assert.equal(item.persisted_as_answer, false);
  }
});

test("EDU-LIT-05 prevents child interviews and protects aggregate counts", () => {
  assert.equal(schema.respondent_eligibility.no_direct_minor_interviews, true);
  assert.equal(schema.respondent_eligibility.no_named_learner_roster, true);
  for (const id of ["EDU-B01","EDU-B02","EDU-B03","EDU-B04","EDU-B05","EDU-B08"]) {
    assert.equal(schema.items.find(x => x.id === id).non_renderable, true);
  }
  assert.ok(schema.validation_rules.some(x => x.id === "EDU-VAL-004"));
  assert.equal(schema.privacy_controls.offline_collection_enabled, false);
  assert.equal(schema.release_gates.fieldwork_authorised, false);
});

test("EDU-LIT-05 consent, response modes and adult self-report gates are explicit", () => {
  const actions = new Set(schema.logic_rules.map(x => x.action));
  assert.ok(actions.has("consent_declined_stop_and_do_not_persist_substantive_payload"));
  assert.ok(actions.has("disable_household_summary"));
  assert.ok(actions.has("enable_adult_self_report_only"));
  assert.ok(actions.has("enable_section_C"));
  assert.ok(actions.has("keep_interview_incomplete_and_do_not_submit"));
  assert.equal(schema.respondent_eligibility.adult_literacy_self_report_only, true);
});
