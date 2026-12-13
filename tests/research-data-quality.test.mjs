import test from "node:test";
import assert from "node:assert/strict";
import { assessResearchDataQuality } from "../preview/research-data-quality.mjs";

const policy = {
  id: "quality-policy-1",
  versionNo: 1,
  status: "approved",
  definitionDigest: "c".repeat(64),
  rules: { maxMissingRate: 0.1, maxInvalidRate: 0.02, minimumValidCount: 5 }
};
const source = {
  bindingId: "binding-1",
  instrumentId: "instrument-1",
  instrumentVersion: "3.0",
  instrumentDigest: "d".repeat(64),
  questionId: "safe_water",
  approved: true
};

test("passes complete aggregate quality counts and records policy and instrument lineage", () => {
  const report = assessResearchDataQuality({
    qualityPolicy: policy,
    questionResults: [{
      source, eligibleCount: 100, validCount: 90,
      missingCount: 5, invalidCount: 2, notApplicableCount: 3
    }]
  });
  assert.equal(report.overallStatus, "pass");
  assert.equal(report.results[0].missingRate, 0.05);
  assert.equal(report.results[0].invalidRate, 0.02);
  assert.equal(report.qualityPolicyDigest, "c".repeat(64));
  assert.equal(report.results[0].source.instrumentVersion, "3.0");
  assert.equal(Object.isFrozen(report), true);
  assert.equal(Object.isFrozen(report.results[0].flags), true);
});

test("fails when missingness, invalid responses or valid-count thresholds exceed policy", () => {
  const report = assessResearchDataQuality({
    qualityPolicy: policy,
    questionResults: [{
      source, eligibleCount: 20, validCount: 4,
      missingCount: 12, invalidCount: 2, notApplicableCount: 2
    }]
  });
  assert.equal(report.overallStatus, "fail");
  assert.deepEqual(report.results[0].flags, [
    "missing_rate_exceeds_policy",
    "invalid_rate_exceeds_policy",
    "valid_count_below_policy"
  ]);
});

test("uses deterministic four-decimal rates and treats zero eligible cases as a failure", () => {
  const report = assessResearchDataQuality({
    qualityPolicy: { ...policy, rules: { ...policy.rules, maxMissingRate: 1, maxInvalidRate: 1, minimumValidCount: 0 } },
    questionResults: [
      { source, eligibleCount: 3, validCount: 2, missingCount: 1, invalidCount: 0, notApplicableCount: 0 }
    ]
  });
  assert.equal(report.results[0].missingRate, 0.3333);

  const empty = assessResearchDataQuality({
    qualityPolicy: policy,
    questionResults: [{
      source, eligibleCount: 0, validCount: 0,
      missingCount: 0, invalidCount: 0, notApplicableCount: 0
    }]
  });
  assert.equal(empty.overallStatus, "fail");
  assert.equal(empty.results[0].missingRate, null);
  assert.deepEqual(empty.results[0].flags, ["no_eligible_cases", "valid_count_below_policy"]);
});

test("rejects unapproved policy, invalid policy thresholds and unapproved source versions", () => {
  assert.throws(() => assessResearchDataQuality({
    qualityPolicy: { ...policy, status: "draft" },
    questionResults: [{ source, eligibleCount: 1, validCount: 1, missingCount: 0, invalidCount: 0, notApplicableCount: 0 }]
  }), /approved immutable/);
  assert.throws(() => assessResearchDataQuality({
    qualityPolicy: { ...policy, rules: { ...policy.rules, maxMissingRate: 1.5 } },
    questionResults: [{ source, eligibleCount: 1, validCount: 1, missingCount: 0, invalidCount: 0, notApplicableCount: 0 }]
  }), /invalid missing/);
  assert.throws(() => assessResearchDataQuality({
    qualityPolicy: policy,
    questionResults: [{ source: { ...source, approved: false }, eligibleCount: 1, validCount: 1, missingCount: 0, invalidCount: 0, notApplicableCount: 0 }]
  }), /approved exact questionnaire/);
  assert.throws(() => assessResearchDataQuality({
    qualityPolicy: { ...policy, definitionDigest: "bad" },
    questionResults: [{ source, eligibleCount: 1, validCount: 1, missingCount: 0, invalidCount: 0, notApplicableCount: 0 }]
  }), /approved immutable/);
});

test("rejects incomplete, inconsistent, negative and unsafe count classifications", () => {
  const base = {
    qualityPolicy: policy,
    questionResults: [{ source, eligibleCount: 10, validCount: 8, missingCount: 1, invalidCount: 1, notApplicableCount: 0 }]
  };
  assert.throws(() => assessResearchDataQuality({
    ...base, questionResults: [{ ...base.questionResults[0], eligibleCount: 11 }]
  }), /exactly account/);
  assert.throws(() => assessResearchDataQuality({
    ...base, questionResults: [{ ...base.questionResults[0], missingCount: -1 }]
  }), /non-negative safe integer/);
  assert.throws(() => assessResearchDataQuality({
    ...base, questionResults: [{ ...base.questionResults[0], validCount: Number.MAX_SAFE_INTEGER + 1 }]
  }), /non-negative safe integer/);
  assert.throws(() => assessResearchDataQuality({ qualityPolicy: policy, questionResults: [] }), /At least one/);
});

test("rejects duplicate question and source identifiers and does not mutate inputs", () => {
  const input = [{
    source, eligibleCount: 10, validCount: 8, missingCount: 1, invalidCount: 1, notApplicableCount: 0
  }];
  const snapshot = structuredClone(input);
  assessResearchDataQuality({ qualityPolicy: policy, questionResults: input });
  assert.deepEqual(input, snapshot);
  assert.throws(() => assessResearchDataQuality({
    qualityPolicy: policy,
    questionResults: [input[0], { ...input[0], source: { ...source, bindingId: "binding-2" } }]
  }), /identifiers must be unique/);
});
