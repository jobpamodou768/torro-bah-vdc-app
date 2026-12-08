# Research module — integration readiness and controlled reconciliation

**Status:** Engineering reconciliation record; not a deployment approval.  
**Created:** 8 December 2026  
**Base:** Current `main` branch  
**Source workstream:** `feature/research-community-intelligence-foundation`  
**Rule:** This record does not authorise a database migration, role assignment, fieldwork, data collection or publication.

## 1. Why this clean workstream exists

The Research foundation branch is substantially divergent from the current application branch (previous comparison: 1,058 commits ahead, 129 behind, 176 changed files). It contains valuable design and test work, but wholesale merging would import unrelated and potentially stale history. Research work must therefore be reconciled selectively into a clean branch based on current `main`.

This branch begins as a readiness and dependency record only. It does not copy or deploy the Research SQL drafts.

## 2. Verified Preview integration facts

Read-only inspection of the configured Preview Supabase project on 8 December 2026 established:

- The existing tenant parent is `public.vdcs`.
- The existing identity and permission engine includes `members`, `user_accounts`, `member_role_assignments`, `roles`, `permissions`, and `role_permissions`.
- The existing helper `public.has_vdc_permission(permission_code, target_vdc_id)` is the intended permission-check integration point; the research work must reuse it rather than introduce duplicate role or VDC systems.
- There are currently zero public `research_*` tables and zero `research_*` routines in this Preview project.
- The `public.permissions` catalogue currently contains none of the Research-specific permission codes listed below.
- The project currently has 61 public SECURITY DEFINER functions; all 61 have an explicit empty `search_path` setting. Only one is executable by `anon`; authenticated users can execute 33. These figures are a snapshot, not a permanent guarantee, and must be rechecked before any migration.
- Four existing VDC governance tables have direct `anon` table privileges despite authenticated-only RLS policies. The corrective migration and regression tests are proposed separately in PR #31; they have not been applied to Preview.

No Research SQL has been deployed and no role permissions have been assigned.

## 3. Research permission dependency inventory

The 12 Research SQL draft files inspected reference these 14 distinct permission codes:

| Permission code | Intended capability | Initial status |
|---|---|---|
| `manage_research` | Configure studies, instruments, questionnaire versions and assignments | Not present in Preview; no role assignment |
| `collect_research` | Conduct and submit assigned interviews | Not present; no role assignment |
| `review_research` | Review submissions and return them with reasons | Not present; no role assignment |
| `verify_research` | Independently verify evidence and quality | Not present; no role assignment |
| `approve_research_findings` | Approve findings for official use | Not present; no role assignment |
| `publish_research_statistics` | Publish approved, disclosure-reviewed aggregates | Not present; no role assignment |
| `view_research_aggregates` | View permitted aggregate statistics | Not present; no role assignment |
| `view_restricted_research` | Access restricted respondent-level information through audited routes | Not present; no role assignment |
| `audit_research_history` | Inspect permitted lifecycle and access history | Not present; no role assignment |
| `manage_external_statistics` | Maintain external source and indicator records | Not present; no role assignment |
| `review_external_statistics` | Review external source/observation quality | Not present; no role assignment |
| `approve_external_statistics` | Approve external statistical evidence for use | Not present; no role assignment |
| `view_external_statistics` | View permitted external statistics | Not present; no role assignment |
| `manage_research_devices` | Manage research device enrolment and lifecycle | Not present; no role assignment |

The list is an inventory of references found in the inspected SQL drafts, not an approved permission catalogue. Before adding codes, engineering must trace every call site, RPC, table policy, device action and export route. No officer role is to receive these permissions by default. A separate governance decision and explicit least-privilege mapping are required.

## 4. Candidate schema scope — not yet accepted for integration

The core schema draft contains 22 table declarations and 34 policy declarations, and the core RPC draft contains 45 function declarations. A second-pass inventory of all 12 SQL draft files found **28 table declarations, 38 policy declarations and 77 function declarations** across the full draft set. One function name, `research_validate_aggregate_snapshot`, is defined in two files, so there are 76 distinct function names; the later compatibility patch replaces the earlier definition. These are static source counts only, not evidence that the complete set executes or is safe against the current Preview schema.

The design principles to preserve are:

- VDC-scoped records with tenant-consistent foreign keys.
- Reuse of existing VDC, member, user and permission tables.
- RLS enabled before any client access; explicit grants reviewed separately.
- No anonymous access to research records.
- Respondent identity separated from answers and exposed only through audited, purpose-bound routes.
- Assignment ownership checked against server-side assignment records.
- Consent and questionnaire version checked server-side.
- Immutable questionnaire versions after publication/use.
- Append-only lifecycle, review and access events.
- No direct client writes to protected lifecycle or approval fields.
- Independent review, verification and approval; no self-approval or skipped workflow stages.
- Only approved, disclosure-reviewed aggregates may be published.
- Android offline storage must be encrypted; plaintext sensitive data in localStorage is prohibited.
- Idempotent offline submission and explicit conflict handling.


### 4.1 Multi-file dependency findings (8 December 2026)

The second-pass inventory identified these additive objects beyond the 22-table core schema:

- `research_private.disclosure_publication_policies` in the separate `research_private` schema.
- Three external-statistics tables: `research_external_sources`, `research_external_observations`, and `research_external_statistics_events`.
- `research_question_exposures`, which depends on the base interview and question tables.
- `research_study_events`, which depends on the base study table and the shared immutable-event trigger function.

The 38 policy declarations comprise 34 core policies, three external-statistics policies and one study-event policy. The 77 function declarations include a deliberate same-name replacement of `research_validate_aggregate_snapshot` in `research-aggregate-calculator-disclosure-compatibility-patch.sql`; applying the files in the wrong order can restore the earlier implementation and bypass the later compatibility/disclosure logic. The patch must therefore be reviewed and tested after both the core RPC and automatic calculator definitions.

Candidate dependency order for isolated testing (not an execution approval):

1. Core Research schema draft.
2. Core Research RPC draft, which alters/extends the base interview lifecycle and depends on the core schema.
3. External statistics register schema, before external lifecycle and comparison RPCs.
4. Study-management RPC draft, after the core schema and shared event trigger function.
5. Question-eligibility ledger patch, after the base interview/question tables.
6. Response-storage classification guard patch, after the response and question storage columns exist.
7. Automatic aggregate calculator, after the core response and aggregate schema/RPC contracts exist.
8. Disclosure publication gate, after aggregate snapshot structures and relevant lifecycle contracts exist.
9. Aggregate calculator/disclosure compatibility patch last, after the calculator and original validator have been defined.
10. External lifecycle and comparison RPCs after the external register schema; exact order between those two files must be confirmed by function-level references.

This ordering is a provisional dependency hypothesis. It must be proven with a clean PostgreSQL 17 database and isolated Supabase Auth/RLS integration, not assumed from filenames. Each file contains its own transaction block; execution tooling must also verify that the selected runner handles those transaction boundaries as intended.

**Important reconciliation finding:** the 14 permission codes are introduced in two separate draft files (10 in the core schema and four in the external-statistics register). The device, interview, restricted identity, approval and publication routes must all be traced to these definitions and their RPC grants before a single permission catalogue change is considered. No role mapping is part of this batch.


### 4.2 SECURITY DEFINER and trigger call-chain review

A static review parsed all 77 function declarations across the 12 SQL drafts:

- 70 are declared `SECURITY DEFINER`.
- All 70 explicitly set an empty `search_path`.
- Eleven SECURITY DEFINER functions do not call `auth.uid()`; these include service-role-only device proof handlers, pure validation/routing helpers, a permission-gated aggregate validator, and trigger functions. Each must be classified by intended caller and EXECUTE ACL rather than treated as an automatic defect.
- The two device-proof completion/failure functions explicitly reject non-`service_role` callers and grant EXECUTE only to `service_role`.
- The question-eligibility capture helper is revoked from client roles and is intended to be called within the trusted submission RPC.

**Trigger call-chain disposition:** `research_suppress_snapshot_before_write()` is an invoker-context trigger and calls `research_suppress_calculated_aggregate_data(jsonb,smallint)`, whose direct EXECUTE privilege is revoked from API roles. The supported client path is the authorised aggregate calculator RPC, which is SECURITY DEFINER and invokes the trigger under its trusted owner context. The clean-main PostgreSQL 17 and local Supabase runtime suites have now passed this supported path. A direct `service_role` table write is not an approved application path; if a future Edge Function requires it, it must use the reviewed RPC or receive a separately reviewed, narrowly scoped trigger/helper ACL design. Never grant helper execution to `PUBLIC` or `anon`.

A separate ACL hardening was added during clean reconciliation: the two trigger-only functions `research_guard_published_version()` and `research_reject_event_mutation()` now explicitly revoke direct EXECUTE from `PUBLIC`, `anon` and `authenticated`. Regression assertions were added for both disposable PostgreSQL and local Supabase catalog checks.


### 4.3 Clean-main runtime reproduction (8 December 2026)

A selective verification branch was created from current `main` (zero commits behind), importing only the 12 SQL drafts, the dedicated Research CI workflow and its disposable PostgreSQL/local Supabase fixtures and tests. It does not merge the divergent Research feature branch.

- PR #33: `[Draft] Research SQL and isolated Supabase runtime verification`.
- Initial clean-main run #1180 completed successfully across all three jobs: static security contracts, PostgreSQL 17 runtime/ACL/tenant checks, and isolated local Supabase Auth JWT + PostgREST RLS integration.
- The PostgreSQL job executed all 12 draft SQL files in the workflow's dependency order, then ran catalogue/grant assertions, lifecycle/revision tests, repeated-query release-history tests, a two-session concurrency race, external-statistics comparison safeguards, and synthetic VDC permission-engine tests.
- The local Supabase job loaded synthetic VDC and permission fixtures, applied the drafts only to its disposable local stack, checked the real local PostgreSQL catalogue, and exercised synthetic Auth JWTs and PostgREST cross-tenant denial cases.
- After the first successful reproduction, two trigger-only functions were found to lack explicit EXECUTE revocations. The clean branch now adds those revocations and matching static, PostgreSQL and local Supabase assertions. CI is rerunning against the updated head; the updated result must pass before the verification batch is considered complete.

This is strong isolated verification, not a production approval. The drafts remain unmerged and undeployed; governance approvals and separate security review are still required.

## 5. Governance and activation gates

The existing Research governance decision pack records G1–G9 as open. It does not authorise production repeated-query enforcement, respondent linkage, real-data fieldwork or public/donor-facing statistics.

The 20 questionnaire instruments remain draft-only: 20/20 drafted, 0/20 formally approved. Real-data fieldwork is not authorised. No synthetic test result changes that governance status.

## 6. Controlled reconciliation sequence

1. Compare the latest `main` and Research branch schemas, migration history, permission helper signatures and naming conventions.
2. Build a dependency graph for all 12 Research SQL drafts, including referenced tables, types, triggers, policies, helper functions and RPCs.
3. Resolve permission semantics against the live Preview permission engine without adding role assignments.
4. Port the smallest additive schema slice to a disposable PostgreSQL 17 test database; apply migrations in dependency order.
5. Add catalogue and ACL tests for every table, sequence, function, view and storage route. Verify anonymous denial, authenticated permission denial, and VDC A/VDC B isolation.
6. Add live Supabase Auth/RLS integration tests using synthetic identities in an isolated test environment; do not run draft migrations against the shared Preview project.
7. Implement and test lifecycle RPCs, append-only protections, consent, sensitive-answer access, identity separation and disclosure controls.
8. Review offline cryptography, device key lifecycle, recovery, revocation and lost-device behavior separately.
9. Prepare a clean, narrowly scoped pull request for review. Keep it draft until tests, security review and required governance approvals are complete.
10. Only after the user explicitly authorises a migration, prepare a separate reviewed deployment plan with backup/restore verification and rollback steps.

## 7. Explicit non-authorisations

This branch does not authorise:

- Applying SQL to Main, Preview or production Supabase.
- Adding Research permissions to `public.permissions` or assigning them to any role.
- Enabling the Research UI or data-collection routes.
- Creating production identity-linkage tokens or cryptographic keys.
- Conducting real fieldwork or entering real respondent/member information.
- Publishing official VDC or donor-facing statistics.
- Merging the Research feature branch wholesale.

The interim Torro Bah record-keeping app remains a separate, frozen project. This workstream concerns only the full multi-VDC platform.
