import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const registry = JSON.parse(await readFile(new URL("docs/questionnaires/questionnaire-catalogue-registry-v0.1.json", root), "utf8"));

test("all 20 normalised schemas conform to shared registry and draft-authorisation metadata", async () => {
  assert.equal(registry.instruments.length, 20);
  for (const source of registry.instruments) {
    assert.equal(source.version, "0.1-draft", `${source.instrument_id}: draft version label is not canonical`);
    const schemaPath = `docs/questionnaires/normalised/${source.instrument_id}-v0.1.schema.json`;
    const schema = JSON.parse(await readFile(new URL(schemaPath, root), "utf8"));
    assert.equal(schema.instrument_id, source.instrument_id);
    assert.equal(schema.instrument_version, source.version);
    assert.equal(schema.source_document, source.source_document);
    assert.equal(schema.source_registry_version, registry.schema_version, `${source.instrument_id}: source registry version drift`);
    assert.equal(schema.status, "draft_schema_for_technical_review");
    assert.equal(schema.vdc_approval_status, "not_approved");
    assert.equal(schema.collection_authorised, false);
    assert.equal(schema.fieldwork_authorised, false);
    assert.equal(schema.rendering_enabled, false);
    assert.equal(schema.rendering_status, "blocked_pending_formal_vdc_approval_and_fieldwork_authorisation");
    assert.ok(Array.isArray(schema.collection_units) && schema.collection_units.length > 0 && schema.collection_units.every(unit => typeof unit === "string" && unit.trim().length > 0), `${source.instrument_id}: canonical collection_units must be a non-empty string array`);

    const sourceById = new Map(source.items.map(item => [item.id, item]));
    const schemaById = new Map(schema.items.map(item => [item.source_item_id || item.id, item]));
    assert.equal(schemaById.size, schema.items.length, `${source.instrument_id}: duplicate mapped source IDs`);
    assert.deepEqual([...schemaById.keys()].sort(), [...sourceById.keys()].sort(), `${source.instrument_id}: source ID coverage mismatch`);
    for (const [id, item] of schemaById) {
      assert.equal(item.label, sourceById.get(id).label, `${source.instrument_id}: source label drift for ${id}`);
      assert.equal(item.source_provenance?.registry_label_exact, true, `${source.instrument_id}: missing exact source provenance for ${id}`);
    }
  }
});

test("PRJ-IMP-20 applies the do-not-infer-zero rule only to its baseline and target item", async () => {
  const schema = JSON.parse(await readFile(new URL("docs/questionnaires/normalised/PRJ-IMP-20-v0.1.schema.json", root), "utf8"));
  const flagged = schema.items.flatMap(item => (item.sub_items || []).filter(sub => sub.do_not_infer_zero).map(sub => sub.id));
  assert.deepEqual(flagged, ["PRJ-10.a"]);
});

test("multi-pathway collection units remain distinct in AGR-LIV-07 and WAT-SAN-11", async () => {
  for (const id of ["AGR-LIV-07", "WAT-SAN-11"]) {
    const schema = JSON.parse(await readFile(new URL(`docs/questionnaires/normalised/${id}-v0.1.schema.json`, root), "utf8"));
    assert.ok(Array.isArray(schema.collection_units));
    assert.equal(schema.collection_units.length, 2);
    assert.ok(schema.collection_units.every(unit => typeof unit === "string" && unit.trim().length > 0));
  }
});


test("all schemas expose canonical pathway, consent, and answer-state policy structures", async () => {
  for (const source of registry.instruments) {
    const schema = JSON.parse(await readFile(new URL(`docs/questionnaires/normalised/${source.instrument_id}-v0.1.schema.json`, root), "utf8"));
    assert.equal(typeof schema.respondent_pathways?.status, "string", `${source.instrument_id}: missing pathway status`);
    assert.ok(Array.isArray(schema.respondent_pathways.pathways), `${source.instrument_id}: pathways must be an array`);
    assert.equal(typeof schema.consent_and_authority?.status, "string", `${source.instrument_id}: missing consent/authority status`);
    assert.equal(schema.consent_and_authority.consent_and_authority_are_separate, true);
    assert.equal(schema.consent_and_authority.respondent_consent_does_not_authorise_third_party_disclosure, true);
    assert.ok(["text_match_candidates_only_not_executable_authorisation", "source_defined_question_ids_pending_rule_mapping_not_executable"].includes(schema.consent_and_authority.candidate_gate_reference_status), `${source.instrument_id}: candidate gate references must remain explicitly non-executable pending review`);
    assert.ok(Array.isArray(schema.consent_and_authority.candidate_consent_gate_source_ids));
    assert.ok(Array.isArray(schema.consent_and_authority.candidate_authority_gate_source_ids));
    for (const reclassified of schema.answer_state_policy.reclassified_source_states || []) {
      if (reclassified.target_dimension === "evidence_states") assert.ok(schema.answer_state_policy.evidence_states.includes(reclassified.state));
      if (reclassified.target_dimension === "interview_lifecycle_states") assert.ok(schema.answer_state_policy.interview_lifecycle_states.includes(reclassified.state));
      if (reclassified.target_dimension === "data_quality_states") assert.ok(schema.answer_state_policy.data_quality_states.includes(reclassified.state));
      if (reclassified.target_dimension === "sharing_authority_states") assert.ok(schema.consent_and_authority.sharing_authority_states.includes(reclassified.state));
    }
    assert.deepEqual(schema.answer_states, schema.answer_state_policy.question_answer_states, `${source.instrument_id}: top-level answer_states must contain only canonical question-answer states`);
    assert.equal(schema.answer_states_semantics, "canonical_question_answer_states_only");
    assert.ok(Array.isArray(schema.source_answer_states_legacy), `${source.instrument_id}: original source state list must remain traceable`);
    assert.ok(Array.isArray(schema.consent_and_authority.sharing_authority_states));
    for (const stateDimension of ["question_answer_states", "interview_lifecycle_states", "logic_eligibility_states", "evidence_states", "data_quality_states"]) {
      assert.ok(Array.isArray(schema.answer_state_policy[stateDimension]) && schema.answer_state_policy[stateDimension].length > 0, `${source.instrument_id}: empty canonical ${stateDimension}`);
    }
    assert.equal(typeof schema.answer_state_policy.state_sources?.question_answer_states, "string");
    assert.equal(typeof schema.answer_state_policy.state_sources?.interview_lifecycle_states, "string");
    assert.equal(typeof schema.answer_state_policy.state_sources?.evidence_states, "string");
    assert.equal(schema.logic_rules_status?.execution_enabled, false, `${source.instrument_id}: draft logic rules must not execute`);
    assert.equal(schema.logic_rules_status?.review_status, "pending_canonical_rule_normalisation");
    assert.equal(schema.logic_rules_status?.source_rule_count, schema.logic_rules.length);
    assert.equal(schema.validation_rules_status?.execution_enabled, false, `${source.instrument_id}: draft validators must not execute`);
    assert.equal(schema.validation_rules_status?.server_side_enforcement_enabled, false);
    assert.equal(schema.validation_rules_status?.review_status, "pending_canonical_validation_normalisation");
    assert.deepEqual(schema.logic_rules_status?.unresolved_source_item_references, []);
    for (const field of ["logic_rules", "validation_rules", "privacy_controls", "reporting_controls", "release_gates"]) {
      assert.notEqual(schema[field], undefined, `${source.instrument_id}: missing canonical ${field}`);
    }
  }
});

test("item answer states are unique and remain within the instrument question-answer dimension", async () => {
  for (const source of registry.instruments) {
    const schema = JSON.parse(await readFile(new URL(`docs/questionnaires/normalised/${source.instrument_id}-v0.1.schema.json`, root), "utf8"));
    const allowed = new Set(schema.answer_state_policy.question_answer_states);
    const visit = items => {
      for (const item of items || []) {
        const states = item.answer_states_allowed || [];
        assert.equal(new Set(states).size, states.length, `${source.instrument_id}/${item.id}: duplicate answer state`);
        for (const state of states) {
          assert.ok(allowed.has(state), `${source.instrument_id}/${item.id}: ${state} belongs outside the question-answer state dimension`);
        }
        for (const mapping of item.reclassified_source_states || []) {
          assert.ok(!states.includes(mapping.state), `${source.instrument_id}/${item.id}: reclassified state remains in question-answer allowances`);
          const targetStates = mapping.target_dimension === "sharing_authority_states"
            ? schema.consent_and_authority?.sharing_authority_states
            : schema.answer_state_policy?.[mapping.target_dimension];
          assert.ok(Array.isArray(targetStates) && targetStates.includes(mapping.state), `${source.instrument_id}/${item.id}: reclassified state is missing from ${mapping.target_dimension}`);
        }
        visit(item.sub_items);
      }
    };
    visit(schema.items);
  }
});

test("all item and child-prompt metadata is explicit and fail-closed where approval is pending", async () => {
  for (const source of registry.instruments) {
    const schema = JSON.parse(await readFile(new URL(`docs/questionnaires/normalised/${source.instrument_id}-v0.1.schema.json`, root), "utf8"));
    const visit = (items, parent = null) => {
      for (const item of items || []) {
        assert.ok(Array.isArray(item.answer_states_allowed), `${source.instrument_id}/${item.id}: answer states must be an array`);
        for (const state of item.answer_states_allowed) assert.ok(["answered", "not_known", "prefer_not_to_answer", "not_applicable", "not_observed", "not_available_from_source"].includes(state), `${source.instrument_id}/${item.id}: non-answer state ${state} appears in answer_states_allowed`);
        for (const moved of item.reclassified_source_states || []) {
          if (moved.target_dimension === "evidence_states") assert.ok(schema.answer_state_policy.evidence_states.includes(moved.state));
          if (moved.target_dimension === "interview_lifecycle_states") assert.ok(schema.answer_state_policy.interview_lifecycle_states.includes(moved.state));
          if (moved.target_dimension === "data_quality_states") assert.ok(schema.answer_state_policy.data_quality_states.includes(moved.state));
          if (moved.target_dimension === "sharing_authority_states") assert.ok(schema.consent_and_authority.sharing_authority_states.includes(moved.state));
        }
        assert.equal(typeof item.sensitivity, "string");
        assert.equal(typeof item.purpose_limitation, "string");
        assert.equal(typeof item.access_class, "string");
        assert.equal(typeof item.statistics_eligibility, "boolean");
        assert.equal(typeof item.statistics_eligibility_status, "string");
        assert.equal(typeof item.answer_states_source, "string");
        assert.equal(typeof item.enumerator_guidance?.status, "string");
        assert.equal(typeof item.normalisation_status, "string");
        assert.equal(typeof item.source_provenance, "object");
        if (parent) {
          assert.equal(item.source_provenance.source_id, parent.source_item_id || parent.id);
          assert.equal(item.source_provenance.registry_label_exact, false);
        } else {
          assert.equal(item.source_provenance.registry_label_exact, true);
        }
        if (item.response_type === "none") {
          assert.deepEqual(item.answer_states_allowed, []);
          assert.equal(item.persisted_as_answer, false, `${source.instrument_id}/${item.id}: metadata-only row must never persist as an answer`);
        }
        else assert.ok(item.answer_states_allowed.length > 0, `${source.instrument_id}/${item.id}: answerable item has no answer states`);
        assert.equal(item.statistics_eligibility, false, `${source.instrument_id}/${item.id}: statistics must remain excluded pending approval`);
        assert.equal(item.statistics_eligibility_status, "excluded_pending_indicator_denominator_and_disclosure_review");
        assert.equal(item.enumerator_guidance.status, "not_approved");
        visit(item.sub_items, item);
      }
    };
    visit(schema.items);
  }
});


test("choice prompts are either configured or explicitly non-renderable, and group containers store no answer", async () => {
  for (const source of registry.instruments) {
    const schema = JSON.parse(await readFile(new URL(`docs/questionnaires/normalised/${source.instrument_id}-v0.1.schema.json`, root), "utf8"));
    const visit = items => {
      for (const item of items || []) {
        if (item.grouping_only) {
          assert.equal(item.response_type, "none", `${source.instrument_id}/${item.id}: group container must not be answerable`);
          assert.equal(item.persisted_as_answer, false);
          assert.equal(item.required, false);
          assert.equal(typeof item.group_required, "boolean");
          assert.ok(Array.isArray(item.sub_items) && item.sub_items.length > 0);
          assert.deepEqual(item.answer_states_allowed, []);
        }
        if (["single_choice", "multiple_choice"].includes(item.response_type)) {
          const options = Array.isArray(item.options) ? item.options : [];
          if (options.length === 0) {
            assert.equal(typeof item.options_source, "string", `${source.instrument_id}/${item.id}: empty choice needs an approved option source`);
            assert.equal(item.unconfigured_state, "non_renderable", `${source.instrument_id}/${item.id}: empty choice must be non-renderable`);
          } else if (item.options_source && /placeholder|pending|requires_vdc|proposed/i.test(item.options_source)) {
            assert.equal(item.unconfigured_state, "non_renderable", `${source.instrument_id}/${item.id}: proposed options must be non-renderable`);
          }
          const values = options.map(option => option.value);
          assert.equal(new Set(values).size, values.length, `${source.instrument_id}/${item.id}: duplicate option codes`);
        }
        visit(item.sub_items);
      }
    };
    visit(schema.items);
  }
});


test("response types stay within the shared contract or an explicitly gated structured-value extension", async () => {
  const allowed = new Set(["none", "text", "integer", "decimal", "boolean", "single_choice", "multiple_choice", "date", "time", "date_range", "integer_range", "decimal_range", "location_category", "observation", "record_reference", "unresolved", "structured_value"]);
  for (const source of registry.instruments) {
    const schema = JSON.parse(await readFile(new URL(`docs/questionnaires/normalised/${source.instrument_id}-v0.1.schema.json`, root), "utf8"));
    const visit = items => {
      for (const item of items || []) {
        assert.ok(allowed.has(item.response_type), `${source.instrument_id}/${item.id}: unsupported response type ${item.response_type}`);
        assert.notEqual(item.response_type, "short_text", `${source.instrument_id}/${item.id}: short_text must use canonical text type`);
        if (item.response_type === "unresolved") {
          assert.equal(item.normalisation_status, "requires_content_review");
          assert.equal(item.unconfigured_state, "non_renderable");
        }
        if (item.response_type === "structured_value") {
          assert.equal(item.unconfigured_state, "non_renderable");
          assert.equal(item.structured_schema?.status, "pending_content_review_non_renderable");
          assert.equal(item.structured_schema?.type, "object");
          assert.equal(item.structured_schema?.additional_properties, false);
          assert.ok(Object.keys(item.structured_schema?.properties || {}).length > 0);
          for (const property of Object.values(item.structured_schema.properties)) assert.equal(property.type, "unresolved");
        }
        visit(item.sub_items);
      }
    };
    visit(schema.items);
  }
});


test("logic and validation references resolve to source or child item IDs", async () => {
  for (const source of registry.instruments) {
    const schema = JSON.parse(await readFile(new URL(`docs/questionnaires/normalised/${source.instrument_id}-v0.1.schema.json`, root), "utf8"));
    const itemIds = new Set();
    const visitItems = items => {
      for (const item of items || []) {
        itemIds.add(item.id);
        visitItems(item.sub_items);
      }
    };
    visitItems(schema.items);
    for (const field of ["logic_rules", "validation_rules"]) {
      const serialised = JSON.stringify(schema[field] || []);
      const references = serialised.matchAll(/(?<![A-Z-])[A-Z]{2,5}-[A-Z]?\d{2}(?:\.[a-z])?\b/g);
      for (const match of references) {
        assert.ok(itemIds.has(match[0]), `${source.instrument_id}: ${field} references unknown item ${match[0]}`);
      }
    }
  }
});
