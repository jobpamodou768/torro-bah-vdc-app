import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const registry = JSON.parse(await readFile(new URL("docs/questionnaires/questionnaire-catalogue-registry-v0.1.json", root), "utf8"));
const schema = JSON.parse(await readFile(new URL("docs/questionnaires/normalised/WAT-SAN-11-v0.1.schema.json", root), "utf8"));

test("WAT-SAN-11 preserves all source section IDs and exact labels", () => {
  const source = registry.instruments.find(x => x.instrument_id === "WAT-SAN-11");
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

test("WAT-SAN-11 separates household reports from public-point observations", () => {
  const point = schema.items.find(x => x.id === "WAT-16");
  assert.equal(point.normalisation_status, "separate_authorisation_required");
  assert.equal(point.sub_items[0].enabled, false);
  assert.equal(point.sub_items[0].non_renderable, true);
  assert.equal(schema.privacy_controls.household_and_public_asset_records_separated, true);
  assert.equal(schema.release_gates.WAT_16_public_asset_authority_and_observation_protocol_separately_approved, true);
});

test("WAT-SAN-11 prohibits unsafe water claims and unauthorised sensitive collection", () => {
  assert.equal(schema.reporting_controls.no_safe_or_potable_claim_from_survey, true);
  assert.equal(schema.reporting_controls.no_disease_or_contamination_inference, true);
  assert.equal(schema.privacy_controls.no_exact_household_location_or_routes, true);
  assert.equal(schema.privacy_controls.no_unapproved_water_samples_or_lab_results, true);
  assert.equal(schema.privacy_controls.offline_collection_enabled, false);
  assert.equal(schema.privacy_controls.plaintext_local_storage, false);
  assert.equal(schema.release_gates.fieldwork_authorised, false);
});
