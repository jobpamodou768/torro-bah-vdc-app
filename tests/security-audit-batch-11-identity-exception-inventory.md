# Security audit batch 11 — identity-based RLS exception inventory

Date: 2026-12-16
Environment: Torro Bah Finance Preview (read-only policy catalog inspection)
Branch: `finance/runtime-verification-mainline`

## Purpose and limitation

This batch inventories public-schema RLS policies that contain direct `auth.uid()` ownership/actor/recipient branches. It distinguishes VDC-permission paths from personal-record visibility. A direct identity match is not automatically a cross-VDC data leak: where the row is bound to the caller's own user ID, it may be an intentional personal-history rule. It does, however, require an explicit account-deactivation policy and runtime testing.

No user rows, respondent data, financial records, device secrets, tokens or sessions were queried. No live configuration was changed.

## Findings by category

### A. Finance: deactivated-owner visibility concern confirmed

- `financial_transactions_view`: `created_by = auth.uid()` is an independent SELECT branch.
- `financial_ledger_entries_view`, `financial_transaction_approvals_view`, `financial_transaction_postings_view`: creator-linked EXISTS branches match the transaction's `created_by` and exact transaction/VDC IDs, but do not independently require the creator account to remain active.
- `financial_action_receipts_read` and `financial_transaction_receipts_view`: actor or recipient identity branches do not independently require active account/approved membership.

These are the previously identified high-priority deactivation visibility gaps. The linked transaction subqueries preserve VDC/transaction identity consistency, but do not enforce current account status.

### B. Research: own-device and delegated-authority history

Direct owner/delegate branches were found in:

- `research_device_registrations_read`: `user_id = auth.uid()`.
- `research_device_key_versions_read`: `user_id = auth.uid()`.
- `research_device_sync_batches_read`: `user_id = auth.uid()`.
- `research_device_events_read`: event's device registration must match the exact device ID, VDC ID and current user ID.
- `research_governance_authorities_read`: `delegated_to = auth.uid()`.
- `research_governance_authority_events_read`: linked authority must match authority ID, VDC ID and delegated user.

The device-owner branches do not themselves assert active account or approved membership. They appear designed for own-device/key/sync metadata visibility; they are not proof of access to respondent answers or private key material. Device key-version metadata must not expose private key bytes. No such values were queried.

The delegated-to branches do not independently require that the delegate remains active or that the delegation remains in force. The other branches require VDC management/governance/audit permissions.

**Required decision:** should suspended/deactivated former device owners and former delegates retain read-only access to their own historical device/delegation metadata? If yes, limit the exact columns and ensure no active device credential, collection, sync or authority capability survives revocation. If no, add an active-account/current-membership predicate and test.

### C. Personal application/request history

Identity branches also exist in:

- `membership_applications_scoped_select`: applicant or submitting user can read their own application.
- `vdc_officer_position_applications_select`: applicant can read their own application.
- `vdc_officer_termination_requests_select`: requester can read their own request.
- `vdc_officer_vacancy_notifications_select_own`: user can read their own notification.
- `user_accounts`: user can read their own account row.
- `members_vdc_select`: own member row is available only while the linked account is active.

These personal-history branches may be appropriate for transparency and appeals, but the deactivation contract should state whether they remain available after account suspension/deactivation. Do not remove access to an application/decision record without considering a safe appeal and records-retention process.

### D. Policies with stronger current-account/VDC checks

The inspected policies below include explicit current-account or permission checks on the relevant branch:

- `members_vdc_select`: own-member branch checks `account_status = active`.
- `vdc_officer_toolkit_records_select`: checks active account, approved membership, user/member linkage and exact VDC before creator/role visibility.
- `vdc_officer_toolkit_records_insert`: checks active account, approved membership, user/member linkage, exact VDC, role and creator.
- `vdc_documents_select`: uploader identity alone is insufficient; the financial-evidence uploader branch also requires `create_payment_requests`.
- `financial_debts_insert` and `vdc_custom_positions_insert`: creator identity is paired with VDC-scoped permission, not a read-visibility exception.
- `research_enumerator_assignments_read`, assignment events, fieldwork authorisation and consent policies: enumerator access is constrained by exact VDC/assignment and, where applicable, current assignment and fieldwork dates/status.

These are policy-expression observations, not authenticated runtime proof.

## Consolidated policy decision required

Adopt one explicit lifecycle matrix for four distinct events:

1. Account suspended.
2. Account deactivated.
3. VDC membership suspended/revoked.
4. Officer role, delegation, device or enumerator assignment expired/revoked.

For each event define:
- immediate loss of operational permissions;
- whether narrowly scoped personal application/receipt/history access remains;
- whether device metadata remains readable;
- immediate cessation of device collection/sync/authority;
- access to confidential reports and VDC documents;
- token/refresh-session handling;
- retention and appeal process.

Do not treat these four lifecycle events as interchangeable. A role ending must not automatically erase a person's membership or account; account deactivation must not silently leave a device authorised for collection.

## Release assessment

- Finance identity exceptions remain a high-priority access-control gap under an immediate-revocation model.
- Research device/delegate and personal application/request branches are policy decisions requiring a documented lifecycle rule and targeted tests; the inventory alone does not prove exploitability or inappropriate disclosure.
- Cross-VDC constraints are present in the linked research and finance row relationships reviewed, but full cross-VDC denial requires two-user/two-VDC authenticated PostgREST tests.
- Hosted Auth/JWT/PostgREST acceptance remains outstanding.

Keep PR #186 in draft and unmerged. This commit is documentation only; no policies, grants, functions, records, device credentials, or sessions were changed.
