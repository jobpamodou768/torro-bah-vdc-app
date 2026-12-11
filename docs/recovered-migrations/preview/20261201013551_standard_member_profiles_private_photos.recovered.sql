-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261201013551
-- Ledger name: standard_member_profiles_private_photos
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

alter table public.members
  add column if not exists village_connection text,
  add column if not exists residence_district text,
  add column if not exists residence_region text,
  add column if not exists residence_country text,
  add column if not exists photo_path text,
  add column if not exists photo_uploaded_at timestamptz;

insert into storage.buckets (id,name,public,file_size_limit,allowed_mime_types)
values ('vdc-member-photos','vdc-member-photos',false,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update
set public=false,file_size_limit=5242880,allowed_mime_types=array['image/jpeg','image/png','image/webp'];

drop policy if exists vdc_member_photos_view on storage.objects;
create policy vdc_member_photos_view on storage.objects
for select to authenticated
using (
  bucket_id='vdc-member-photos'
  and public.has_vdc_permission('view_members',(storage.foldername(name))[1]::uuid)
);

drop policy if exists vdc_member_photos_upload on storage.objects;
create policy vdc_member_photos_upload on storage.objects
for insert to authenticated
with check (
  bucket_id='vdc-member-photos'
  and array_length(storage.foldername(name),1)>=3
  and public.has_vdc_permission('manage_members',(storage.foldername(name))[1]::uuid)
);

drop policy if exists vdc_member_photos_update on storage.objects;
create policy vdc_member_photos_update on storage.objects
for update to authenticated
using (
  bucket_id='vdc-member-photos'
  and public.has_vdc_permission('manage_members',(storage.foldername(name))[1]::uuid)
)
with check (
  bucket_id='vdc-member-photos'
  and public.has_vdc_permission('manage_members',(storage.foldername(name))[1]::uuid)
);

drop policy if exists vdc_member_photos_delete on storage.objects;
create policy vdc_member_photos_delete on storage.objects
for delete to authenticated
using (
  bucket_id='vdc-member-photos'
  and public.has_vdc_permission('manage_members',(storage.foldername(name))[1]::uuid)
);

