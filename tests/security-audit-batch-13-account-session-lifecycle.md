# Security Audit Batch 13 — Account Deactivation, Session and Token Lifecycle

Date: 2026-12-16
Environment: connected Torro Bah Finance Preview
Repository: jobpamodou768/torro-bah-vdc-app
Branch: finance/runtime-verification-mainline

## Scope and safety

Read-only inspection of account lifecycle function inventory, account-table triggers, and existing RLS/grant findings. No Auth users, account rows, sessions, refresh tokens or credentials were read or changed. No JWT was issued or tested; no session was revoked; no account status was changed.

## Confirmed database-side findings

- `user_accounts.account_status` supports `pending`, `active`, `suspended` and `deactivated`.
- Authenticated users have SELECT-only access to `user_accounts`; they do not have direct INSERT/UPDATE/DELETE privileges.
- The only public-schema SECURITY DEFINER function found by the targeted function-source scan that updates `user_accounts` is `approve_user_account(target_user_id)`. It permits pending-to-active approval, rejects self-approval, requires an active approved VDC member with `approve_accounts` in the same VDC, and writes an `account_status_history` event.
- No public-schema account suspension/deactivation RPC was identified in the targeted function inventory.
- No non-internal trigger is installed on `user_accounts`; therefore no table trigger was found to append status history or initiate session revocation when an account status changes.
- Auth session/refresh-token tables had RLS enabled in the earlier catalog review. This is not proof that access tokens, refresh tokens, provider sessions or already-issued signed URLs are invalidated when an account is suspended or deactivated.
- The earlier identity-exception review found finance creator/receipt branches and several personal-history/device-owner branches that do not independently require active account/current membership. Their intended retention behaviour remains a policy decision.

## Assessment

This is a lifecycle completeness and hosted acceptance gap, not evidence that an authenticated user can directly suspend or deactivate another user. Database status values exist, but a complete authorised and auditable lifecycle transition was not demonstrated.

The platform must distinguish these independent events:
1. Account suspension — temporary account-level operational block.
2. Account deactivation — account-level closure with a defined reactivation and retention policy.
3. VDC membership suspension/revocation — loss of rights in that VDC, potentially while the account remains usable in another VDC.
4. Officer appointment/role expiry or revocation — loss of that role's permissions without necessarily ending membership.
5. Delegation revocation/expiry — immediate loss of the delegated action only.
6. Device/enumerator assignment revocation — stop that device/assignment's collection and sync capability, independent of general account state.

Do not collapse these events into one account flag; doing so could incorrectly remove a user's legitimate access to other VDCs or leave revoked role/device authority active.

## Required remediation contract

Before production acceptance, implement or formally specify controlled account suspension/deactivation/reactivation operations with:
- A narrowly permissioned administrator workflow and exact target/account identity checks.
- Required reason, actor, timestamp, old/new state and append-only status history.
- No self-suspension/deactivation through the administrative workflow unless a separate safe self-service process is intentionally designed.
- Concurrency protection and legal transition validation.
- Immediate server-side denial of operational requests for suspended/deactivated accounts, including RPCs, PostgREST, Storage object requests and device/sync gateways.
- Explicit session policy: revoke refresh tokens/sessions where supported, define access-token expiry/revocation strategy, and test existing JWTs after state change.
- Reauthentication and audited reactivation; do not silently restore revoked VDC roles, delegations, devices or assignments.
- Retention rules for personal application history, action receipts and account audit history. If personal-history access is retained, expose only the minimum fields through a separately defined, read-only policy and do not retain operational capabilities.
- VDC membership suspension/revocation must remove only that VDC's permissions, not the user's legitimate access to another VDC.
- Device/enumerator revocation must block new enrolment proof, collection and sync acceptance; handle queued/offline submissions under an explicit cutoff and race policy.

## Hosted acceptance matrix still required

Using dedicated synthetic accounts and VDCs:
1. Capture a valid access token and refresh token before suspension; test existing JWT, refresh, new sign-in and API calls after suspension.
2. Repeat for deactivation, then test reactivation without restoring old role/device/delegation grants.
3. Suspend membership in VDC A and verify loss of A access while approved access in VDC B remains.
4. Revoke an officer assignment and delegation independently; verify the affected capability stops immediately while unrelated membership rights remain.
5. Revoke a research device/enumerator assignment and verify enrolment, sync and collection gateways reject subsequent actions, including queued/offline batches at the defined cutoff.
6. Test Storage signed URLs after account and membership revocation; document their expiry/revocation limitations.
7. Verify personal application/receipt history behaviour against the formally approved retention policy.
8. Confirm every status transition produces one append-only audit event and concurrent conflicting transitions cannot both succeed.

## Release decision

Account lifecycle/session handling remains a release blocker for claims of immediate access revocation. Hosted Auth/JWT/PostgREST/Storage behaviour is untested. Do not claim that setting an account status alone invalidates existing sessions or signed URLs. No live changes were made.
