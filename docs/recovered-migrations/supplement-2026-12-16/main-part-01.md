# Main ledger SQL supplement — part 1

> **ARCHIVAL EVIDENCE ONLY — NOT A MIGRATION FILE.** These statements were read from the hosted Supabase migration ledger. Do not execute this document, replay it, or copy its SQL blocks into `supabase/migrations/`. It is not a canonical migration chain. Review each statement against the live schema and repository history before any future forward-only change. No hosted database was modified by this export.

## 20261216111053 — optimise_auth_rls_initplan_policies

Source: hosted main project migration ledger. Stored statement payload; character count: 5378.

````sql
BEGIN;
DROP POLICY financial_approvals_insert ON public.financial_approvals;
CREATE POLICY financial_approvals_insert ON public.financial_approvals AS PERMISSIVE FOR INSERT TO authenticated
WITH CHECK (
  officer_id = (SELECT auth.uid()) AND (
    (approval_stage = 'verification' AND decision = ANY (ARRAY['verified','rejected']) AND acted_under_delegation = false AND delegation_id IS NULL AND public.has_vdc_financial_permission(vdc_id,'verify_payments'))
    OR (approval_stage = 'final_approval' AND decision = 'approved' AND acted_under_delegation = false AND delegation_id IS NULL AND public.has_vdc_financial_permission(vdc_id,'approve_payments'))
    OR (approval_stage = 'final_approval' AND decision = 'rejected' AND acted_under_delegation = false AND delegation_id IS NULL AND public.has_vdc_financial_permission(vdc_id,'reject_payments'))
    OR (approval_stage = 'final_approval' AND decision = ANY (ARRAY['approved','rejected']) AND acted_under_delegation = true AND delegation_id IS NOT NULL AND public.can_use_financial_delegation_for_action(vdc_id,payment_request_id,delegation_id,officer_id,CASE WHEN decision='approved' THEN 'approve_payments' WHEN decision='rejected' THEN 'reject_payments' ELSE NULL END))
  )
);
DROP POLICY financial_ledger_entries_view ON public.financial_ledger_entries;
CREATE POLICY financial_ledger_entries_view ON public.financial_ledger_entries AS PERMISSIVE FOR SELECT TO authenticated
USING (
 public.has_vdc_financial_permission(vdc_id,'manage_finances')
 OR public.has_vdc_financial_permission(vdc_id,'audit_records')
 OR EXISTS (SELECT 1 FROM public.financial_transactions t WHERE t.id=financial_ledger_entries.transaction_id AND t.vdc_id=financial_ledger_entries.vdc_id AND t.created_by=(SELECT auth.uid()))
);
DROP POLICY financial_transaction_approvals_view ON public.financial_transaction_approvals;
CREATE POLICY financial_transaction_approvals_view ON public.financial_transaction_approvals AS PERMISSIVE FOR SELECT TO authenticated
USING (
 EXISTS (SELECT 1 FROM public.financial_transactions t WHERE t.id=financial_transaction_approvals.transaction_id AND t.vdc_id=financial_transaction_approvals.vdc_id AND t.created_by=(SELECT auth.uid()))
 OR public.has_vdc_financial_permission(vdc_id,'manage_finances')
 OR public.has_vdc_financial_permission(vdc_id,'verify_payments')
 OR public.has_vdc_financial_permission(vdc_id,'approve_payments')
 OR public.has_vdc_financial_permission(vdc_id,'reject_payments')
 OR public.has_vdc_financial_permission(vdc_id,'audit_records')
);
DROP POLICY financial_transaction_postings_view ON public.financial_transaction_postings;
CREATE POLICY financial_transaction_postings_view ON public.financial_transaction_postings AS PERMISSIVE FOR SELECT TO authenticated
USING (
 public.has_vdc_financial_permission(vdc_id,'manage_finances')
 OR public.has_vdc_financial_permission(vdc_id,'audit_records')
 OR public.has_vdc_financial_permission(vdc_id,'verify_payments')
 OR public.has_vdc_financial_permission(vdc_id,'approve_payments')
 OR public.has_vdc_financial_permission(vdc_id,'reject_payments')
 OR EXISTS (SELECT 1 FROM public.financial_transactions t WHERE t.id=financial_transaction_postings.transaction_id AND t.vdc_id=financial_transaction_postings.vdc_id AND t.created_by=(SELECT auth.uid()))
);
DROP POLICY financial_transactions_view ON public.financial_transactions;
CREATE POLICY financial_transactions_view ON public.financial_transactions AS PERMISSIVE FOR SELECT TO authenticated
USING (
 created_by=(SELECT auth.uid())
 OR public.has_vdc_financial_permission(vdc_id,'manage_finances')
 OR public.has_vdc_financial_permission(vdc_id,'verify_payments')
 OR public.has_vdc_financial_permission(vdc_id,'approve_payments')
 OR public.has_vdc_financial_permission(vdc_id,'reject_payments')
 OR public.has_vdc_financial_permission(vdc_id,'audit_records')
);
DROP POLICY members_select_own_linked_record ON public.members;
CREATE POLICY members_select_own_linked_record ON public.members AS PERMISSIVE FOR SELECT TO authenticated
USING (EXISTS (SELECT 1 FROM public.user_accounts ua WHERE ua.id=(SELECT auth.uid()) AND ua.member_id=members.id AND ua.account_status='active'));
DROP POLICY chairperson_can_submit_verification ON public.membership_verifications;
CREATE POLICY chairperson_can_submit_verification ON public.membership_verifications AS PERMISSIVE FOR INSERT TO authenticated
WITH CHECK ((SELECT auth.uid())=verified_by AND officer_role='chairperson' AND public.has_active_vdc_role('chairperson'));
DROP POLICY secretary_can_submit_verification ON public.membership_verifications;
CREATE POLICY secretary_can_submit_verification ON public.membership_verifications AS PERMISSIVE FOR INSERT TO authenticated
WITH CHECK ((SELECT auth.uid())=verified_by AND officer_role='secretary' AND public.has_active_vdc_role('secretary_general'));
DROP POLICY "Users can view own account" ON public.user_accounts;
CREATE POLICY "Users can view own account" ON public.user_accounts AS PERMISSIVE FOR SELECT TO authenticated
USING (id=(SELECT auth.uid()));
DROP POLICY authorised_officers_can_view_pending_accounts ON public.user_accounts;
CREATE POLICY authorised_officers_can_view_pending_accounts ON public.user_accounts AS PERMISSIVE FOR SELECT TO authenticated
USING (id=(SELECT auth.uid()) OR (account_status='pending' AND public.has_permission('approve_accounts')));
COMMIT;
````

