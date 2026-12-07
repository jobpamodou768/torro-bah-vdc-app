-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: generic (epijlomphuouyrucwcqg)
-- Ledger version: 20261201205708
-- Ledger name: repair_membership_profiles_and_cards
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- REDACTED: fixed identifiers and/or personal membership details replaced with placeholders.
-- This redacted copy is intentionally NOT executable; consult the secured hosted ledger for controlled review.

alter table public.members
  add column if not exists residence_district text,
  add column if not exists residence_region text,
  add column if not exists residence_country text,
  add column if not exists village_connection text,
  add column if not exists photo_path text,
  add column if not exists photo_uploaded_at timestamptz;

alter table public.membership_applications
  add column if not exists vdc_id uuid references public.vdcs(id),
  add column if not exists submitted_by uuid references auth.users(id);
alter table public.membership_applications alter column applicant_user_id drop not null;
update public.membership_applications
set vdc_id = '[REDACTED_VDC_UUID]'::uuid
where vdc_id is null;
create index if not exists membership_applications_vdc_submitted_idx
  on public.membership_applications(vdc_id, submitted_at desc);

drop policy if exists officers_can_submit_membership_applications on public.membership_applications;
create policy officers_can_submit_membership_applications
  on public.membership_applications for insert to authenticated
  with check (
    submitted_by = (select auth.uid())
    and applicant_user_id is null
    and application_status = 'pending'
    and vdc_id is not null
    and public.has_vdc_permission('manage_members', vdc_id)
  );

insert into public.permissions(permission_code, permission_name, description)
values ('issue_membership_cards','Issue Membership Cards','Issue, replace and review official VDC membership cards')
on conflict (permission_code) do nothing;
insert into public.role_permissions(role_id, permission_id)
select r.id, p.id from public.roles r cross join public.permissions p
where r.role_code = 'secretary_general' and p.permission_code = 'issue_membership_cards'
and not exists (select 1 from public.role_permissions rp where rp.role_id=r.id and rp.permission_id=p.id);

create or replace function public.get_my_vdc_permissions(target_vdc_id uuid)
returns table(permission_code text)
language sql stable security definer set search_path = ''
as $function$
  select distinct p.permission_code
  from public.user_accounts ua
  join public.members m on m.id = ua.member_id
  join public.member_role_assignments a on a.member_id = m.id and a.vdc_id = target_vdc_id
  join public.roles r on r.id = a.role_id and r.is_active = true
  join public.role_permissions rp on rp.role_id = r.id
  join public.permissions p on p.id = rp.permission_id
  where ua.id = (select auth.uid()) and ua.account_status = 'active'
    and m.user_id = ua.id and m.vdc_id = target_vdc_id and m.status = 'approved'
    and a.is_active = true and a.start_date <= current_date
    and (a.end_date is null or a.end_date >= current_date);
$function$;
revoke all on function public.get_my_vdc_permissions(uuid) from public, anon;
grant execute on function public.get_my_vdc_permissions(uuid) to authenticated;

insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values ('vdc-member-photos','vdc-member-photos',false,5242880,array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public=false,file_size_limit=5242880,
allowed_mime_types=array['image/jpeg','image/png','image/webp'];

drop policy if exists vdc_member_photos_authorised_select on storage.objects;
create policy vdc_member_photos_authorised_select on storage.objects
for select to authenticated using (
  bucket_id='vdc-member-photos'
  and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
  and public.has_vdc_permission('manage_members',((storage.foldername(name))[1])::uuid)
);
drop policy if exists vdc_member_photos_authorised_insert on storage.objects;
create policy vdc_member_photos_authorised_insert on storage.objects
for insert to authenticated with check (
  bucket_id='vdc-member-photos'
  and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
  and public.has_vdc_permission('manage_members',((storage.foldername(name))[1])::uuid)
);
drop policy if exists vdc_member_photos_authorised_delete on storage.objects;
create policy vdc_member_photos_authorised_delete on storage.objects
for delete to authenticated using (
  bucket_id='vdc-member-photos'
  and (storage.foldername(name))[1] ~* '^[0-9a-f-]{36}$'
  and public.has_vdc_permission('manage_members',((storage.foldername(name))[1])::uuid)
);

create sequence if not exists public.vdc_membership_card_serial_seq;
create table if not exists public.vdc_membership_cards (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id),
  member_id uuid not null references public.members(id),
  card_serial text not null unique,
  token_hash bytea not null unique,
  card_status text not null default 'active' check(card_status in ('active','replaced','revoked')),
  issue_reason text,
  issued_by uuid references auth.users(id),
  issued_at timestamptz not null default now(),
  replaced_at timestamptz
);
create index if not exists vdc_membership_cards_member_history_idx
  on public.vdc_membership_cards(vdc_id,member_id,issued_at desc);
create unique index if not exists vdc_membership_cards_one_active_per_member
  on public.vdc_membership_cards(member_id) where card_status='active';
alter table public.vdc_membership_cards enable row level security;
revoke all on public.vdc_membership_cards from anon,authenticated;
grant select on public.vdc_membership_cards to authenticated;
drop policy if exists vdc_membership_cards_authorised_read on public.vdc_membership_cards;
create policy vdc_membership_cards_authorised_read on public.vdc_membership_cards
for select to authenticated using(public.has_vdc_permission('issue_membership_cards',vdc_id));

create or replace function public.issue_vdc_membership_card(target_member_id uuid, issue_reason text default null)
returns table(verification_token text,card_serial text,issued_at timestamptz)
language plpgsql security definer set search_path=''
as $function$
declare
  v_vdc_id uuid; v_status text; v_membership_id text; v_photo_path text;
  v_has_active boolean; v_token text; v_serial text; v_issued_at timestamptz;
begin
  if (select auth.uid()) is null then raise exception 'Authentication required'; end if;
  select m.vdc_id,m.status,m.membership_id,m.photo_path
    into v_vdc_id,v_status,v_membership_id,v_photo_path
  from public.members m where m.id=target_member_id for update;
  if not found or v_vdc_id is null then raise exception 'Member record not found'; end if;
  if not public.has_vdc_permission('issue_membership_cards',v_vdc_id) then
    raise exception 'You do not have permission to issue membership cards';
  end if;
  if v_status<>'approved' or v_membership_id is null or btrim(v_membership_id)='' then
    raise exception 'Only approved members with a membership number can receive a card';
  end if;
  if v_photo_path is null or btrim(v_photo_path)='' then raise exception 'A member photograph is required before card issuance'; end if;
  if not exists(select 1 from storage.objects o where o.bucket_id='vdc-member-photos' and o.name=v_photo_path) then
    raise exception 'The member photograph file could not be found in secure storage';
  end if;
  select exists(select 1 from public.vdc_membership_cards c where c.member_id=target_member_id and c.card_status='active')
    into v_has_active;
  if v_has_active and nullif(btrim(issue_reason),'') is null then
    raise exception 'A reason is required when replacing an existing card';
  end if;
  update public.vdc_membership_cards set card_status='replaced',replaced_at=now()
  where member_id=target_member_id and card_status='active';
  v_token:=encode(extensions.gen_random_bytes(32),'hex');
  v_serial:='TBVDC-CARD-'||extract(year from current_date)::integer::text||'-'||lpad(nextval('public.vdc_membership_card_serial_seq')::text,6,'0');
  insert into public.vdc_membership_cards(vdc_id,member_id,card_serial,token_hash,card_status,issue_reason,issued_by)
  values(v_vdc_id,target_member_id,v_serial,extensions.digest(convert_to(v_token,'UTF8'),'sha256'),
    'active',nullif(btrim(issue_reason),''),(select auth.uid()))
  returning public.vdc_membership_cards.issued_at into v_issued_at;
  return query select v_token,v_serial,v_issued_at;
end;
$function$;
revoke all on function public.issue_vdc_membership_card(uuid,text) from public,anon;
grant execute on function public.issue_vdc_membership_card(uuid,text) to authenticated;

create or replace function public.get_vdc_membership_card_history(target_member_id uuid)
returns table(card_serial text,card_status text,issued_at timestamptz,issue_reason text)
language plpgsql security definer set search_path=''
as $function$
declare v_vdc_id uuid;
begin
  if (select auth.uid()) is null then raise exception 'Authentication required'; end if;
  select m.vdc_id into v_vdc_id from public.members m where m.id=target_member_id;
  if v_vdc_id is null or not public.has_vdc_permission('issue_membership_cards',v_vdc_id) then
    raise exception 'You do not have permission to view this card history';
  end if;
  return query select c.card_serial,c.card_status,c.issued_at,c.issue_reason
  from public.vdc_membership_cards c where c.member_id=target_member_id and c.vdc_id=v_vdc_id
  order by c.issued_at desc;
end;
$function$;
revoke all on function public.get_vdc_membership_card_history(uuid) from public,anon;
grant execute on function public.get_vdc_membership_card_history(uuid) to authenticated;

create or replace function public.verify_vdc_membership_card(card_token text)
returns table(verification_status text,vdc_name text,member_name text,membership_number text,membership_status text,card_serial text,issued_at timestamptz)
language sql stable security definer set search_path=''
as $function$
  select case
    when c.card_status='replaced' then 'REPLACED'
    when c.card_status='revoked' then 'REVOKED'
    when m.status<>'approved' then 'MEMBER_NOT_APPROVED'
    else 'VALID' end,
    v.vdc_name,m.full_name,m.membership_id,m.status,c.card_serial,c.issued_at
  from public.vdc_membership_cards c
  join public.members m on m.id=c.member_id and m.vdc_id=c.vdc_id
  join public.vdcs v on v.id=c.vdc_id
  where card_token is not null and length(card_token) between 32 and 256
    and c.token_hash=extensions.digest(convert_to(card_token,'UTF8'),'sha256')
  limit 1;
$function$;
revoke all on function public.verify_vdc_membership_card(text) from public;
grant execute on function public.verify_vdc_membership_card(text) to anon,authenticated;

