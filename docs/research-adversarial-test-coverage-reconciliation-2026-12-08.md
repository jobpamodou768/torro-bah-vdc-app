# Research & Statistics adversarial-test coverage reconciliation — 8 December 2026

**Source reviewed:** `feature/research-community-intelligence-foundation`  
**Working integration branch:** `work/research-integration-reconciliation-2026-12-08`  
**Status:** Static review of existing test sources; no tests executed during this reconciliation.

## 1. Existing test assets discovered

The source branch already contains a substantial multi-layer test suite. It should be reused selectively rather than rewritten or duplicated.

### Local Supabase Auth/PostgREST integration suite

`tests/supabase-local/auth-rls.integration.test.mjs` contains 46 named test cases in the reviewed source snapshot. It uses GoTrue-created users and issued access tokens for ordinary PostgREST requests.

Existing coverage includes:
- VDC row isolation for studies and external-statistics sources, observations and events.
- Direct-write denial for selected research tables and append-only event ledgers.
- Cross-VDC creation denial for studies and external-statistics sources.
- A cross-VDC pairwise-comparison RPC denial case.
- No-permission, inactive assignment, expired assignment, pending membership, pending account and inactive-role denials.
- Finding self-review and separation between reviewer, verifier, approver, disclosure reviewer and publisher.
- Interview submission, conditional eligibility, duplicate submission and rollback behaviour.
- Questionnaire routing rules and protected-response handling.
- Anonymous access restrictions and private respondent identity protection.
- External-statistics lifecycle separation and returned/revised observation workflow.

### Disposable PostgreSQL checks

The source branch also contains:
- `tests/research-postgres-assertions.sql` for catalog, RLS, grants and synthetic runtime assertions.
- `tests/research-postgres-real-permission-engine.sql` for a synthetic reproduction of the inspected Preview VDC permission function and lifecycle cases.
- External-statistics lifecycle and comparison SQL tests.
- A synthetic release-history model and a two-session concurrency race script for repeated-query disclosure controls.

The PostgreSQL compatibility fixture intentionally contains test-only custom settings. The local Auth/PostgREST suite is a separate test layer and uses GoTrue-issued JWTs. Keep these evidence categories distinct.

## 2. Important gaps found in the current cross-VDC tests

The existing tests are useful, but the current integration suite does **not** yet demonstrate a complete record-ID substitution matrix across all RPCs.

Examples:
- The main study RPC test proves a VDC A manager cannot create a study in VDC B. It does not prove that the same manager cannot submit VDC A plus an existing VDC B study/interview/respondent/finding/snapshot UUID to every target-row RPC.
- The external comparison cross-VDC test submits VDC B with the VDC B observation IDs while authenticated as a VDC A manager. This tests tenant permission denial, but not the more subtle mismatch case of VDC A plus an actual VDC B row ID.
- The lifecycle test includes source ownership and reviewer/approver separation, but does not systematically attempt every operation with the correct caller VDC paired with a foreign target record ID.
- The reviewed suite has strong examples for selected workflow transitions, but does not prove every row-ID-only RPC derives and authorises the VDC from the selected row.
- The existing tests do not establish a universal before/after assertion that every rejected cross-tenant mutation leaves both the target record and event ledger unchanged.
- The reviewed integration suite does not establish adversarial concurrency coverage for every research state transition. The separate race script covers the synthetic disclosure-release model, not every workflow RPC.

## 3. Required extension matrix

For every RPC that accepts a VDC ID and a target row ID, add at least these negative cases with real local Auth JWTs:

| Case | Authenticated actor | Supplied VDC | Target record | Expected |
|---|---|---|---|---|
| Valid control | VDC A authorised actor | VDC A | VDC A row | Success only if workflow state/role permits |
| Foreign row substitution | VDC A authorised actor | VDC A | VDC B row | Denied; no row/event change |
| Foreign VDC | VDC A authorised actor | VDC B | VDC B row | Denied |
| Reverse substitution | VDC B authorised actor | VDC B | VDC A row | Denied; no row/event change |
| Wrong tenant for parent | VDC A actor | VDC A | VDC A child + VDC B parent | Denied |
| Guessed/nonexistent ID | VDC A actor | VDC A | Unknown UUID | Denied or safe not-found; no side effect |

The RPC inventory to map includes, at minimum:
- Study and instrument/questionnaire management.
- Interview creation, encrypted response submission, review, verification, return and final submission.
- Private respondent read, consent withdrawal, retention scheduling and anonymisation.
- Finding creation, review, verification, approval, disclosure review and publication.
- Aggregate snapshot creation, review, approval, publication, listing and event access.
- Device enrolment, challenge and proof lifecycle.
- External-statistics source transitions, observation submission/revision, review, return, approval, rejection, archive, metadata changes and pairwise comparison.

Row-ID-only RPCs must also be included: test that the VDC is derived from the stored target row and that an actor authorised in a different VDC cannot operate on it.

## 4. Side-effect and history assertions

Each rejected mutation test should snapshot and compare:
1. Target row status and mutable columns.
2. Relevant child/linked rows.
3. Event/audit row count and latest event.
4. Any idempotency or submission-ledger row.
5. Any disclosure-history row.

A denial response alone is insufficient if a function can partially mutate state before returning an error. Use a transaction/rollback-safe fixture or query the database after the API request to prove there was no partial side effect.

## 5. Separation-of-duties extension

The current finding and external-statistics tests already demonstrate several independent-stage checks. Expand with:
- One actor holding multiple workflow permissions, attempting to perform two prohibited stages on the same record.
- Role overlap through multiple active assignments, not just a single combined role.
- Returned/resubmitted cycles where the original reviewer/verifier attempts to take the next stage.
- Two simultaneous requests competing for the same state transition.
- Assert exactly one valid transition/event wins and the other request fails without a second event.

Do not infer or deploy a VDC officer role matrix from synthetic test roles. The test roles only prove technical capability separation.

## 6. Safe integration approach

1. Keep the existing source branch untouched as the reference implementation until each asset has been reconciled.
2. Port the SQL drafts, fixtures, test files and workflow as a coherent dependency set into the clean integration branch; do not copy only a test file whose schema and fixtures are absent.
3. Add the missing cross-VDC row-substitution and no-side-effect tests to the local Auth/PostgREST suite.
4. Add a machine-readable inventory mapping each RPC signature to its test IDs and evidence layer.
5. Run static checks, disposable PostgreSQL 17 checks and local Supabase Auth/RLS tests in CI; retain the exact commit and CI run evidence.
6. Compare the resulting function signatures, owners, SECURITY DEFINER flags, empty search paths and effective grants with the read-only Preview catalog before proposing any hosted migration.

## 7. Current conclusion

The existing source branch is further along in testing than the clean integration branch currently reflects. This is valuable prior work, but the 46 local Auth tests and PostgreSQL scripts have not been run or revalidated in this current review. The clean branch intentionally remains a documentation/reconciliation branch; its SQL, fixtures, test suite and CI workflow have not yet been selectively ported as a tested, coherent unit.

**Do not describe the research backend as runtime-validated or production-ready on the basis of these source files.** The outstanding tenant row-substitution, no-side-effect and broad concurrency cases remain explicit gates.

No hosted Supabase project, VDC permission, role assignment, research data or production deployment was changed.
