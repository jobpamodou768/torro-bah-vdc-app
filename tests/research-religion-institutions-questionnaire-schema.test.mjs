import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const registry = JSON.parse(await readFile(new URL("docs/questionnaires/questionnaire-catalogue-registry-v0.1.json", root), "utf8"));
const schema = JSON.parse(await readFile(new URL("docs/questionnaires/normalised/REL-INS-04-v0.1.schema.json", root), "utf8"));

test("REL-INS-04 preserves all source identifiers and exact labels", () => {
  const source = registry.instruments.find(x => x.instrument_id === "REL-INS-04");
  assert.ok(source);
  assert.equal(schema.instrument_id, source.instrument_id);
  assert.equal(schema.collection_authorised, false);
  assert.equal(schema.vdc_approval_status, "not_approved");
  const bySource = new Map(source.items.map(x => [x.id, x]));
  const bySchema = new Map(schema.items.map(x => [x.id, x]));
  assert.equal(bySchema.size, source.items.length);
  assert.deepEqual([...bySchema.keys()].sort(), [...bySource.keys()].sort());
  for (const item of schema.items) {
    assert.equal(item.label, bySource.get(item.id).label, `label mismatch: ${item.id}`);
    if (["single_choice", "multiple_choice", "location_category"].includes(item.response_type)) {
      assert.ok(item.options.length || (item.options_source && item.unconfigured_state === "non_renderable"), `unconfigured choice is not fail-closed: ${item.id}`);
    }
    if (item.response_type === "unresolved") assert.equal(item.non_renderable, true);
  }
});

test("REL-INS-04 institution inventory and individual belief data are separated", () => {
  const a = schema.sections.find(x => x.code === "A");
  const b = schema.sections.find(x => x.code === "B");
  assert.equal(a.enabled_by_default, false);
  assert.equal(b.enabled_by_default, false);
  assert.ok(a.gate);
  assert.ok(b.gate);
  assert.equal(schema.privacy_controls.individual_belief_collection_default, false);
  assert.equal(schema.privacy_controls.no_belief_register, true);
  assert.equal(schema.reporting_controls.no_adherent_estimates, true);
  assert.equal(schema.release_gates.fieldwork_authorised, false);
});

test("REL-INS-04 directory consent, authority and sensitive belief safeguards are explicit", () => {
  const actions = new Set(schema.logic_rules.map(x => x.action));
  assert.ok(actions.has("do_not_publish_or_list_in_directory"));
  assert.ok(actions.has("stop_institutional_claims_and_route_to_verification"));
  assert.ok(actions.has("block_part_b_before_render"));
  assert.ok(actions.has("consent_declined_stop_and_do_not_persist_belief_response"));
  assert.ok(actions.has("exclude_belief_answer_from_all_aggregate_analysis"));
  assert.ok(actions.has("invoke_approved_withdrawal_and_deletion_workflow"));
  assert.equal(schema.privacy_controls.offline_collection_enabled, false);
  assert.equal(schema.privacy_controls.plaintext_local_storage, false);
});

test("REL-INS-04 maps both source-defined pathways and their separate authority/consent gates without enabling collection", () => {
  assert.equal(schema.respondent_pathways.status, "mapped_from_existing_separate_collection_pathways_pending_vdc_review");
  assert.deepEqual(schema.respondent_pathways.pathways.map(x => x.id), ["institution_representative_part_a", "adult_self_description_part_b"]);
  const partA = schema.respondent_pathways.pathways[0];
  const partB = schema.respondent_pathways.pathways[1];
  assert.equal(partA.authority_required, true);
  assert.equal(partA.publication_permission_separate_from_contact_permission, true);
  assert.equal(partB.minimum_age, 18);
  assert.equal(partB.self_report_only, true);
  assert.equal(partB.consent_required, true);
  assert.equal(partB.separate_sensitive_research_authorisation_required, true);
  assert.equal(partA.enabled_by_default, false);
  assert.equal(partB.enabled_by_default, false);
  assert.deepEqual(schema.consent_and_authority.candidate_consent_gate_source_ids, ["REL-A04", "REL-A11", "REL-A12", "REL-B03", "REL-B04", "REL-B05"]);
  assert.deepEqual(schema.consent_and_authority.candidate_authority_gate_source_ids, ["REL-A02", "REL-B01", "REL-B02"]);
  assert.equal(schema.consent_and_authority.candidate_gate_reference_status, "source_defined_question_ids_pending_rule_mapping_not_executable");
  assert.equal(schema.consent_and_authority.consent_and_authority_are_separate, true);
  assert.equal(schema.collection_authorised, false);
  assert.equal(schema.release_gates.fieldwork_authorised, false);
});

