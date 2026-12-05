// Synthetic-only model of repeated-query release history.
// This is NOT imported by application code and is NOT the production disclosure control.
// Tokens in these fixtures are fictional labels, never hashes of real identifiers.

function canonicalScope(candidate) {
  const required = ["vdcId", "reportingProfile", "protectedUnitType"];
  for (const key of required) {
    if (typeof candidate?.[key] !== "string" || !candidate[key].trim()) {
      throw new TypeError(`INVALID_CANDIDATE_SCOPE:${key}`);
    }
  }
  return [candidate.vdcId, candidate.reportingProfile, candidate.protectedUnitType].join("::");
}

export function evaluateSyntheticReleaseCandidate({ candidate, history }) {
  let scope;
  try {
    scope = canonicalScope(candidate);
  } catch {
    return { allowed: false, reason: "INVALID_CANDIDATE_SCOPE" };
  }
  if (!Array.isArray(candidate.protectedUnitTokens) || candidate.protectedUnitTokens.length === 0 ||
      candidate.protectedUnitTokens.some((token) => typeof token !== "string" || !token.trim()) ||
      new Set(candidate.protectedUnitTokens).size !== candidate.protectedUnitTokens.length) {
    return { allowed: false, reason: "INVALID_OR_DUPLICATE_COHORT_EVIDENCE" };
  }
  if (!Array.isArray(history)) {
    return { allowed: false, reason: "RELEASE_HISTORY_UNAVAILABLE" };
  }

  const candidateUnits = new Set(candidate.protectedUnitTokens);
  for (const prior of history) {
    // History deliberately includes published, withdrawn, corrected and superseded
    // releases: once disclosed, a release cannot be erased from differencing history.
    if (!prior || prior.historyRetained !== true || typeof prior.scope !== "string" ||
        !Array.isArray(prior.protectedUnitTokens) ||
        prior.protectedUnitTokens.some((token) => typeof token !== "string" || !token.trim())) {
      return { allowed: false, reason: "INCOMPLETE_RELEASE_HISTORY" };
    }
    if (prior.scope !== scope) continue;
    if (prior.protectedUnitTokens.length === 0) {
      return { allowed: false, reason: "PRIOR_COHORT_EVIDENCE_UNAVAILABLE" };
    }
    const overlap = prior.protectedUnitTokens.some((token) => candidateUnits.has(token));
    if (overlap) {
      return { allowed: false, reason: "OVERLAPPING_COHORT_BLOCKED" };
    }
  }
  return { allowed: true, reason: "NO_OVERLAP_IN_COMPLETE_SYNTHETIC_HISTORY" };
}

export function makeSyntheticHistoryEntry(candidate, lifecycle = "published") {
  return {
    scope: canonicalScope(candidate),
    protectedUnitTokens: [...candidate.protectedUnitTokens],
    lifecycle,
    historyRetained: true
  };
}
