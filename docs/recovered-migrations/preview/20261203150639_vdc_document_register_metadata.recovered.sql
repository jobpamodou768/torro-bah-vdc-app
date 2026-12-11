-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261203150639
-- Ledger name: vdc_document_register_metadata
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
ALTER TABLE public.vdc_documents
  ADD COLUMN IF NOT EXISTS document_title text;

ALTER TABLE public.vdc_documents
  ADD CONSTRAINT vdc_documents_title_length_check
  CHECK (document_title IS NULL OR length(btrim(document_title)) BETWEEN 3 AND 200);

DROP POLICY IF EXISTS vdc_documents_storage_delete_unregistered ON storage.objects;
CREATE POLICY vdc_documents_storage_delete_unregistered
ON storage.objects
FOR DELETE TO authenticated
USING (
  bucket_id = 'vdc-documents'
  AND (storage.foldername(name))[3] = auth.uid()::text
  AND has_vdc_financial_permission(((storage.foldername(name))[1])::uuid, 'manage_documents')
  AND NOT EXISTS (
    SELECT 1 FROM public.vdc_documents d WHERE d.storage_path = name
  )
);

