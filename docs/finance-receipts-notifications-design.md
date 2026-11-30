# Financial action receipts and notifications — design proposal

**Status:** Design only. Not applied to Supabase. Do not deploy until reviewed and tested.

## Objectives
- Permanent receipt for every payment request submission and every verification/final decision.
- Preserve `record_financial_approval(...)` as the sole decision mechanism.
- Create receipts and notifications in the same database transaction as the source action.
- Notify the current active Treasurer in-app when the Secretary General rejects a request at verification, including the written reason and request reference.
- Preserve separation of duties, RLS, immutable financial records and VDC isolation.

## Existing architecture confirmed
- The client currently inserts payment requests into `financial_payment_requests`.
- `financial_approvals` records decisions. The existing RPC locks the request, checks actor/status/permissions/delegation, prevents self-approval, requires a written rejection reason, inserts the approval row and updates request status.
- `member_role_assignments` links members and roles, scoped by VDC and active/date fields. `user_accounts.member_id` maps a member to an auth user.
- Torro Bah's current Treasurer assignment resolves to Kebba Bah with a linked account. Implementation must resolve the current active assignment dynamically; never hard-code a user.
- Existing approval history SELECT policy includes manage_finances, verify_payments, approve_payments and audit_records, but not explicitly reject_payments. Review this separately.
- Existing RPC currently supports GMD only. Do not change that in this work.

## Proposed objects

### `financial_action_receipts`
Fields: UUID primary key; unique server-generated `receipt_number`; `vdc_id`; `payment_request_id`; optional `approval_id`; constrained `action_type` (request_submitted, verification_approved, verification_rejected, payment_approved, payment_rejected); `actor_user_id`; `action_at`; immutable JSONB `snapshot` of relevant request facts and decision comments.
- Unique partial index: one submission receipt per request.
- Unique constraint/index: one decision receipt per approval row.
- No client INSERT/UPDATE/DELETE grants or policies. Reads must be VDC-scoped and no broader than the corresponding request/action history.
- Add database-level protection against updates/deletes. Receipt numbering should use a database sequence; final global vs VDC/year format remains to be decided.

### Receipt generation
- AFTER INSERT trigger on `financial_payment_requests` creates the submission receipt.
- AFTER INSERT trigger on `financial_approvals` creates the decision receipt.
- Both run in the source transaction: if receipt creation fails, the action rolls back rather than being left without a receipt.
- Actor, VDC and receipt number come from trusted source/database values, never client-supplied receipt fields.
- Trigger functions use empty `search_path`, schema-qualified objects, minimum privileges and are not exposed as client-callable RPCs.
- Explicitly test authenticated and service-role insert behaviour.

### `financial_notifications`
Fields: UUID primary key; `vdc_id`; `recipient_user_id` referencing auth.users; `payment_request_id`; `approval_id`; constrained `notification_type` (initially verification_rejected); title/message; nullable `read_at`; `created_at`.
- Unique (approval_id, recipient_user_id, notification_type) prevents duplicates.
- No client INSERT/DELETE. Recipient may update only their own `read_at`; other fields immutable.
- SELECT restricted to the intended recipient and matching VDC.

### Treasurer notification
- AFTER INSERT on `financial_approvals`, only for `approval_stage='verification'` and `decision='rejected'`.
- Resolve the Treasurer dynamically from that VDC using active role assignment, date validity, linked user account and active account status.
- Never notify all users with a broad finance permission. If no valid Treasurer account exists, retain the rejection and receipt but do not guess a recipient; add an operational exception path before release.
- Message includes request number/title, written rejection reason, receipt number, actor and time. In-app only; no email/SMS/push implied.

## Client work after database approval
- Show receipt number and view/print receipt from request details/action history.
- Add an in-app notification inbox and unread indicator for Treasurer.
- Show rejection reason and receipt to Treasurer.
- Keep the full-details-before-decision UI. Client review flags are not a security boundary; database checks remain authoritative.
- Keep submission preview, then submit through the existing secure insert path.

## Release test checklist
1. Submission creates exactly one receipt with correct VDC, actor and request snapshot.
2. Secretary verification creates one receipt and no Treasurer rejection notification.
3. Secretary rejection creates one receipt and one notification to the current active Treasurer with exact reason/reference.
4. Missing/inactive/expired Treasurer: rejection remains receipted; no unrelated recipient notified.
5. Chairperson decisions create correct final receipt and no verification notification.
6. Replayed/duplicate calls cannot duplicate decisions, receipts or notifications.
7. Client cannot forge, alter or delete receipts/notifications.
8. Cross-VDC receipt reads and cross-user notification reads fail.
9. Existing self-approval, permission, delegation, approval-limit, written-rejection, status-transition and transaction protections still pass.
10. Snapshots remain unchanged after later request metadata edits.
11. Failure to create receipt/notification rolls back the source action.
12. Existing GMD-only guard remains until multi-currency rules are designed separately.

## Outstanding checks
- Confirm all source-table grants, RLS, constraints and trigger ordering.
- Confirm exact account status values and role date semantics.
- Decide whether requesters can view their own receipts; current request SELECT policy is permission-based.
- Finalize receipt number format and sequence scope.
- Review SELECT access for reject_payments-only officers.
- Build/test in a non-production Supabase project before any production migration.
