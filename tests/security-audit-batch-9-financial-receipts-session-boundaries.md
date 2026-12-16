# Security audit batch 9 — financial receipts and session boundaries

Date: 2026-12-16
Environment: Torro Bah Finance Preview (read-only catalog inspection)
Branch: `finance/runtime-verification-mainline`

## Findings

### Financial receipt visibility

Two authenticated SELECT policies were inspected:

- `financial_action_receipts_read`
- `financial_transaction_receipts_view`

Both allow a row when the caller's `auth.uid()` matches `actor_user_id` or `recipient_user_id`, independently of VDC permission helpers. The remaining branches are VDC-scoped finance permissions.

This confirms the same deactivated-owner/recipient access pattern identified in Batch 6 and Batch 8. If a suspended/deactivated account retains a valid JWT, identity-only branches may continue to expose its own/received receipt rows. No valid-JWT hosted test was performed.

**Decision required:** determine whether deactivated users may retain a narrowly scoped personal receipt archive. If not, add an explicit active-account and approved-membership predicate to the actor/recipient branches. If yes, define exactly which receipt fields and VDC context may remain visible, for how long, and through which separate access path; do not leave a broad exception as an accidental policy.

### Account status history

- `account_status_history` SELECT is restricted to VDC-scoped `approve_accounts` or `manage_accounts` permission.
- Those helpers require an active account and approved VDC membership, so ordinary deactivated users do not gain history visibility from a self-identity exception.
- This is a read policy only; it does not establish that all service/admin account status changes are automatically recorded.

### Auth session metadata

- Catalog metadata confirms RLS is enabled on `auth.sessions`, `auth.refresh_tokens`, and `auth.users`.
- This catalog fact does not prove access-token invalidation, refresh-token revocation, or immediate rejection of already-issued JWTs after account suspension/deactivation.
- No auth session/token rows were queried. No sign-in, refresh, ban, logout, or token operation was performed.

## Required runtime acceptance

Use dedicated disposable test accounts and synthetic VDCs only:

1. Capture an access token and refresh token for a user with finance creator/recipient receipts.
2. Suspend and separately deactivate the account through the authorised lifecycle path.
3. Attempt reads of `financial_transactions`, ledger entries, approvals, postings, both receipt tables, documents, officer reports, membership and research data using the still-issued access token.
4. Attempt token refresh and a new sign-in; verify exact expected denial/restriction.
5. Verify cross-VDC attempts fail even where actor/recipient IDs are known.
6. Verify authorised reactivation restores only current, approved, VDC-scoped access and does not revive expired/revoked assignments or stale device credentials.
7. Verify audit history records every transition and is visible only to authorised VDC officers.

## Release assessment

Receipt actor/recipient branches are a confirmed policy-expression gap for the chosen immediate-revocation model, or an unresolved privacy-policy decision if personal archive retention is intended. Hosted Auth/JWT behaviour remains unverified. Keep PR #186 in draft and do not deploy these policies as accepted until the policy decision and runtime tests are complete.

No live records, credentials, sessions, or tokens were read or changed.
