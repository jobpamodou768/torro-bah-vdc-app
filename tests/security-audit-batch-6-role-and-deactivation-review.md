# Security audit batch 6 — role matrix, posting eligibility and deactivation visibility

Date: 16 December 2026  
Repository: `jobpamodou768/torro-bah-vdc-app`  
Branch: `finance/runtime-verification-mainline`  
Preview project: read-only catalog inspection only  
Safety: no live rows, policies, grants, functions, accounts, sessions or Auth settings changed.

## 1. Authenticated SECURITY DEFINER exception review

A fresh scan of public-schema SECURITY DEFINER functions executable by `authenticated`, excluding functions matching the named permission-helper/auth.uid patterns, returned two functions:

- `can_view_pending_user_account(uuid)`: returns true only when the target member exists and `has_vdc_permission('approve_accounts', member.vdc_id)` returns true. The helper derives the current actor from `auth.uid()` and checks active account, approved membership, current active VDC role assignment, active role and requested permission. No unauthorised account data path was identified in this helper's body.
- `verify_vdc_membership_card(text)`: still returns `member_name` and `membership_number` and remains executable by `anon` and `authenticated` in Preview. This is the previously confirmed public disclosure issue. The approved four-field privacy correction exists on this branch but is not in Preview migration history. Keep it release-blocking until separately authorised and verified.

The scan is a heuristic over function bodies and is not a substitute for reviewing every callable function and its dependencies.

## 2. Finance role matrix and Assistant Treasurer fallback

Read-only role/permission catalogue inspection confirms:

- Treasurer: `manage_finances`, `create_payment_requests`, `view_finances`, `view_reports`.
- Assistant Treasurer: `post_financial_transactions`, `view_finances`, `view_reports`.
- Secretary General: `verify_payments` and `view_finances`, but no `post_financial_transactions`.
- Chairperson: `approve_payments`, `reject_payments` and `view_finances`, but no posting permission.
- Auditor: `audit_records` and `view_finances`, but no posting permission.

The Assistant Treasurer's catalogue-level posting permission is intentionally conditional, not unconditional. The live Preview function bodies `can_post_financial_transaction(uuid)` and `post_financial_transaction(uuid)` were inspected:

- Only an approved transaction can be posted; creator, verifier and approver are all disqualified from posting that transaction.
- The caller must have the applicable VDC finance permission and be an active, approved member with a current role assignment.
- If the caller is an Assistant Treasurer, the function checks for any active approved Treasurer in that VDC who is not already disqualified as creator, verifier or approver. If such a Treasurer exists, Assistant Treasurer posting is denied. Assistant Treasurer posting is allowed only when no eligible Treasurer remains.
- A non-Assistant-Treasurer poster must have `manage_finances`; this excludes Secretary General, Chairperson and Auditor under the current role catalogue.
- The posting RPC repeats the eligibility check, locks the transaction, rejects duplicate posting and requires the prior verification and approval records before writing ledger/posting rows.

**Conclusion:** the role catalogue alone looks permissive for Assistant Treasurer, but the database posting gate enforces the approved fallback rule. The disposable PostgreSQL runtime suite separately tested both sides of that fallback. Do not remove or broaden the permission without a new governance decision and corresponding regression tests.

## 3. Current-account checks in central permission helpers

The inspected `has_vdc_permission` and `has_vdc_financial_permission` helpers both derive the actor from `auth.uid()` and require:
- account status = active;
- member status = approved and member/user linkage matches;
- exact requested VDC match;
- active, in-date role assignment in that VDC;
- active role and requested permission.

The account approval RPC also requires a signed-in approver, blocks self-approval, requires the applicant and approver to be active/approved members of the same VDC, and checks `approve_accounts` before activation.

No function with an obvious `deactivate`, `suspend` or `account_status` name was returned by the targeted function-name scan. This does not establish that no deactivation path exists; status may be changed through a differently named administrative workflow. The exact deactivation lifecycle and refresh-token revocation path therefore remain to be traced and tested.

## 4. Finance SELECT policy deactivation residual

The current Preview RLS expressions include identity-only visibility branches:

- `financial_transactions`: `created_by = auth.uid()`.
- `financial_transaction_approvals` and `financial_transaction_postings`: creator-linked EXISTS branches.
- `financial_action_receipts` and `financial_transaction_action_receipts`: actor or recipient equals `auth.uid()`.

Those branches do not independently check current active account status or approved membership. The permission-helper alternatives do check current account/member/role state. Therefore, if an account is deactivated but a valid access token remains usable, its creator/actor/recipient branch may continue to expose the user's own related finance records. This is a confirmed policy-expression gap requiring an explicit policy decision and hosted runtime acceptance; whether it is exploitable in the hosted request path has not been demonstrated with a valid JWT.

Required resolution:
1. Decide whether account deactivation means immediate loss of all VDC data access, or whether a tightly limited personal read-only receipt archive is permitted.
2. Apply the same principle consistently to finance, documents, reports, membership and research data; never allow an identity-only exception to become continued VDC-wide access.
3. Test deactivated creator, verifier, approver and receipt recipient with still-valid synthetic JWTs against PostgREST, including transaction, approval, posting and receipt reads.
4. Test access-token expiry and refresh-token/session revocation separately. UI logout is not sufficient evidence.
5. Add cross-VDC tests to prove that an actor/recipient exception cannot expose another VDC's records.

No policy or session change was made.

## 5. Batch outcome and release gates

- Role catalogue and posting RPCs: reviewed; Assistant Treasurer fallback is enforced by the posting eligibility function and covered by disposable runtime tests.
- Authenticated SECURITY DEFINER heuristic exceptions: one helper is permission-gated; the public QR verifier remains a confirmed privacy release blocker.
- Deactivated-account visibility: residual access-control gap is recorded; hosted Auth/JWT/PostgREST acceptance is still not run.
- Officer-report author UPDATE protection documented in the preceding audit remains a high-priority integrity/confidentiality release blocker.
- Hosted Preview QR correction, hosted deactivation tests, independent review, leaked-password protection decision and final CI review remain outstanding.

This batch was read-only against Preview. No live database, account, role, financial or research data was changed. PR #186 remains draft and must not be merged while these release gates remain open.
