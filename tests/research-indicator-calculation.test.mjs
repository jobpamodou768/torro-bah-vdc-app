import test from "node:test";
import assert from "node:assert/strict";
import { calculateResearchIndicator } from "../preview/research-indicator-calculation.mjs";

const version = {
  id: "version-1",
  indicatorId: "indicator-1",
  versionNo: 2,
  status: "approved",
  definitionDigest: "a".repeat(64)
};
const bindings = [
  {
    id: "binding-num",
    instrumentId: "instrument-1",
    instrumentVersion: "2.0",
    instrumentDigest: "b".repeat(64),
    questionId: "water_access",
    sourceRole: "numerator",
    approved: true
  },
  {
    id: "binding-den",
    instrumentId: "instrument-1",
    instrumentVersion: "2.0",
    instrumentDigest: "b".repeat(64),
    questionId: "valid_households",
    sourceRole: "denominator",
    approved: true
  }
];

test("calculates a count and records immutable indicator and source lineage", () => {
  const receipt = calculateResearchIndicator({
    indicatorVersion: version,
    sourceBindings: [bindings[0]],
    formula: { operation: "count" },
    numeratorCount: 17
  });
  assert.equal(receipt.value, 17);
  assert.equal(receipt.operation, "count");
  assert.equal(receipt.indicatorVersionId, "version-1");
  assert.equal(receipt.definitionDigest, "a".repeat(64));
  assert.equal(receipt.sourceBindings[0].questionId, "water_access");
  assert.equal(Object.isFrozen(receipt), true);
  assert.equal(Object.isFrozen(receipt.sourceBindings), true);
});

test("calculates a ratio using exact integer rounding and explicit scale", () => {
  const receipt = calculateResearchIndicator({
    indicatorVersion: version,
    sourceBindings: bindings,
    formula: { operation: "ratio", scaleFactor: 100, precision: 2 },
    numeratorCount: 1,
    denominatorCount: 3
  });
  assert.equal(receipt.value, 33.33);
  assert.equal(receipt.scaleFactor, 100);
  assert.equal(receipt.precision, 2);
  assert.equal(receipt.denominatorCount, 3);
});

test("rounds half upward deterministically and supports non-percent ratios", () => {
  const receipt = calculateResearchIndicator({
    indicatorVersion: version,
    sourceBindings: bindings,
    formula: { operation: "ratio", scaleFactor: 1, precision: 2 },
    numeratorCount: 1,
    denominatorCount: 8
  });
  assert.equal(receipt.value, 0.13);
});

test("rejects unapproved versions, missing or malformed lineage and missing formula", () => {
  assert.throws(() => calculateResearchIndicator({
    indicatorVersion: { ...version, status: "draft" },
    sourceBindings: bindings, formula: { operation: "count" }, numeratorCount: 1
  }), /approved immutable/);
  assert.throws(() => calculateResearchIndicator({
    indicatorVersion: { ...version, definitionDigest: "bad" },
    sourceBindings: bindings, formula: { operation: "count" }, numeratorCount: 1
  }), /lineage/);
  assert.throws(() => calculateResearchIndicator({
    indicatorVersion: version, sourceBindings: [], formula: { operation: "count" }, numeratorCount: 1
  }), /source binding/);
  assert.throws(() => calculateResearchIndicator({
    indicatorVersion: version, sourceBindings: [{ ...bindings[0], approved: false }],
    formula: { operation: "count" }, numeratorCount: 1
  }), /approved exact questionnaire/);
  assert.throws(() => calculateResearchIndicator({
    indicatorVersion: version, sourceBindings: [bindings[0], bindings[0]],
    formula: { operation: "count" }, numeratorCount: 1
  }), /unique/);
  assert.throws(() => calculateResearchIndicator({
    indicatorVersion: version, sourceBindings: bindings, formula: {}, numeratorCount: 1
  }), /Supported calculation/);
});

test("rejects invalid counts, zero denominator, invalid scale and precision", () => {
  const base = {
    indicatorVersion: version, sourceBindings: bindings,
    formula: { operation: "ratio", scaleFactor: 100, precision: 2 },
    numeratorCount: 1, denominatorCount: 0
  };
  assert.throws(() => calculateResearchIndicator(base), /zero denominator/);
  assert.throws(() => calculateResearchIndicator({ ...base, numeratorCount: -1, denominatorCount: 2 }), /non-negative/);
  assert.throws(() => calculateResearchIndicator({ ...base, numeratorCount: 1.5, denominatorCount: 2 }), /non-negative/);
  assert.throws(() => calculateResearchIndicator({ ...base, denominatorCount: Number.MAX_SAFE_INTEGER + 1 }), /non-negative/);
  assert.throws(() => calculateResearchIndicator({ ...base, denominatorCount: 2, formula: { operation: "ratio", scaleFactor: 0, precision: 2 } }), /scaleFactor/);
  assert.throws(() => calculateResearchIndicator({ ...base, denominatorCount: 2, formula: { operation: "ratio", scaleFactor: 100, precision: 7 } }), /precision/);
});

test("does not mutate caller-owned indicator metadata or source bindings", () => {
  const inputVersion = structuredClone(version);
  const inputBindings = structuredClone(bindings);
  calculateResearchIndicator({
    indicatorVersion: inputVersion,
    sourceBindings: inputBindings,
    formula: { operation: "ratio", scaleFactor: 100, precision: 1 },
    numeratorCount: 4,
    denominatorCount: 5
  });
  assert.deepEqual(inputVersion, version);
  assert.deepEqual(inputBindings, bindings);
});
