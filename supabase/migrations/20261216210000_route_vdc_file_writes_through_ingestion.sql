-- Force all new VDC file objects through the authenticated ingestion Edge Function.
-- The function re-checks the caller's active VDC permissions, validates bytes,
-- writes objects with its server-only service key, and records document metadata.

drop policy if exists vdc_member_photos_upload on storage.objects;
drop policy if exists vdc_member_photos_update on storage.objects;
drop policy if exists vdc_member_photos_delete on storage.objects;
drop policy if exists vdc_documents_storage_insert on storage.objects;
drop policy if exists vdc_documents_storage_delete_unregistered on storage.objects;

-- No browser/client role may forge a document metadata row. The ingestion
-- function inserts with service_role only after checking the caller's JWT
-- and category-specific permission through the user-scoped client.
revoke insert on table public.vdc_documents from public, anon, authenticated;
grant insert on table public.vdc_documents to service_role;

-- Keep SELECT policies in place: private object reads remain bound to the
-- exact document metadata row or the exact current member photo_path.
-- service_role bypasses Storage RLS for the trusted Edge Function only.
