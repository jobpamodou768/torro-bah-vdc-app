// Synthetic-only model of repeated-query release history.
// This is NOT imported by application code and is NOT the production disclosure control.
// Tokens in these fixtures are fictional labels, never hashes of real identifiers.

function canonicalScope(candidate) {
  const required = ["vdcId", "protectedUnitType"];
  for (const key of required) {
    if (typeof candidate?.[key] !== "string" || !candidate[key].trim()) {
      throw new TypeError(`INVALID_CANDIDATE_SCOPE:${key}`);
    }
  }
  // Profile/study/period labels are deliberately excluded: changing them must not reset history.\n  return [candidate.vdcId, candidate.protectedUnitType].join("::");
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
        !Array.isArray(prior.protectedUnitTokens) || prior.protectedUnitTokens.length === 0 ||
        prior.protectedUnitTokens.some((token) => typeof token !== "string" || !token.trim())) {
      return { allowed: false, reason: "INCOMPLETE_RELEASE_HISTORY" };
    }
    if (prior.scope !== scope) continue;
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

/**
 * Synthetic-only publication binding check. It models the invariant that an
 * approval must refer to the exact server-built candidate, content digest and
 * policy version. It is not a production authorization function.
 */
export function evaluateSyntheticPublication({ candidate, decision, approval }) {
  if (!candidate || candidate.source !== "server_calculated" ||
      typeof candidate.candidateId !== "string" || !candidate.candidateId ||
      typeof candidate.contentHash !== "string" || !candidate.contentHash ||
      typeof candidate.policyVersion !== "string" || !candidate.policyVersion) {
    return { allowed: false, reason: "UNTRUSTED_OR_INCOMPLETE_CANDIDATE" };
  }
  if (!decision || decision.allowed !== true ||
      decision.candidateId !== candidate.candidateId ||
      decision.contentHash !== candidate.contentHash ||
      decision.policyVersion !== candidate.policyVersion) {
    return { allowed: false, reason: "MISSING_OR_STALE_DISCLOSURE_DECISION" };
  }
  if (!approval || approval.approved !== true ||
      approval.candidateId !== candidate.candidateId ||
      approval.contentHash !== candidate.contentHash ||
      approval.policyVersion !== candidate.policyVersion) {
    return { allowed: false, reason: "MISSING_OR_STALE_APPROVAL" };
  }
  return { allowed: true, reason: "EXACT_CANDIDATE_DECISION_AND_APPROVAL_MATCH" };
}
