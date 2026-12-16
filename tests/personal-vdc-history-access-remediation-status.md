# Batch 16 — personal VDC history access remediation

Date: 2026-12-16
PR: #186
Branch: finance/runtime-verification-mainline

## Policy changes prepared

Migration:
`supabase/migrations/20261216160000_require_active_access_for_personal_vdc_history.sql`

It updates four SELECT policies:

1. `membership_applications_scoped_select`
   - The applicant's own application remains readable while their platform account is active, even if membership is still pending.
   - A separate submitter does not receive identity-only access; staff access is through existing VDC manage/approve-members permissions.
2. `vdc_officer_position_applications_select`
   - Applicant self-read additionally requires active account and approved membership in the exact VDC.
   - Existing VDC manager/approver branches remain.
3. `vdc_officer_termination_requests_select`
   - Requester self-read additionally requires active account and approved membership in the exact VDC.
   - Existing VDC member-view/approval branches remain.
4. `vdc_officer_vacancy_notifications_select_own`
   - Recipient self-read additionally requires active account and approved membership in the exact VDC.

The implementation reuses `private.is_approved_vdc_member(vdc_id)`, which the Preview function definition confirms checks `user_accounts.account_status='active'`, the caller's linked member and approved membership in the exact VDC.

## Automated regression

Added:
- `tests/personal-vdc-history-policy-fixture.sql`
- `tests/personal-vdc-history-policy-acceptance.sql`
- `tests/personal-vdc-history-policy-runtime.sh`
- A dedicated PostgreSQL 17 job in `.github/workflows/finance-security-regression.yml`

The structural test checks that the applicant policy includes an active-account predicate and the other three policies include the exact-VDC approved-membership helper. This is intentionally a small policy-expression test, not an end-to-end RLS test with JWT claims.

## Important remaining privacy issue

The policies control which rows can be read; they do not hide individual columns. The officer-position applicant's own row includes `review_notes`, and membership/termination records include decision reasons and other case details. Some of these fields may be appropriate for transparency, while internal reviewer notes may need a separate decision.

Do not claim that a minimal appeal/status channel exists yet. A separate view/RPC with a strict allowlist of fields is still a future design/implementation task. It must preserve applicant access to their own pending membership application while preventing suspended/deactivated accounts from reading it through normal PostgREST.

The `user_accounts` self-read policy is intentionally not changed in this migration: it allows a user to see their own account status, which is useful for explaining why access is unavailable. Its column exposure should be rechecked if sensitive columns are later added.

## Deployment and test limits

- Migration is on the PR branch only; not applied to Preview or production.
- No account, membership, application, role or notification rows were read or changed.
- No Auth session or Storage URL was changed.
- Hosted JWT/PostgREST acceptance remains required to prove that suspended/deactivated accounts with previously issued JWTs are denied.
- PR #186 remains draft and unmerged pending CI, full-schema compatibility, independent review and hosted acceptance.
