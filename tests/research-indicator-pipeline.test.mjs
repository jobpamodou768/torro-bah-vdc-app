import test from "node:test";
import assert from "node:assert/strict";
import { runResearchIndicatorPipeline } from "../preview/research-indicator-pipeline.mjs";

const policy = {
  id: "quality-policy-1", versionNo: 1, status: "approved",
  definitionDigest: "c".repeat(64),
  rules: { maxMissingRate: 0.1, maxInvalidRate: 0.02, minimumValidCount: 5 }
};
const binding = {
  id: "binding-1", instrumentId: "instrument-1", instrumentVersion: "3.0",
  instrumentDigest: "d".repeat(64), questionId: "safe_water",
  sourceRole: "numerator", approved: true
};
const qualityResult = {
  source: {
    bindingId: binding.id, instrumentId: binding.instrumentId,
    instrumentVersion: binding.instrumentVersion, instrumentDigest: binding.instrumentDigest,
    questionId: binding.questionId, approved: true
  },
  eligibleCount: 100, validCount: 90, missingCount: 5, invalidCount: 2, notApplicableCount: 3
};
const version = {
  id: "indicator-version-2", indicatorId: "indicator-1", versionNo: 2,
  status: "approved", definitionDigest: "a".repeat(64),
  formulaSpec: { operation: "count" }
};
const history = {
  sequence: 1, previousHash: "0".repeat(64),
  recordedAt: "2026-12-12T16:00:00.000Z", actorId: "trusted-user-id"
};

test("runs quality, exact source-lineage check, calculation and history as one controlled flow", async () => {
  const result = await runResearchIndicatorPipeline({
    qualityPolicy: policy, questionResults: [qualityResult],
    indicatorVersion: version, sourceBindings: [binding], numeratorCount: 90,
    history
  });
  assert.equal(result.status, "calculated_and_recorded");
  assert.equal(result.qualityAssessment.overallStatus, "pass");
  assert.equal(result.calculationReceipt.value, 90);
  assert.equal(result.historyEntry.sequence, 1);
  assert.equal(result.historyEntry.qualityReference.assessmentDigest.length, 64);
  assert.equal(result.historyEntry.qualityReference.qualityPolicyDigest, policy.definitionDigest);
  assert.equal(Object.isFrozen(result), true);
});

test("blocks calculation when quality policy fails", async () => {
  await assert.rejects(runResearchIndicatorPipeline({
    qualityPolicy: policy,
    questionResults: [{ ...qualityResult, validCount: 70, missingCount: 25 }],
    indicatorVersion: version, sourceBindings: [binding], numeratorCount: 70, history
  }), /quality policy was not satisfied/);
});

test("blocks a source binding that is absent from the passing quality assessment", async () => {
  await assert.rejects(runResearchIndicatorPipeline({
    qualityPolicy: policy, questionResults: [qualityResult],
    indicatorVersion: version,
    sourceBindings: [{ ...binding, questionId: "different_question" }],
    numeratorCount: 90, history
  }), /source is missing/);
});

test("requires trusted history metadata and does not mutate supplied inputs", async () => {
  const questions = structuredClone([qualityResult]);
  const bindings = structuredClone([binding]);
  await assert.rejects(runResearchIndicatorPipeline({
    qualityPolicy: policy, questionResults: questions,
    indicatorVersion: version, sourceBindings: bindings, numeratorCount: 90
  }), /Trusted history metadata/);
  assert.deepEqual(questions, [qualityResult]);
  assert.deepEqual(bindings, [binding]);
});
