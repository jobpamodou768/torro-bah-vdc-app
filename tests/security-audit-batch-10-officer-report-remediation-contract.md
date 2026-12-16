# Security audit batch 10 — officer-report remediation contract

Date: 2026-12-16
Environment: Torro Bah Finance Preview (read-only catalog inspection)
Branch: `finance/runtime-verification-mainline`

## Confirmed current state

The Preview catalog inspection confirms:

- Authenticated users have INSERT, SELECT and UPDATE table privileges on `vdc_officer_reports`.
- The INSERT policy binds the creator, active account, approved membership, exact VDC and active officer role, and requires initial `draft` status.
- The SELECT policy requires VDC `view_reports` and applies standard/confidential visibility rules.
- The UPDATE policy permits the creator to update their own report while the old and new status are in `draft` or `needs_clarification`. Its WITH CHECK revalidates active account, approved membership, VDC and role.
- The UPDATE policy does not constrain changed columns.
- No BEFORE UPDATE trigger protecting workflow/reviewer/confidentiality columns was found. Existing report triggers prevent duplicate reports and append an event snapshot after INSERT/UPDATE.
- `log_vdc_officer_report_event()` snapshots the full resulting row. It can preserve evidence of a forged metadata change but does not prevent that change.

The table contains author/content fields, confidentiality, status, submission timestamps, Secretary General reviewer identity/time/notes, Chairperson reviewer identity/time/notes, and creation/update metadata.

## Required security contract

### Author-controlled fields

An author may edit only the report content fields while the report is in `draft` or `needs_clarification`:

- `report_title`
- `report_type`
- `reporting_period_type`
- `period_start`
- `period_end`
- `report_data`

The author must not be able to directly change:

- `id`, `vdc_id`, `created_by`, `created_member_id`, `created_role_code`
- `confidentiality`
- `status`, `submitted_at`
- `secretary_reviewed_by`, `secretary_reviewed_at`, `secretary_review_notes`
- `chair_reviewed_by`, `chair_reviewed_at`, `chair_review_notes`
- `created_at`, `updated_at`

### Workflow-controlled fields

Only validated workflow functions may change status, submission timestamp, reviewer metadata, reviewer notes and update timestamp:

- `submit_vdc_officer_report`
- `resubmit_vdc_officer_report`
- `review_vdc_officer_report`

Each function must lock the report row, verify current actor/account/membership/VDC/role and legal transition, prevent self-review, and write reviewer identity and timestamp from the authenticated server context—not caller-supplied identity fields.

### Confidentiality

- A report's confidentiality must be chosen under an authorised, explicit rule at creation or changed only by a separately authorised workflow.
- An author must never downgrade confidential to standard.
- Visibility must be checked against the current stored confidentiality value on every read.
- Tests must prove a confidential report remains invisible to ordinary `view_reports` users and visible only to the explicitly authorised roles/creator as policy intends.

## Implementation options to evaluate

Prefer both layers where supported:

1. Column-level UPDATE grants for the six author-editable content columns, with table-level UPDATE revoked from `authenticated`.
2. A BEFORE UPDATE trigger that rejects changes to protected fields for any authenticated direct-table update, while permitting only valid transitions made by the trusted workflow functions.
3. If SECURITY DEFINER workflow functions need a controlled bypass, use a narrowly scoped, transaction-local, non-user-forgeable context mechanism or a dedicated private implementation path. Do not rely on a client-settable custom GUC or a caller-supplied flag as proof of trust.
4. Keep workflow functions SECURITY DEFINER only where necessary, pin `search_path`, fully qualify object names, revoke PUBLIC execution and grant only intended roles.
5. Ensure the event trigger logs only valid state transitions and captures trusted actor identity. Preserve append-only event history.

Do not apply a blanket grant or policy change without first validating PostgreSQL column privilege semantics, Supabase PostgREST update behaviour, function ownership/bypass behaviour, and existing UI save flows.

## Mandatory regression matrix

Use disposable synthetic VDCs, accounts and reports only.

| Scenario | Expected result |
|---|---|
| Author edits title/type/period/report_data in draft | Allow |
| Author edits same content after clarification | Allow |
| Author edits content after submission/under review/acknowledged | Deny |
| Author changes confidentiality | Deny |
| Author changes status or submitted_at directly | Deny |
| Author forges either reviewer ID/time/notes | Deny |
| Author changes VDC, creator or creator role | Deny |
| Author changes created_at/updated_at | Deny |
| Secretary General reviews submitted report through RPC | Allow if eligible |
| Chairperson acknowledges only after Secretary General review | Allow if eligible and distinct actor |
| Same actor attempts both review stages | Deny |
| Author attempts own review | Deny |
| Ordinary VDC report viewer reads confidential report | Deny |
| Author or specifically authorised officer reads confidential report | Allow only as policy specifies |
| Cross-VDC user guesses report UUID | Deny |
| Two concurrent reviewers attempt same transition | Exactly one valid transition; no contradictory event |
| Failed review function | No partial status/metadata/event changes |

Run both disposable PostgreSQL tests and authenticated Supabase PostgREST tests. Verify the event snapshot, current report row and visibility policy after each accepted/rejected attempt.

## Release assessment

**High severity — release blocker.** The current table-wide UPDATE grant plus row-only policy permits authors to forge review metadata and potentially downgrade confidentiality while the report is editable. Do not treat event logging as a substitute for prevention.

This commit documents the remediation contract only. No migration, grant, policy, trigger, function, report row, or Preview data was changed. Keep PR #186 in draft and unmerged until the fix is implemented, tested, independently reviewed, and hosted acceptance is complete.
