import test from "node:test";
import assert from "node:assert/strict";
import { calculateQuestionStats } from "./helpers/research-statistics-reference.mjs";

const base = {
  vdcId: "vdc-a",
  studyId: "study-1",
  questionnaireVersionId: "version-1",
  status: "verified",
  submittedAt: "2026-10-15",
  exposure: { WATER: "eligible" },
  responses: {}
};

test("counts only verified, tenant-matched, version-matched eligible interviews", () => {
  const interviews = [
    { ...base, responses: { WATER: { status: "answered", value: "BOREHOLE" } } },
    { ...base, status: "submitted", responses: { WATER: { status: "answered", value: "PIPE" } } },
    { ...base, vdcId: "vdc-b", responses: { WATER: { status: "answered", value: "PIPE" } } },
    { ...base, questionnaireVersionId: "version-2", responses: { WATER: { status: "answered", value: "PIPE" } } },
    { ...base, exposure: { WATER: "hidden_by_rule" }, responses: { WATER: { status: "answered", value: "PIPE" } } }
  ];
  const result = calculateQuestionStats({
    interviews, vdcId: "vdc-a", studyId: "study-1",
    questionnaireVersionId: "version-1", questionCode: "WATER",
    responseType: "single_choice", options: ["BOREHOLE", "PIPE"]
  });
  assert.equal(result.eligibleN, 1);
  assert.equal(result.validN, 1);
  assert.equal(result.results.find((x) => x.option === "BOREHOLE").count, 1);
});

test("preserves missing and explicit dispositions in the denominator", () => {
  const interviews = [
    { ...base, responses: { WATER: { status: "answered", value: "BOREHOLE" } } },
    { ...base, responses: {} },
    { ...base, responses: { WATER: { status: "dont_know", value: null } } },
    { ...base, responses: { WATER: { status: "prefer_not_to_answer", value: null } } },
    { ...base, responses: { WATER: { status: "not_applicable", value: null } } }
  ];
  const result = calculateQuestionStats({
    interviews, vdcId: "vdc-a", studyId: "study-1",
    questionnaireVersionId: "version-1", questionCode: "WATER",
    responseType: "single_choice", options: ["BOREHOLE"]
  });
  assert.equal(result.eligibleN, 5);
  assert.equal(result.validN, 1);
  assert.equal(result.missingN, 1);
  assert.deepEqual(result.dispositions, {
    notApplicable: 1, dontKnow: 1, preferNotToAnswer: 1
  });
});

test("multiple-response percentages use respondent denominator and can exceed 100%", () => {
  const interviews = [
    { ...base, responses: { WATER: { status: "answered", value: ["BOREHOLE", "WELL"] } } },
    { ...base, responses: { WATER: { status: "answered", value: ["BOREHOLE", "PIPE"] } } }
  ];
  const result = calculateQuestionStats({
    interviews, vdcId: "vdc-a", studyId: "study-1",
    questionnaireVersionId: "version-1", questionCode: "WATER",
    responseType: "multiple_choice", options: ["BOREHOLE", "WELL", "PIPE"]
  });
  assert.equal(result.validN, 2);
  assert.equal(result.results.find((x) => x.option === "BOREHOLE").pctOfValid, 100);
  assert.equal(result.results.reduce((sum, x) => sum + x.pctOfValid, 0), 200);
});

test("numeric summaries exclude missing and invalid values and handle empty denominators", () => {
  const interviews = [
    { ...base, exposure: { AGE: "eligible" }, responses: { AGE: { status: "answered", value: 20 } } },
    { ...base, exposure: { AGE: "eligible" }, responses: { AGE: { status: "answered", value: 30 } } },
    { ...base, exposure: { AGE: "eligible" }, responses: {} }
  ];
  const result = calculateQuestionStats({
    interviews, vdcId: "vdc-a", studyId: "study-1",
    questionnaireVersionId: "version-1", questionCode: "AGE",
    responseType: "integer"
  });
  assert.equal(result.eligibleN, 3);
  assert.equal(result.validN, 2);
  assert.equal(result.missingN, 1);
  assert.equal(result.numeric.mean, 25);
  assert.equal(result.numeric.median, 25);

  const empty = calculateQuestionStats({
    interviews: [], vdcId: "vdc-a", studyId: "study-1",
    questionnaireVersionId: "version-1", questionCode: "AGE",
    responseType: "integer"
  });
  assert.equal(empty.numeric.mean, null);
});
