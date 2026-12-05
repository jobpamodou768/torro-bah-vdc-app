import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const root = new URL("../", import.meta.url);
const registry = JSON.parse(await readFile(new URL("docs/questionnaires/questionnaire-catalogue-registry-v0.1.json", root), "utf8"));
const schema = JSON.parse(await readFile(new URL("docs/questionnaires/normalised/HH-FAM-02-v0.1.schema.json", root), "utf8"));

test("HH-FAM-02 digital schema preserves every source identifier and exact source label", () => {
  const source = registry.instruments.find(x => x.instrument_id === "HH-FAM-02");
  assert.ok(source);
  assert.equal(schema.instrument_id, source.instrument_id);
  assert.equal(schema.source_document, source.source_document);
  assert.equal(schema.collection_authorised, false);
  assert.equal(schema.vdc_approval_status, "not_approved");
  const sourceById = new Map(source.items.map(x => [x.id, x]));
  const schemaById = new Map(schema.items.map(x => [x.id, x]));
  assert.equal(schema.items.length, source.items.length);
  assert.equal(schemaById.size, schema.items.length);
  assert.deepEqual([...schemaById.keys()].sort(), [...sourceById.keys()].sort());
  for (const item of schema.items) {
    assert.equal(item.label, sourceById.get(item.id).label, `source wording changed: ${item.id}`);
    assert.ok(item.response_type);
    if (["single_choice", "multiple_choice"].includes(item.response_type)) {
      const configured = item.options.length > 0;
      const safelyUnconfigured = item.options.length === 0 && item.options_source && item.unconfigured_state;
      assert.ok(configured || safelyUnconfigured, `choice options missing without fail-closed state: ${item.id}`);
      assert.equal(new Set(item.options.map(x => x.value)).size, item.options.length);
    }
  }
});

test("HH-FAM-02 consent and anonymous-member section remain fail-closed", () => {
  assert.equal(schema.collection_authorised, false);
  const section = schema.sections.find(x => x.code === "C");
  assert.equal(section.enabled_by_default, false);
  assert.equal(section.gate, "anonymous_member_slots_approved");
  for (const id of ["HH-C01","HH-C02","HH-C03","HH-C04","HH-C05","HH-C06","HH-C07"]) {
    assert.equal(schema.items.find(x => x.id === id).section_gate, "anonymous_member_slots_approved");
  }
  const consent = schema.items.find(x => x.id === "HH-A05");
  assert.equal(consent.consent_gate, true);
  assert.equal(consent.if_no, "stop_and_do_not_persist_substantive_payload");
});

test("HH-FAM-02 conditional references resolve and count fields are whole-number validated", () => {
  const ids = new Set(schema.items.map(x => x.id));
  for (const item of schema.items) {
    if (item.visible_when?.question_id) assert.ok(ids.has(item.visible_when.question_id), `unknown condition reference in ${item.id}`);
    if (item.response_type === "integer") {
      assert.equal(item.validation.whole_number, true, `integer must be whole-number validated: ${item.id}`);
      assert.ok(Number.isInteger(item.validation.minimum));
    }
  }
  assert.ok(schema.logic_rules.some(x => x.id === "HH-LOG-006"));
  assert.ok(schema.logic_rules.some(x => x.id === "HH-LOG-007"));
  assert.ok(schema.logic_rules.some(x => x.id === "HH-LOG-008"));
});
