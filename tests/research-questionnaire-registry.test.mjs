import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const registryPath = new URL("../docs/questionnaires/questionnaire-catalogue-registry-v0.1.json", import.meta.url);
const registry = JSON.parse(await readFile(registryPath, "utf8"));

test("questionnaire registry covers all 20 draft instruments with stable unique identifiers", async () => {
  assert.equal(registry.instruments.length, 20);
  assert.equal(registry.summary.instruments, 20);
  assert.equal(registry.summary.table_field_ids_q01_q05, 162);
  assert.equal(registry.summary.question_section_ids_q06_q20, 264);
  assert.equal(registry.summary.total_identifiers, 426);
  assert.equal(registry.summary.duplicate_identifiers, 0);
  assert.equal(registry.summary.approved_instruments, 0);
  assert.equal(registry.summary.real_data_authorised, false);

  const allIds = [];
  for (const instrument of registry.instruments) {
    assert.equal(instrument.status, "draft_not_approved");
    assert.equal(instrument.collection_authorised, false);
    assert.ok(instrument.items.length > 0, instrument.instrument_id);
    const source = await readFile(new URL("../" + instrument.source_document.replace(/^docs\//, "docs/"), import.meta.url), "utf8");
    for (const item of instrument.items) {
      assert.ok(source.includes(item.id), `${instrument.instrument_id}: missing source ID ${item.id}`);
      assert.ok(source.includes(item.label), `${instrument.instrument_id}: source label mismatch for ${item.id}`);
      assert.equal(item.response_schema_status, "pending_normalisation");
      allIds.push(item.id);
    }
  }
  assert.equal(allIds.length, 426);
  assert.equal(new Set(allIds).size, 426, "questionnaire identifiers must be globally unique");
});

test("registry preserves the two source-document identifier formats without conflating them", () => {
  for (const instrument of registry.instruments.slice(0, 5)) {
    assert.ok(instrument.items.every(item => item.source_format === "table_field"));
  }
  for (const instrument of registry.instruments.slice(5)) {
    assert.ok(instrument.items.every(item => item.source_format === "question_section"));
  }
  assert.match(registry.note, /combined count is not a count of equivalent question units/i);
});
