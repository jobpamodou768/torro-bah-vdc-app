-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130165705
-- Ledger name: tighten_secretary_general_finance_visibility
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

BEGIN;

-- Remove the broad finance-view permission from the Secretary General role.
DELETE FROM public.role_permissions rp
USING public.roles r, public.permissions p
WHERE rp.role_id = r.id
  AND rp.permission_id = p.id
  AND r.role_code = 'secretary_general'
  AND p.permission_code = 'view_finances';

-- Account labels are limited to finance managers, auditors and final approvers.
-- Verifiers can review payment requests, but cannot enumerate bank/cashbook labels.
CREATE OR REPLACE FUNCTION public.get_financial_account_labels(target_vdc_id uuid)
RETURNS TABLE(
  account_type text,
  account_id uuid,
  account_label text,
  institution_label text,
  currency text,
  is_active boolean,
  purpose text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
BEGIN
  IF (SELECT auth.uid()) IS NULL
     OR NOT (
       public.has_vdc_financial_permission(target_vdc_id, 'manage_finances')
       OR public.has_vdc_financial_permission(target_vdc_id, 'audit_records')
       OR public.has_vdc_financial_permission(target_vdc_id, 'approve_payments')
       OR public.has_vdc_financial_permission(target_vdc_id, 'reject_payments')
     ) THEN
    RAISE EXCEPTION 'You are not authorised to view financial account references.'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
    SELECT 'bank'::text, b.id, b.account_name, b.bank_name,
           b.currency, b.is_active, NULL::text
    FROM public.vdc_bank_accounts b
    WHERE b.vdc_id = target_vdc_id
    UNION ALL
    SELECT 'cashbook'::text, c.id, c.cashbook_name, NULL::text,
           c.currency, c.is_active, c.purpose
    FROM public.vdc_cashbooks c
    WHERE c.vdc_id = target_vdc_id;
END;
$function$;

-- Approval-limit changes belong to final approvers, not payment verifiers.
ALTER POLICY financial_approval_limits_insert
ON public.financial_approval_limits
WITH CHECK (
  recorded_by = (SELECT auth.uid())
  AND public.has_vdc_financial_permission(vdc_id, 'approve_payments')
);

ALTER POLICY financial_approval_limits_view
ON public.financial_approval_limits
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

-- Verifiers do not need general debt or delegation registers.
ALTER POLICY financial_delegations_view
ON public.financial_delegations
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

ALTER POLICY financial_debts_view
ON public.financial_debts
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

ALTER POLICY debt_repayments_view
ON public.financial_debt_repayments
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

-- Payment verifiers review payment requests, not the separate ledger transaction register.
ALTER POLICY financial_transactions_view
ON public.financial_transactions
USING (
  created_by = (SELECT auth.uid())
  OR public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR public.has_vdc_financial_permission(vdc_id, 'reject_payments')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

ALTER POLICY financial_transaction_approvals_view
ON public.financial_transaction_approvals
USING (
  EXISTS (
    SELECT 1
    FROM public.financial_transactions t
    WHERE t.id = financial_transaction_approvals.transaction_id
      AND t.vdc_id = financial_transaction_approvals.vdc_id
      AND t.created_by = (SELECT auth.uid())
  )
  OR public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR public.has_vdc_financial_permission(vdc_id, 'reject_payments')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

ALTER POLICY financial_transaction_postings_view
ON public.financial_transaction_postings
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
  OR public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR public.has_vdc_financial_permission(vdc_id, 'reject_payments')
  OR EXISTS (
    SELECT 1
    FROM public.financial_transactions t
    WHERE t.id = financial_transaction_postings.transaction_id
      AND t.vdc_id = financial_transaction_postings.vdc_id
      AND t.created_by = (SELECT auth.uid())
  )
);

-- Keep verifier access to documents attached specifically to payment requests.
ALTER POLICY vdc_documents_select
ON public.vdc_documents
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_documents')
  OR (
    document_category = ANY (ARRAY[
      'invoice','quotation','payment_voucher','receipt','delivery_note',
      'completion_certificate','bank_deposit_slip','withdrawal_evidence',
      'transfer_confirmation','approval_evidence'
    ])
    AND (
      public.has_vdc_financial_permission(vdc_id, 'manage_finances')
      OR public.has_vdc_financial_permission(vdc_id, 'approve_payments')
      OR public.has_vdc_financial_permission(vdc_id, 'reject_payments')
      OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
      OR (
        public.has_vdc_financial_permission(vdc_id, 'verify_payments')
        AND payment_request_id IS NOT NULL
      )
      OR (
        uploaded_by = (SELECT auth.uid())
        AND public.has_vdc_financial_permission(vdc_id, 'create_payment_requests')
      )
    )
  )
);

-- A verifier can still see receipts for actions they performed or received,
-- but not every officer's complete financial receipt history.
ALTER POLICY financial_action_receipts_read
ON public.financial_action_receipts
USING (
  actor_user_id = (SELECT auth.uid())
  OR recipient_user_id = (SELECT auth.uid())
  OR public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

ALTER POLICY financial_transaction_receipts_view
ON public.financial_transaction_action_receipts
USING (
  actor_user_id = (SELECT auth.uid())
  OR recipient_user_id = (SELECT auth.uid())
  OR public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR public.has_vdc_financial_permission(vdc_id, 'reject_payments')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

COMMIT;

