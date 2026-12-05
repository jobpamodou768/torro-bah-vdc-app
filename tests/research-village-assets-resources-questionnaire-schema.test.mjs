import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
const root=new URL("../",import.meta.url);
const registry=JSON.parse(await readFile(new URL("docs/questionnaires/questionnaire-catalogue-registry-v0.1.json",root),"utf8"));
const schema=JSON.parse(await readFile(new URL("docs/questionnaires/normalised/VIL-AST-19-v0.1.schema.json",root),"utf8"));
test("VIL-AST-19 preserves all registered source IDs and exact labels",()=>{const src=registry.instruments.find(x=>x.instrument_id==="VIL-AST-19");assert.ok(src);assert.equal(src.items.length,20);assert.equal(schema.items.length,20);for(const item of schema.items){const original=src.items.find(x=>x.id===item.id);assert.ok(original);assert.equal(item.label,original.label);assert.equal(item.sub_items[0].source_item_id,item.id);}});
test("VIL-AST-19 separates ownership, custody, use and evidence",()=>{assert.equal(schema.asset_record_model.ownership_control!==schema.asset_record_model.custody_stewardship,true);assert.equal(schema.validation_rules.some(x=>x.includes("does not establish legal ownership")),true);assert.equal(schema.release_gates.fieldwork_authorised,false);});
test("VIL-AST-19 protects sensitive locations, restricted evidence and unsafe assumptions",()=>{assert.equal(schema.privacy_controls.no_sensitive_location_or_exact_gps_storage,true);assert.equal(schema.privacy_controls.restricted_evidence_remains_in_authorised_source_system,true);assert.equal(schema.validation_rules.some(x=>x.includes("Condition descriptions are non-technical")),true);assert.equal(schema.privacy_controls.offline_collection_enabled,false);assert.equal(schema.privacy_controls.plaintext_local_storage,false);});
