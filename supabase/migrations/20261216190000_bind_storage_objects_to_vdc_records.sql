-- PR-branch-only: bind document paths to metadata and member photos to member rows.
alter table public.vdc_documents
  add constraint vdc_documents_storage_identity_path_check
  check (
    array_length(string_to_array(storage_path, '/'), 1) = 4
    and split_part(storage_path, '/', 1) = vdc_id::text
    and split_part(storage_path, '/', 2) = document_category
    and split_part(storage_path, '/', 3) = uploaded_by::text
    and split_part(storage_path, '/', 4) <> ''
  ) not valid;
alter table public.vdc_documents
  validate constraint vdc_documents_storage_identity_path_check;

drop policy if exists vdc_member_photos_upload on storage.objects;
create policy vdc_member_photos_upload on storage.objects
for insert to authenticated with check (
  bucket_id = 'vdc-member-photos'
  and array_length(storage.foldername(name), 1) = 2
  and exists (select 1 from public.members m
    where m.id::text=(storage.foldername(name))[2]
      and m.vdc_id::text=(storage.foldername(name))[1])
  and has_vdc_permission('manage_members',((storage.foldername(name))[1])::uuid)
);

drop policy if exists vdc_member_photos_update on storage.objects;
create policy vdc_member_photos_update on storage.objects
for update to authenticated
using (
  bucket_id='vdc-member-photos'
  and array_length(storage.foldername(name),1)=2
  and exists (select 1 from public.members m
    where m.id::text=(storage.foldername(name))[2]
      and m.vdc_id::text=(storage.foldername(name))[1])
  and has_vdc_permission('manage_members',((storage.foldername(name))[1])::uuid)
)
with check (
  bucket_id='vdc-member-photos'
  and array_length(storage.foldername(name),1)=2
  and exists (select 1 from public.members m
    where m.id::text=(storage.foldername(name))[2]
      and m.vdc_id::text=(storage.foldername(name))[1])
  and has_vdc_permission('manage_members',((storage.foldername(name))[1])::uuid)
);

drop policy if exists vdc_member_photos_delete on storage.objects;
create policy vdc_member_photos_delete on storage.objects
for delete to authenticated using (
  bucket_id='vdc-member-photos'
  and array_length(storage.foldername(name),1)=2
  and exists (select 1 from public.members m
    where m.id::text=(storage.foldername(name))[2]
      and m.vdc_id::text=(storage.foldername(name))[1])
  and has_vdc_permission('manage_members',((storage.foldername(name))[1])::uuid)
);

drop policy if exists vdc_member_photos_view on storage.objects;
create policy vdc_member_photos_view on storage.objects
for select to authenticated using (
  bucket_id='vdc-member-photos'
  and array_length(storage.foldername(name),1)=2
  and exists (select 1 from public.members m
    where m.id::text=(storage.foldername(name))[2]
      and m.vdc_id::text=(storage.foldername(name))[1]
      and m.photo_path=objects.name
      and has_vdc_permission('view_members',m.vdc_id))
);
