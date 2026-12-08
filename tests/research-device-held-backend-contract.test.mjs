import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const contract = await readFile(new URL("../docs/research-device-held-backend-contract.md", import.meta.url), "utf8");
const schema = await readFile(new URL("../docs/sql-drafts/research-community-intelligence-schema-draft.sql", import.meta.url), "utf8");
const rpc = await readFile(new URL("../docs/sql-drafts/research-community-intelligence-rpc-draft.sql", import.meta.url), "utf8");
const calculator = await readFile(new URL("../docs/sql-drafts/research-community-intelligence-automatic-calculator.sql", import.meta.url), "utf8");

test("backend contract explicitly blocks plaintext answer storage for protected fields", () => {
  assert.match(contract, /protected_encrypted and sensitive_encrypted answers must never enter answer_value/i);
  assert.match(contract, /defaults to protected_encrypted/i);
  assert.match(contract, /client-supplied classification is ignored/i);
});
test("current SQL drafts are explicitly identified as incompatible and non-deployable", () => {
  assert.match(schema, /answer_value jsonb/i);
  assert.match(rpc, /answer_value/);
  assert.match(contract, /Confirmed implementation mismatch/);
  assert.match(contract, /no database migration or live collection is authorised/i);
});
test("calculator design is required to consume aggregate-safe responses only", () => {
  assert.match(calculator, /research_responses/);
  assert.match(contract, /Aggregate calculators read only aggregate_safe coded responses/i);
  assert.match(contract, /repeated-query differencing controls/i);
});
