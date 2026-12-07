-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130165838
-- Ledger name: restrict_financial_documents_from_general_document_access
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

ALTER POLICY vdc_documents_select
ON public.vdc_documents
USING (
  (
    public.has_vdc_financial_permission(vdc_id, 'manage_documents')
    AND document_category NOT IN (
      'invoice','quotation','payment_voucher','receipt','delivery_note',
      'completion_certificate','bank_deposit_slip','withdrawal_evidence',
      'transfer_confirmation','approval_evidence'
    )
  )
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

