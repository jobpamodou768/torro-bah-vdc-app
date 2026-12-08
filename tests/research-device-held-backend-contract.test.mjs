import test from "node:test";
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";

const contract = await readFile(new URL("../docs/research-device-held-backend-contract.md", import.meta.url), "utf8");

test("backend contract blocks plaintext answer storage for protected fields", () => {
  assert.match(contract, /protected_encrypted and sensitive_encrypted answers must never enter answer_value/i);
  assert.match(contract, /defaults to protected_encrypted/i);
  assert.match(contract, /client-supplied classification is ignored/i);
});
test("device recipient and recovery boundaries are explicit", () => {
  assert.match(contract, /reviewers\/verifiers must have an approved device recipient envelope/i);
  assert.match(contract, /dual-custodian recovery procedure/i);
  assert.match(contract, /cannot erase plaintext already seen/i);
});
test("aggregate calculators are limited to coded aggregate-safe responses", () => {
  assert.match(contract, /Aggregate calculators read only aggregate_safe coded responses/i);
  assert.match(contract, /repeated-query differencing controls/i);
});
