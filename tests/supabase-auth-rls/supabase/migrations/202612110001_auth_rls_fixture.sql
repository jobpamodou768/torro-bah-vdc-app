-- Synthetic-only core VDC permission engine and Research tables for real
-- Supabase Auth/JWT/PostgREST tests. No hosted data or credentials are used.

begin;

create extension if not exists pgcrypto with schema extensions;

create table public.vdcs (id uuid primary key);
create table public.permissions (
 id uuid primary key,
 permission_code text not null unique,
 permission_name text not null
);
create table public.roles (
 id uuid primary key,
 role_code text not null unique,
 is_active boolean not null default true
);
create table public.members (
 id uuid primary key,
 user_id uuid not null references auth.users(id),
 status text not null,
 vdc_id uuid not null references public.vdcs(id)
);
create table public.user_accounts (
 id uuid primary key references auth.users(id),
 member_id uuid not null references public.members(id),
 account_status text not null
);
create table public.member_role_assignments (
 id uuid primary key,
 member_id uuid not null references public.members(id),
 role_id uuid not null references public.roles(id),
 vdc_id uuid not null references public.vdcs(id),
 is_active boolean not null default true,
 start_date date not null default current_date,
 end_date date
);
create table public.role_permissions (
 role_id uuid not null references public.roles(id),
 permission_id uuid not null references public.permissions(id),
 primary key(role_id,permission_id)
);

insert into public.vdcs(id) values
 ('00000000-0000-4000-8000-000000000001'),
 ('00000000-0000-4000-8000-000000000002')
on conflict do nothing;

insert into public.permissions(id,permission_code,permission_name) values
 ('a0000000-0000-4000-8000-000000000001','manage_research_enumerator_assignments','Manage Research enumerator assignments'),
 ('a0000000-0000-4000-8000-000000000002','audit_research_history','Audit Research history'),
 ('a0000000-0000-4000-8000-000000000003','authorize_research_fieldwork','Authorize Research fieldwork'),
 ('a0000000-0000-4000-8000-000000000004','create_research_projects','Create Research projects'),
 ('a0000000-0000-4000-8000-000000000005','manage_research_governance','Manage Research governance'),
 ('a0000000-0000-4000-8000-000000000006','manage_research_indicators','Manage Research indicators'),
 ('a0000000-0000-4000-8000-000000000007','manage_research_instruments','Manage Research instruments'),
 ('a0000000-0000-4000-8000-000000000008','request_research_fieldwork','Request Research fieldwork'),
 ('a0000000-0000-4000-8000-000000000009','approve_research_instruments','Approve Research instruments'),
 ('a0000000-0000-4000-8000-000000000010','approve_research_projects','Approve Research projects'),
 ('a0000000-0000-4000-8000-000000000011','review_research_indicators','Review Research indicators')
on conflict(permission_code) do nothing;

insert into public.roles(id,role_code,is_active) values
 ('b0000000-0000-4000-8000-000000000014','research_enumerator',true),
 ('b0000000-0000-4000-8000-000000000015','secretary_general',true),
 ('b0000000-0000-4000-8000-000000000016','auditor',true),
 ('b0000000-0000-4000-8000-000000000017','chairperson',true)
on conflict(role_code) do nothing;

insert into public.role_permissions(role_id,permission_id) values
 ('b0000000-0000-4000-8000-000000000015','a0000000-0000-4000-8000-000000000001'),
 ('b0000000-0000-4000-8000-000000000016','a0000000-0000-4000-8000-000000000002'),
 ('b0000000-0000-4000-8000-000000000017','a0000000-0000-4000-8000-000000000003'),
 ('b0000000-0000-4000-8000-000000000015','a0000000-0000-4000-8000-000000000004'),
 ('b0000000-0000-4000-8000-000000000015','a0000000-0000-4000-8000-000000000005'),
 ('b0000000-0000-4000-8000-000000000015','a0000000-0000-4000-8000-000000000006'),
 ('b0000000-0000-4000-8000-000000000015','a0000000-0000-4000-8000-000000000007'),
 ('b0000000-0000-4000-8000-000000000015','a0000000-0000-4000-8000-000000000008'),
 ('b0000000-0000-4000-8000-000000000017','a0000000-0000-4000-8000-000000000009'),
 ('b0000000-0000-4000-8000-000000000017','a0000000-0000-4000-8000-000000000010'),
 ('b0000000-0000-4000-8000-000000000017','a0000000-0000-4000-8000-000000000011')
on conflict do nothing;

create or replace function public.has_vdc_permission(p_permission_code text,p_vdc_id uuid)
returns boolean
language sql stable security definer
set search_path to ''
as $function$
  select exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id=ua.member_id
    join public.member_role_assignments a on a.member_id=m.id
    join public.roles r on r.id=a.role_id
    join public.role_permissions rp on rp.role_id=r.id
    join public.permissions p on p.id=rp.permission_id
    where ua.id=(select auth.uid())
      and ua.account_status='active'
      and m.user_id=ua.id
      and m.status='approved'
      and m.vdc_id=p_vdc_id
      and a.vdc_id=p_vdc_id
      and a.is_active=true
      and a.start_date<=current_date
      and (a.end_date is null or a.end_date>=current_date)
      and r.is_active=true
      and p.permission_code=p_permission_code
  );
$function$;

create table public.research_studies (
 id uuid primary key,
 vdc_id uuid not null,
 status text not null,
 created_by uuid not null references auth.users(id)
);

create table public.research_instruments (
 id uuid primary key,
 vdc_id uuid not null,
 study_id uuid not null,
 instrument_code text not null,
 instrument_version text not null,
 title text not null,
 purpose text not null,
 question_schema jsonb not null,
 status text not null,
 created_by uuid not null references auth.users(id),
 approved_by uuid references auth.users(id),
 approved_at timestamptz,
 content_digest text not null,
 unique(id,vdc_id,study_id,instrument_version,content_digest)
);

create or replace function public.research_instrument_content_digest(
 p_code text,p_version text,p_title text,p_purpose text,p_schema jsonb
) returns text
language sql immutable set search_path=''
as $function$
 select encode(extensions.digest(convert_to(
  jsonb_build_object(
   'digest_format','torro-bah-research-instrument-v1',
   'instrument_code',p_code,
   'instrument_version',p_version,
   'title',p_title,
   'purpose',p_purpose,
   'question_schema',p_schema
  )::text,'UTF8'),'sha256'),'hex');
$function$;

create table public.research_fieldwork_authorizations (
 id uuid primary key,
 vdc_id uuid not null,
 study_id uuid not null,
 status text not null,
 fieldwork_start date not null,
 fieldwork_end date not null,
 safeguards jsonb not null default '{}'::jsonb,
 instrument_id uuid not null,
 instrument_version text not null,
 instrument_digest text not null
);

create table public.research_enumerator_assignments (
 id uuid primary key,
 vdc_id uuid not null,
 study_id uuid not null,
 fieldwork_authorization_id uuid not null,
 enumerator_user_id uuid not null,
 status text not null,
 assignment_start date not null,
 assignment_end date not null
);

create table public.research_participant_consents (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 fieldwork_authorization_id uuid not null,
 instrument_id uuid not null,
 instrument_version text not null,
 instrument_digest text not null,
 participant_ref text not null,
 consent_protocol_ref text not null,
 consent_version text not null,
 consent_decision text not null,
 consent_method text not null,
 recorded_by uuid not null,
 withdrawn_at timestamptz,
 withdrawal_scope text,
 withdrawal_channel text,
 updated_at timestamptz not null default now()
);

create table public.research_participant_consent_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 consent_id uuid not null,
 actor_user_id uuid not null,
 event_type text not null,
 event_data jsonb not null default '{}'::jsonb,
 occurred_at timestamptz not null default now()
);

alter table public.vdcs enable row level security;
alter table public.permissions enable row level security;
alter table public.roles enable row level security;
alter table public.members enable row level security;
alter table public.user_accounts enable row level security;
alter table public.member_role_assignments enable row level security;
alter table public.role_permissions enable row level security;
alter table public.research_studies enable row level security;
alter table public.research_instruments enable row level security;
alter table public.research_fieldwork_authorizations enable row level security;
alter table public.research_enumerator_assignments enable row level security;
alter table public.research_participant_consents enable row level security;
alter table public.research_participant_consent_events enable row level security;

create policy research_enumerator_assignments_read
on public.research_enumerator_assignments
for select to authenticated using (
 public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
 or public.has_vdc_permission('audit_research_history',vdc_id)
 or enumerator_user_id=auth.uid()
);

grant all on public.vdcs, public.permissions, public.roles, public.members,
 public.user_accounts, public.member_role_assignments, public.role_permissions,
 public.research_studies, public.research_instruments,
 public.research_fieldwork_authorizations, public.research_enumerator_assignments,
 public.research_participant_consents, public.research_participant_consent_events
to service_role;
revoke all on public.research_fieldwork_authorizations,
 public.research_enumerator_assignments,
 public.research_participant_consents,
 public.research_participant_consent_events from public, anon;
revoke all on function public.research_instrument_content_digest(text,text,text,text,jsonb) from public, anon, authenticated;
grant execute on function public.research_instrument_content_digest(text,text,text,text,jsonb) to service_role;

grant select on public.research_fieldwork_authorizations,
 public.research_enumerator_assignments,
 public.research_participant_consents,
 public.research_participant_consent_events to authenticated;

revoke all on function public.has_vdc_permission(text,uuid) from public, anon;
grant execute on function public.has_vdc_permission(text,uuid) to authenticated, service_role;

commit;
