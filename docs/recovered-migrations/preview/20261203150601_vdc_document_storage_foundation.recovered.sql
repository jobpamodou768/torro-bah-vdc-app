-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261203150601
-- Ledger name: vdc_document_storage_foundation
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- Secure private storage foundation for VDC Document Management.
-- Existing document metadata and finance evidence remain intact.
ALTER TABLE public.vdc_documents
  DROP CONSTRAINT IF EXISTS vdc_documents_category_check;

ALTER TABLE public.vdc_documents
  ADD CONSTRAINT vdc_documents_category_check
  CHECK (document_category = ANY (ARRAY[
    'invoice','quotation','payment_voucher','receipt','delivery_note',
    'completion_certificate','bank_deposit_slip','withdrawal_evidence',
    'transfer_confirmation','approval_evidence','construction_document',
    'code_of_conduct','other',
    'constitution','governance_policy','meeting_minutes','meeting_attendance',
    'resolution','correspondence_incoming','correspondence_outgoing',
    'project_proposal','project_agreement','project_report','project_supporting',
    'procurement_document','asset_record','stakeholder_document','general_record'
  ]::text[]));

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES (
  'vdc-documents',
  'vdc-documents',
  false,
  15728640,
  ARRAY[
    'application/pdf',
    'image/jpeg',
    'image/png',
    'application/msword',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.ms-excel',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'text/plain'
  ]
)
ON CONFLICT (id) DO UPDATE
SET public = false,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS vdc_documents_storage_insert ON storage.objects;
CREATE POLICY vdc_documents_storage_insert
ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'vdc-documents'
  AND array_length(storage.foldername(name), 1) >= 2
  AND (
    has_vdc_financial_permission(((storage.foldername(name))[1])::uuid, 'manage_documents')
    OR (
      (storage.foldername(name))[2] = ANY (ARRAY[
        'invoice','quotation','payment_voucher','receipt','delivery_note',
        'completion_certificate','bank_deposit_slip','withdrawal_evidence',
        'transfer_confirmation','approval_evidence'
      ]::text[])
      AND (
        has_vdc_financial_permission(((storage.foldername(name))[1])::uuid, 'manage_finances')
        OR has_vdc_financial_permission(((storage.foldername(name))[1])::uuid, 'create_payment_requests')
      )
    )
  )
);

DROP POLICY IF EXISTS vdc_documents_storage_select ON storage.objects;
CREATE POLICY vdc_documents_storage_select
ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'vdc-documents'
  AND EXISTS (
    SELECT 1
    FROM public.vdc_documents d
    WHERE d.storage_path = name
      AND d.vdc_id::text = (storage.foldername(name))[1]
  )
);

-- Deliberately no UPDATE or DELETE policy: uploaded originals are retained.

