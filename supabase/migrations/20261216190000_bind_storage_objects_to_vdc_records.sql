-- PR-branch-only: bind document paths to metadata and member photos to member rows.

-- Check member identity through a narrow helper so a VDC manager with
-- manage_members but without view_members can still manage photo objects.
-- Text path segments are parsed safely so legacy malformed objects cannot
-- break a Storage list/read query through an invalid UUID cast.
drop function if exists private.member_photo_object_allowed(uuid,uuid,text,text,boolean);
drop function if exists private.member_photo_object_allowed(text,text,text,text,boolean);
create function private.member_photo_object_allowed(
  p_member_id_text text,
  p_vdc_id_text text,
  p_object_path text,
  p_required_permission text,
  p_require_current_link boolean
)
returns boolean
language plpgsql
stable
security definer
set search_path = ''
as $function$
declare
  v_member_id uuid;
  v_vdc_id uuid;
begin
  if auth.uid() is null
     or p_required_permission not in ('manage_members', 'view_members') then
    return false;
  end if;

  begin
    v_member_id := p_member_id_text::uuid;
    v_vdc_id := p_vdc_id_text::uuid;
  exception
    when invalid_text_representation then
      return false;
  end;

  if not public.has_vdc_permission(p_required_permission, v_vdc_id) then
    return false;
  end if;

  return exists (
    select 1
    from public.members m
    where m.id = v_member_id
      and m.vdc_id = v_vdc_id
      and (not p_require_current_link or m.photo_path = p_object_path)
  );
end;
$function$;

revoke all on function private.member_photo_object_allowed(text,text,text,text,boolean) from public, anon;
grant execute on function private.member_photo_object_allowed(text,text,text,text,boolean) to authenticated;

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
    (storage.foldername(name))[2],
    (storage.foldername(name))[1],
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
    (storage.foldername(name))[2],
    (storage.foldername(name))[1],
    name,
    'manage_members',
    false
  )
)
with check (
  bucket_id = 'vdc-member-photos'
  and array_length(storage.foldername(name), 1) = 2
  and private.member_photo_object_allowed(
    (storage.foldername(name))[2],
    (storage.foldername(name))[1],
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
    (storage.foldername(name))[2],
    (storage.foldername(name))[1],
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
    (storage.foldername(name))[2],
    (storage.foldername(name))[1],
    name,
    'view_members',
    true
  )
);
