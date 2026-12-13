import test from "node:test";
import assert from "node:assert/strict";
import { createCalculationHistoryEntry, verifyCalculationHistory } from "../preview/research-calculation-history.mjs";

const receipt = {
  calculationVersion: "research-calculation-v1",
  indicatorId: "indicator-1",
  indicatorVersionId: "indicator-version-4",
  indicatorVersionNo: 4,
  definitionDigest: "a".repeat(64),
  operation: "ratio",
  numeratorCount: 30,
  denominatorCount: 40,
  scaleFactor: 100,
  precision: 2,
  value: 75,
  sourceBindings: [{ id: "binding-1", instrumentId: "instrument-1", instrumentVersion: "2.1", instrumentDigest: "b".repeat(64), questionId: "water_access", sourceRole: "numerator" }]
};
const quality = {
  assessmentVersion: "research-data-quality-v1",
  overallStatus: "pass",
  qualityPolicyId: "quality-policy-1",
  qualityPolicyDigest: "c".repeat(64),
  results: []
};
const at = "2026-12-12T15:00:00.000Z";

async function entry(sequence, previousHash = "0".repeat(64), overrides = {}) {
  return createCalculationHistoryEntry({
    calculationReceipt: receipt,
    qualityAssessment: quality,
    sequence,
    previousHash,
    recordedAt: at,
    actorId: "user-123",
    ...overrides
  });
}

test("creates and verifies a hash-linked history chain", async () => {
  const first = await entry(1);
  const second = await entry(2, first.entryHash);
  const result = await verifyCalculationHistory([first, second]);
  assert.equal(result.valid, true);
  assert.equal(result.verifiedEntries, 2);
  assert.equal(result.latestHash, second.entryHash);
  assert.equal(first.entryHash.length, 64);
});

test("detects changed calculation content, changed actor and changed timestamp", async () => {
  const first = await entry(1);
  const tampered = { ...first, actorId: "different-user" };
  const result = await verifyCalculationHistory([tampered]);
  assert.equal(result.valid, false);
  assert.equal(result.errors[0].reason, "entry_content_tampered");
  const alteredTime = await verifyCalculationHistory([{ ...first, recordedAt: "2026-12-12T15:01:00.000Z" }]);
  assert.equal(alteredTime.valid, false);
});

test("detects reordered, missing and replaced entries", async () => {
  const first = await entry(1);
  const second = await entry(2, first.entryHash);
  const third = await entry(3, second.entryHash);
  assert.equal((await verifyCalculationHistory([second, first])).valid, false);
  assert.equal((await verifyCalculationHistory([first, third])).errors[0].reason, "sequence_mismatch");
  assert.equal((await verifyCalculationHistory([first, { ...third, previousHash: "f".repeat(64) }])).valid, false);
});

test("requires canonical timestamps, actor, receipt lineage and correct genesis", async () => {
  await assert.rejects(entry(1, "f".repeat(64)), /genesis/);
  await assert.rejects(entry(1, undefined, { recordedAt: "yesterday" }), /canonical ISO/);
  await assert.rejects(entry(1, undefined, { actorId: "" }), /actorId/);
  await assert.rejects(entry(1, undefined, { calculationReceipt: { ...receipt, definitionDigest: "bad" } }), /incomplete or invalid/);
});

test("only links a passing quality assessment and rejects malformed history input", async () => {
  await assert.rejects(entry(1, undefined, { qualityAssessment: { ...quality, overallStatus: "fail" } }), /passing quality/);
  await assert.rejects(verifyCalculationHistory(null), /array/);
  const first = await entry(1);
  const broken = await verifyCalculationHistory([{ ...first, entryHash: "invalid" }]);
  assert.equal(broken.valid, false);
  assert.equal(broken.errors[0].reason, "entry_hash_invalid");
});

test("canonical hashing is independent of object key insertion order", async () => {
  const one = await entry(1);
  const body = { ...one };
  const reordered = {};
  for (const key of Object.keys(body).reverse()) reordered[key] = body[key];
  assert.equal((await verifyCalculationHistory([one])).valid, true);
  assert.equal((await verifyCalculationHistory([reordered])).valid, true);
});
