import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const registry = JSON.parse(await readFile(new URL("docs/questionnaires/questionnaire-catalogue-registry-v0.1.json", root), "utf8"));
const schema = JSON.parse(await readFile(new URL("docs/questionnaires/normalised/POP-DEM-01-v0.1.schema.json", root), "utf8"));

test("POP-DEM-01 digital schema preserves every source registry identifier and label", () => {
  const source = registry.instruments.find(x => x.instrument_id === "POP-DEM-01");
  assert.ok(source);
  assert.equal(schema.instrument_id, source.instrument_id);
  assert.equal(schema.instrument_version, source.version);
  assert.equal(schema.source_document, source.source_document);
  assert.equal(schema.collection_authorised, false);
  assert.equal(schema.vdc_approval_status, "not_approved");

  const sourceById = new Map(source.items.map(x => [x.id, x]));
  const schemaById = new Map(schema.items.map(x => [x.id, x]));
  assert.equal(schema.items.length, source.items.length);
  assert.equal(schemaById.size, schema.items.length, "schema item IDs must be unique");
  assert.deepEqual([...schemaById.keys()].sort(), [...sourceById.keys()].sort());

  for (const item of schema.items) {
    const original = sourceById.get(item.id);
    assert.equal(item.label, original.label, `source wording changed for ${item.id}`);
    assert.ok(["none", "single_choice", "multiple_choice", "integer", "decimal", "short_text", "text", "date", "integer_range", "decimal_range"].includes(item.response_type), `unsupported response type for ${item.id}`);
    if (["single_choice", "multiple_choice"].includes(item.response_type)) {
      const hasOptions = Array.isArray(item.options) && item.options.length > 0;
      const safelyUnconfigured = Array.isArray(item.options) && item.options.length === 0 && typeof item.options_source === "string" && typeof item.unconfigured_state === "string" && typeof item.required_when === "string";
      assert.ok(hasOptions || safelyUnconfigured, `choice item has neither options nor a fail-closed configuration: ${item.id}`);
      const values = item.options.map(x => x.value);
      assert.equal(new Set(values).size, values.length, `duplicate option value: ${item.id}`);
    }
    if (item.response_type === "integer" && item.validation) {
      assert.equal(item.validation.whole_number, true, `integer validation must preserve whole-number semantics: ${item.id}`);
      if (item.validation.minimum !== undefined) assert.ok(Number.isInteger(item.validation.minimum));
      if (item.validation.maximum !== undefined) assert.ok(Number.isInteger(item.validation.maximum));
    }
  }
});

test("POP-DEM-01 conditional question references resolve within the same instrument", () => {
  const ids = new Set(schema.items.map(x => x.id));
  for (const item of schema.items) {
    for (const key of ["visible_when", "enabled_when", "required_when"]) {
      const rule = item[key];
      if (rule?.question_id) assert.ok(ids.has(rule.question_id), `${item.id} references unknown question ${rule.question_id}`);
    }
  }
});

test("POP-DEM-01 sensitive aggregate vital-event questions remain gated", () => {
  for (const id of ["POP-E01", "POP-E02", "POP-E03", "POP-E04"]) {
    const item = schema.items.find(x => x.id === id);
    assert.ok(item, `missing gated item ${id}`);
    assert.equal(item.section_gate, "vital_events_approved");
  }
  assert.equal(schema.collection_authorised, false);
});
