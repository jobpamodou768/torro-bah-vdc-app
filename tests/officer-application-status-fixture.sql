-- Disposable fixture: applicant status is allowlisted; reviewer notes stay private.
create role anon nologin;
create role authenticated nologin;
create schema auth;
create schema private;
create or replace function auth.uid() returns uuid language sql stable as $$
  select nullif(current_setting('request.jwt.claim.sub', true),'')::uuid
$$;
create table public.user_accounts(id uuid primary key,account_status text not null);
create table public.members(id uuid primary key,vdc_id uuid not null,status text not null);
create or replace function private.is_approved_vdc_member(p_vdc_id uuid)
returns boolean language sql stable security definer set search_path=''
as $$
 select exists (
   select 1 from public.user_accounts ua
   join public.members m on m.id=(select null::uuid)
   where ua.id=(select auth.uid()) and ua.account_status='active'
     and m.vdc_id=p_vdc_id and m.status='approved'
 )
$$;
-- Replace helper with the real account/member relationship fixture.
alter table public.user_accounts add column member_id uuid;
create or replace function private.is_approved_vdc_member(p_vdc_id uuid)
returns boolean language sql stable security definer set search_path=''
as $$
 select exists (
   select 1 from public.user_accounts ua
   join public.members m on m.id=ua.member_id
   where ua.id=(select auth.uid()) and ua.account_status='active'
     and m.vdc_id=p_vdc_id and m.status='approved'
 )
$$;
create or replace function public.has_vdc_permission(text,uuid)
returns boolean language sql stable as $$ select false $$;
create table public.vdc_officer_vacancies(id uuid primary key,vdc_id uuid not null,position_title text not null);
create table public.vdc_officer_position_applications(
 id uuid primary key,vdc_id uuid not null,vacancy_id uuid not null,
 applicant_member_id uuid not null,applicant_user_id uuid not null,
 motivation_statement text not null,relevant_experience text,qualifications text,
 application_status text not null,submitted_at timestamptz not null,
 reviewed_by uuid,reviewed_at timestamptz,review_notes text,
 created_at timestamptz not null,updated_at timestamptz not null
);
alter table public.vdc_officer_position_applications enable row level security;
create policy vdc_officer_position_applications_select
on public.vdc_officer_position_applications for select to authenticated
using (applicant_user_id=(select auth.uid()) or public.has_vdc_permission('approve_members',vdc_id));
grant select on public.vdc_officer_position_applications to authenticated;
grant execute on function auth.uid() to authenticated;
grant execute on function private.is_approved_vdc_member(uuid) to authenticated;
grant execute on function public.has_vdc_permission(text,uuid) to authenticated;

insert into public.user_accounts(id,account_status,member_id) values
('10000000-0000-0000-0000-000000000001','active','20000000-0000-0000-0000-000000000001');
insert into public.members(id,vdc_id,status) values
('20000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','approved');
insert into public.vdc_officer_vacancies(id,vdc_id,position_title) values
('40000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001','Treasurer');
insert into public.vdc_officer_position_applications(
 id,vdc_id,vacancy_id,applicant_member_id,applicant_user_id,motivation_statement,
 application_status,submitted_at,reviewed_at,review_notes,created_at,updated_at
) values (
 '50000000-0000-0000-0000-000000000001','30000000-0000-0000-0000-000000000001',
 '40000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001',
 '10000000-0000-0000-0000-000000000001','Synthetic motivation statement long enough',
 'not_selected',now(),now(),'PRIVATE INTERNAL REVIEW NOTE',now(),now()
);
