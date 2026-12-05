// Test-only reference implementation. Not imported by the application runtime.
// Mirrors the intended server-side statistical contract using synthetic records.

const DISPOSITIONS = new Set([
  "not_applicable",
  "dont_know",
  "prefer_not_to_answer"
]);

function median(values) {
  const sorted = [...values].sort((a, b) => a - b);
  if (!sorted.length) return null;
  const mid = Math.floor(sorted.length / 2);
  return sorted.length % 2
    ? sorted[mid]
    : (sorted[mid - 1] + sorted[mid]) / 2;
}

export function calculateQuestionStats({
  interviews,
  vdcId,
  studyId,
  questionnaireVersionId,
  questionCode,
  responseType,
  options = [],
  periodStart = null,
  periodEnd = null
}) {
  const eligibleInterviews = interviews.filter((interview) => {
    if (interview.status !== "verified") return false;
    if (interview.vdcId !== vdcId || interview.studyId !== studyId) return false;
    if (interview.questionnaireVersionId !== questionnaireVersionId) return false;
    if (interview.sensitiveQuestions?.includes(questionCode)) return false;
    if (interview.exposure?.[questionCode] !== "eligible") return false;
    const date = interview.submittedAt;
    if (periodStart && (!date || date < periodStart)) return false;
    if (periodEnd && (!date || date > periodEnd)) return false;
    return true;
  });

  const result = {
    questionCode,
    responseType,
    eligibleN: eligibleInterviews.length,
    validN: 0,
    missingN: 0,
    dispositions: {
      notApplicable: 0,
      dontKnow: 0,
      preferNotToAnswer: 0
    },
    results: []
  };

  const validValues = [];
  const optionCounts = new Map((responseType === "boolean" ? ["yes", "no"] : options).map((option) => [option, 0]));

  for (const interview of eligibleInterviews) {
    const response = interview.responses?.[questionCode];
    if (!response) {
      result.missingN += 1;
      continue;
    }

    if (DISPOSITIONS.has(response.status)) {
      if (response.status === "not_applicable") result.dispositions.notApplicable += 1;
      if (response.status === "dont_know") result.dispositions.dontKnow += 1;
      if (response.status === "prefer_not_to_answer") result.dispositions.preferNotToAnswer += 1;
      continue;
    }

    if (response.status !== "answered") {
      result.missingN += 1;
      continue;
    }

    const value = response.value;
    if (responseType === "single_choice") {
      if (typeof value !== "string" || !optionCounts.has(value)) {
        result.missingN += 1;
        continue;
      }
      optionCounts.set(value, optionCounts.get(value) + 1);
      result.validN += 1;
      validValues.push(value);
    } else if (responseType === "multiple_choice") {
      if (!Array.isArray(value) || value.some((v) => typeof v !== "string" || !optionCounts.has(v))) {
        result.missingN += 1;
        continue;
      }
      const uniqueValues = [...new Set(value)];
      for (const option of uniqueValues) optionCounts.set(option, optionCounts.get(option) + 1);
      result.validN += 1;
      validValues.push(uniqueValues);
    } else if (responseType === "boolean") {
      if (typeof value !== "boolean") {
        result.missingN += 1;
        continue;
      }
      const key = value ? "yes" : "no";
      optionCounts.set(key, (optionCounts.get(key) || 0) + 1);
      result.validN += 1;
      validValues.push(value);
    } else if (responseType === "integer" || responseType === "decimal") {
      if (typeof value !== "number" || !Number.isFinite(value) ||
          (responseType === "integer" && !Number.isInteger(value))) {
        result.missingN += 1;
        continue;
      }
      validValues.push(value);
      result.validN += 1;
    } else {
      result.missingN += 1;
    }
  }

  if (["single_choice", "multiple_choice", "boolean"].includes(responseType)) {
    result.results = [...optionCounts.entries()].map(([option, count]) => ({
      option,
      count,
      pctOfValid: result.validN ? (count / result.validN) * 100 : null,
      pctOfEligible: result.eligibleN ? (count / result.eligibleN) * 100 : null
    }));
    if (responseType === "boolean") {
      result.results = result.results.filter((item) => item.option === "yes" || item.option === "no");
    }
  }

  if (responseType === "integer" || responseType === "decimal") {
    const sorted = [...validValues].sort((a, b) => a - b);
    result.numeric = {
      mean: sorted.length ? sorted.reduce((sum, value) => sum + value, 0) / sorted.length : null,
      median: median(sorted),
      min: sorted.length ? sorted[0] : null,
      max: sorted.length ? sorted[sorted.length - 1] : null
    };
  }

  return result;
}
