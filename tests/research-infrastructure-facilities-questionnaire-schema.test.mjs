import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const registry = JSON.parse(await readFile(new URL("docs/questionnaires/questionnaire-catalogue-registry-v0.1.json", root), "utf8"));
const schema = JSON.parse(await readFile(new URL("docs/questionnaires/normalised/INF-FAC-12-v0.1.schema.json", root), "utf8"));

test("INF-FAC-12 preserves all 18 source section IDs and exact labels", () => {
  const source = registry.instruments.find(x => x.instrument_id === "INF-FAC-12");
  assert.ok(source);
  assert.equal(source.items.length, 18);
  assert.equal(schema.collection_authorised, false);
  assert.equal(schema.vdc_approval_status, "not_approved");
  assert.equal(schema.release_gates.fieldwork_authorised, false);
  const expected = new Map(source.items.map(x => [x.id, x]));
  const actual = new Map(schema.items.map(x => [x.id, x]));
  assert.equal(actual.size, source.items.length);
  assert.deepEqual([...actual.keys()].sort(), [...expected.keys()].sort());
  for (const item of schema.items) {
    assert.equal(item.label, expected.get(item.id).label, `source label mismatch: ${item.id}`);
    for (const child of item.sub_items) {
      assert.ok(child.id.startsWith(item.id + "."));
      assert.equal(child.source_item_id, item.id);
      if (child.options_source) {
        assert.deepEqual(child.options, []);
        assert.equal(child.unconfigured_state, "non_renderable");
      }
    }
  }
});

test("INF-FAC-12 separates evidence classes and limits facility observations", () => {
  assert.deepEqual(schema.evidence_classes, [
    "community_report", "authorised_visual_observation", "official_service_record",
    "qualified_technical_report", "not_assessed"
  ]);
  const evidence = schema.items.find(x => x.id === "INF-17");
  assert.equal(evidence.sub_items[0].required, true);
  assert.equal(schema.reporting_controls.evidence_class_and_reference_period_required, true);
  assert.equal(schema.validation_rules.some(x => x.rule.includes("No unsafe entry")), true);
  assert.equal(schema.privacy_controls.public_asset_and_household_records_separated, true);
});

test("INF-FAC-12 blocks personal, security-sensitive and unapproved collection", () => {
  assert.equal(schema.respondent_eligibility.no_direct_minor_interviews, true);
  assert.equal(schema.privacy_controls.no_personal_identifiers, true);
  assert.equal(schema.privacy_controls.no_security_layouts_access_codes_or_network_configurations, true);
  assert.equal(schema.privacy_controls.offline_collection_enabled, false);
  assert.equal(schema.privacy_controls.plaintext_local_storage, false);
  assert.equal(schema.reporting_controls.not_assessed_distinct_from_not_available, true);
  assert.equal(schema.release_gates.fieldwork_authorised, false);
});
