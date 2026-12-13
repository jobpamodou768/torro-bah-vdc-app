# Research & Statistics Release-Gate Audit — 12 December 2026

## Purpose and release boundary

This is a current engineering acceptance snapshot. It distinguishes repository work and automated tests from hosted deployment and governance authorization.

**Decision: the Research module remains a protected development environment. It is not accepted for real respondent data, fieldwork, offline collection, AI processing of respondent data, statistical publication or production deployment.**

## Current repository work verified

- VDC-scoped Research project creation and approval controls.
- Governance decision register with separate proposal and Chairperson endorsement actions.
- Fieldwork request, authorization and revocation controls.
- Enumerator assignment controls and participant consent recording/withdrawal safeguards.
- Relational binding of approved instrument identity, version and content digest.
- Versioned statistical indicator catalogue, source binding, metadata validation history, rule-set controls and retirement safeguards.
- Database security-posture runtime checks for RLS, grants, scoped read policies, SECURITY DEFINER search paths and explicit authenticated RPC exposure.
- Indicator catalogue interface selectively integrated into the current Research shell.
- Session/VDC-switch protections, abortable requests, stale-workspace clearing, request-error handling and duplicate-submit protection.
- Browser SDK version pinning and regression test.
- CodeQL JavaScript/TypeScript analysis and weekly GitHub Actions dependency updates.

## Latest automated validation snapshot

On the latest PR #131 head recorded for this audit:

- Research UI shell and indicator browser acceptance: passed.
- Research module JavaScript syntax check: passed.
- Browser SDK exact-version regression: passed.
- CodeQL JavaScript/TypeScript analysis: passed.
- PR #130 PostgreSQL 17 indicator catalogue schema/workflow and security-posture checks: passed on the recorded tested code tree.
- PR #129 migration-version guard and related regression checks: passed on the recorded tested code tree.

These checks are branch/commit-specific. A later code change requires the relevant checks to run again.

## Remaining release gates

### 1. Independent review and repository consolidation

- PRs #129, #130 and #131 remain draft/unmerged and require independent review.
- Review the migration-version corrections, indicator schema/workflow and security posture, UI session lifecycle, browser coverage, SDK pin and CodeQL configuration.
- Review remaining platform-wide hardening PRs #127 and #128 separately. In particular, #128 changes global function execution defaults across schemas and requires compatibility review.
- Triage any CodeQL alerts in GitHub Code Scanning; a successful analysis run is not the same as alert triage.

### 2. Hosted Preview reconciliation

- The intended project is Torro Bah Finance Preview, Supabase project `vnzqwjzqbijilppzanod`.
- The latest read-only ledger observation recorded in the migration reconciliation document ends at `20261209173116`.
- Compare each unapplied migration's SQL and resulting schema against the actual hosted objects. Similar migration names or timestamps are not proof of equivalence.
- Do not edit the migration ledger manually or apply migrations merely to make it match repository history.
- Any hosted migration requires a separately reviewed, ordered plan and explicit authorization.

### 3. Offline device and sync acceptance

- The Offline page is not an accepted respondent-data capture workflow.
- Static PWA asset caching is not encrypted respondent-data storage.
- Device enrolment/key-lifecycle foundations and an isolated Edge Function exist in repository work, but are not equivalent to a fully deployed, accepted offline collection/sync system.
- Encrypted local storage, account/VDC-bound queue lifecycle, signed batch transport, replay-safe retries, conflict handling, revocation, restore/recovery and end-to-end acceptance remain release gates.

### 4. Statistics, reporting and publication

- Indicator metadata approval is not statistical calculation or publication approval.
- A future statistics pipeline must implement validation, privacy-safe aggregation, disclosure controls, small-cell suppression and VDC isolation.
- Reports require independent technical review and the Chairperson's final publication endorsement, with an immutable decision trail.
- No publication activation is authorized.

### 5. AI Research Workspace

- AI-generated text or analysis must remain a draft and cannot approve studies, instruments, fieldwork, consent or publication.
- Before processing research data, define permitted data classes, minimisation/redaction, VDC access, provider retention/training terms, user confirmation, cost limits, audit history and a non-AI fallback.
- No identifiable respondent data may be sent to an AI provider by default.

### 6. Ethics and operational readiness

- Privacy notice, retention/deletion schedule, anonymisation, participant withdrawal handling, independent ethical review, field procedures and officer training remain operational release gates.
- The consent withdrawal channel is caller-reported unless independently verified; the system must distinguish the reported requester, authenticated recorder and any actual verification evidence.

## Explicitly not authorized

This audit does not authorize hosted database changes, Edge Function deployment, respondent-data entry, real-data fieldwork, offline collection, AI processing of identifiable research data, cross-VDC aggregation or public statistical publication.

A separate governance decision and documented end-to-end acceptance are required before any of those activities begin.


## Fresh hosted Preview ACL observation — 12 Dec 2026

A new read-only catalog check was performed against the intended Preview project `vnzqwjzqbijilppzanod`:

- The migration ledger still ends at `20261209173116`; no later Research or VDC hardening migration is recorded.
- All 60 public tables currently report RLS enabled; the 14 Research tables are among them.
- The four VDC tables targeted by draft PR #127 — `vdc_custom_positions`, `vdc_officer_appointments`, `vdc_officer_report_events` and `vdc_officer_reports` — still report direct anon SELECT, INSERT, UPDATE and DELETE privileges in the hosted catalog.
- The same four tables also report direct authenticated CRUD grants. Their current authenticated RLS policies are narrower and VDC/actor-scoped: custom positions are permission-gated; appointments are insert/select only; report events are select-only; officer reports are limited to authoring/review states and role/confidentiality scope. The direct grants remain broader than the policy intent and should be reconciled deliberately, not assumed safe merely because RLS is enabled.
- No anonymous policies were returned for these four tables; their current anon grants therefore remain an unnecessary exposure surface even though RLS is enabled.
- The public membership-card verifier `verify_vdc_membership_card(text)` remains SECURITY DEFINER with an empty `search_path`, and is explicitly executable by anon, authenticated and service_role. This is the intentional QR-verification exception preserved by PR #127; it is not a blanket grant to other functions.

**Interpretation:** PR #127's intended hardening is still needed in Preview and has not been deployed. The read-only check does not prove a data breach or that anonymous callers can see rows; RLS remains enabled and no anon policies were present. It does prove the direct ACL cleanup is outstanding. Do not change hosted grants until the migration and its role/policy effects receive independent review and separate deployment authorization.


## Authenticated VDC officer ACL reconciliation — repository-only change (12 Dec 2026)

The application write-path review for the four VDC tables confirms the following direct operations in the current `preview/app-v80.js` runtime:

- `vdc_custom_positions`: SELECT and INSERT only. The RLS policy includes an UPDATE rule, but no current application update call exists; direct UPDATE is therefore withheld until an update feature is implemented and tested.
- `vdc_officer_appointments`: SELECT and INSERT only. Appointment approval/rejection uses the authorised review workflow rather than direct table UPDATE.
- `vdc_officer_reports`: SELECT, INSERT and UPDATE for draft editing; submission, resubmission and review use dedicated RPCs.
- `vdc_officer_report_events`: SELECT only. The event log is appended by a SECURITY DEFINER trigger.

Draft PR #127 now contains migration `202612120002_restrict_vdc_officer_authenticated_table_privileges.sql` and PostgreSQL runtime assertions for allowed and denied authenticated operations. All five relevant workflows passed on PR #127 head `1d7fee0ced60765230dc35df435a73ca42811605`. PR #127 remains draft/unmerged, has no independent review, and has not been applied to Preview. The live ACL finding therefore remains outstanding until review and separate deployment authorization.


## Hosted Preview protected workflow confirmation — 12 Dec 2026

A read-only `pg_proc` catalogue check confirms the protected workflow functions relevant to the VDC ACL reduction:

- `record_officer_appointment_decision`: SECURITY DEFINER, postgres owner, empty pinned search_path; executable by authenticated, not anon.
- `submit_vdc_officer_report`, `resubmit_vdc_officer_report` and `review_vdc_officer_report`: SECURITY DEFINER, postgres owner, empty pinned search_path; executable by authenticated, not anon.
- `log_vdc_officer_report_event`: SECURITY DEFINER, postgres owner, empty pinned search_path; not directly executable by anon/authenticated and invoked by the report-table trigger.

This confirms the intended separation between direct client table operations and protected status-transition/event-writing paths. The catalogue check did not invoke these functions or change hosted state. The proposed ACL migration remains draft/unmerged and requires independent review and separate deployment authorization.


## Expanded ACL runtime workflow preservation tests — 12 Dec 2026

The latest PR #127 PostgreSQL 17 fixture now checks the complete authenticated privilege matrix, complete anonymous denial (including TRIGGER, REFERENCES and MAINTAIN), and preservation of service_role's existing full table privileges. It also simulates authenticated use of protected SECURITY DEFINER appointment/report RPCs after direct UPDATE revocation, and confirms a SECURITY DEFINER report trigger can append event history after authenticated direct INSERT is revoked. The fixture checks that the RPCs remain authenticated-only and the trigger function is not directly executable by API roles.

All five relevant workflows passed on PR #127 head `1d7fee0ced60765230dc35df435a73ca42811605`. The migration remains draft/unmerged, independently unreviewed and unapplied to Preview.


## Consolidated global function-default correction — 12 Dec 2026

The global PostgreSQL default PUBLIC EXECUTE correction formerly isolated in draft PR #128 has been consolidated into PR #127's canonical migration `202612120001_revoke_anon_public_schema_default_privileges.sql`. It now revokes the global default PUBLIC EXECUTE privilege for functions created by both `postgres` and `supabase_admin`, while separately revoking schema-scoped anonymous defaults in `public`.

The merged runtime fixture models and verifies:
- both owners' global defaults are removed;
- future functions created outside `public` do not inherit EXECUTE for anon/authenticated/service_role absent an explicit schema grant;
- explicit `graphql` and `graphql_public` schema defaults for anon/authenticated/service_role remain effective for future Supabase-managed functions;
- the existing `graphql_public.graphql` endpoint keeps its pre-existing PUBLIC and named-role EXECUTE grants; and
- the four-table VDC direct privilege matrix and protected officer RPC/trigger paths remain intact.

The global change affects future functions across schemas, so actual Supabase-managed dependencies still require independent review before hosted application. No Preview changes have been made.


## Consolidated global function-default compatibility result — 12 Dec 2026

The global function-default change previously tracked separately in PR #128 is now consolidated in PR #127 and PR #128 is closed as superseded. The canonical migration revokes global default PUBLIC EXECUTE for both `postgres` and `supabase_admin`. PostgreSQL 17 runtime coverage now includes both owners' future functions outside `public`, preserves explicit named-role defaults in `graphql` and `graphql_public`, and verifies the existing `graphql_public.graphql` endpoint retains its explicit PUBLIC and named API-role ACLs. The VDC ACL runtime guard and Research trigger-function guard passed on the consolidated PR #127 head `1d7fee0ced60765230dc35df435a73ca42811605`.

This is still repository/CI evidence only. It does not establish the safety of every Supabase-managed dependency or authorize hosted migration. Independent review remains required.


## Indicator-family concurrency hardening — 12 Dec 2026

Self-review of the indicator lifecycle found that approval and retirement operations on different versions of the same indicator family could race while locking only individual version rows. PR #130 now adds migration `202612120003_research_indicator_family_retirement_concurrency_guard.sql`. Approval, submission, revision creation and retirement lock the individual version row and then the shared indicator-definition row in a consistent order. Approval, submission and revision creation fail closed once the family is retired; retirement marks the family retired only after confirming no other approved version remains under the shared lock.

The disposable PostgreSQL 17 workflow now creates a pending submission and a draft revision before retiring the final approved version, then verifies that the pending approval, draft submission and later revision creation are rejected after retirement. The same workflow runs the migration-version uniqueness/device-order guard. The complete catalogue workflow and migration-version guard passed on PR #130 head `28b5d533fe72ff2504732837b14d28090a631e8c`. No hosted database was changed; independent review and hosted schema reconciliation remain outstanding.


## Versioned small-cell disclosure threshold — 12 Dec 2026

PR #130 now adds migration `202612120004_research_indicator_small_cell_threshold_guard.sql`. The validator requires small-cell suppression to be enabled and `minimum_cell_size` to be a whole number of at least five. The stronger rule is versioned as immutable `metadata-rules-v2`; prior `metadata-rules-v1` definitions and validation receipts are not rewritten. New validation and submission RPCs use validator version `metadata-v2` and rule-set v2. PostgreSQL tests reject a missing threshold, a value below five, a fractional value and a text value. The PR #132 UI default now includes `{"small_cell_suppression":true,"minimum_cell_size":5}` and its browser test asserts the default is passed to the secured RPC. The parent PR #130 PostgreSQL workflow and migration-version guard passed on head `b97313d203bf16a1e32a18590edc2f9aa6e710f0`. This remains synthetic test evidence; no real statistical calculations or publication are enabled.


## Preview trigger-only function ACL correction — 12 Dec 2026

A fresh read-only Preview inventory found two trigger-only functions still carrying direct anonymous and inherited PUBLIC EXECUTE grants: `research_governance_authority_event_immutable()` and `validate_member_role_assignment()`. PR #127 migration `202612120001_revoke_anon_public_schema_default_privileges.sql` now explicitly revokes PUBLIC, anon, authenticated and service_role execution on both functions. The PostgreSQL runtime test checks that API roles cannot invoke either function directly and that both database trigger attachments remain present. This is a repository-only correction; Preview remains unchanged pending independent review and separate deployment authorization.


The same Preview ACL sweep also found direct anonymous SELECT, UPDATE and USAGE on `membership_card_issues_card_sequence_seq`. The PR #127 schema-wide sequence revoke covers it, and the PostgreSQL runtime fixture now models this exact sequence name and verifies all anonymous sequence privileges are removed.


The latest PR #127 security-hardening head `1d7fee0ced60765230dc35df435a73ca42811605` passed all five relevant workflows. The expanded VDC PostgreSQL runtime test covers the four-table ACL matrix, membership-card sequence anon denial, trigger-only routine API denial and continued trigger execution, protected officer RPC/trigger compatibility, and preservation of service_role's required table privileges. The branch remains draft/unmerged, independently unreviewed and unapplied to hosted Preview.
