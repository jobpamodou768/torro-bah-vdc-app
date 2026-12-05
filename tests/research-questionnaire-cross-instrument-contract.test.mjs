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
