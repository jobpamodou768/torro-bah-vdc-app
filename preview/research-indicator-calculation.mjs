/**
 * Deterministic Research indicator calculation core.
 *
 * This module consumes aggregate counts only; it does not read respondent
 * records, call Supabase, infer missing answers, or publish results.
 * Callers must obtain the approved immutable indicator version and its
 * exact source bindings through the permission-checked backend.
 */

const SHA256_HEX = /^[0-9a-f]{64}$/;
const SAFE_INTEGER_MAX = Number.MAX_SAFE_INTEGER;

function requireCount(value, name) {
  if (!Number.isSafeInteger(value) || value < 0) {
    throw new TypeError(name + " must be a non-negative safe integer");
  }
  return value;
}

function validateLineage(version, bindings, operation) {
  if (!version || version.status !== "approved") {
    throw new TypeError("Only an approved immutable indicator version can be calculated");
  }
  if (typeof version.id !== "string" || !version.id.trim()
    || typeof version.indicatorId !== "string" || !version.indicatorId.trim()
    || !Number.isSafeInteger(version.versionNo) || version.versionNo < 1
    || typeof version.definitionDigest !== "string"
    || !SHA256_HEX.test(version.definitionDigest)) {
    throw new TypeError("Approved indicator version lineage is incomplete or invalid");
  }
  if (!Array.isArray(bindings) || bindings.length === 0) {
    throw new TypeError("At least one exact approved questionnaire source binding is required");
  }
  const seen = new Set();
  let numeratorSources = 0;
  let denominatorSources = 0;
  const frozenBindings = bindings.map((binding) => {
    if (!binding || typeof binding.id !== "string" || !binding.id.trim()
      || typeof binding.instrumentId !== "string" || !binding.instrumentId.trim()
      || typeof binding.instrumentVersion !== "string" || !binding.instrumentVersion.trim()
      || typeof binding.instrumentDigest !== "string"
      || !SHA256_HEX.test(binding.instrumentDigest)
      || typeof binding.questionId !== "string" || !/^[a-z][a-z0-9_]{1,39}$/.test(binding.questionId)
      || !["numerator", "denominator", "disaggregation", "context"].includes(binding.sourceRole)
      || binding.approved !== true) {
      throw new TypeError("Every source binding must identify an approved exact questionnaire version and question");
    }
    if (seen.has(binding.id)) throw new TypeError("Source binding identifiers must be unique");
    seen.add(binding.id);
    if (binding.sourceRole === "numerator") numeratorSources += 1;
    if (binding.sourceRole === "denominator") denominatorSources += 1;
    return Object.freeze({
      id: binding.id,
      instrumentId: binding.instrumentId,
      instrumentVersion: binding.instrumentVersion,
      instrumentDigest: binding.instrumentDigest,
      questionId: binding.questionId,
      sourceRole: binding.sourceRole
    });
  });
  if (numeratorSources === 0) throw new TypeError("At least one numerator source binding is required");
  if (operation === "ratio" && denominatorSources === 0) {
    throw new TypeError("Ratio calculations require at least one denominator source binding");
  }
  return Object.freeze(frozenBindings);
}

export function calculateResearchIndicator({
  indicatorVersion,
  sourceBindings,
  numeratorCount,
  denominatorCount
}) {
  // Formula settings come from the approved immutable version itself; callers
  // cannot substitute a different operation or rounding rule at calculation time.
  const formula = indicatorVersion?.formulaSpec;
  if (!formula || !["count", "ratio"].includes(formula.operation)) {
    throw new TypeError("Approved indicator version must contain a supported formula specification");
  }
  const operation = formula.operation;
  const bindings = validateLineage(indicatorVersion, sourceBindings, operation);
  const numerator = requireCount(numeratorCount, "numeratorCount");

  let value;
  let denominator = null;
  let scaleFactor = 1;
  let precision = 0;

  if (operation === "count") {
    value = numerator;
  } else {
    denominator = requireCount(denominatorCount, "denominatorCount");
    if (denominator === 0) {
      throw new RangeError("A ratio cannot be calculated with a zero denominator");
    }
    scaleFactor = formula.scaleFactor;
    precision = formula.precision;
    if (!Number.isSafeInteger(scaleFactor) || scaleFactor < 1 || scaleFactor > 10000) {
      throw new TypeError("Ratio scaleFactor must be a whole number from 1 to 10,000");
    }
    if (!Number.isSafeInteger(precision) || precision < 0 || precision > 6) {
      throw new TypeError("Ratio precision must be a whole number from 0 to 6");
    }

    // Integer arithmetic avoids floating-point rounding differences.
    const factor = BigInt(scaleFactor) * (10n ** BigInt(precision));
    const dividend = BigInt(numerator) * factor;
    const divisor = BigInt(denominator);
    const roundedUnits = (2n * dividend + divisor) / (2n * divisor);
    if (roundedUnits > BigInt(SAFE_INTEGER_MAX)) {
      throw new RangeError("Calculated result exceeds the safe numeric range");
    }
    value = Number(roundedUnits) / (10 ** precision);
  }

  const receipt = Object.freeze({
    calculationVersion: "research-calculation-v1",
    indicatorId: indicatorVersion.indicatorId,
    indicatorVersionId: indicatorVersion.id,
    indicatorVersionNo: indicatorVersion.versionNo,
    definitionDigest: indicatorVersion.definitionDigest,
    operation,
    numeratorCount: numerator,
    denominatorCount: denominator,
    scaleFactor,
    precision,
    value,
    sourceBindings: bindings
  });

  return receipt;
}
