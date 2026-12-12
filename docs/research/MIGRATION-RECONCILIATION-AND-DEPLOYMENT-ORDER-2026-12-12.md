# Research and VDC migration reconciliation — 12 December 2026

## Purpose and safety boundary

This record separates repository migrations from what is actually deployed in the intended hosted Preview project. It is a deployment-planning aid, not approval to apply migrations.

Target: **Torro Bah Finance Preview**, Supabase project `vnzqwjzqbijilppzanod`.

The latest hosted inspection was read-only. The migration ledger's latest entry is `20261209173116` (`research_delegate_authority_read_scope`). The 13 ledger entries at/after 9 December are listed below. No hosted DDL/DML, migration-ledger edits, respondent data access, fieldwork, or publication activation occurred.

## What the Preview ledger confirms

The 13 recent applied entries are:
- `20261209023412` research governance decision register
- `20261209024231` research governance read permission alignment
- `20261209075550` research fieldwork authorization gate
- `20261209075958` research fieldwork revocation
- `20261209083901` consent withdrawal safeguards
- `20261209083904` enumerator assignment controls
- `20261209085146` assigned fieldwork read scope
- `20261209090349` instrument registry approval
- `20261209091838` instrument question labels
- `20261209164251` governance admin record hardening
- `20261209170333` admin authority enforcement
- `20261209172121` delegate capability scope
- `20261209173116` delegate authority read scope

The Preview ledger uses timestamp-like versions and some normalized names that differ from repository filenames. **Do not infer equivalence from similar names alone.** The canonical migration body and resulting schema must be compared before marking a migration as applied or reconciling history.

## Migration groups that remain outside the observed Preview ledger

### A. Consent, instrument and question safeguards already on main

Repository files `202612090014` and `202612100009`–`202612100019` are not represented by the observed Preview ledger entries:
- relational binding of approved instruments to consent/authorization;
- explicit offline-upload deadline;
- question privacy classification and stable option identifiers;
- trigger-only function EXECUTE revocations;
- null-input validation for consent and authority decisions;
- live-assignment checks and row locking around consent withdrawal;
- deterministic withdrawal/assignment lock ordering;
- current-authorization read-scope enforcement.

These are related but not interchangeable. Review their SQL preconditions, RPC signatures, triggers, RLS, grants and runtime tests as one ordered consent/governance batch. In particular, concurrency changes in `100016`–`100018` must be reviewed together, not cherry-picked.

### B. Indicator catalogue is still on a stacked feature branch

PR #69 (indicator session reliability) and PR #70 (security hardening/catalogue) are drafts stacked on older feature branches, not mainline PRs. A comparison found the PR #69 base branch diverged from main (240 commits ahead / 29 behind at audit time). Do not merge or rebase the entire branch stack blindly.

The catalogue database migration chain has now been selectively ported to mainline in draft PR #130, stacked on this migration-version cleanup branch:
- PR #130 includes migrations `202612100001`–`202612100007`, catalogue schema/workflow runtime tests, and the Research security-posture runtime test.
- It deliberately excludes `202612100008_research_trigger_function_execute_restrictions.sql` because that overlaps the canonical mainline `202612100012_revoke_research_authority_trigger_execute.sql`.
- PR #130's PostgreSQL 17 catalogue workflow passed, including schema/source-binding, authoring/review/revision, and security-posture checks. Its other four relevant CI workflows and migration-version guard also passed.

The remaining PR #69 session-reliability UI changes are not yet ported. PR #69's three-file UI change sits on a much older stack that changes the Research HTML/CSS shell and app version. Mainline already has a different, newer Research module shell, so blindly copying `preview/index.html`, `app-v80.js`, or the full feature-branch UI would risk overwriting newer work. The UI/session changes require a selective merge against the current mainline Research module and its DOM contract.

PR #70 also contains SDK pinning, CodeQL and additional security hardening. These should be ported selectively after the indicator UI integration, not by merging the diverged stack wholesale. Mainline `202612100013` additionally restricts `validate_member_role_assignment()` and remains covered by its dedicated trigger-function privilege workflow.

### C. Device enrolment and key lifecycle

PRs #116–#118 are closed and their changes are on main:
- #116: device persistence/enrolment/approval/key lifecycle migrations and PostgreSQL runtime tests;
- #117: isolated P-256 device-enrolment Edge Function;
- #118: local Supabase Auth/PostgREST enrolment integration tests.

The device migration files on main are `202612110001`, `202612110002`, and `202612110006`–`202612110009`. Preview currently has no `research_device%` tables, so this is not deployed there. Keep the database foundation, enrolment RPC, manager RLS alignment, challenge key-version, key registry and activation steps in dependency order. The Edge Function remains dormant until separately deployed and authorized. No signed offline sync acceptance or respondent-response capture is included in these merged PRs.

### D. VDC anonymous privilege hardening and officer search-path

PR #127 is the canonical draft security-hardening batch; PR #128 has been closed as superseded after its unique changes were consolidated into #127:
- #127 revokes existing anon privileges on four public VDC tables/sequences/functions and removes anon public-schema defaults for future objects.
- #127 also removes global default PUBLIC EXECUTE for functions created by both `postgres` and `supabase_admin`. This is cross-schema, not limited to public; it requires independent review of Supabase-managed function-creation dependencies and future grants.
- #127 narrows authenticated direct grants on the four VDC officer tables to current UI operations, while preserving protected appointment/report RPCs and the report-event trigger.
- The intentionally public membership-card QR verification RPC remains an explicit exception.
- PR #129 renames the colliding officer search-path migration to `202612100020` and adds migration-version CI protection.

PR #128's global default change has been consolidated into PR #127. Do not apply the global default migration until its cross-schema and Supabase-managed dependency implications are independently reviewed.

### E. Authenticated VDC officer table privileges

PR #127 now includes `202612120002_restrict_vdc_officer_authenticated_table_privileges.sql` after its anonymous/default-privilege migration. The migration revokes broad direct anon/authenticated privileges from four VDC tables and restores only the current application operations for authenticated users:
- custom positions: SELECT/INSERT (UPDATE is withheld because no current UI update call exists, despite an UPDATE RLS policy);
- officer appointments: SELECT/INSERT (review/approval uses the authorised workflow);
- officer reports: SELECT/INSERT/UPDATE (draft editing; status transitions use dedicated RPCs);
- report events: SELECT only (trigger-appended event history).

The PostgreSQL runtime test checks both positive and negative table privileges. All five relevant PR #127 workflows passed on head `1d7fee0ced60765230dc35df435a73ca42811605`. The consolidated migration also tests both object owners' global function defaults outside `public`, preserves future GraphQL schema-scoped grants, and preserves the existing GraphQL endpoint ACL. This is repository-only and remains draft/unmerged with no independent review. Preview grants remain unchanged; include this migration in the VDC hardening deployment group only after review and separate authorization.

## Required order before any Preview deployment

1. **Repository integrity:** merge/reconcile the unique migration-version correction only after its review; verify the full migration directory and the remote ledger use unique, canonical versions.
2. **Baseline reconciliation:** obtain/compare a canonical schema-only baseline and inspect every migration against the actual Preview objects. The ledger's normalized names are not proof of equivalent SQL.
3. **Governance/consent batch:** relational instrument binding, question/privacy metadata, consent validation and concurrency/read-scope safeguards; run PostgreSQL and real local Supabase Auth/RLS tests.
4. **Indicator catalogue batch:** review and integrate PR #130's mainline database migration chain; then selectively port the remaining UI/session-reliability and SDK/CodeQL/security changes. Run browser, PostgreSQL, session/VDC isolation and CodeQL checks.
5. **Device foundation batch:** apply device persistence before enrolment RPC and subsequent RLS/key lifecycle migrations; run PostgreSQL and local Auth/PostgREST integration tests. Keep gateway deployment separate.
6. **VDC anonymous privilege batch:** apply #127 only after its full catalog/runtime review; review #127's consolidated global cross-schema function-default change and its Supabase-managed dependency compatibility inventory.
7. **Post-deployment verification:** re-run catalog, RLS, ACL, SECURITY DEFINER search_path, cross-VDC isolation, Auth/RPC and workflow acceptance checks; compare the resulting schema and migration ledger.
8. **Separate release authorization:** only a distinct governance decision can authorize hosted activation, real respondent data, fieldwork, offline collection, or publication.

## Current blockers — do not silently waive

- No independent reviewer has approved PRs #69, #70, #127, #129 or #130. PR #128 is closed as superseded by the consolidated #127 changes.
- PR #69/#70 branch stack is materially diverged from main; the database migration subset is now ported in #130, but the UI/session-reliability and remaining security/SDK/CodeQL changes still need selective mainline integration.
- The hosted Preview migration ledger and repository migration filenames use differing version/name conventions; exact schema/body reconciliation remains necessary.
- The latest Preview has not received the post-9-Dec migration batches.
- PR #128 changes global function defaults across schemas and needs platform compatibility review.
- No real respondent data, fieldwork, publication, hosted migration or Edge Function deployment is authorized by this record.

## Verification record

- Preview target verified: `vnzqwjzqbijilppzanod`.
- Latest read-only migration ledger query: 13 entries from 9 December; final version `20261209173116`.
- Preview catalog: 60 public tables with RLS enabled; 14 Research tables with RLS enabled; no Research device tables.
- PR #116–#118 tests passed on their respective commits; they are closed and on main.
- PR #127's consolidated VDC privilege and global function-default runtime tests passed on head `1d7fee0ced60765230dc35df435a73ca42811605`; PR #128 was closed as superseded.
- PR #129 migration-version guard and three other relevant workflows passed on its recorded head; it remains draft pending review.

## Mainline UI and security extraction update — 12 Dec 2026

The selective mainline integration of PR #69/#70's remaining UI/session and browser-security work is now in draft PR #131, stacked on PR #130:
- Current mainline Research shell and preview/research-module.js were retained; the older full shell/module was not copied over.
- Indicator catalogue navigation and panel were added to the current shell.
- Session lifecycle protections were ported selectively: stale-workspace clearing, abortable requests, fail-closed session/VDC transitions, rejected-request handling and duplicate-submit protection.
- The PWA module/cache version was refreshed and the current shell acceptance test updated.
- Browser Supabase SDK references are pinned to 2.120.0 with a regression test.
- CodeQL JavaScript/TypeScript analysis and weekly GitHub Actions Dependabot configuration were ported.
- The UI/browser acceptance workflow and JavaScript syntax check passed on PR #131 head c30208d6d7711f863c2de01266ee8f505e323175; CodeQL analysis also completed successfully on that head.
- Current governance-admin, consent-binding and browser workflows/tests were already newer on the mainline port than their PR #70 counterparts. They were deliberately retained rather than overwritten.
- The old validation-history workflow was not copied because it contains obsolete branch triggers and migration/test paths; its lifecycle atomicity assertions are already exercised by the current catalogue workflow runtime test. A current lifecycle acceptance matrix and updated release-gate audit were added instead.

PR #131 remains draft, unmerged and without an independent review. PR #129 and #130 remain prerequisites in the stack. The successful checks do not authorize hosted migration or release activation.


## Fresh read-only Preview ACL confirmation — 12 Dec 2026

A second live catalog pass against project `vnzqwjzqbijilppzanod` confirms the ledger still ends at `20261209173116`. The four public VDC tables targeted by PR #127 still have direct anon SELECT/INSERT/UPDATE/DELETE privileges in Preview: `vdc_custom_positions`, `vdc_officer_appointments`, `vdc_officer_report_events` and `vdc_officer_reports`. RLS is enabled on all four and the current policies contain authenticated-only predicates; no anon policies were returned. This is an outstanding ACL-hardening item, not evidence that anon has already read or changed rows.

The same four tables also show direct authenticated CRUD grants. Their current RLS policies are narrower than those grants: custom positions are permission-gated; appointments allow insert/select only; report events allow select only; officer reports allow scoped insert/select and constrained draft updates. Review whether the authenticated table grants should be narrowed to the minimum operations required, rather than relying on RLS alone. Do not remove legitimate authenticated workflows without validating the application paths and policy semantics.

The public QR verifier `verify_vdc_membership_card(text)` remains explicitly executable by anon, authenticated and service_role, with SECURITY DEFINER and empty `search_path`. This is the deliberate exception retained by PR #127. The catalog check found no evidence of a blanket anonymous grant being intentionally needed for other RPCs.

No Preview DDL/DML was performed. PR #127 remains a draft and its migration has not been applied. The ACL observation has also been recorded in the PR #131 release-gate audit.


## Global versus schema-scoped function defaults — additional Preview evidence

A read-only `pg_default_acl` inventory shows that the Preview has schema-specific function EXECUTE defaults for `supabase_admin` in `graphql` and `graphql_public`, including explicit entries for anon, authenticated and service_role. Those are distinct from the global PUBLIC EXECUTE default. PR #128 removes the global PUBLIC default but is intended to preserve these named-role schema-specific defaults. Its PostgreSQL 17 regression fixture now models both GraphQL schemas, creates future functions as `supabase_admin`, and asserts that the named API-role grants survive while broad PUBLIC EXECUTE does not.

This reduces one compatibility ambiguity in the proposed migration but does not replace a platform-owner review of Supabase-managed functions, current function ACLs, and any schemas or services not represented by the fixture. PR #128 remains draft and unapplied.


The current Preview also contains one Supabase-managed function in `graphql_public`: `graphql(operationName text, query text, variables jsonb, extensions jsonb)`, owned by `supabase_admin`. Its current ACL explicitly includes PUBLIC EXECUTE and named anon/authenticated/service_role EXECUTE. This is an existing endpoint, distinct from defaults for future functions. PR #128 does not revoke existing function ACLs; its runtime fixture now verifies that an existing GraphQL endpoint's explicit PUBLIC and named-role grants survive, while future functions receive only their explicit schema-scoped grants and no inherited global PUBLIC EXECUTE. The endpoint's continued operation remains part of the independent Supabase compatibility review.


## Expanded ACL runtime workflow preservation tests — 12 Dec 2026

The latest PR #127 PostgreSQL 17 fixture now checks the complete authenticated privilege matrix, complete anonymous denial (including TRIGGER, REFERENCES and MAINTAIN), and preservation of service_role's existing full table privileges. It also simulates authenticated use of protected SECURITY DEFINER appointment/report RPCs after direct UPDATE revocation, and confirms a SECURITY DEFINER report trigger can append event history after authenticated direct INSERT is revoked. The fixture checks that the RPCs remain authenticated-only and the trigger function is not directly executable by API roles.

All five relevant workflows passed on PR #127 head `1cafec0cb55b77079ce46e39bc0a5c4eeb57f9c8`. The migration remains draft/unmerged, independently unreviewed and unapplied to Preview.


## Consolidated global function-default migration update — 12 Dec 2026

PR #128 has been closed as superseded. Its unique change is now part of PR #127 migration `202612120001_revoke_anon_public_schema_default_privileges.sql`: global default PUBLIC EXECUTE is revoked for both `postgres` and `supabase_admin`. The consolidated PostgreSQL 17 test now checks future functions outside `public` for both owners, explicit named-role defaults in `graphql` and `graphql_public`, and preservation of the existing GraphQL endpoint's explicit PUBLIC and named-role grants. The VDC runtime guard and Research trigger-function guard pass on the consolidated branch. This remains draft and unapplied pending independent review.


## Indicator-family concurrency hardening — 12 Dec 2026

Self-review of the indicator lifecycle found that approval and retirement operations on different versions of the same indicator family could race while locking only individual version rows. PR #130 now adds migration `202612120003_research_indicator_family_retirement_concurrency_guard.sql`. Approval, submission, revision creation and retirement lock the individual version row and then the shared indicator-definition row in a consistent order. Approval, submission and revision creation fail closed once the family is retired; retirement marks the family retired only after confirming no other approved version remains under the shared lock.

The disposable PostgreSQL 17 workflow now creates a pending submission and a draft revision before retiring the final approved version, then verifies that the pending approval, draft submission and later revision creation are rejected after retirement. The same workflow runs the migration-version uniqueness/device-order guard. The complete catalogue workflow and migration-version guard passed on PR #130 head `28b5d533fe72ff2504732837b14d28090a631e8c`. No hosted database was changed; independent review and hosted schema reconciliation remain outstanding.


## Versioned small-cell disclosure threshold — 12 Dec 2026

PR #130 now adds migration `202612120004_research_indicator_small_cell_threshold_guard.sql`. The validator requires small-cell suppression to be enabled and `minimum_cell_size` to be a whole number of at least five. The stronger rule is versioned as immutable `metadata-rules-v2`; prior `metadata-rules-v1` definitions and validation receipts are not rewritten. New validation and submission RPCs use validator version `metadata-v2` and rule-set v2. PostgreSQL tests reject a missing threshold, a value below five, a fractional value and a text value. The PR #132 UI default now includes `{"small_cell_suppression":true,"minimum_cell_size":5}` and its browser test asserts the default is passed to the secured RPC. The parent PR #130 PostgreSQL workflow and migration-version guard passed on head `b97313d203bf16a1e32a18590edc2f9aa6e710f0`. This remains synthetic test evidence; no real statistical calculations or publication are enabled.


## Preview trigger-only function ACL correction — 12 Dec 2026

A fresh read-only Preview inventory found two trigger-only functions still carrying direct anonymous and inherited PUBLIC EXECUTE grants: `research_governance_authority_event_immutable()` and `validate_member_role_assignment()`. PR #127 migration `202612120001_revoke_anon_public_schema_default_privileges.sql` now explicitly revokes PUBLIC, anon, authenticated and service_role execution on both functions. The PostgreSQL runtime test checks that API roles cannot invoke either function directly and that both database trigger attachments remain present. This is a repository-only correction; Preview remains unchanged pending independent review and separate deployment authorization.


The latest PR #127 security-hardening head `1d7fee0ced60765230dc35df435a73ca42811605` passed all five relevant workflows. The expanded VDC PostgreSQL runtime test covers the four-table ACL matrix, membership-card sequence anon denial, trigger-only routine API denial and continued trigger execution, protected officer RPC/trigger compatibility, and preservation of service_role's required table privileges. The branch remains draft/unmerged, independently unreviewed and unapplied to hosted Preview.


## Supabase Storage default-privilege compatibility test — 12 Dec 2026

A further read-only Preview pg_default_acl inventory confirmed that the postgres owner has explicit schema-scoped function EXECUTE defaults for storage, granting anon, authenticated and service_role. PR #127's global PUBLIC EXECUTE change is intended to preserve these explicit schema-scoped grants. The PostgreSQL 17 regression fixture now creates a future function in a simulated storage schema under the postgres owner and asserts that the three named API-role grants remain effective after the global default change. All five PR #127 workflows passed on updated head 4ee7b439938a3690a1a2972dfed12089d86dbafe.

This is a compatibility regression test, not a live Storage API integration test. The hosted migration ledger remains at 20261209173116; the VDC security migration is not applied. Independent review of Supabase-managed dependencies and separate deployment authorization remain required.
