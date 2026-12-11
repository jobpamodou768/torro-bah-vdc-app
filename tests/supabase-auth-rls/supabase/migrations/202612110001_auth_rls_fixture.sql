-- Minimal synthetic schema for real Supabase Auth, JWT claims and PostgREST RLS.
begin;

-- Minimal, synthetic-only core for real local Supabase Auth/JWT/PostgREST tests.
-- This is isolated from the hosted project and does not replace the canonical VDC schema.

create table public.test_vdc_permissions (
  user_id uuid not null,
  vdc_id uuid not null,
  permission_code text not null,
  primary key (user_id, vdc_id, permission_code)
);

create or replace function public.has_vdc_permission(p_permission text, p_vdc_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.test_vdc_permissions p
    where p.user_id = (select auth.uid())
      and p.vdc_id = p_vdc_id
      and p.permission_code = p_permission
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

alter table public.test_vdc_permissions enable row level security;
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

revoke all on public.test_vdc_permissions from public, anon, authenticated;
grant all on public.test_vdc_permissions to service_role;
grant select on public.research_fieldwork_authorizations,
 public.research_enumerator_assignments,
 public.research_participant_consents,
 public.research_participant_consent_events to authenticated;
grant all on public.research_fieldwork_authorizations,
 public.research_enumerator_assignments,
 public.research_participant_consents,
 public.research_participant_consent_events to service_role;

revoke all on function public.has_vdc_permission(text,uuid) from public, anon;
grant execute on function public.has_vdc_permission(text,uuid) to authenticated, service_role;

commit;
