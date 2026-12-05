import test from "node:test";
import assert from "node:assert/strict";
import {
  evaluateSyntheticReleaseCandidate,
  makeSyntheticHistoryEntry,
  evaluateSyntheticPublication
} from "./helpers/research-release-history-model.mjs";

const base = {
  vdcId: "synthetic-vdc-01",
  reportingProfile: "synthetic-water-profile-v1",
  protectedUnitType: "synthetic-household-unit"
};

test("blocks a one-unit difference even when all displayed cells could exceed five", () => {
  const prior = { ...base, protectedUnitTokens: ["SYN-U01", "SYN-U02", "SYN-U03", "SYN-U04", "SYN-U05", "SYN-U06", "SYN-U07", "SYN-U08", "SYN-U09", "SYN-U10"] };
  const next = { ...base, protectedUnitTokens: ["SYN-U02", "SYN-U03", "SYN-U04", "SYN-U05", "SYN-U06", "SYN-U07", "SYN-U08", "SYN-U09", "SYN-U10", "SYN-U11"] };
  const result = evaluateSyntheticReleaseCandidate({
    candidate: next,
    history: [makeSyntheticHistoryEntry(prior)]
  });
  assert.deepEqual(result, { allowed: false, reason: "OVERLAPPING_COHORT_BLOCKED" });
});

test("snapshot code or period labels do not change the protected disclosure scope", () => {
  const prior = { ...base, snapshotCode: "FIRST", periodStart: "2026-01-01", periodEnd: "2026-06-30", protectedUnitTokens: ["SYN-U01", "SYN-U02"] };
  const next = { ...base, snapshotCode: "RENAMED", periodStart: "2026-02-01", periodEnd: "2026-07-31", protectedUnitTokens: ["SYN-U02", "SYN-U03"] };
  assert.equal(evaluateSyntheticReleaseCandidate({
    candidate: next, history: [makeSyntheticHistoryEntry(prior, "withdrawn")]
  }).reason, "OVERLAPPING_COHORT_BLOCKED");
});

test("checks overlap across studies when they share the same approved reporting scope", () => {
  const prior = { ...base, studyId: "study-A", protectedUnitTokens: ["SYN-U-HOUSEHOLD-9"] };
  const next = { ...base, studyId: "study-B", protectedUnitTokens: ["SYN-U-HOUSEHOLD-9", "SYN-U-HOUSEHOLD-10"] };
  assert.equal(evaluateSyntheticReleaseCandidate({
    candidate: next, history: [makeSyntheticHistoryEntry(prior)]
  }).allowed, false);
});

test("keeps withdrawn, corrected and superseded disclosures in history", () => {
  const candidate = { ...base, protectedUnitTokens: ["SYN-U01"] };
  for (const lifecycle of ["withdrawn", "corrected", "superseded"]) {
    const prior = { ...base, protectedUnitTokens: ["SYN-U01"] };
    assert.equal(evaluateSyntheticReleaseCandidate({
      candidate, history: [makeSyntheticHistoryEntry(prior, lifecycle)]
    }).reason, "OVERLAPPING_COHORT_BLOCKED");
  }
});

test("fails closed when history is unavailable or incomplete", () => {
  const candidate = { ...base, protectedUnitTokens: ["SYN-U01"] };
  assert.equal(evaluateSyntheticReleaseCandidate({ candidate, history: null }).reason, "RELEASE_HISTORY_UNAVAILABLE");
  assert.equal(evaluateSyntheticReleaseCandidate({
    candidate, history: [{ scope: "other", historyRetained: false }]
  }).reason, "INCOMPLETE_RELEASE_HISTORY");
  assert.equal(evaluateSyntheticReleaseCandidate({
    candidate, history: [{ historyRetained: true, protectedUnitTokens: ["SYN-U02"] }]
  }).reason, "INCOMPLETE_RELEASE_HISTORY");
});

test("fails closed for missing, duplicate or malformed cohort evidence", () => {
  assert.equal(evaluateSyntheticReleaseCandidate({
    candidate: { ...base, protectedUnitTokens: ["SYN-U01", "SYN-U01"] }, history: []
  }).reason, "INVALID_OR_DUPLICATE_COHORT_EVIDENCE");
  assert.equal(evaluateSyntheticReleaseCandidate({
    candidate: { ...base, protectedUnitTokens: [" "] }, history: []
  }).reason, "INVALID_OR_DUPLICATE_COHORT_EVIDENCE");
  assert.equal(evaluateSyntheticReleaseCandidate({
    candidate: { ...base, protectedUnitTokens: [] }, history: []
  }).reason, "INVALID_OR_DUPLICATE_COHORT_EVIDENCE");
  assert.equal(evaluateSyntheticReleaseCandidate({
    candidate: { ...base, protectedUnitTokens: ["SYN-U01"] }, history: [{ scope: "x", historyRetained: true }]
  }).reason, "INCOMPLETE_RELEASE_HISTORY");
});

test("allows only a disjoint synthetic cohort in a complete history", () => {
  const prior = { ...base, protectedUnitTokens: ["SYN-U01", "SYN-U02"] };
  const next = { ...base, protectedUnitTokens: ["SYN-U03", "SYN-U04"] };
  assert.deepEqual(evaluateSyntheticReleaseCandidate({
    candidate: next, history: [makeSyntheticHistoryEntry(prior)]
  }), { allowed: true, reason: "NO_OVERLAP_IN_COMPLETE_SYNTHETIC_HISTORY" });
});

test("blocks overlap across reporting profiles but isolates separate VDCs", () => {
  const prior = { ...base, reportingProfile: "water-profile", protectedUnitTokens: ["SYN-U01"] };
  const crossProfile = { ...base, reportingProfile: "forestry-profile", protectedUnitTokens: ["SYN-U01"] };
  assert.equal(evaluateSyntheticReleaseCandidate({
    candidate: crossProfile, history: [makeSyntheticHistoryEntry(prior)]
  }).reason, "OVERLAPPING_COHORT_BLOCKED");

  const otherVdc = { ...base, vdcId: "synthetic-vdc-02", protectedUnitTokens: ["SYN-U01"] };
  assert.equal(evaluateSyntheticReleaseCandidate({
    candidate: otherVdc, history: [makeSyntheticHistoryEntry(prior)]
  }).allowed, true);
});

test("caller-supplied scope labels cannot reset the canonical synthetic history scope", () => {
  const prior = { ...base, reportingProfile: "water-v1", protectedUnitTokens: ["SYN-U07"] };
  const next = { ...base, reportingProfile: "new-profile", scope: "forged-empty-scope", protectedUnitTokens: ["SYN-U07"] };
  assert.equal(evaluateSyntheticReleaseCandidate({
    candidate: next, history: [makeSyntheticHistoryEntry(prior)]
  }).reason, "OVERLAPPING_COHORT_BLOCKED");
});

test("rejects candidates with incomplete scope", () => {
  assert.deepEqual(evaluateSyntheticReleaseCandidate({
    candidate: { protectedUnitTokens: ["SYN-U01"] }, history: []
  }), { allowed: false, reason: "INVALID_CANDIDATE_SCOPE" });
});

const publicationCandidate = {
  source: "server_calculated",
  candidateId: "SYN-CANDIDATE-01",
  contentHash: "synthetic-content-digest-v1",
  policyVersion: "synthetic-policy-v1"
};
const matchingDecision = {
  allowed: true,
  candidateId: publicationCandidate.candidateId,
  contentHash: publicationCandidate.contentHash,
  policyVersion: publicationCandidate.policyVersion
};
const matchingApproval = {
  approved: true,
  candidateId: publicationCandidate.candidateId,
  contentHash: publicationCandidate.contentHash,
  policyVersion: publicationCandidate.policyVersion
};

test("rejects caller-supplied manual aggregate payloads as publication candidates", () => {
  assert.deepEqual(evaluateSyntheticPublication({
    candidate: { ...publicationCandidate, source: "manual_client_payload" },
    decision: matchingDecision,
    approval: matchingApproval
  }), { allowed: false, reason: "UNTRUSTED_OR_INCOMPLETE_CANDIDATE" });
});

test("rejects changed aggregate content after disclosure review", () => {
  assert.deepEqual(evaluateSyntheticPublication({
    candidate: { ...publicationCandidate, contentHash: "synthetic-content-digest-v2" },
    decision: matchingDecision,
    approval: matchingApproval
  }), { allowed: false, reason: "MISSING_OR_STALE_DISCLOSURE_DECISION" });
});

test("rejects approval or decision from an older policy version", () => {
  assert.equal(evaluateSyntheticPublication({
    candidate: { ...publicationCandidate, policyVersion: "synthetic-policy-v2" },
    decision: matchingDecision,
    approval: matchingApproval
  }).allowed, false);
});

test("allows publication only when candidate, decision and approval bindings match exactly", () => {
  assert.deepEqual(evaluateSyntheticPublication({
    candidate: publicationCandidate,
    decision: matchingDecision,
    approval: matchingApproval
  }), { allowed: true, reason: "EXACT_CANDIDATE_DECISION_AND_APPROVAL_MATCH" });
});
