# Research SQL and test foundation — selective port record
Prepared 8 December 2026

**Integration branch:** `work/research-integration-reconciliation-2026-12-08`  
**Source reference:** `feature/research-community-intelligence-foundation`  
**Status:** Drafts and isolated test assets selectively copied; no hosted deployment or runtime certification.

## What was ported

The following SQL draft dependency set is now present under `docs/sql-drafts/`:
1. Research community-intelligence schema.
2. Question-eligibility ledger patch.
3. Response-storage classification guard patch.
4. Core research RPC draft.
5. Study-management RPC draft.
6. Automatic aggregate calculator.
7. Aggregate-calculator disclosure compatibility patch.
8. Disclosure-publication policy gate.
9. Statistics-review RPC draft.
10. External-statistics register draft.
11. External-statistics lifecycle RPC draft.
12. External-statistics comparison RPC draft.

The following isolated test assets were also copied:
- Static Research SQL contract tests.
- Disposable PostgreSQL compatibility bootstrap.
- PostgreSQL catalog/grant/RLS assertions.
- Synthetic real-permission-engine fixture assertions.
- External-statistics lifecycle and comparison tests.
- Repeated-query release-history model and concurrent release-race script.
- Synthetic VDC base schema for local Supabase.
- Local Supabase research RLS/catalog assertions.
- Auth-issued JWT and PostgREST integration suite.

The older source branch remains untouched. The integration branch is not a merge of that branch.

## Test-only authorization boundary

Added:
- `tests/research-test-fixture-boundary.test.mjs`
- `.github/workflows/research-fixture-boundary.yml`

The Node test scans application/runtime, Supabase migration/function and SQL-draft source roots for two custom settings that exist only in the disposable PostgreSQL compatibility fixture. It prevents these simplified test authorization settings from leaking into deployable code.

The guard workflow completed successfully on commit `0192bf791bffabcbb3820c18a58c184bfdd12317`. That successful run validates the guard in the then-current branch state. The later SQL/test port and workflow changes still require a fresh complete CI run.

## CI reconciliation

The research SQL CI workflow was ported and its push trigger extended to this integration branch. A disposable local Supabase initialisation step was added because the source workflow starts the CLI stack from `tests/supabase-local`; the repository did not contain a committed CLI project config at that path.

The workflow remains unverified after porting. Confirm that `supabase init --force` is supported by the pinned CLI version and that the resulting local stack starts successfully in GitHub Actions. The full PostgreSQL and Auth/PostgREST jobs must pass before treating the SQL drafts as runtime-tested.

## Critical unresolved technical gates

1. Add the missing cross-VDC **row-ID substitution** cases: correct VDC A supplied with actual VDC B target row IDs, reverse direction, parent/child mismatches, and row-ID-only RPCs.
2. Prove denied operations leave target rows, child rows, idempotency records and event ledgers unchanged.
3. Expand separation-of-duties tests for overlapping permissions/assignments and returned/resubmitted workflow cycles.
4. Add broad concurrent-transition tests; the existing two-session race test covers the disclosure-release model only.
5. Verify the automatic aggregate calculator is used end-to-end and that client-supplied aggregate JSON cannot bypass it.
6. Close cross-snapshot differencing and small-cell disclosure risks with tested release-history controls.
7. Verify all RPC owners, SECURITY DEFINER flags, empty search paths and effective EXECUTE grants in disposable Supabase, then compare with Preview read-only catalog.
8. Implement trusted device proof verification, enrolment approval/revocation, key lifecycle and offline-device safeguards before field collection.
9. Implement operational end-to-end encryption and key recovery/rotation; ciphertext columns alone are not proof of client-side encryption.
10. Integrate functional research UI, adaptive questionnaire authoring, field collection, review, verification, reports, external statistics and Master Development Record views.
11. Finalise retention, legal holds, backup/export, access logging and VDC governance rules.
12. Obtain explicit VDC approval for the permission-to-role matrix. No role mappings are created by this port.

## Safety and deployment boundary

- SQL files remain under `docs/sql-drafts`; they are not migrations.
- No SQL has been applied to hosted Preview or production.
- No hosted permission definitions, role mappings, memberships or financial/governance records were changed.
- Use synthetic data and disposable environments only.
- Do not use field devices or real respondent data until the device trust and encryption gates are closed.

## Completion assessment

The clean branch now contains a coherent candidate backend/test foundation instead of only reconciliation documents. This is a significant integration milestone, not module completion. The next action is to obtain a clean CI run, fix any reproducible failures, then implement the adversarial tenant-substitution tests before frontend and operational security integration.
