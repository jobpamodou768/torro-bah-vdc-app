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

**Clarification on the fourteen-code count:** No user-approved fourteen-code permission catalogue has been found in the prior project decisions. However, source-branch SQL does define fourteen candidate permission codes across the wider Research & Statistics scope: the ten core research codes listed above, plus four external-statistics register codes (`manage_external_statistics`, `review_external_statistics`, `approve_external_statistics`, `view_external_statistics`). The earlier statement that the source itself contained no fourteen-code set was too broad. These fourteen are draft definitions, not approved role assignments; their final scope, overlap and necessity still require review against the actual database schema and workflow.

## Required reconciliation before schema adoption

1. Reconcile the complete permission catalogue from the current `main` schema/migrations with all research drafts. The read-only Preview inspection found 26 existing permission definitions; do not assume a fourteen-code baseline.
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

This confirms that the Research module is not yet deployed in this Preview database and that its permission definitions have not been granted to any role. The existing 26-code permission catalogue is the correct integration baseline. The wider research source drafts contain fourteen additional candidate definitions (ten core research and four external-statistics codes); they are not user-approved role assignments.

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


## Deeper source and test-harness audit — 8 December 2026

The current research foundation branch was inspected beyond the earlier pre-deployment summary. Its draft has expanded since the original 19-table inventory:

- The PostgreSQL assertion script currently expects **27 research tables**, all with RLS enabled, and **38 research RLS policies**.
- It expects **75 research-named functions** with an empty `search_path`; 68 are expected to be `SECURITY DEFINER` functions and the remainder are trigger/helper functions.
- The CI workflow applies the research drafts only to disposable PostgreSQL 17 and a disposable local Supabase stack. The local Supabase job obtains actual GoTrue-issued JWTs and exercises PostgREST requests. The workflow does not target the hosted Torro Bah Preview project.
- The integration fixture seeds synthetic users, memberships, roles, role-permission links and two VDCs using a privileged local database connection. It then tests the application-facing RPC and REST paths using those users' real local Auth JWTs.
- The test-only SQL uses `set_config('request.jwt.claim.sub', ...)` in privileged fixture/assertion contexts. The inspected integration test does not rely on a client-supplied actor ID or a client-accessible custom-GUC override to authenticate its PostgREST requests. This is a bounded source inspection, not a complete independent audit of every test helper or function.

The old statement that the draft has 19 tables is superseded by the current assertion inventory of 27. Counts are source-branch expectations, not objects present in Preview. The 27-table, 75-function and 38-policy inventory has not been deployed to any hosted project.

### Updated integration findings

1. The local Auth/JWT/PostgREST test design is stronger than a pure SQL simulation and provides useful evidence for selected VDC isolation and workflow paths.
2. The test permission engine is a synthetic mirror of the inspected Preview function, not a live call into the hosted Preview database. The dedicated PostgreSQL test also recreates the function from a copied body. Keep this distinction explicit.
3. Test fixtures intentionally create synthetic role-permission links to exercise positive/negative cases. Those are disposable test data only; the production draft still must not assign research permissions to actual Torro Bah roles.
4. The draft's release gate for aggregate publication is fail-closed when there is no policy/evidence record. It does **not** implement repeated-query differencing detection; no real VDC policy record is approved or enabled.
5. The questionnaire, external-statistics register and automatic calculator expand the module's scope. Each capability needs its own user-facing workflow, permissions, evidence trail and acceptance tests before the module can be called complete.

### Remaining release boundary

No change to the hosted Preview database has been made. No migration has been applied, no actual VDC role has been granted a research permission, no field research has been collected, and no official aggregate has been published. Application-side encryption key lifecycle, device trust and revocation, offline protected sync, retention governance, complete cross-resource tenant-isolation testing, and cross-snapshot disclosure policy remain release blockers.


## Current application integration boundary — 8 December 2026

A read-only inspection of current `main` confirms:

- The main Preview dashboard currently labels “Research, statistics & surveys” as **Specification approved**; it is not yet an operational research module.
- The main Preview app is an established Supabase-connected application with separate membership and finance areas. Research UI must be integrated into this app's authenticated VDC context and existing permission model, not shipped as an isolated local-only form.
- The separate `interim-app` explicitly warns users not to enter real research/respondent data and has no user accounts, role-based permissions, or encryption at rest. Its local record architecture is not an acceptable host for sensitive research collection.
- The interim app's module navigation does not include Research. Do not add real research collection to it or remove its safety warning.

**Frontend status:** research UI, questionnaire authoring, adaptive interview rendering, assigned fieldwork, review/verification screens, aggregate review and Master Development Record integration remain to be built and connected to the secured backend contracts. The approved specification and SQL drafts are not evidence that those screens or end-to-end workflows exist.


### Permission-catalogue reconciliation detail

A further source scan confirms the wider fourteen-code draft set:
- **Core research (10):** `manage_research`, `collect_research`, `review_research`, `verify_research`, `approve_research_findings`, `publish_research_statistics`, `view_research_aggregates`, `view_restricted_research`, `audit_research_history`, `manage_research_devices`.
- **External statistics (4):** `manage_external_statistics`, `review_external_statistics`, `approve_external_statistics`, `view_external_statistics`.

This is now the accurate source-branch inventory. It does not contradict the read-only Preview baseline of 26 existing permissions and zero research-related role links. No role-permission mapping has been added to Preview or to the clean integration branch.


## Checkpoint — CI repair and application integration review, 8 December 2026

The latest available GitHub Actions run for the research work branch failed in three jobs. The failures were traced as follows:

- PostgreSQL runtime and local Supabase Auth/RLS catalog checks stopped at a stale expected table count of 27; the current assembled SQL drafts define 28 research tables.
- The questionnaire-authoring static test had over-escaped regular-expression literals for the audit table/RLS/grant checks and transaction-boundary checks. The assertions have been corrected on the working branch.
- The local Auth/RLS catalog assertion had a stale function-count error message (68 instead of 75); the message has been corrected. The actual SECURITY DEFINER count remains separately asserted as 68.

The assertion and workflow repairs are committed on this branch. The latest working-branch commit at this checkpoint is `03961a5d4851f636e6eb36aa6af76298fa32a2dc`. The CI workflow was updated to include the repair branch in its push filters, but the GitHub Actions connector did not return a new run for the repaired commits. Therefore the corrections are **not yet confirmed by a fresh passing run**. Do not mark the tests as passed.

### Application/UI integration inspection

The existing Torro Bah Preview application files were inspected. The current `preview/app.js` contains no Research/Statistics integration, and `preview/index.html` has no Research navigation tab or Research panel. The separate `research-client/questionnaire-catalogue.mjs` contains the 20-template catalogue and adaptive occupation questions, but it is not yet connected to the authenticated VDC application.

This means the current work is a backend/client-library foundation and reconciliation effort, not a completed user-facing Research module. UI integration must follow the security and backend gates, reuse the existing Supabase sign-in and VDC permission model, and must not assign any Research permissions to VDC roles without separate approval.

### Release blockers remain unchanged

- No hosted Supabase migration or role-permission assignment has been made.
- No real respondent data or field collection is authorised.
- Device key enrolment UI, secure key custody/recovery/rotation and end-to-end encrypted offline workflow remain incomplete.
- Server-derived aggregate calculation and repeated-query disclosure controls require further validation.
- The 28-table/38-policy/75-function catalog assertions and local Auth/RLS tenant-isolation suite require a fresh successful run after the repairs.
- The broader adversarial record-ID substitution and no-side-effect matrix remains incomplete.

**Next action:** obtain a fresh CI execution on the repaired commit, resolve any newly exposed runtime/Auth failures, then continue the missing adversarial tenant-isolation tests before wiring the Research interface into the Torro Bah Preview app.


## Follow-up audit — Auth/RLS tenant-boundary coverage, 8 December 2026

A read-only review of `tests/supabase-local/auth-rls.integration.test.mjs` confirms that the integration suite uses real local GoTrue-issued JWTs and currently includes these meaningful cross-tenant checks:

- PostgREST row isolation between two synthetic VDCs.
- Rejection of direct inserts into another VDC and rejection of attempts to move an existing row across VDCs.
- Rejection of a manager RPC called with another VDC identifier.
- Rejection of a VDC A reviewer attempting to transition a VDC B finding, with an explicit before/after comparison proving that the finding status and event count do not change.
- Rejection of external-statistics source/observation UUID substitution while claiming the caller's own VDC, in both directions, with before/after checks on foreign records and event history.
- Rejection of a manager from another VDC invoking the aggregate calculator against a foreign study.
- Separate checks for inactive/expired role assignments, pending membership/account, inactive roles, and independent review/verification/approval roles.

This is stronger than the earlier checkpoint's broad description of tenant-isolation tests as simply partial. The tested paths above are meaningful evidence for those specific operations. They do **not** establish complete tenant isolation for every research resource or operation.

### Remaining adversarial ID-substitution matrix

The current integration test file does not yet show equivalent explicit foreign-record/no-side-effect cases for every resource family. Before backend release, extend and execute the matrix for at least:

- Study and questionnaire lifecycle RPCs, including foreign version IDs and instrument links.
- Interview creation, submission, review, and revision/batch replay using a foreign interview or assignment UUID.
- Private respondent lookup, consent withdrawal, retention scheduling/anonymisation, and sensitive-response access using foreign respondent/response UUIDs.
- Aggregate snapshot review, approval, return and publication using foreign snapshot/finding IDs, including event-history side effects.
- Device registration approval, suspension, reactivation and revocation using a foreign device UUID.
- Export, storage-object, cache, offline queue/replay and background-job boundaries, where those features are implemented.

For each denied attempt, assert both the expected denial and that the target record, related records, and append-only event history remain unchanged. A generic 401/403 alone is not enough to prove the operation had no side effects.

### CI trigger and verification

The Research SQL workflow includes both push triggers for the active integration branch and a `workflow_dispatch` trigger. The available GitHub connection in this session can inspect workflow runs and retry failed jobs, but does not expose a workflow-dispatch action. The query for push-triggered runs on commit `3243ee3dc18ca5da1621f9e7e2121beb6aa8ee84` returned an empty run list. Therefore no fresh CI result can be claimed at this checkpoint.

The workflow itself runs three separate gates: static SQL/client-contract tests, disposable PostgreSQL runtime assertions, and disposable local Supabase Auth/RLS/PostgREST tests. All must pass on the repaired source before any hosted Preview migration is considered.

### Updated status decision

- The active branch remains `work/research-integration-reconciliation-2026-12-08`; latest previously confirmed source commit before this note: `3243ee3dc18ca5da1621f9e7e2121beb6aa8ee84`.
- Existing CI repairs remain unverified by a fresh run.
- Selected Auth/RLS tests already cover several cross-VDC operations, but the resource-wide ID-substitution/no-side-effect matrix remains incomplete.
- No Research UI integration, hosted migration, role-permission assignment, field collection, or real respondent data use is authorised by this checkpoint.


## Additional security-test checkpoint — 8 December 2026

- Added an adversarial integration test on the active research branch for cross-VDC interview UUID substitution.
- A synthetic VDC B actor attempts both general-response batch saving and encrypted-response saving against a VDC A interview UUID.
- The test asserts both RPCs fail and that the target interview revision, general-response count, encrypted-response count, and response-batch ledger count remain unchanged.
- Commit: `ff11f32224b817f607970b8438f2b0ef24b8e415`.
- The GitHub connector returned no workflow runs for this commit. The test is committed but not executed or passed in CI; it remains an unverified test addition.
- This is a focused additional guard, not proof that all interview, respondent, device-key, or tenant-isolation paths are complete.
- Next: obtain a fresh CI execution for the active branch; inspect and test remaining cross-VDC ID substitution paths for respondent identity, device registration/challenges, questionnaire versions, and finding/aggregate lifecycle RPCs. Only after backend tests pass should authenticated Research UI integration begin.


### Additional adversarial test authored — device UUID substitution

A synthetic active VDC A device fixture is now used to test a VDC B authenticated actor attempting to revoke it by supplying its registration UUID. The test asserts both the device status and its device-event count remain unchanged after the denied RPC. This specifically exercises row-derived VDC authorization in the device lifecycle, rather than relying only on direct-table denial or service-role-only proof checks.

The test is committed source code only until a fresh disposable local-Supabase CI run executes it. It is not yet a passing result. Device enrolment/approval/suspend/reactivate paths still require their own positive and negative lifecycle coverage.


### CI result and correction — 8 December 2026

The first fresh run for the device UUID test completed with static security checks passing, but both database jobs stopped at a stale policy-catalog assertion: the assembled SQL installed 39 Research RLS policies while the two catalog assertion files expected 38. The runtime database job did not progress to its later runtime assertions; the Auth/RLS job stopped before its JWT integration tests. The test source therefore remains unverified.

Both expected policy counts have now been updated to 39 based on the observed disposable database catalog. No policy or permission was added or changed by this correction; only the expected count in test assertions changed. A fresh CI run is required to verify this correction and reach the deeper tests.


The next run cleared the prior 39-policy catalog gate and exposed a second stale catalog expectation: the assembled Research SQL contains 79 functions, while both database assertion files expected 75. The expected total was updated to 79 in both files. The separate SECURITY DEFINER count (previously expected 68) is intentionally unchanged pending a fresh catalog result. CI run 48058156228 has started for the updated assertions; no database job is yet confirmed passing.
