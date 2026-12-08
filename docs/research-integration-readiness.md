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

The core schema draft contains 22 table declarations and 34 policy declarations. The core RPC draft contains 45 function declarations. These counts are source-file checks only; they do not establish that the full multi-file SQL set executes correctly or is safe against the current Preview schema.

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
