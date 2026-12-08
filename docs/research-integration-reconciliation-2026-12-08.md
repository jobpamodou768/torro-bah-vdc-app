# Research integration reconciliation — 8 December 2026

**Branch:** `work/research-integration-reconciliation-2026-12-08`  
**Base:** current `main` at branch creation  
**Status:** controlled integration work in progress; no database deployment performed.

## Safety boundary

- This branch was created from `main`; the older research foundation branch is not merged or rewritten.
- Research SQL remains design/draft material. Do not copy it into `supabase/migrations` or apply it to Preview/production until reconciliation and adversarial tests pass.
- Do not create role-permission assignments. Permission catalogue definitions are capabilities only; no role receives them from this work.
- Use synthetic users and synthetic VDCs only. Do not enter real respondent/member data.
- Keep the interim local-only app separate and unchanged.

## Existing integration points to preserve

The research design is intended to reuse the current VDC governance and authorisation model:
`public.vdcs`, `public.members`, `public.user_accounts`, `public.member_role_assignments`, `public.roles`, `public.role_permissions`, `public.permissions`, and `public.has_vdc_permission(permission_code, target_vdc_id)`.

The existing permission check must remain the authority for active account, approved membership, VDC scope, active role assignment, date validity and permission membership. Research must not introduce duplicate users, members, roles or VDC tables.

## Research capability catalogue found in the draft

The research SQL draft currently defines ten permission codes:

1. `manage_research`
2. `collect_research`
3. `review_research`
4. `verify_research`
5. `approve_research_findings`
6. `publish_research_statistics`
7. `view_research_aggregates`
8. `view_restricted_research`
9. `audit_research_history`
10. `manage_research_devices`

These definitions do not assign any permission to any role. The permission-security matrix explicitly leaves role assignment blank.

**Correction to the earlier working note:** A review of the available prior project discussion found no previously agreed fourteen-code research permission catalogue. The earlier reference to fourteen definitions was unsupported and is withdrawn. Do not search for or invent four additional codes to satisfy that number. The ten draft codes above are the current candidate catalogue; their final scope and necessity still require review against the actual database schema and workflow.

## Required reconciliation before schema adoption

1. Enumerate the canonical fourteen permission definitions from the current `main` schema/migrations and all research drafts.
2. Compare code, name, description and intended capability. Preserve existing canonical codes; resolve duplicates and naming conflicts explicitly.
3. Confirm every research RPC calls the existing `has_vdc_permission` with the correct VDC derived from the target row, not a client-trusted VDC claim.
4. Confirm no research migration inserts rows into `role_permissions` and no role assignments are changed.
5. Confirm authenticated table grants, RLS, views, sequences and RPC EXECUTE grants independently.
6. Preserve separation between ordinary collection/review, restricted identity access, auditing, findings approval and statistics publication.
7. Run positive and negative tests with synthetic users belonging to at least two VDCs, including guessed UUIDs, cross-VDC foreign keys, inactive accounts, unapproved members, expired assignments, revoked permissions and unauthorised RPC execution.
8. Keep the SQL under `docs/sql-drafts` until all gates pass and a separately reviewed migration is prepared.

## Device security gate

Device registration must remain disabled for field use until the trusted Edge proof verifier is implemented and tested. A client must never complete proof verification itself or pass a boolean claiming proof succeeded. Device approval requires independent authority and reason; revocation is terminal. No key release, offline lease or respondent plaintext is enabled by device registration alone.


## Branch divergence evidence

A GitHub comparison of `main` and `feature/research-community-intelligence-foundation` reports:

- Status: `diverged`
- Research branch: 1,058 commits ahead
- Research branch: 129 commits behind
- Merge base: `5887cbf8b1af5b4f93f21e8b1b814e974496f343`
- Current `main` comparison commit: `1ad41085f05e5aa12e0e51d2307d53e67467dcad`

The research branch contains a broad set of assets, including 20 questionnaire drafts, normalised questionnaire schemas, security and workflow specifications, SQL drafts, static-check workflows and PostgreSQL assertion tests. The commit divergence makes a wholesale merge inappropriate. Port selected files only after each dependency and current-main compatibility check.

The existing main-branch permission helper `get_my_vdc_permissions(target_vdc_id)` derives the user from `auth.uid()`, checks active account, approved membership, VDC scope, active/date-valid role assignment and active role, then returns effective permission codes. Research should integrate with this established contract rather than introduce a parallel permission engine.

The current research SQL assertion file contains synthetic fixtures and test-specific permission setup. Before execution, inspect every test helper and confirm no test-only bypass or custom-GUC override can be enabled in a real application session. A passing static assertion suite alone is not production authorisation evidence.


## Live Preview database baseline — read-only inspection, 8 December 2026

The connected Supabase project named **Torro Bah Finance Preview** was inspected using read-only catalogue queries. No schema or data was changed.

Observed facts:

- Existing `public.permissions` contains 26 permission definitions.
- The current catalogue includes membership, groups, finance, documents, reports, accounts, roles, procurement, projects and welfare capabilities.
- No table matching `public.research_%` currently exists.
- No existing role-permission link has a permission code containing `research`.
- The deployed `public.has_vdc_permission(requested_permission, target_vdc_id)` is a `STABLE SECURITY DEFINER` SQL function with an empty search path. It derives the actor from `auth.uid()` and checks active account, approved member, matching VDC, active/date-valid role assignment, active role and matching permission code.
- The Preview project is healthy and runs PostgreSQL 17.

This confirms that the Research module is not yet deployed in this Preview database and that its permission definitions have not been granted to any role. The existing 26-code permission catalogue is the correct integration baseline; the research draft's ten proposed codes are additional candidates, not fourteen previously agreed codes.

No role mappings should be created until the VDC approves a separate role-to-permission matrix. Do not alter the existing 26 permissions or their role links as part of this integration.


## Research release blockers confirmed from the source-branch QA plan

The research branch's own pre-deployment QA plan records the following unresolved P0/P1 gates. These must be treated as release blockers even though selected disposable PostgreSQL/local-Supabase tests are reported as passing:

- Application-side key creation, protected device storage, backup/recovery, rotation, revocation and lost-device handling are not implemented.
- VDC-approved retention periods, legal/operational holds, downstream copies/backups and governance of already-published aggregates remain open.
- Aggregate publication remains blocked by repeated-query differencing risk. Per-snapshot small-cell checks are not enough; overlapping/near-identical populations can reveal a respondent. A fail-closed publication gate exists in the draft but does not itself detect differencing.
- Tenant-isolation tests are partial. Guessed-UUID coverage across all resources, offline replay, exports, storage, caches and background jobs remain to be tested.
- P1 work includes full conditional-logic validation, idempotency/replay, strict enumerator scoping, independent review/verification/approval, append-only events, all SECURITY DEFINER ownership/grants, and privacy checks across backups/logs/exports/caches.

The source QA plan reports 46 selected local integration tests using a fixture that mirrors the Preview permission function and authorization table shapes. This is useful evidence but is not direct testing of the hosted Preview database or every deployment path. The test suite must be independently reviewed before its results are treated as release evidence.

**Release decision:** No research field collection, restricted identity access, official statistics publication, or offline protected data is to be enabled until all P0 gates are closed and the remaining P1 tests pass.

## Current verified status

- Clean integration branch created from `main`.
- Existing research foundation branch is materially diverged from `main`; it must not be merged wholesale.
- Research foundation includes extensive questionnaires, SQL drafts, security contracts and synthetic test assertions that can be selectively reconciled.
- Research SQL is not a deployment migration.
- No hosted database migration, role assignment, production secret change or research data collection has been performed.

## Next execution sequence

A. Identify and reconcile the canonical fourteen permission definitions.  
B. Build the research schema/RPC integration against current `main` conventions without role assignments.  
C. Execute isolated SQL tests with synthetic users in at least two VDCs.  
D. Resolve every failing security assertion before preparing a migration.  
E. Only after approval, integrate the research UI and backend contract; keep collection disabled until device, consent, encryption, offline sync and workflow gates are verified.
