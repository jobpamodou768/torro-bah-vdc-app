-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261201014026
-- Ledger name: correct_member_photo_folder_policy
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
drop policy if exists vdc_member_photos_upload on storage.objects;
create policy vdc_member_photos_upload on storage.objects
for insert to authenticated
with check (
 bucket_id='vdc-member-photos'
 and array_length(storage.foldername(name),1)>=2
 and public.has_vdc_permission('manage_members',(storage.foldername(name))[1]::uuid)
);
