create role anon nologin;
create role authenticated nologin;
create schema auth;
create schema storage;
grant usage on schema storage to authenticated;
create or replace function auth.uid() returns uuid language sql stable as $$
 select nullif(current_setting('request.jwt.claim.sub',true),'')::uuid
$$;
create or replace function storage.foldername(p_name text) returns text[] language sql immutable as $$
 select case when array_length(string_to_array(p_name,'/'),1)>1
 then (string_to_array(p_name,'/'))[1:array_length(string_to_array(p_name,'/'),1)-1]
 else array[]::text[] end
$$;
create table public.members(id uuid primary key,vdc_id uuid not null,photo_path text);
alter table public.members enable row level security;
create policy fixture_members_select on public.members for select to authenticated using(true);
grant select on public.members to authenticated;
create or replace function public.has_vdc_permission(p_permission text,p_vdc_id uuid)
returns boolean language sql stable as $$
 select coalesce(current_setting('test.vdc_id',true),'')=p_vdc_id::text
 and coalesce(current_setting('test.manage_members',true),'')='true'
 and p_permission in ('manage_members','view_members')
$$;
grant execute on function public.has_vdc_permission(text,uuid) to authenticated;
create or replace function public.has_vdc_financial_permission(p_vdc_id uuid,p_permission text)
returns boolean language sql stable as $
 select coalesce(current_setting('test.vdc_id',true),'')=p_vdc_id::text
 and (
   (p_permission='manage_documents' and coalesce(current_setting('test.manage_documents',true),'')='true')
   or (p_permission in ('manage_finances','create_payment_requests') and coalesce(current_setting('test.manage_finances',true),'')='true')
 )
$;
grant execute on function public.has_vdc_financial_permission(uuid,text) to authenticated;
create table public.vdc_documents(id uuid primary key,vdc_id uuid not null,document_category text not null,storage_path text not null,uploaded_by uuid not null);
create table storage.objects(id uuid primary key default gen_random_uuid(),bucket_id text not null,name text not null unique);
alter table storage.objects enable row level security;
grant select,insert,update,delete on storage.objects to authenticated;
create policy vdc_member_photos_upload on storage.objects for insert to authenticated
with check(bucket_id='vdc-member-photos' and array_length(storage.foldername(name),1)>=2 and has_vdc_permission('manage_members',((storage.foldername(name))[1])::uuid));
create policy vdc_member_photos_update on storage.objects for update to authenticated
using(bucket_id='vdc-member-photos' and has_vdc_permission('manage_members',((storage.foldername(name))[1])::uuid))
with check(bucket_id='vdc-member-photos' and has_vdc_permission('manage_members',((storage.foldername(name))[1])::uuid));
create policy vdc_member_photos_delete on storage.objects for delete to authenticated
using(bucket_id='vdc-member-photos' and has_vdc_permission('manage_members',((storage.foldername(name))[1])::uuid));
create policy vdc_member_photos_view on storage.objects for select to authenticated
using(bucket_id='vdc-member-photos' and has_vdc_permission('view_members',((storage.foldername(name))[1])::uuid));
insert into public.members(id,vdc_id,photo_path) values
('20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001/20000000-0000-0000-0000-000000000001/current.jpg'),
('20000000-0000-0000-0000-000000000002','30000000-0000-0000-0000-000000000001',null),
('20000000-0000-0000-0000-000000000003','30000000-0000-0000-0000-000000000002',null);
insert into storage.objects(bucket_id,name) values
('vdc-member-photos','30000000-0000-0000-0000-000000000001/20000000-0000-0000-0000-000000000001/current.jpg'),
('vdc-member-photos','30000000-0000-0000-0000-000000000001/20000000-0000-0000-0000-000000000002/orphan.jpg'),
('vdc-member-photos','30000000-0000-0000-0000-000000000002/20000000-0000-0000-0000-000000000003/other-vdc.jpg');
