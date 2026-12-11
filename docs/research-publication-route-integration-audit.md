# Research publication route integration audit

**Status:** Engineering audit only — not a VDC policy, deployment approval or publication authorisation.  
**Date:** 8 December 2026  
**Scope:** Current Research SQL drafts and isolated test evidence.

## 1. Current verified position

- The current hosted Preview has no `research_*` tables or routines.
- The 12 SQL drafts remain under `docs/sql-drafts/`; none is a hosted migration.
- Updated clean-main PR #33 CI run #1185 passed static checks, PostgreSQL 17 runtime/ACL/tenant tests and isolated local Supabase Auth JWT + PostgREST RLS integration.
- The synthetic local Supabase suite exercises 49 tests, including tenant separation, permission denials and publication gating.
- The fail-closed publication policy table is in the non-Data-API `research_private` schema. No VDC policy row is seeded. Without approved evidence, the database trigger rejects a transition to `published`.
- This gate does not implement cross-publication differencing protection. Passing the current tests does not authorise publication.

## 2. Existing aggregate lifecycle routes

| Route | Current draft behaviour | Remaining disclosure-control gap |
|---|---|---|
| `research_calculate_aggregate_snapshot` | Server derives aggregates from verified interviews and revision-matched eligible exposures; excludes sensitive and free-text questions | Accepts optional date windows; does not persist protected cohort membership or compare with prior releases |
| `research_create_aggregate_snapshot` | Manager RPC accepts caller-supplied aggregate JSON and creates a draft snapshot | Manual payload is not tied to a server-derived candidate/cohort; must never gain a path to publication without the same release policy |
| `research_update_aggregate_snapshot` | Creator may update own draft/returned snapshot; clears prior disclosure-review and approval state | Must invalidate any future candidate/decision binding and require fresh evaluation |
| `research_review_snapshot_disclosure` | Independent verifier checks the single snapshot validator | Validator is per-snapshot; it does not compare prior released cohorts |
| `research_approve_aggregate_snapshot` | Separate approver, distinct from creator and disclosure reviewer, approves reviewed draft | Approval is not itself a cross-snapshot disclosure decision |
| `research_publish_aggregate_snapshot` | Separate publisher, distinct from creator/reviewer/approver, reruns single-snapshot validation and transitions status | Must atomically require a matching, immutable cross-snapshot release decision and policy version |
| Snapshot publication trigger | Blocks publication unless a private VDC policy record contains approval evidence and independent enforcement-review evidence | It is a fail-closed prerequisite gate only; it does not detect overlapping cohorts, one-record differences or repeated-query attacks |

## 3. Why the current gate must remain closed

The per-snapshot validator checks aggregate structure and small-cell/complementary suppression. It does not know whether two separately acceptable outputs expose the difference between their populations. The existing calculator's source fingerprint is an MD5 over interview IDs and revision numbers; it is not a protected membership ledger and must not be treated as one.

A future release candidate needs a server-derived canonical descriptor, an approved protected reporting unit, a restricted membership-evidence representation, immutable prior-release history and a transactionally serialised decision. The exact identity-linkage and key approach must remain unselected until the required VDC and independent privacy/security/statistical decisions are recorded.

The current synthetic repeated-query model and concurrency tests are useful policy-model evidence. They do not prove the live calculator, manual aggregate route, all lifecycle RPCs, every export or every publication surface is protected by an integrated cross-snapshot policy.

## 4. Required future enforcement contract

Before publication can be enabled:

1. Derive the candidate population and reporting profile from trusted source records; ignore client-supplied cohort IDs, hashes and membership lists.
2. Require a formally approved reporting profile defining protected unit, periods, filters, dimensions, permitted frequencies and scope.
3. Compare the candidate against all relevant historical releases, including corrected, withdrawn or superseded releases; never erase prior exposure history.
4. Deny if policy, protected evidence, history, key service or transaction lock is missing or unavailable.
5. Bind disclosure decision, exact snapshot content hash, approval evidence and publication event atomically.
6. Make manual aggregate payloads non-publishable unless independently transformed into a server-validated candidate through the same boundary.
7. Require every dashboard, API, PDF, CSV, spreadsheet, print, scheduled report, cache, shared link and external endpoint to resolve an immutable approved release reference.
8. Inventory owner, service-role, administrative, background-job and direct-database routes; none may bypass the release boundary.
9. Test adversarial one-record differences, shifted periods, changed snapshot codes, cross-study overlap, manual payloads, withdrawal/correction history, altered artifacts and concurrent overlapping requests.

## 5. Governance dependencies — not engineering defaults

The following remain subject to VDC-specific decision and independent review where applicable:

- Protected unit and cross-study linkage scope.
- Lawful purpose, participant information/consent compatibility and rights.
- Key custody, token domain separation, rotation, recovery, compromise response and retention.
- Reporting catalogue, thresholds, periods, geography, dimensions and publication frequency.
- Retention and treatment of prior releases after withdrawal/correction.
- Approval roles, publication channels and route-coverage acceptance.

A product-level design default is not a VDC resolution. No role mapping, protected membership token table, production key or VDC disclosure-policy row is authorised by this audit.

## 6. Explicit hold points

- Keep all 20 questionnaire instruments draft-only and disabled; formal approvals remain 0/20.
- Do not conduct real-data fieldwork.
- Do not enable the Research UI or publication routes against hosted Preview/production.
- Do not publish official VDC or donor-facing statistics.
- Do not apply any draft SQL to hosted Supabase.
- Keep the interim Torro Bah Record-Keeping App separate and frozen.

**Conclusion:** The current Research SQL foundation has passed clean-main isolated technical verification, and its per-snapshot controls plus fail-closed publication gate work in the test environment. Cross-snapshot differencing protection remains unimplemented and is a release blocker.