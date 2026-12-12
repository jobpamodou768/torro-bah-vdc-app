/**
 * Aggregate-only Research data-quality checks.
 *
 * This module validates completeness and response-status counts supplied by
 * a permission-checked service. It never reads individual respondent records,
 * fetches data, or authorizes fieldwork/publication.
 */

const DIGEST = /^[0-9a-f]{64}$/;
const STATUSES = ["valid", "missing", "invalid", "notApplicable"];

function count(value, field) {
  if (!Number.isSafeInteger(value) || value < 0) {
    throw new TypeError(field + " must be a non-negative safe integer");
  }
  return value;
}

function approvedIdentity(record, label) {
  if (!record || record.status !== "approved"
    || typeof record.id !== "string" || !record.id.trim()
    || !Number.isSafeInteger(record.versionNo) || record.versionNo < 1
    || typeof record.definitionDigest !== "string" || !DIGEST.test(record.definitionDigest)) {
    throw new TypeError(label + " must be an approved immutable version with a SHA-256 digest");
  }
}

function validatePolicy(policy) {
  approvedIdentity(policy, "Quality policy");
  const rules = policy.rules;
  if (!rules
    || typeof rules.maxMissingRate !== "number"
    || !Number.isFinite(rules.maxMissingRate)
    || rules.maxMissingRate < 0 || rules.maxMissingRate > 1
    || typeof rules.maxInvalidRate !== "number"
    || !Number.isFinite(rules.maxInvalidRate)
    || rules.maxInvalidRate < 0 || rules.maxInvalidRate > 1
    || !Number.isSafeInteger(rules.minimumValidCount)
    || rules.minimumValidCount < 0) {
    throw new TypeError("Approved quality policy has invalid missing, invalid or minimum-valid thresholds");
  }
  return Object.freeze({
    maxMissingRate: rules.maxMissingRate,
    maxInvalidRate: rules.maxInvalidRate,
    minimumValidCount: rules.minimumValidCount
  });
}

function validateQuestionSource(source) {
  if (!source || typeof source.bindingId !== "string" || !source.bindingId.trim()
    || typeof source.instrumentId !== "string" || !source.instrumentId.trim()
    || typeof source.instrumentVersion !== "string" || !source.instrumentVersion.trim()
    || typeof source.instrumentDigest !== "string" || !DIGEST.test(source.instrumentDigest)
    || typeof source.questionId !== "string" || !/^[a-z][a-z0-9_]{1,39}$/.test(source.questionId)
    || source.approved !== true) {
    throw new TypeError("Every quality result requires an approved exact questionnaire source binding");
  }
  return Object.freeze({
    bindingId: source.bindingId,
    instrumentId: source.instrumentId,
    instrumentVersion: source.instrumentVersion,
    instrumentDigest: source.instrumentDigest,
    questionId: source.questionId
  });
}

function roundedRate(part, whole) {
  if (whole === 0) return null;
  // Deterministic four-decimal rate, rounded half upward using integer math.
  const scaled = (2n * BigInt(part) * 10000n + BigInt(whole)) / (2n * BigInt(whole));
  return Number(scaled) / 10000;
}

export function assessResearchDataQuality({ qualityPolicy, questionResults }) {
  approvedIdentity(qualityPolicy, "Quality policy");
  const rules = validatePolicy(qualityPolicy);
  if (!Array.isArray(questionResults) || questionResults.length === 0) {
    throw new TypeError("At least one aggregate question result is required");
  }

  const seenQuestions = new Set();
  const seenBindings = new Set();
  let questionCount = 0;
  let passCount = 0;
  let failCount = 0;

  const results = questionResults.map((item) => {
    const source = validateQuestionSource(item?.source);
    if (seenQuestions.has(source.questionId) || seenBindings.has(source.bindingId)) {
      throw new TypeError("Question and source binding identifiers must be unique within a quality assessment");
    }
    seenQuestions.add(source.questionId);
    seenBindings.add(source.bindingId);

    const eligible = count(item.eligibleCount, "eligibleCount");
    const valid = count(item.validCount, "validCount");
    const missing = count(item.missingCount, "missingCount");
    const invalid = count(item.invalidCount, "invalidCount");
    const notApplicable = count(item.notApplicableCount, "notApplicableCount");

    const classified = BigInt(valid) + BigInt(missing) + BigInt(invalid) + BigInt(notApplicable);
    if (classified !== BigInt(eligible)) {
      throw new RangeError("Valid, missing, invalid and not-applicable counts must exactly account for eligible cases");
    }

    const missingRate = roundedRate(missing, eligible);
    const invalidRate = roundedRate(invalid, eligible);
    const flags = [];
    if (eligible === 0) flags.push("no_eligible_cases");
    if (missingRate !== null && missingRate > rules.maxMissingRate) flags.push("missing_rate_exceeds_policy");
    if (invalidRate !== null && invalidRate > rules.maxInvalidRate) flags.push("invalid_rate_exceeds_policy");
    if (valid < rules.minimumValidCount) flags.push("valid_count_below_policy");

    const status = flags.length ? "fail" : "pass";
    questionCount += 1;
    if (status === "pass") passCount += 1;
    else failCount += 1;

    return Object.freeze({
      source,
      eligibleCount: eligible,
      validCount: valid,
      missingCount: missing,
      invalidCount: invalid,
      notApplicableCount: notApplicable,
      missingRate,
      invalidRate,
      status,
      flags: Object.freeze(flags)
    });
  });

  return Object.freeze({
    assessmentVersion: "research-data-quality-v1",
    qualityPolicyId: qualityPolicy.id,
    qualityPolicyVersionNo: qualityPolicy.versionNo,
    qualityPolicyDigest: qualityPolicy.definitionDigest,
    questionCount,
    passCount,
    failCount,
    overallStatus: failCount === 0 ? "pass" : "fail",
    results: Object.freeze(results)
  });
}
