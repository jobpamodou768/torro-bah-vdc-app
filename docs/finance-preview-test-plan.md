# Finance preview role-based test plan

**Environment:** Supabase project `vnzqwjzqbijilppzanod` only  
**Data:** synthetic preview-only users and records  
**Production:** never use live payment requests for these tests  
**Status:** test plan prepared; browser execution pending

## Test accounts

Create dedicated preview Auth accounts and VDC memberships for:
- Treasurer — `create_payment_requests` and `manage_finances` as configured; no verification or final approval permissions.
- Secretary General — `verify_payments` only for the payment-request workflow; no `approve_payments` or `reject_payments`.
- Chairperson — `approve_payments` and `reject_payments`; no `verify_payments`.
- Auditor — `audit_records`; read-only access to financial history and receipts.

Use separate email addresses and strong, unique passwords. Do not reuse production officer credentials.

## Core request and receipt tests

| Actor | Test | Expected result |
|---|---|---|
| Treasurer | Open request form, enter synthetic details, tap submit | Full pre-submit review appears; nothing is saved until explicit confirmation |
| Treasurer | Confirm submission | Request becomes `pending_verification`; submission receipt is generated and viewable/printable |
| Treasurer | Open submitted request | Can expand all details and view receipt; cannot verify, approve or reject |
| Secretary General | Open pending verification request | Can expand all details, see requester and officer identities, then verify or reject |
| Secretary General | Reject at verification stage without a reason | Rejected; written reason is required before confirmation |
| Secretary General | Try final approval-stage actions | No approval or final-rejection controls are shown |
| Chairperson | Open request after successful verification | Request is `pending_approval`; full detail review appears before action |
| Chairperson | Approve | Approval receipt is generated; request is not posted/paid by this action |
| Chairperson | Reject | Written reason required; rejection receipt is generated and requester sees the rejection notification |
| Auditor | Open requests, history and receipts | Can review/audit; no create, verify, approve, reject or mutation controls |
| Any role | Open a receipt | Receipt number, request snapshot, actor, recipient, decision/reason and timestamp are displayed |
| Any role | Attempt client insert/update/delete on receipt table | Database denies mutation |

## Separation-of-duties and scope tests

1. Treasurer cannot verify, approve or reject.
2. Secretary General can verify or reject only at the verification stage; cannot approve or reject at final approval.
3. Chairperson can approve or reject only at final approval; cannot verify.
4. Auditor cannot mutate or decide.
5. No actor can approve their own request.
6. A user with finance permissions in VDC A must not see action controls or gain access to VDC B's requests.
7. Direct RPC attempts with the wrong role or wrong VDC must be denied by the database even if a client modifies the UI.
8. Duplicate/replayed decisions must be rejected and must not generate duplicate successful action receipts.
9. Rejection reason must be preserved in the approval history, receipt, and requester notification.
10. Every successful submission/verification/approval/rejection must create exactly one durable receipt.

## Scope limits for first browser test

- Use only synthetic preview data and low-value test amounts.
- Do not create bank movements, post transactions, or alter real account balances.
- Test payment-request decisions only; do not treat approval as payment execution.
- Record screenshots or test notes for each role and any error message.
- Do not merge or deploy the feature PR until all four roles pass and any failures are corrected.

## Future multi-currency test cases

Once currency schema and UI are implemented:
- Main currency is enabled by default for each VDC; other currencies must be explicitly enabled.
- Disabled or unknown currency codes are rejected.
- Approval/delegation limits cannot be compared across currencies without a recorded rate.
- Same-currency transfers use rate 1 and equal source/destination amounts.
- Cross-currency transfers require both amounts and a positive, directional, effective-dated rate snapshot.
- Posted transaction rates and ledger legs remain immutable; rounding follows the target currency's minor units.
