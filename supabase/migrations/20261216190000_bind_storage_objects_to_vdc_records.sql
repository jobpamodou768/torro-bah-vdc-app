-- PR-branch-only: bind document paths to metadata and member photos to member rows.

-- Check member identity through a narrow helper so a VDC manager with
-- manage_members but without view_members can still manage photo objects.
create or replace function private.member_photo_object_allowed(
  p_member_id uuid,
  p_vdc_id uuid,
  p_object_path text,
  p_required_permission text,
  p_require_current_link boolean
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select auth.uid() is not null
    and p_required_permission in ('manage_members', 'view_members')
    and public.has_vdc_permission(p_required_permission, p_vdc_id)
    and exists (
      select 1
      from public.members m
      where m.id = p_member_id
        and m.vdc_id = p_vdc_id
        and (not p_require_current_link or m.photo_path = p_object_path)
    );
$function$;

revoke all on function private.member_photo_object_allowed(uuid,uuid,text,text,boolean) from public, anon;
grant execute on function private.member_photo_object_allowed(uuid,uuid,text,text,boolean) to authenticated;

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
  and private.member_photo_object_allowed(
    ((storage.foldername(name))[2])::uuid,
    ((storage.foldername(name))[1])::uuid,
    name,
    'manage_members',
    false
  )
);

drop policy if exists vdc_member_photos_update on storage.objects;
create policy vdc_member_photos_update on storage.objects
for update to authenticated
using (
  bucket_id = 'vdc-member-photos'
  and array_length(storage.foldername(name), 1) = 2
  and private.member_photo_object_allowed(
    ((storage.foldername(name))[2])::uuid,
    ((storage.foldername(name))[1])::uuid,
    name,
    'manage_members',
    false
  )
)
with check (
  bucket_id = 'vdc-member-photos'
  and array_length(storage.foldername(name), 1) = 2
  and private.member_photo_object_allowed(
    ((storage.foldername(name))[2])::uuid,
    ((storage.foldername(name))[1])::uuid,
    name,
    'manage_members',
    false
  )
);

drop policy if exists vdc_member_photos_delete on storage.objects;
create policy vdc_member_photos_delete on storage.objects
for delete to authenticated using (
  bucket_id = 'vdc-member-photos'
  and array_length(storage.foldername(name), 1) = 2
  and private.member_photo_object_allowed(
    ((storage.foldername(name))[2])::uuid,
    ((storage.foldername(name))[1])::uuid,
    name,
    'manage_members',
    false
  )
);

drop policy if exists vdc_member_photos_view on storage.objects;
create policy vdc_member_photos_view on storage.objects
for select to authenticated using (
  bucket_id = 'vdc-member-photos'
  and array_length(storage.foldername(name), 1) = 2
  and private.member_photo_object_allowed(
    ((storage.foldername(name))[2])::uuid,
    ((storage.foldername(name))[1])::uuid,
    name,
    'view_members',
    true
  )
);
