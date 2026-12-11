-- Synthetic-only core VDC permission engine and Research tables for real
-- Supabase Auth/JWT/PostgREST tests. No hosted data or credentials are used.

begin;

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
 ('a0000000-0000-4000-8000-000000000002','audit_research_history','Audit Research history')
on conflict(permission_code) do nothing;

insert into public.roles(id,role_code,is_active) values
 ('b0000000-0000-4000-8000-000000000014','research_enumerator',true),
 ('b0000000-0000-4000-8000-000000000015','research_assignment_manager',true),
 ('b0000000-0000-4000-8000-000000000016','research_auditor',true)
on conflict(role_code) do nothing;

insert into public.role_permissions(role_id,permission_id) values
 ('b0000000-0000-4000-8000-000000000015','a0000000-0000-4000-8000-000000000001'),
 ('b0000000-0000-4000-8000-000000000016','a0000000-0000-4000-8000-000000000002')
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

create table public.research_fieldwork_authorizations (
 id uuid primary key,
 vdc_id uuid not null,
 study_id uuid not null,
 status text not null,
 fieldwork_start date not null,
 fieldwork_end date not null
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
 id uuid primary key,
 vdc_id uuid not null,
 study_id uuid not null,
 fieldwork_authorization_id uuid not null,
 recorded_by uuid not null,
 participant_ref text not null,
 consent_decision text not null,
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
 public.research_fieldwork_authorizations, public.research_enumerator_assignments,
 public.research_participant_consents, public.research_participant_consent_events
to service_role;
revoke all on public.research_fieldwork_authorizations,
 public.research_enumerator_assignments,
 public.research_participant_consents,
 public.research_participant_consent_events from public, anon;
grant select on public.research_fieldwork_authorizations,
 public.research_enumerator_assignments,
 public.research_participant_consents,
 public.research_participant_consent_events to authenticated;

revoke all on function public.has_vdc_permission(text,uuid) from public, anon;
grant execute on function public.has_vdc_permission(text,uuid) to authenticated, service_role;

commit;
