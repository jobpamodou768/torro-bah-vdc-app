# Geography Evidence Archive — Control-to-Test Traceability Matrix

**Date:** 5 December 2026  
**Status:** Draft assurance artefact; proposed controls/tests only, no execution evidence  
**Parent documents:**
- `docs/research-external-statistics-geography-evidence-archive-adversarial-review.md`
- `docs/research-external-statistics-geography-evidence-archive-critical-control-remediation-specification.md`
- `docs/research-external-statistics-geography-evidence-archive-and-review-register.md`
- `docs/research-external-statistics-geography-source-response-evaluation-and-approval-procedure.md`

## 1. Purpose and assurance boundary

This matrix connects each of the 25 adversarial scenarios to a proposed control, a test or explicit test gap, required governance decisions, and an accountable role to be formally designated. It is a traceability review, not proof that a control exists or works.

**No test in this document has been executed.** No control has been implemented or independently verified. Role names below are functional placeholders, not assigned authorities. No individual or existing application role is granted archive powers by this document.

## 2. Governance dependency key

| Dependency | Decision required |
|---|---|
| GOV-01 | Shared-catalogue ownership and accountability |
| GOV-02 | Proposal, verification, approval and publication authority |
| GOV-03 | Catalogue visibility and access by publication state |
| GOV-04 | Copyright, licence, attribution and permitted-use evidence |
| GOV-05 | Authoritative geography systems, editions and crosswalk governance |
| GOV-08 | VDC access boundaries for private notes, drafts, comparisons and audit history |
| GOV-09 | Who may persist and approve comparison decisions |
| GOV-10 | Source correction, withdrawal and historical citation handling |
| GOV-11 | Separation of shared publication status from VDC review/observation decisions |
| GOV-12 | Retention and approval policy for comparison records and audit events |

Additional prerequisites include formally approved information-security, privacy, retention, incident-response, quorum and conflict-of-interest policies. These are not assumed to be resolved by the GOV identifiers alone.

## 3. Scenario-to-control-to-test traceability

| Adversarial scenario | Severity | Proposed control / remediation section | Test mapping | Governance dependencies | Accountable function (TBD) | Traceability assessment |
|---|---|---|---|---|---|---|
| GEO-ADV-01 Conflicting Gazette notices | Critical | Quarantine and legal-conflict escalation; remediation §2; evaluation procedure conflict handling | ARC-GEO-03 **gap**: add conflicting-instrument precedence/quarantine test | GOV-01, GOV-02, GOV-05 | Legal/authority reviewer; independent approver | Partial — no test for competing legal instruments |
| GEO-ADV-02 Correction, withdrawal or supersession | High | Immutable change event, suspension and downstream impact; remediation §§4,10 | ARC-RGT-02 partially covers licence withdrawal; add source-correction dependency test | GOV-05, GOV-10, GOV-11, GOV-12 | Source-monitoring steward; VDC decision owner | Partial — source correction distinct from licence change |
| GEO-ADV-03 Reused geographic code | Critical | System + edition-scoped identity; remediation §§9–10 | ARC-GEO-02 | GOV-05 | Geography data steward; independent reviewer | Partial — test needs exact reused-code fixture and fail-closed expected result |
| GEO-ADV-04 Rename, split, merge or boundary continuity | High | Explicit relationship type/cardinality and temporal validity; remediation §9 | ARC-GEO-02 partially; add split/merge cardinality test | GOV-05, GOV-09, GOV-10 | Geography analyst; approver | Partial — one-to-many/many-to-many and unknown continuity need explicit fixtures |
| GEO-ADV-05 Same edition label, different bytes | High | Separate artefacts; checksum and edition conflict quarantine; remediation §§2,11 | ARC-SEC-01 partially; add edition-label/byte-conflict test | GOV-02, GOV-05, GOV-10 | Evidence custodian; independent reviewer | Partial — integrity test does not alone test edition identity conflict |
| GEO-ADV-06 Identical bytes, different provenance metadata | Medium | Separate acquisition records; content-hash relationship; remediation §§2,11 | **No dedicated test**; add provenance-distinction test | GOV-02, GOV-05, GOV-10 | Evidence custodian | Gap — must prove identical content does not collapse provenance/rights records |
| GEO-ADV-07 Corruption or checksum drift | Critical | Quarantine, hash re-verification and incident record; remediation §§2,11 | ARC-SEC-01, ARC-OPS-01 | GOV-02, GOV-10, GOV-12 | Security/evidence custodian | Covered at design level — execution evidence absent |
| GEO-ADV-08 Licence withdrawal or expiry | Critical | Immediate suspension and downstream rights remediation; remediation §§3–4 | ARC-RGT-02 | GOV-04, GOV-10, GOV-11, GOV-12 | Rights reviewer; source-use owner | Partial — expiry, derivative inventory and closure verification need separate cases |
| GEO-ADV-09 Public availability mistaken for reuse rights | Critical | Action-specific rights matrix; link-only/restricted states; remediation §3 | ARC-RGT-01 | GOV-04, GOV-03 | Rights reviewer | Covered at design level — test evidence absent |
| GEO-ADV-10 Official institution, out-of-mandate geography | High | Exact mandate instrument and scope verification; evaluation gates A/B; remediation §7 | **No dedicated test**; add out-of-mandate authority test | GOV-01, GOV-02, GOV-05 | Legal/mandate reviewer | Gap — institutional identity must not substitute for subject-matter authority |
| GEO-ADV-11 Settlement point/directory mistaken for boundary polygon | High | Geometry type and semantic validation; remediation §§2,9 | **No dedicated test**; add geometry-type mismatch test | GOV-05 | GIS reviewer | Gap — intake must reject semantic substitution |
| GEO-ADV-12 Statistical geography joined to legal/electoral geography | Critical | Exact-edition join binding; no implicit join; remediation §9 | ARC-GEO-01 | GOV-05, GOV-09, GOV-11 | Geography analyst; comparison approver | Partial — explicit different-authority and mismatched-unit fixtures needed |
| GEO-ADV-13 Oral/unsigned/impersonated source response | High | Independent channel and sender verification; evaluation Gate A | **No dedicated test**; add sender impersonation/unverified-response test | GOV-01, GOV-02, GOV-05 | Evidence verifier | Gap — authenticity gate lacks a concrete acceptance fixture |
| GEO-ADV-14 Malicious GIS, traversal, macro or decompression bomb | Critical | Allowlist, isolated scanning, no execution, extraction/resource limits; remediation §5 | ARC-SEC-02, ARC-SEC-03, ARC-SEC-04 | GOV-01, GOV-02; security policy | Security engineer; evidence custodian | Covered at design level — scanner/tool and test environment not selected |
| GEO-ADV-15 Restricted material published to public GitHub | Critical | Repository classification, scanning, access control and incident response; remediation §6 | **No dedicated test**; add public-repository prevention and exposure drill | GOV-01, GOV-03, GOV-04, GOV-12; security/privacy policy | Security incident lead; repository maintainer | Gap — response and prevention require separate tests |
| GEO-ADV-16 Self-approval, absent quorum or conflict of interest | Critical | Separation, quorum, recusal and independent approval; remediation §7 | ARC-GOV-01, ARC-GOV-02 | GOV-01, GOV-02, GOV-05 | Governance secretary; independent approver | Partial — quorum/recusal rules must first be adopted |
| GEO-ADV-17 Tenant edits shared catalogue or another VDC's data | Critical | Server-side tenant isolation and shared-catalogue immutability; remediation §8 | ARC-TEN-01, ARC-TEN-02 | GOV-01, GOV-02, GOV-03, GOV-08, GOV-11 | Platform security owner; tenant data owner | Partial — add storage paths, bulk export, cache, jobs and forged-ID tests |
| GEO-ADV-18 Unapproved crosswalk/roll-up in comparison | Critical | Approved source/target edition and purpose binding; remediation §9 | ARC-GEO-01 | GOV-05, GOV-09, GOV-11 | Comparison reviewer; authorised approver | Partial — test must cover roll-ups, interpolation and transformed geometry |
| GEO-ADV-19 New edition silently changes historical result | High | Observation-time pinning and immutable historical reproduction; remediation §10 | ARC-HIS-01 | GOV-05, GOV-09, GOV-10, GOV-11, GOV-12 | Research data steward; audit reviewer | Covered at design level — regression test evidence absent |
| GEO-ADV-20 Backup restore alters files or loses metadata | High | Quarantined restore, hash/relationship/access validation; remediation §11 | ARC-OPS-01, ARC-OPS-02 | GOV-10, GOV-12; security/retention policy | Operations/recovery owner; independent verifier | Covered at design level — recovery objectives and actual restore test absent |
| GEO-ADV-21 Decision changed without actor/reason/evidence | High | Append-only attributable decision/change history; remediation §§2,7,11 | **No dedicated test**; add tamper/attribution test | GOV-01, GOV-02, GOV-10, GOV-12 | Audit owner; platform security owner | Gap — append-only and tamper-evidence not technically specified |
| GEO-ADV-22 Metadata contradicts file contents | High | Independent metadata-to-content validation; quarantine mismatch; remediation §§2,5 | **No dedicated test**; add CRS/edition/geometry/rights mismatch fixtures | GOV-02, GOV-04, GOV-05 | Technical evidence reviewer | Gap — content validation dimensions and expected handling need test cases |
| GEO-ADV-23 Duplicate or premature archive identifier | Medium | Controlled identifier allocation after governance approval; archive design §2 | **No dedicated test**; add collision and draft-ID misuse test | GOV-01, GOV-02, GOV-05 | Register administrator; independent auditor | Gap — allocation authority and collision behaviour are not specified |
| GEO-ADV-24 External URL unavailable; no retained evidence | High | Link-only status, acquisition history and evidence-sufficiency rule; archive design §§3,5 | **No dedicated test**; add unavailable-source/reproducibility test | GOV-03, GOV-04, GOV-05, GOV-10, GOV-12 | Evidence custodian; source reviewer | Gap — define when link-only evidence is insufficient for approval |
| GEO-ADV-25 Direct storage/database bypass of approval | Critical | Approval as governed workflow, not upload/metadata mutation; remediation §§2,7,8 | **No dedicated test**; add direct-write/privileged-bypass test | GOV-01, GOV-02, GOV-08, GOV-11 | Platform security owner; governance approver | Gap — no implemented enforcement or bypass-resistance evidence |

## 4. Traceability coverage summary

The initial remediation specification contains 15 proposed acceptance tests. Against the 25 adversarial scenarios:

- **Direct or partial test mapping:** 15 scenarios have at least one related proposed test, but several mappings are only partial.
- **No dedicated test currently mapped:** 10 scenarios — GEO-ADV-01, 06, 10, 11, 13, 15, 21, 22, 23 and 24.
- **All 25 scenarios remain NOT EXECUTED.**
- No test is reported as passed, failed or blocked by runtime evidence; the gaps above are design-level traceability findings.

A related test is not automatically sufficient. The exact adversarial fixture, preconditions, expected denial/quarantine state, evidence to retain and reviewer must be specified before execution.

## 5. Required additions to the acceptance suite

Before test implementation, add at least the following dedicated cases:

1. Competing Gazette instruments with conflicting dates and authority.
2. Identical bytes with different acquisition provenance and rights.
3. Authority outside its documented mandate.
4. Geometry type mismatch (settlement point versus boundary polygon).
5. Unverified/impersonated source response.
6. Restricted-file commit prevention and incident-response exercise.
7. Append-only decision history and privileged tampering attempt.
8. Metadata/content contradiction across CRS, edition, geometry and licence.
9. Identifier collision and attempted use of an unallocated draft identifier.
10. Source URL unavailable with no permitted retained copy.
11. Split/merge relationship cardinality and unknown-continuity handling.
12. Full tenant isolation across direct API/RPC, storage paths, exports, caches and background jobs.
13. Crosswalk/roll-up/interpolation denial without explicit approval.
14. Direct database/storage write attempting to bypass the approval workflow.
15. Licence expiry, withdrawal and downstream derivative/export closure.

These are additional proposed tests, not executed work.

## 6. Ownership and decision assignment

No named owner is assigned in this draft. Before implementation, the authorised governance body must designate:
- shared-catalogue owner and publication authority (GOV-01/GOV-02);
- rights/licensing decision owner (GOV-04);
- geography authority and edition decision owner (GOV-05);
- VDC data/access decision owner (GOV-08/GOV-11);
- comparison approval owner (GOV-09);
- source-change and historical-citation owner (GOV-10);
- retention and audit owner (GOV-12);
- security, incident-response and recovery owners under formally approved policies.

Each test must have a preparer, independent reviewer, execution owner and approval authority. One person must not silently occupy incompatible roles. Role assignments must be documented through the authorised process, not inferred from job titles or application permissions.

## 7. Exit criteria before implementation

- All 25 adversarial scenarios have one or more unambiguous control mappings.
- Every scenario has a dedicated test or a documented, approved reason why a test is not applicable.
- All partial mappings and 15 additional proposed cases above are resolved into a versioned acceptance suite.
- Governance dependencies are decided, with evidence and accountable owners.
- Test environment, safe synthetic fixtures and expected outcomes are defined.
- Tenant-isolation, security, licence, historical and recovery tests are independently reviewed.
- Test execution evidence is retained and linked to exact code/configuration versions.
- Critical findings have no open exception; High findings have approved remediation before operational use.
- Migration preflight is re-reviewed; NOT READY remains until all its independent stop conditions are satisfied.

## 8. Current status and explicit non-actions

This matrix is a design assurance document only. It does not implement controls, allocate roles, approve source evidence, adopt policies, or authorise operational use. All 25 adversarial scenarios and all proposed acceptance tests remain **NOT EXECUTED**.

No archive service or storage bucket has been provisioned; no source material has been ingested; no SQL, database, RLS, RPC, grants, permissions, hosted Supabase settings or production deployment has been changed. The 17-table target inventory is unchanged. Migration readiness remains **NOT READY**. PR #14 remains open and draft; no merge is authorised.

**Result: TRACEABILITY REVIEW COMPLETE — 10 DEDICATED TEST GAPS IDENTIFIED — IMPLEMENTATION NOT AUTHORISED.**

## 9. Change log

- 5 December 2026: mapped 25 adversarial scenarios to remediation controls, proposed acceptance tests, GOV dependencies and unassigned accountable functions; identified partial mappings and missing dedicated tests.


## 10. Expanded acceptance suite follow-up — 5 December 2026

The expanded acceptance specification is now available at `docs/research-external-statistics-geography-evidence-archive-expanded-acceptance-test-specification.md`. It defines one dedicated case for each of the 25 GEO-ADV scenarios and five cross-cutting cases (30 total). The ten former dedicated-test gaps are specified. This supersedes the earlier gap count as a current design status; the historical analysis above remains retained for traceability.

**Current specification coverage: 25/25 scenarios mapped; 30 cases specified; 0 executed.** All cases remain NOT EXECUTED. Environment, tooling, build/schema/config identifiers, named owners and controlled evidence location are TBD. The matrix and expanded specification remain design artefacts only; no implementation or approval is implied. The 17-table target remains unchanged and migration remains NOT READY.

**Updated result: TRACEABILITY AND EXPANDED SPECIFICATION COMPLETE — 25/25 SCENARIOS MAPPED — 30 CASES NOT EXECUTED — IMPLEMENTATION NOT AUTHORISED.**
