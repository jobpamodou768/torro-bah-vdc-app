# Account lifecycle identity-read remediation — implementation status

Date: 2026-12-16
PR: #186
Branch: finance/runtime-verification-mainline

## Completed on the PR branch

New migration:
`supabase/migrations/20261216130000_require_active_vdc_membership_for_identity_reads.sql`

It tightens twelve previously inventoried finance/research SELECT policies. Identity-only creator, actor, recipient, device-owner and delegated-to branches now also require `private.is_approved_vdc_member(vdc_id)`. Existing VDC permission branches remain intact and continue to use the established permission helpers.

Affected policies:
- `financial_transactions_view`
- `financial_ledger_entries_view`
- `financial_transaction_approvals_view`
- `financial_transaction_postings_view`
- `financial_action_receipts_read`
- `financial_transaction_receipts_view`
- `research_device_registrations_read`
- `research_device_key_versions_read`
- `research_device_sync_batches_read`
- `research_device_events_read`
- `research_governance_authorities_read`
- `research_governance_authority_events_read`

The existing helper was inspected in Preview and requires the caller's account to be active, the linked membership to be approved, and the membership to match the requested VDC. The finance permission helper independently enforces active account, approved membership, exact VDC and active/in-date role assignment.

## Tests added

- `tests/account-lifecycle-identity-read-fixture.sql`: minimal synthetic table/policy fixture.
- `tests/account-lifecycle-identity-read-policy-acceptance.sql`: asserts all twelve target SELECT policies contain the active approved VDC membership guard.
- `tests/account-lifecycle-identity-read-runtime.sh`: creates the disposable fixture, applies the migration, and runs structural assertions.
- `.github/workflows/finance-security-regression.yml`: adds a dedicated PostgreSQL 17 job for this regression.

GitHub Actions run #49758074454 completed the dedicated `account-lifecycle-identity-reads` job successfully. The officer-report protection, financial-debt-write-guard and member-identity-binding jobs also passed in this run; the remaining finance matrix jobs were still running at the time of this note.

## Important limits

This migration is a targeted RLS read-policy tightening. It does NOT:
- implement account suspend/deactivate/reactivate operations;
- ban or unban Supabase Auth identities;
- invalidate already-issued access JWTs or refresh tokens;
- revoke already-issued signed Storage URLs;
- implement a separate appeal/archive channel;
- test actual hosted PostgREST/JWT/Storage behaviour;
- change account status, VDC membership, roles, delegations, devices or assignments.

The broader lifecycle authority contract is documented in `tests/account-membership-role-session-lifecycle-contract.md`. Global account suspension authority must be explicitly defined before adding a privileged account lifecycle RPC; VDC officers must not gain platform-wide suspension power by accident.

## Deployment safety

Migration exists only on the PR branch and has not been applied to Preview or production. No live records or permissions were changed. Keep PR #186 draft and unmerged pending disposable regression, independent review, full-schema compatibility and explicit deployment approval.
