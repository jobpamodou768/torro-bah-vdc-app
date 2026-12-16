# Batch 17 — officer application reviewer-note isolation

Date: 2026-12-16
PR: #186
Branch: finance/runtime-verification-mainline

## Finding and fix

The applicant's previous row-level SELECT branch on `vdc_officer_position_applications` exposed the entire application row, including `review_notes`. Row-level security cannot hide one column from a row that is otherwise readable.

A new PR-branch migration:
`supabase/migrations/20261216180000_isolate_officer_application_reviewer_notes.sql`

- Removes applicant self-read from the base application table.
- Preserves existing VDC `manage_members` and `approve_members` reviewer/manager access.
- Adds `public.get_my_vdc_officer_application_status()`, a SECURITY DEFINER, stable, empty-search-path RPC.
- The RPC returns only application ID, vacancy ID, applicant user ID, application status, submission/review timestamps and public vacancy position title.
- It returns only the caller's own applications and requires `private.is_approved_vdc_member(a.vdc_id)`, which checks active account and approved membership in the exact VDC.
- Execute is revoked from PUBLIC and anon and granted to authenticated.

## UI change

`preview/app-v80.js` now:
- Uses the full table query only for users whose permission check grants `manage_members` or `approve_members`.
- Uses the allowlisted status RPC for ordinary applicants.
- Retains the existing applicant-facing vacancy status and duplicate-application detection without retrieving reviewer notes.

## Disposable test

Added:
- `tests/officer-application-status-fixture.sql`
- `tests/officer-application-status-acceptance.sql`
- `tests/officer-application-status-runtime.sh`
- Dedicated PostgreSQL 17 GitHub Actions job.

The test is designed to prove:
1. An active applicant cannot SELECT the base application row.
2. The applicant can read one own status summary from the RPC.
3. The RPC return-column contract contains no `review_notes`.
4. After synthetic account suspension, the applicant receives no base row and no RPC status.

The test workflow is queued/running at the time of this record; do not mark it passed until the job completes successfully.

## Limits

- This is an officer-application status channel, not a general account-suspension appeal channel.
- Suspended users cannot use this RPC. A separate appeal/status route for account-level suspensions remains a design task and must not restore ordinary PostgREST or Storage access.
- No live Preview migration, UI deployment, user row read, or account change was performed.
- Hosted JWT/PostgREST acceptance and independent review remain release gates.
