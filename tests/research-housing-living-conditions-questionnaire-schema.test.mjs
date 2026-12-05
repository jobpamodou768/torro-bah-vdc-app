import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const registry = JSON.parse(await readFile(new URL("docs/questionnaires/questionnaire-catalogue-registry-v0.1.json", root), "utf8"));
const schema = JSON.parse(await readFile(new URL("docs/questionnaires/normalised/HOU-LIV-10-v0.1.schema.json", root), "utf8"));

test("HOU-LIV-10 preserves all source section IDs and exact labels", () => {
  const source = registry.instruments.find(x => x.instrument_id === "HOU-LIV-10");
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

test("HOU-LIV-10 validates household counts and prevents legal inferences", () => {
  const counts = schema.items.find(x => x.id === "HOU-08").sub_items;
  assert.equal(counts.length, 2);
  for (const count of counts) {
    assert.equal(count.response_type, "integer");
    assert.equal(count.minimum, 0);
    assert.equal(count.whole_number, true);
    assert.equal(count.requires_approved_household_definition, true);
  }
  assert.equal(schema.reporting_controls.no_ownership_or_legal_tenure_inference, true);
  assert.equal(schema.reporting_controls.no_structural_safety_or_wealth_inference, true);
  assert.equal(schema.reporting_controls.no_assistance_eligibility_or_poverty_scoring, true);
});

test("HOU-LIV-10 protects household privacy and keeps fieldwork disabled", () => {
  assert.equal(schema.privacy_controls.no_personal_identifiers, true);
  assert.equal(schema.privacy_controls.no_exact_home_address_or_gps, true);
  assert.equal(schema.privacy_controls.no_property_or_identity_documents, true);
  assert.equal(schema.privacy_controls.offline_collection_enabled, false);
  assert.equal(schema.privacy_controls.plaintext_local_storage, false);
  assert.equal(schema.release_gates.fieldwork_authorised, false);
});
