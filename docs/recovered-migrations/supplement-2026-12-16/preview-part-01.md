# Preview ledger SQL supplement — part 1

> **ARCHIVAL EVIDENCE ONLY — NOT A MIGRATION FILE.** These statements were read from the hosted Supabase migration ledger. Do not execute this document, replay it, or copy its SQL blocks into `supabase/migrations/`. It is not a canonical migration chain. Review each statement against the live schema and repository history before any future forward-only change. No hosted database was modified by this export.

## 20261208002616 — harden_security_definer_rpc_execute_privileges

Source: hosted preview project migration ledger. Stored statement payload; character count: 1630.

````sql
-- Harden SECURITY DEFINER function execution in the VDC Preview database.
-- Preserve authenticated access only for existing non-trigger RPCs that already
-- supported the authenticated app; remove inherited PUBLIC/anon access.
-- The QR membership-card verification endpoint remains intentionally public.
-- Trigger functions are never directly executable by API roles.

do $migration$
declare
  f record;
begin
  for f in
    select
      p.oid,
      n.nspname,
      p.proname,
      oidvectortypes(p.proargtypes) as argument_types,
      has_function_privilege('authenticated', p.oid, 'EXECUTE') as had_authenticated_execute,
      exists (
        select 1
        from pg_trigger t
        where t.tgfoid = p.oid
          and not t.tgisinternal
      ) as is_trigger_function
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.prokind = 'f'
      and p.prosecdef
  loop
    execute format(
      'revoke execute on function %I.%I(%s) from public, anon, authenticated',
      f.nspname,
      f.proname,
      f.argument_types
    );

    if f.proname = 'verify_vdc_membership_card'
       and f.argument_types = 'text' then
      execute format(
        'grant execute on function %I.%I(%s) to anon, authenticated',
        f.nspname,
        f.proname,
        f.argument_types
      );
    elsif f.had_authenticated_execute and not f.is_trigger_function then
      execute format(
        'grant execute on function %I.%I(%s) to authenticated',
        f.nspname,
        f.proname,
        f.argument_types
      );
    end if;
  end loop;
end;
$migration$;
````

## 20261208003423 — harden_vacancy_rpc_search_paths

Source: hosted preview project migration ledger. Stored statement payload; character count: 179.

````sql
alter function public.publish_vdc_officer_vacancy(uuid) set search_path = '';
alter function public.review_vdc_officer_position_application(uuid, text, text) set search_path = '';
````

## 20261208193854 — research_project_creation

Source: hosted preview project migration ledger. Stored statement payload; character count: 6589.

````sql
-- Research project creation foundation.
-- Additive migration: installs only the project registry, immutable lifecycle
-- events, and the two permission-gated RPCs needed to create/list projects.
-- It deliberately does not assign manage_research to any VDC role.
begin;

insert into public.permissions(permission_code, permission_name, description)
values (
  'manage_research',
  'Manage Research',
  'Create and manage VDC research projects and their study configuration.'
)
on conflict (permission_code) do nothing;

create table if not exists public.research_studies (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  study_code text not null,
  title text not null,
  purpose text not null,
  methodology text,
  start_date date,
  end_date date,
  status text not null default 'draft'
    check (status in ('draft','active','paused','completed','archived')),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (vdc_id, study_code),
  unique (id, vdc_id),
  check (end_date is null or start_date is null or end_date >= start_date)
);

create index if not exists research_studies_vdc_created_idx
  on public.research_studies(vdc_id, created_at desc);

create table if not exists public.research_study_events (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null,
  study_id uuid not null,
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  event_type text not null check (event_type in
    ('study_created','study_updated','instrument_attached','study_activated',
     'study_paused','study_completed','study_archived')),
  event_data jsonb not null default '{}'::jsonb
    check (jsonb_typeof(event_data)='object'),
  created_at timestamptz not null default now(),
  foreign key (study_id, vdc_id)
    references public.research_studies(id, vdc_id) on delete restrict
);

create index if not exists research_study_events_vdc_study_time_idx
  on public.research_study_events(vdc_id, study_id, created_at desc);

create or replace function public.research_reject_event_mutation()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  raise exception using errcode='55000', message='RESEARCH_EVENT_LOG_IS_APPEND_ONLY';
end;
$function$;

revoke all on function public.research_reject_event_mutation() from public, anon, authenticated;

drop trigger if exists research_study_events_immutable on public.research_study_events;
create trigger research_study_events_immutable
  before update or delete on public.research_study_events
  for each row execute function public.research_reject_event_mutation();

alter table public.research_studies enable row level security;
alter table public.research_study_events enable row level security;

drop policy if exists research_studies_read on public.research_studies;
create policy research_studies_read on public.research_studies
  for select to authenticated using (
    public.has_vdc_permission('manage_research', vdc_id)
    or public.has_vdc_permission('audit_research_history', vdc_id)
  );

drop policy if exists research_study_events_read on public.research_study_events;
create policy research_study_events_read on public.research_study_events
  for select to authenticated using (
    public.has_vdc_permission('manage_research', vdc_id)
    or public.has_vdc_permission('audit_research_history', vdc_id)
  );

revoke all on public.research_studies, public.research_study_events from public, anon, authenticated;
grant select on public.research_studies, public.research_study_events to authenticated;

create or replace function public.research_list_studies(p_vdc_id uuid)
returns table (
  id uuid, study_code text, title text, purpose text, methodology text,
  start_date date, end_date date, status text, created_by uuid,
  created_at timestamptz, updated_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if auth.uid() is null
    or not public.has_vdc_permission('manage_research', p_vdc_id) then
    raise exception using errcode='42501', message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
  end if;
  return query
    select s.id, s.study_code, s.title, s.purpose, s.methodology,
      s.start_date, s.end_date, s.status, s.created_by, s.created_at, s.updated_at
    from public.research_studies s
    where s.vdc_id=p_vdc_id
    order by s.created_at desc, s.id;
end;
$function$;

create or replace function public.research_create_study(
  p_vdc_id uuid,
  p_study_code text,
  p_title text,
  p_purpose text,
  p_methodology text default null,
  p_start_date date default null,
  p_end_date date default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_id uuid;
begin
  if v_actor is null
    or not public.has_vdc_permission('manage_research', p_vdc_id) then
    raise exception using errcode='42501', message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
  end if;

  if p_study_code is null
    or p_study_code !~ '^[A-Z0-9][A-Z0-9_-]{2,39}$'
    or p_title is null or length(btrim(p_title)) not between 3 and 160
    or p_purpose is null or length(btrim(p_purpose)) not between 10 and 4000
    or (p_methodology is not null and length(p_methodology)>4000)
    or (p_start_date is not null and p_end_date is not null and p_end_date<p_start_date) then
    raise exception using errcode='22023', message='RESEARCH_STUDY_INPUT_INVALID';
  end if;

  insert into public.research_studies(
    vdc_id, study_code, title, purpose, methodology, start_date, end_date, created_by
  )
  values (
    p_vdc_id, p_study_code, btrim(p_title), btrim(p_purpose),
    nullif(btrim(p_methodology),''), p_start_date, p_end_date, v_actor
  )
  returning id into v_id;

  insert into public.research_study_events(
    vdc_id, study_id, actor_user_id, event_type, event_data
  )
  values (
    p_vdc_id, v_id, v_actor, 'study_created',
    jsonb_build_object('study_code',p_study_code,'title',btrim(p_title))
  );

  return v_id;
end;
$function$;

revoke all on function public.research_list_studies(uuid) from public, anon, authenticated;
revoke all on function public.research_create_study(uuid,text,text,text,text,date,date)
  from public, anon, authenticated;
grant execute on function public.research_list_studies(uuid) to authenticated;
grant execute on function public.research_create_study(uuid,text,text,text,text,date,date)
  to authenticated;

commit;

````

## 20261208193858 — research_project_separation_of_duties

Source: hosted preview project migration ledger. Stored statement payload; character count: 9550.

````sql
-- Research project separation of duties.
-- Secretary General submits projects; Chairperson independently approves;
-- Auditor has read-only visibility. No fieldwork permissions are granted here.
begin;

insert into public.permissions(permission_code, permission_name, description)
values
  ('create_research_projects','Create Research Projects','Create and submit VDC research projects for independent approval.'),
  ('approve_research_projects','Approve Research Projects','Review and approve research projects submitted by another authorised officer.'),
  ('audit_research_history','Audit Research History','Read research project records and immutable project event history.')
on conflict (permission_code) do nothing;

-- Grant only the role-level permissions required for this workflow.
insert into public.role_permissions(role_id, permission_id)
select r.id, p.id
from public.roles r
join public.permissions p on p.permission_code='create_research_projects'
where r.role_code='secretary_general'
  and not exists (
    select 1 from public.role_permissions rp
    where rp.role_id=r.id and rp.permission_id=p.id
  );

insert into public.role_permissions(role_id, permission_id)
select r.id, p.id
from public.roles r
join public.permissions p on p.permission_code='approve_research_projects'
where r.role_code='chairperson'
  and not exists (
    select 1 from public.role_permissions rp
    where rp.role_id=r.id and rp.permission_id=p.id
  );

insert into public.role_permissions(role_id, permission_id)
select r.id, p.id
from public.roles r
join public.permissions p on p.permission_code='audit_research_history'
where r.role_code='auditor'
  and not exists (
    select 1 from public.role_permissions rp
    where rp.role_id=r.id and rp.permission_id=p.id
  );

alter table public.research_studies
  drop constraint if exists research_studies_status_check;
alter table public.research_studies
  add constraint research_studies_status_check
  check (status in ('draft','draft','pending_approval','approved','rejected','active','paused','completed','archived'));
alter table public.research_studies
  alter column status set default 'pending_approval';

alter table public.research_study_events
  drop constraint if exists research_study_events_event_type_check;
alter table public.research_study_events
  add constraint research_study_events_event_type_check
  check (event_type in
    ('study_created','study_submitted','study_approved','study_rejected',
     'study_updated','instrument_attached','study_activated','study_paused',
     'study_completed','study_archived'));

drop policy if exists research_studies_read on public.research_studies;
create policy research_studies_read on public.research_studies
  for select to authenticated using (
    public.has_vdc_permission('create_research_projects', vdc_id)
    or public.has_vdc_permission('approve_research_projects', vdc_id)
    or public.has_vdc_permission('audit_research_history', vdc_id)
  );

drop policy if exists research_study_events_read on public.research_study_events;
create policy research_study_events_read on public.research_study_events
  for select to authenticated using (
    public.has_vdc_permission('create_research_projects', vdc_id)
    or public.has_vdc_permission('approve_research_projects', vdc_id)
    or public.has_vdc_permission('audit_research_history', vdc_id)
  );

create or replace function public.research_list_studies(p_vdc_id uuid)
returns table (
  id uuid, study_code text, title text, purpose text, methodology text,
  start_date date, end_date date, status text, created_by uuid,
  created_at timestamptz, updated_at timestamptz
)
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if auth.uid() is null or not (
    public.has_vdc_permission('create_research_projects', p_vdc_id)
    or public.has_vdc_permission('approve_research_projects', p_vdc_id)
    or public.has_vdc_permission('audit_research_history', p_vdc_id)
  ) then
    raise exception using errcode='42501', message='RESEARCH_PROJECT_ACCESS_NOT_AUTHORISED';
  end if;
  return query
    select s.id, s.study_code, s.title, s.purpose, s.methodology,
      s.start_date, s.end_date, s.status, s.created_by, s.created_at, s.updated_at
    from public.research_studies s
    where s.vdc_id=p_vdc_id
    order by s.created_at desc, s.id;
end;
$function$;

create or replace function public.research_create_study(
  p_vdc_id uuid,
  p_study_code text,
  p_title text,
  p_purpose text,
  p_methodology text default null,
  p_start_date date default null,
  p_end_date date default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_id uuid;
begin
  if v_actor is null
    or not public.has_vdc_permission('create_research_projects', p_vdc_id) then
    raise exception using errcode='42501', message='RESEARCH_PROJECT_CREATION_NOT_AUTHORISED';
  end if;

  if p_study_code is null
    or p_study_code !~ '^[A-Z0-9][A-Z0-9_-]{2,39}$'
    or p_title is null or length(btrim(p_title)) not between 3 and 160
    or p_purpose is null or length(btrim(p_purpose)) not between 10 and 4000
    or (p_methodology is not null and length(p_methodology)>4000)
    or (p_start_date is not null and p_end_date is not null and p_end_date<p_start_date) then
    raise exception using errcode='22023', message='RESEARCH_STUDY_INPUT_INVALID';
  end if;

  insert into public.research_studies(
    vdc_id, study_code, title, purpose, methodology, start_date, end_date,
    status, created_by
  )
  values (
    p_vdc_id, p_study_code, btrim(p_title), btrim(p_purpose),
    nullif(btrim(p_methodology),''), p_start_date, p_end_date,
    'pending_approval', v_actor
  )
  returning id into v_id;

  insert into public.research_study_events(
    vdc_id, study_id, actor_user_id, event_type, event_data
  )
  values (
    p_vdc_id, v_id, v_actor, 'study_submitted',
    jsonb_build_object('study_code',p_study_code,'title',btrim(p_title))
  );

  return v_id;
end;
$function$;

create or replace function public.research_reject_study(
  p_vdc_id uuid,
  p_study_id uuid,
  p_reason text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_creator uuid;
begin
  if v_actor is null
    or not public.has_vdc_permission('approve_research_projects', p_vdc_id) then
    raise exception using errcode='42501', message='RESEARCH_PROJECT_REJECTION_NOT_AUTHORISED';
  end if;

  if p_reason is null or length(btrim(p_reason)) not between 5 and 2000 then
    raise exception using errcode='22023', message='RESEARCH_REJECTION_REASON_REQUIRED';
  end if;

  select s.created_by into v_creator
  from public.research_studies s
  where s.id=p_study_id and s.vdc_id=p_vdc_id
    and s.status='pending_approval'
  for update;

  if not found then
    raise exception using errcode='22023', message='RESEARCH_PROJECT_NOT_PENDING_APPROVAL';
  end if;

  if v_creator = v_actor then
    raise exception using errcode='42501', message='RESEARCH_SELF_DECISION_NOT_ALLOWED';
  end if;

  update public.research_studies
  set status='rejected', updated_at=now()
  where id=p_study_id and vdc_id=p_vdc_id;

  insert into public.research_study_events(
    vdc_id, study_id, actor_user_id, event_type, event_data
  )
  values (
    p_vdc_id, p_study_id, v_actor, 'study_rejected',
    jsonb_build_object('reason',btrim(p_reason),'rejected_creator',v_creator)
  );

  return p_study_id;
end;
$function$;

create or replace function public.research_approve_study(
  p_vdc_id uuid,
  p_study_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_creator uuid;
begin
  if v_actor is null
    or not public.has_vdc_permission('approve_research_projects', p_vdc_id) then
    raise exception using errcode='42501', message='RESEARCH_PROJECT_APPROVAL_NOT_AUTHORISED';
  end if;

  select s.created_by into v_creator
  from public.research_studies s
  where s.id=p_study_id and s.vdc_id=p_vdc_id
    and s.status='pending_approval'
  for update;

  if not found then
    raise exception using errcode='22023', message='RESEARCH_PROJECT_NOT_PENDING_APPROVAL';
  end if;

  if v_creator = v_actor then
    raise exception using errcode='42501', message='RESEARCH_SELF_APPROVAL_NOT_ALLOWED';
  end if;

  update public.research_studies
  set status='approved', updated_at=now()
  where id=p_study_id and vdc_id=p_vdc_id;

  insert into public.research_study_events(
    vdc_id, study_id, actor_user_id, event_type, event_data
  )
  values (
    p_vdc_id, p_study_id, v_actor, 'study_approved',
    jsonb_build_object('approved_creator',v_creator)
  );

  return p_study_id;
end;
$function$;

revoke all on function public.research_list_studies(uuid) from public, anon, authenticated;
revoke all on function public.research_create_study(uuid,text,text,text,text,date,date)
  from public, anon, authenticated;
revoke all on function public.research_approve_study(uuid,uuid) from public, anon, authenticated;
revoke all on function public.research_reject_study(uuid,uuid,text) from public, anon, authenticated;
grant execute on function public.research_list_studies(uuid) to authenticated;
grant execute on function public.research_create_study(uuid,text,text,text,text,date,date) to authenticated;
grant execute on function public.research_approve_study(uuid,uuid) to authenticated;
grant execute on function public.research_reject_study(uuid,uuid,text) to authenticated;

commit;

````

## 20261209023412 — research_governance_decision_register

Source: hosted preview project migration ledger. Stored statement payload; character count: 10261.

````sql

begin;

insert into public.permissions(permission_code, permission_name, description)
values ('manage_research_governance','Manage Research Governance Register','Create and submit research governance decision proposals; does not grant endorsement authority.')
on conflict (permission_code) do nothing;

insert into public.role_permissions(role_id, permission_id)
select r.id, p.id
from public.roles r cross join public.permissions p
where r.role_code='secretary_general'
  and p.permission_code='manage_research_governance'
on conflict do nothing;

create table if not exists public.research_governance_decisions (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  decision_code text not null check (decision_code ~ '^[A-Z0-9][A-Z0-9_-]{1,39}$'),
  title text not null check (length(btrim(title)) between 3 and 180),
  decision_text text not null check (length(btrim(decision_text)) between 10 and 10000),
  rationale text,
  evidence jsonb not null default '[]'::jsonb check (jsonb_typeof(evidence)='array'),
  status text not null default 'draft'
    check (status in ('draft','submitted','endorsed','rejected','superseded')),
  version_no integer not null default 1 check (version_no > 0),
  proposed_by uuid not null references auth.users(id) on delete restrict,
  submitted_at timestamptz,
  endorsed_by uuid references auth.users(id) on delete restrict,
  endorsed_at timestamptz,
  endorsement_note text,
  rejection_reason text,
  effective_from date,
  effective_until date,
  supersedes_id uuid references public.research_governance_decisions(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(vdc_id, decision_code, version_no),
  check (effective_until is null or effective_from is null or effective_until >= effective_from),
  check ((status <> 'endorsed') or (endorsed_by is not null and endorsed_at is not null))
);

create index if not exists research_governance_decisions_vdc_status_idx
  on public.research_governance_decisions(vdc_id,status,decision_code);

create table if not exists public.research_governance_events (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  decision_id uuid not null references public.research_governance_decisions(id) on delete restrict,
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  event_type text not null check (event_type in ('created','updated','submitted','endorsed','rejected','superseded')),
  event_data jsonb not null default '{}'::jsonb check (jsonb_typeof(event_data)='object'),
  occurred_at timestamptz not null default now()
);

create index if not exists research_governance_events_decision_idx
  on public.research_governance_events(decision_id,occurred_at);

alter table public.research_governance_decisions enable row level security;
alter table public.research_governance_events enable row level security;

drop policy if exists research_governance_decisions_read on public.research_governance_decisions;
create policy research_governance_decisions_read on public.research_governance_decisions
for select to authenticated
using (
  public.has_vdc_permission('create_research_projects',vdc_id)
  or public.has_vdc_permission('approve_research_projects',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);

drop policy if exists research_governance_events_read on public.research_governance_events;
create policy research_governance_events_read on public.research_governance_events
for select to authenticated
using (
  public.has_vdc_permission('create_research_projects',vdc_id)
  or public.has_vdc_permission('approve_research_projects',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);

create or replace function public.research_governance_create(
  p_vdc_id uuid, p_decision_code text, p_title text, p_decision_text text,
  p_rationale text default null, p_evidence jsonb default '[]'::jsonb,
  p_effective_from date default null, p_effective_until date default null
) returns uuid
language plpgsql security definer set search_path=''
as $$
declare v_actor uuid := auth.uid(); v_id uuid;
begin
  if v_actor is null or not public.has_vdc_permission('manage_research_governance',p_vdc_id) then
    raise exception using errcode='42501', message='RESEARCH_GOVERNANCE_CREATE_NOT_AUTHORISED';
  end if;
  if p_decision_code is null or p_decision_code !~ '^[A-Z0-9][A-Z0-9_-]{1,39}$'
     or p_title is null or length(btrim(p_title)) not between 3 and 180
     or p_decision_text is null or length(btrim(p_decision_text)) not between 10 and 10000
     or coalesce(jsonb_typeof(p_evidence),'null') <> 'array'
     or (p_effective_from is not null and p_effective_until is not null and p_effective_until < p_effective_from) then
    raise exception using errcode='22023', message='RESEARCH_GOVERNANCE_INPUT_INVALID';
  end if;
  insert into public.research_governance_decisions(
    vdc_id,decision_code,title,decision_text,rationale,evidence,proposed_by,effective_from,effective_until
  ) values (
    p_vdc_id,p_decision_code,btrim(p_title),btrim(p_decision_text),nullif(btrim(p_rationale),''),p_evidence,v_actor,p_effective_from,p_effective_until
  ) returning id into v_id;
  insert into public.research_governance_events(vdc_id,decision_id,actor_user_id,event_type,event_data)
  values(p_vdc_id,v_id,v_actor,'created',jsonb_build_object('decision_code',p_decision_code));
  return v_id;
end;
$$;

create or replace function public.research_governance_submit(p_vdc_id uuid,p_decision_id uuid)
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_actor uuid := auth.uid();
begin
  if v_actor is null or not public.has_vdc_permission('manage_research_governance',p_vdc_id) then
    raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_SUBMIT_NOT_AUTHORISED';
  end if;
  update public.research_governance_decisions
  set status='submitted',submitted_at=now(),updated_at=now()
  where id=p_decision_id and vdc_id=p_vdc_id and proposed_by=v_actor and status='draft';
  if not found then raise exception using errcode='22023',message='RESEARCH_GOVERNANCE_DRAFT_NOT_FOUND'; end if;
  insert into public.research_governance_events(vdc_id,decision_id,actor_user_id,event_type)
  values(p_vdc_id,p_decision_id,v_actor,'submitted');
  return p_decision_id;
end;
$$;

create or replace function public.research_governance_endorse(
  p_vdc_id uuid,p_decision_id uuid,p_note text default null
) returns uuid language plpgsql security definer set search_path=''
as $$
declare v_actor uuid := auth.uid(); v_proposer uuid;
begin
  if v_actor is null or not public.has_vdc_permission('approve_research_projects',p_vdc_id) then
    raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_ENDORSE_NOT_AUTHORISED';
  end if;
  select proposed_by into v_proposer from public.research_governance_decisions
  where id=p_decision_id and vdc_id=p_vdc_id and status='submitted' for update;
  if not found then raise exception using errcode='22023',message='RESEARCH_GOVERNANCE_NOT_PENDING'; end if;
  if v_proposer=v_actor then raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_SELF_ENDORSEMENT_NOT_ALLOWED'; end if;
  update public.research_governance_decisions
  set status='endorsed',endorsed_by=v_actor,endorsed_at=now(),endorsement_note=nullif(btrim(p_note),''),updated_at=now()
  where id=p_decision_id and vdc_id=p_vdc_id;
  insert into public.research_governance_events(vdc_id,decision_id,actor_user_id,event_type,event_data)
  values(p_vdc_id,p_decision_id,v_actor,'endorsed',jsonb_build_object('note',p_note));
  return p_decision_id;
end;
$$;

create or replace function public.research_governance_reject(
  p_vdc_id uuid,p_decision_id uuid,p_reason text
) returns uuid language plpgsql security definer set search_path=''
as $$
declare v_actor uuid := auth.uid(); v_proposer uuid;
begin
  if v_actor is null or not public.has_vdc_permission('approve_research_projects',p_vdc_id) then
    raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_REJECT_NOT_AUTHORISED';
  end if;
  if p_reason is null or length(btrim(p_reason)) < 5 or length(p_reason)>2000 then
    raise exception using errcode='22023',message='RESEARCH_GOVERNANCE_REJECTION_REASON_REQUIRED';
  end if;
  select proposed_by into v_proposer from public.research_governance_decisions
  where id=p_decision_id and vdc_id=p_vdc_id and status='submitted' for update;
  if not found then raise exception using errcode='22023',message='RESEARCH_GOVERNANCE_NOT_PENDING'; end if;
  if v_proposer=v_actor then raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_SELF_REJECTION_NOT_ALLOWED'; end if;
  update public.research_governance_decisions
  set status='rejected',rejection_reason=btrim(p_reason),updated_at=now()
  where id=p_decision_id and vdc_id=p_vdc_id;
  insert into public.research_governance_events(vdc_id,decision_id,actor_user_id,event_type,event_data)
  values(p_vdc_id,p_decision_id,v_actor,'rejected',jsonb_build_object('reason',btrim(p_reason)));
  return p_decision_id;
end;
$$;

revoke all on public.research_governance_decisions from anon,authenticated;
revoke all on public.research_governance_events from anon,authenticated;
grant select on public.research_governance_decisions,public.research_governance_events to authenticated;
revoke all on function public.research_governance_create(uuid,text,text,text,text,jsonb,date,date) from public,anon;
revoke all on function public.research_governance_submit(uuid,uuid) from public,anon;
revoke all on function public.research_governance_endorse(uuid,uuid,text) from public,anon;
revoke all on function public.research_governance_reject(uuid,uuid,text) from public,anon;
grant execute on function public.research_governance_create(uuid,text,text,text,text,jsonb,date,date) to authenticated;
grant execute on function public.research_governance_submit(uuid,uuid) to authenticated;
grant execute on function public.research_governance_endorse(uuid,uuid,text) to authenticated;
grant execute on function public.research_governance_reject(uuid,uuid,text) to authenticated;

commit;
````

## 20261209024231 — research_governance_read_permission_alignment

Source: hosted preview project migration ledger. Stored statement payload; character count: 970.

````sql
begin;
drop policy if exists research_governance_decisions_read on public.research_governance_decisions;
create policy research_governance_decisions_read on public.research_governance_decisions
for select to authenticated using (
 public.has_vdc_permission('manage_research_governance',vdc_id)
 or public.has_vdc_permission('create_research_projects',vdc_id)
 or public.has_vdc_permission('approve_research_projects',vdc_id)
 or public.has_vdc_permission('audit_research_history',vdc_id)
);
drop policy if exists research_governance_events_read on public.research_governance_events;
create policy research_governance_events_read on public.research_governance_events
for select to authenticated using (
 public.has_vdc_permission('manage_research_governance',vdc_id)
 or public.has_vdc_permission('create_research_projects',vdc_id)
 or public.has_vdc_permission('approve_research_projects',vdc_id)
 or public.has_vdc_permission('audit_research_history',vdc_id)
);
commit;
````

## 20261209075550 — research_fieldwork_authorization_gate

Source: hosted preview project migration ledger. Stored statement payload; character count: 8908.

````sql
-- Separate fieldwork authorization gate. Approval of a study does not authorize respondent contact or data collection.
begin;

insert into public.permissions(permission_code,permission_name,description)
values
 ('request_research_fieldwork','Request Research Fieldwork','Submit a fieldwork authorization request for an independently approved research study.'),
 ('authorize_research_fieldwork','Authorize Research Fieldwork','Independently authorize or reject fieldwork requests for an approved research study.')
on conflict(permission_code) do nothing;

insert into public.role_permissions(role_id,permission_id)
select r.id,p.id from public.roles r cross join public.permissions p
where r.role_code='secretary_general' and p.permission_code='request_research_fieldwork'
on conflict do nothing;

insert into public.role_permissions(role_id,permission_id)
select r.id,p.id from public.roles r cross join public.permissions p
where r.role_code='chairperson' and p.permission_code='authorize_research_fieldwork'
on conflict do nothing;

create table if not exists public.research_fieldwork_authorizations (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null,
  study_id uuid not null,
  request_no text not null,
  fieldwork_start date not null,
  fieldwork_end date not null,
  safeguards jsonb not null,
  status text not null default 'pending_review'
    check(status in ('pending_review','authorized','rejected','revoked')),
  requested_by uuid not null,
  requested_at timestamptz not null default now(),
  decided_by uuid,
  decided_at timestamptz,
  decision_note text,
  rejection_reason text,
  created_at timestamptz not null default now(),
  unique(vdc_id,request_no),
  unique(id,vdc_id),
  foreign key(study_id,vdc_id) references public.research_studies(id,vdc_id)
);

create table if not exists public.research_fieldwork_authorization_events (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null,
  authorization_id uuid not null,
  actor_user_id uuid not null,
  event_type text not null check(event_type in ('requested','authorized','rejected','revoked')),
  event_data jsonb not null default '{}'::jsonb,
  occurred_at timestamptz not null default now(),
  foreign key(authorization_id,vdc_id) references public.research_fieldwork_authorizations(id,vdc_id) on delete restrict
);

alter table public.research_fieldwork_authorizations enable row level security;
alter table public.research_fieldwork_authorization_events enable row level security;
create or replace function public.research_fieldwork_event_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_FIELDWORK_EVENT_LOG_IS_APPEND_ONLY';
end;$function$;
revoke all on function public.research_fieldwork_event_immutable() from public,anon,authenticated;
drop trigger if exists research_fieldwork_authorization_events_immutable on public.research_fieldwork_authorization_events;
create trigger research_fieldwork_authorization_events_immutable
before update or delete on public.research_fieldwork_authorization_events
for each row execute function public.research_fieldwork_event_immutable();


drop policy if exists research_fieldwork_authorizations_read on public.research_fieldwork_authorizations;
create policy research_fieldwork_authorizations_read on public.research_fieldwork_authorizations
for select to authenticated using (
  public.has_vdc_permission('request_research_fieldwork',vdc_id)
  or public.has_vdc_permission('authorize_research_fieldwork',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);

drop policy if exists research_fieldwork_authorization_events_read on public.research_fieldwork_authorization_events;
create policy research_fieldwork_authorization_events_read on public.research_fieldwork_authorization_events
for select to authenticated using (
  public.has_vdc_permission('request_research_fieldwork',vdc_id)
  or public.has_vdc_permission('authorize_research_fieldwork',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);

revoke all on public.research_fieldwork_authorizations,public.research_fieldwork_authorization_events from public,anon,authenticated;
grant select on public.research_fieldwork_authorizations,public.research_fieldwork_authorization_events to authenticated;

create or replace function public.research_request_fieldwork(
  p_vdc_id uuid,p_study_id uuid,p_request_no text,
  p_fieldwork_start date,p_fieldwork_end date,p_safeguards jsonb
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_id uuid; v_study public.research_studies%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('request_research_fieldwork',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_FIELDWORK_REQUEST_NOT_AUTHORISED';
 end if;
 if p_request_no is null or p_request_no !~ '^[A-Z0-9][A-Z0-9_-]{2,39}$'
  or p_fieldwork_start is null or p_fieldwork_end is null or p_fieldwork_end<p_fieldwork_start
  or jsonb_typeof(p_safeguards)<>'object'
  or exists(select 1 from unnest(array['ethics_clearance_ref','consent_protocol_ref','approved_instrument_ref','enumerator_plan_ref','safety_plan_ref']) as required(key)
    where length(btrim(coalesce(p_safeguards->>required.key,'')))<3)
 then raise exception using errcode='22023',message='RESEARCH_FIELDWORK_SAFEGUARDS_INCOMPLETE'; end if;
 select * into v_study from public.research_studies
 where id=p_study_id and vdc_id=p_vdc_id and status='approved' for update;
 if not found then raise exception using errcode='22023',message='RESEARCH_STUDY_NOT_APPROVED'; end if;
 if (v_study.start_date is not null and p_fieldwork_start<v_study.start_date)
  or (v_study.end_date is not null and p_fieldwork_end>v_study.end_date)
 then raise exception using errcode='22023',message='FIELDWORK_DATES_OUTSIDE_APPROVED_STUDY'; end if;
 insert into public.research_fieldwork_authorizations(vdc_id,study_id,request_no,fieldwork_start,fieldwork_end,safeguards,requested_by)
 values(p_vdc_id,p_study_id,upper(btrim(p_request_no)),p_fieldwork_start,p_fieldwork_end,p_safeguards,v_actor)
 returning id into v_id;
 insert into public.research_fieldwork_authorization_events(vdc_id,authorization_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_id,v_actor,'requested',jsonb_build_object('study_id',p_study_id,'request_no',upper(btrim(p_request_no))));
 return v_id;
end;$function$;

create or replace function public.research_decide_fieldwork(
 p_vdc_id uuid,p_authorization_id uuid,p_authorize boolean,p_note text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_request public.research_fieldwork_authorizations%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('authorize_research_fieldwork',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_FIELDWORK_DECISION_NOT_AUTHORISED';
 end if;
 if p_authorize is null or (not p_authorize and length(btrim(coalesce(p_note,'')))<5)
  or length(coalesce(p_note,''))>2000 then
  raise exception using errcode='22023',message='FIELDWORK_DECISION_NOTE_REQUIRED';
 end if;
 select * into v_request from public.research_fieldwork_authorizations
 where id=p_authorization_id and vdc_id=p_vdc_id and status='pending_review' for update;
 if not found then raise exception using errcode='22023',message='FIELDWORK_REQUEST_NOT_PENDING'; end if;
 if v_request.requested_by=v_actor then
  raise exception using errcode='42501',message='FIELDWORK_SELF_AUTHORIZATION_NOT_ALLOWED';
 end if;
 update public.research_fieldwork_authorizations
 set status=case when p_authorize then 'authorized' else 'rejected' end,
  decided_by=v_actor,decided_at=now(),
  decision_note=case when p_authorize then nullif(btrim(p_note),'') else null end,
  rejection_reason=case when not p_authorize then btrim(p_note) else null end
 where id=p_authorization_id and vdc_id=p_vdc_id;
 insert into public.research_fieldwork_authorization_events(vdc_id,authorization_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_authorization_id,v_actor,case when p_authorize then 'authorized' else 'rejected' end,
  jsonb_build_object('note',case when p_authorize then nullif(btrim(p_note),'') else null end,
   'reason',case when not p_authorize then btrim(p_note) else null end));
 return p_authorization_id;
end;$function$;

revoke all on function public.research_request_fieldwork(uuid,uuid,text,date,date,jsonb) from public,anon,authenticated;
revoke all on function public.research_decide_fieldwork(uuid,uuid,boolean,text) from public,anon,authenticated;
grant execute on function public.research_request_fieldwork(uuid,uuid,text,date,date,jsonb) to authenticated;
grant execute on function public.research_decide_fieldwork(uuid,uuid,boolean,text) to authenticated;

commit;

````

## 20261209075958 — research_fieldwork_revocation

Source: hosted preview project migration ledger. Stored statement payload; character count: 1801.

````sql
-- Allow the Chairperson to revoke a previously granted fieldwork authorization.
begin;

alter table public.research_fieldwork_authorizations
  add column if not exists revocation_reason text;

create or replace function public.research_revoke_fieldwork(
 p_vdc_id uuid,p_authorization_id uuid,p_reason text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_request public.research_fieldwork_authorizations%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('authorize_research_fieldwork',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_FIELDWORK_REVOCATION_NOT_AUTHORISED';
 end if;
 if p_reason is null or length(btrim(p_reason)) not between 5 and 2000 then
  raise exception using errcode='22023',message='FIELDWORK_REVOCATION_REASON_REQUIRED';
 end if;
 select * into v_request from public.research_fieldwork_authorizations
 where id=p_authorization_id and vdc_id=p_vdc_id and status='authorized' for update;
 if not found then
  raise exception using errcode='22023',message='FIELDWORK_AUTHORIZATION_NOT_ACTIVE';
 end if;
 update public.research_fieldwork_authorizations
 set status='revoked',revocation_reason=btrim(p_reason),decided_by=v_actor,decided_at=now()
 where id=p_authorization_id and vdc_id=p_vdc_id;
 insert into public.research_fieldwork_authorization_events(vdc_id,authorization_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_authorization_id,v_actor,'revoked',jsonb_build_object('reason',btrim(p_reason)));
 return p_authorization_id;
end;$function$;

revoke all on function public.research_revoke_fieldwork(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.research_revoke_fieldwork(uuid,uuid,text) to authenticated;

commit;

````

## 20261209083901 — 202612090005_research_consent_withdrawal_safeguards.sql

Source: hosted preview project migration ledger. Stored statement payload; character count: 9364.

````sql
-- Informed-consent and participant-withdrawal safeguards.
-- Pseudonymous references only; no names, contact details, addresses, or free-text participant notes.
begin;

insert into public.permissions(permission_code,permission_name,description)
values
 ('manage_research_consent','Record and manage research consent','Record participant consent decisions and withdrawals for an assigned, currently authorized fieldwork study.')
on conflict(permission_code) do nothing;

create table if not exists public.research_participant_consents (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 fieldwork_authorization_id uuid not null,
 participant_ref text not null,
 consent_protocol_ref text not null,
 consent_version text not null,
 consent_decision text not null check(consent_decision in ('agreed','declined')),
 consent_method text not null check(consent_method in ('written','verbal','accessible_format')),
 consented_at timestamptz not null default now(),
 recorded_by uuid not null,
 withdrawn_at timestamptz,
 withdrawal_scope text check(withdrawal_scope in ('future_collection_only','future_and_existing_data_review')),
 withdrawal_channel text check(withdrawal_channel in ('participant','guardian','authorized_representative')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(id,vdc_id),
 unique(vdc_id,study_id,participant_ref),
 foreign key(study_id,vdc_id) references public.research_studies(id,vdc_id),
 foreign key(fieldwork_authorization_id,vdc_id) references public.research_fieldwork_authorizations(id,vdc_id),
 check(participant_ref ~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'),
 check(length(btrim(consent_protocol_ref)) between 3 and 160),
 check(length(btrim(consent_version)) between 1 and 40),
 check((withdrawn_at is null and withdrawal_scope is null and withdrawal_channel is null)
    or (withdrawn_at is not null and withdrawal_scope is not null and withdrawal_channel is not null))
);

create table if not exists public.research_participant_consent_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 consent_id uuid not null,
 actor_user_id uuid not null,
 event_type text not null check(event_type in ('consent_agreed','consent_declined','withdrawal_recorded')),
 event_data jsonb not null default '{}'::jsonb,
 occurred_at timestamptz not null default now(),
 foreign key(consent_id,vdc_id) references public.research_participant_consents(id,vdc_id) on delete restrict
);

alter table public.research_participant_consents enable row level security;
alter table public.research_participant_consent_events enable row level security;

drop policy if exists research_participant_consents_read on public.research_participant_consents;
create policy research_participant_consents_read on public.research_participant_consents
 for select to authenticated using (
  public.has_vdc_permission('manage_research_consent',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );

drop policy if exists research_participant_consent_events_read on public.research_participant_consent_events;
create policy research_participant_consent_events_read on public.research_participant_consent_events
 for select to authenticated using (
  public.has_vdc_permission('manage_research_consent',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );

revoke all on public.research_participant_consents,public.research_participant_consent_events from public,anon,authenticated;
grant select on public.research_participant_consents,public.research_participant_consent_events to authenticated;

create or replace function public.research_consent_event_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_CONSENT_EVENT_LOG_IS_APPEND_ONLY';
end;$function$;
revoke all on function public.research_consent_event_immutable() from public,anon,authenticated;
drop trigger if exists research_participant_consent_events_immutable on public.research_participant_consent_events;
create trigger research_participant_consent_events_immutable
before update or delete on public.research_participant_consent_events
for each row execute function public.research_consent_event_immutable();

create or replace function public.research_record_participant_consent(
 p_vdc_id uuid,p_study_id uuid,p_authorization_id uuid,p_participant_ref text,
 p_protocol_ref text,p_consent_version text,p_decision text,p_method text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_auth public.research_fieldwork_authorizations%rowtype;
 v_study public.research_studies%rowtype;
 v_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_consent',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_CONSENT_NOT_AUTHORISED';
 end if;
 if p_participant_ref is null or p_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
  or p_protocol_ref is null or length(btrim(p_protocol_ref)) not between 3 and 160
  or p_consent_version is null or length(btrim(p_consent_version)) not between 1 and 40
  or p_decision not in ('agreed','declined')
  or p_method not in ('written','verbal','accessible_format') then
  raise exception using errcode='22023',message='RESEARCH_CONSENT_INPUT_INVALID';
 end if;
 select * into v_auth from public.research_fieldwork_authorizations
 where id=p_authorization_id and vdc_id=p_vdc_id and study_id=p_study_id
  and status='authorized' and current_date between fieldwork_start and fieldwork_end
 for update;
 if not found then
  raise exception using errcode='42501',message='RESEARCH_FIELDWORK_NOT_CURRENTLY_AUTHORIZED';
 end if;
 if coalesce(v_auth.safeguards->>'consent_protocol_ref','')<>btrim(p_protocol_ref) then
  raise exception using errcode='22023',message='CONSENT_PROTOCOL_REFERENCE_MISMATCH';
 end if;
 select * into v_study from public.research_studies
 where id=p_study_id and vdc_id=p_vdc_id and status='approved';
 if not found then raise exception using errcode='42501',message='RESEARCH_STUDY_NOT_APPROVED'; end if;
 if exists(select 1 from public.research_participant_consents
   where vdc_id=p_vdc_id and study_id=p_study_id and participant_ref=upper(btrim(p_participant_ref))) then
  raise exception using errcode='23505',message='PARTICIPANT_CONSENT_REFERENCE_ALREADY_EXISTS';
 end if;
 insert into public.research_participant_consents(
  vdc_id,study_id,fieldwork_authorization_id,participant_ref,
  consent_protocol_ref,consent_version,consent_decision,consent_method,recorded_by
 ) values (
  p_vdc_id,p_study_id,p_authorization_id,upper(btrim(p_participant_ref)),
  btrim(p_protocol_ref),btrim(p_consent_version),p_decision,p_method,v_actor
 ) returning id into v_id;
 insert into public.research_participant_consent_events(
  vdc_id,consent_id,actor_user_id,event_type,event_data
 ) values (
  p_vdc_id,v_id,v_actor,case when p_decision='agreed' then 'consent_agreed' else 'consent_declined' end,
  jsonb_build_object('protocol_ref',btrim(p_protocol_ref),'consent_version',btrim(p_consent_version),'method',p_method)
 );
 return v_id;
end;$function$;

create or replace function public.research_withdraw_participant_consent(
 p_vdc_id uuid,p_consent_id uuid,p_scope text,p_channel text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_consent public.research_participant_consents%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_consent',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_WITHDRAWAL_NOT_AUTHORISED';
 end if;
 if p_scope not in ('future_collection_only','future_and_existing_data_review')
  or p_channel not in ('participant','guardian','authorized_representative') then
  raise exception using errcode='22023',message='RESEARCH_WITHDRAWAL_INPUT_INVALID';
 end if;
 select * into v_consent from public.research_participant_consents
 where id=p_consent_id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='42501',message='RESEARCH_CONSENT_NOT_FOUND'; end if;
 if v_consent.consent_decision<>'agreed' or v_consent.withdrawn_at is not null then
  raise exception using errcode='22023',message='RESEARCH_CONSENT_NOT_ACTIVE';
 end if;
 update public.research_participant_consents
 set withdrawn_at=now(),withdrawal_scope=p_scope,withdrawal_channel=p_channel,updated_at=now()
 where id=p_consent_id and vdc_id=p_vdc_id;
 insert into public.research_participant_consent_events(
  vdc_id,consent_id,actor_user_id,event_type,event_data
 ) values (
  p_vdc_id,p_consent_id,v_actor,'withdrawal_recorded',
  jsonb_build_object('scope',p_scope,'channel',p_channel)
 );
 return p_consent_id;
end;$function$;

revoke all on function public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text) from public,anon,authenticated;
revoke all on function public.research_withdraw_participant_consent(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text) to authenticated;
grant execute on function public.research_withdraw_participant_consent(uuid,uuid,text,text) to authenticated;

commit;

````

## 20261209083904 — 202612090006_research_enumerator_assignment_controls.sql

Source: hosted preview project migration ledger. Stored statement payload; character count: 16424.

````sql
-- Enumerator assignment, eligibility, suspension and revocation controls.
begin;

insert into public.permissions(permission_code,permission_name,description)
values ('manage_research_enumerator_assignments','Manage Research Enumerator Assignments',
 'Assign, verify eligibility, suspend, reinstate and revoke enumerators for authorized research fieldwork.')
on conflict(permission_code) do nothing;

insert into public.role_permissions(role_id,permission_id)
select r.id,p.id from public.roles r cross join public.permissions p
where r.role_code='secretary_general'
 and p.permission_code='manage_research_enumerator_assignments'
on conflict do nothing;

create table if not exists public.research_enumerator_assignments (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 fieldwork_authorization_id uuid not null,
 enumerator_user_id uuid not null references auth.users(id),
 assigned_by uuid not null references auth.users(id),
 assignment_start date not null,
 assignment_end date not null,
 training_evidence_ref text not null,
 safeguarding_check_ref text not null,
 status text not null default 'active' check(status in ('active','suspended','revoked')),
 status_reason text,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(id,vdc_id),
 unique(vdc_id,fieldwork_authorization_id,enumerator_user_id),
 foreign key(study_id,vdc_id) references public.research_studies(id,vdc_id),
 foreign key(fieldwork_authorization_id,vdc_id) references public.research_fieldwork_authorizations(id,vdc_id),
 check(assignment_end>=assignment_start),
 check(length(btrim(training_evidence_ref)) between 3 and 160),
 check(length(btrim(safeguarding_check_ref)) between 3 and 160)
);

create table if not exists public.research_enumerator_assignment_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 assignment_id uuid not null,
 actor_user_id uuid not null references auth.users(id),
 event_type text not null check(event_type in ('assigned','suspended','reinstated','revoked')),
 event_data jsonb not null default '{}'::jsonb,
 occurred_at timestamptz not null default now(),
 foreign key(assignment_id,vdc_id) references public.research_enumerator_assignments(id,vdc_id) on delete restrict
);

drop policy if exists research_participant_consents_read on public.research_participant_consents;
create policy research_participant_consents_read on public.research_participant_consents
 for select to authenticated using (
  public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or exists(select 1 from public.research_enumerator_assignments a
   where a.vdc_id=research_participant_consents.vdc_id
    and a.study_id=research_participant_consents.study_id
    and a.fieldwork_authorization_id=research_participant_consents.fieldwork_authorization_id
    and a.enumerator_user_id=auth.uid() and a.status='active')
 );
drop policy if exists research_participant_consent_events_read on public.research_participant_consent_events;
create policy research_participant_consent_events_read on public.research_participant_consent_events
 for select to authenticated using (
  public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or exists(select 1 from public.research_participant_consents c
   join public.research_enumerator_assignments a
    on a.vdc_id=c.vdc_id and a.study_id=c.study_id
    and a.fieldwork_authorization_id=c.fieldwork_authorization_id
   where c.id=research_participant_consent_events.consent_id
    and c.vdc_id=research_participant_consent_events.vdc_id
    and a.enumerator_user_id=auth.uid() and a.status='active')
 );

alter table public.research_enumerator_assignments enable row level security;
alter table public.research_enumerator_assignment_events enable row level security;

drop policy if exists research_enumerator_assignments_read on public.research_enumerator_assignments;
create policy research_enumerator_assignments_read on public.research_enumerator_assignments
 for select to authenticated using (
  public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or enumerator_user_id=auth.uid()
 );
drop policy if exists research_enumerator_assignment_events_read on public.research_enumerator_assignment_events;
create policy research_enumerator_assignment_events_read on public.research_enumerator_assignment_events
 for select to authenticated using (
  public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or exists(select 1 from public.research_enumerator_assignments a
    where a.id=research_enumerator_assignment_events.assignment_id and a.vdc_id=research_enumerator_assignment_events.vdc_id and a.enumerator_user_id=auth.uid())
 );

revoke all on public.research_enumerator_assignments,public.research_enumerator_assignment_events from public,anon,authenticated;
grant select on public.research_enumerator_assignments,public.research_enumerator_assignment_events to authenticated;

create or replace function public.research_enumerator_assignment_event_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_ENUMERATOR_ASSIGNMENT_HISTORY_IS_APPEND_ONLY';
end;$function$;
revoke all on function public.research_enumerator_assignment_event_immutable() from public,anon,authenticated;
drop trigger if exists research_enumerator_assignment_events_immutable on public.research_enumerator_assignment_events;
create trigger research_enumerator_assignment_events_immutable
before update or delete on public.research_enumerator_assignment_events
for each row execute function public.research_enumerator_assignment_event_immutable();

create or replace function public.research_manage_enumerator_assignment(
 p_vdc_id uuid,p_study_id uuid,p_authorization_id uuid,p_enumerator_user_id uuid,
 p_start date,p_end date,p_training_ref text,p_safeguarding_ref text,
 p_action text,p_reason text default null
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_auth public.research_fieldwork_authorizations%rowtype;
 v_member public.members%rowtype;
 v_assignment public.research_enumerator_assignments%rowtype;
 v_id uuid;
 v_event text;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_enumerator_assignments',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_ENUMERATOR_ASSIGNMENT_NOT_AUTHORISED';
 end if;
 if p_action is null or p_action not in ('assign','suspend','reinstate','revoke') then
  raise exception using errcode='22023',message='RESEARCH_ENUMERATOR_ACTION_INVALID';
 end if;
 if p_action='assign' then
  if p_enumerator_user_id is null or p_start is null or p_end is null or p_end<p_start
   or length(btrim(coalesce(p_training_ref,''))) not between 3 and 160
   or length(btrim(coalesce(p_safeguarding_ref,''))) not between 3 and 160 then
   raise exception using errcode='22023',message='RESEARCH_ENUMERATOR_ELIGIBILITY_EVIDENCE_REQUIRED';
  end if;
  select * into v_auth from public.research_fieldwork_authorizations
  where id=p_authorization_id and vdc_id=p_vdc_id and study_id=p_study_id
   and status='authorized' and current_date between fieldwork_start and fieldwork_end
   and p_start>=fieldwork_start and p_end<=fieldwork_end for update;
  if not found then raise exception using errcode='42501',message='RESEARCH_FIELDWORK_NOT_CURRENTLY_AUTHORIZED'; end if;
  select m.* into v_member from public.user_accounts ua
  join public.members m on m.id=ua.member_id
  where ua.id=p_enumerator_user_id and ua.account_status='active'
   and m.user_id=ua.id and m.status='approved' and m.vdc_id=p_vdc_id;
  if not found then raise exception using errcode='42501',message='ENUMERATOR_MUST_HAVE_ACTIVE_APPROVED_VDC_MEMBERSHIP'; end if;
  insert into public.research_enumerator_assignments(
   vdc_id,study_id,fieldwork_authorization_id,enumerator_user_id,assigned_by,
   assignment_start,assignment_end,training_evidence_ref,safeguarding_check_ref,status
  ) values(
   p_vdc_id,p_study_id,p_authorization_id,p_enumerator_user_id,v_actor,
   p_start,p_end,btrim(p_training_ref),btrim(p_safeguarding_ref),'active'
  ) returning id into v_id;
  v_event:='assigned';
 else
  select * into v_assignment from public.research_enumerator_assignments
  where id=p_authorization_id and vdc_id=p_vdc_id and study_id=p_study_id for update;
  if not found then raise exception using errcode='22023',message='RESEARCH_ENUMERATOR_ASSIGNMENT_NOT_FOUND'; end if;
  if p_action in ('suspend','revoke') and length(btrim(coalesce(p_reason,''))) not between 5 and 2000 then
   raise exception using errcode='22023',message='ENUMERATOR_STATUS_REASON_REQUIRED';
  end if;
  if (p_action='suspend' and v_assignment.status<>'active')
   or (p_action='reinstate' and v_assignment.status<>'suspended')
   or (p_action='revoke' and v_assignment.status='revoked') then
   raise exception using errcode='22023',message='ENUMERATOR_ASSIGNMENT_STATUS_TRANSITION_INVALID';
  end if;
  if p_action='reinstate' then
   select * into v_auth from public.research_fieldwork_authorizations
   where id=v_assignment.fieldwork_authorization_id and vdc_id=p_vdc_id
    and status='authorized' and current_date between fieldwork_start and fieldwork_end;
   if not found or current_date not between v_assignment.assignment_start and v_assignment.assignment_end then
    raise exception using errcode='42501',message='FIELDWORK_OR_ASSIGNMENT_NOT_CURRENTLY_VALID';
   end if;
  end if;
  update public.research_enumerator_assignments
  set status=case p_action when 'suspend' then 'suspended' when 'revoke' then 'revoked' else 'active' end,
   status_reason=case when p_action='reinstate' then null else nullif(btrim(p_reason),'') end,
   updated_at=now()
  where id=v_assignment.id and vdc_id=p_vdc_id returning id into v_id;
  v_event:=case p_action when 'suspend' then 'suspended' when 'revoke' then 'revoked' else 'reinstated' end;
 end if;
 insert into public.research_enumerator_assignment_events(vdc_id,assignment_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_id,v_actor,v_event,jsonb_build_object('reason',nullif(btrim(coalesce(p_reason,'')),'')));
 return v_id;
end;$function$;

create or replace function public.research_record_participant_consent(
 p_vdc_id uuid,p_study_id uuid,p_authorization_id uuid,p_participant_ref text,
 p_protocol_ref text,p_consent_version text,p_decision text,p_method text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_auth public.research_fieldwork_authorizations%rowtype;
 v_id uuid;
begin
 if v_actor is null or p_participant_ref is null or p_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
  or p_protocol_ref is null or length(btrim(p_protocol_ref)) not between 3 and 160
  or p_consent_version is null or length(btrim(p_consent_version)) not between 1 and 40
  or p_decision not in ('agreed','declined')
  or p_method not in ('written','verbal','accessible_format') then
  raise exception using errcode='22023',message='RESEARCH_CONSENT_INPUT_INVALID';
 end if;
 select * into v_auth from public.research_fieldwork_authorizations
 where id=p_authorization_id and vdc_id=p_vdc_id and study_id=p_study_id
  and status='authorized' and current_date between fieldwork_start and fieldwork_end
 for update;
 if not found then raise exception using errcode='42501',message='RESEARCH_FIELDWORK_NOT_CURRENTLY_AUTHORIZED'; end if;
 if coalesce(v_auth.safeguards->>'consent_protocol_ref','')<>btrim(p_protocol_ref) then
  raise exception using errcode='22023',message='CONSENT_PROTOCOL_REFERENCE_MISMATCH';
 end if;
 if not exists(select 1 from public.research_enumerator_assignments a
  where a.vdc_id=p_vdc_id and a.study_id=p_study_id and a.fieldwork_authorization_id=p_authorization_id
   and a.enumerator_user_id=v_actor and a.status='active'
   and current_date between a.assignment_start and a.assignment_end) then
  raise exception using errcode='42501',message='ENUMERATOR_NOT_CURRENTLY_ASSIGNED_TO_THIS_FIELDWORK';
 end if;
 if not exists(select 1 from public.research_studies s
  where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='approved') then
  raise exception using errcode='42501',message='RESEARCH_STUDY_NOT_APPROVED';
 end if;
 if exists(select 1 from public.research_participant_consents
  where vdc_id=p_vdc_id and study_id=p_study_id and participant_ref=upper(btrim(p_participant_ref))) then
  raise exception using errcode='23505',message='PARTICIPANT_CONSENT_REFERENCE_ALREADY_EXISTS';
 end if;
 insert into public.research_participant_consents(
  vdc_id,study_id,fieldwork_authorization_id,participant_ref,consent_protocol_ref,
  consent_version,consent_decision,consent_method,recorded_by
 ) values(
  p_vdc_id,p_study_id,p_authorization_id,upper(btrim(p_participant_ref)),btrim(p_protocol_ref),
  btrim(p_consent_version),p_decision,p_method,v_actor
 ) returning id into v_id;
 insert into public.research_participant_consent_events(vdc_id,consent_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_id,v_actor,case when p_decision='agreed' then 'consent_agreed' else 'consent_declined' end,
  jsonb_build_object('protocol_ref',btrim(p_protocol_ref),'consent_version',btrim(p_consent_version),'method',p_method));
 return v_id;
end;$function$;

create or replace function public.research_withdraw_participant_consent(
 p_vdc_id uuid,p_consent_id uuid,p_scope text,p_channel text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_consent public.research_participant_consents%rowtype;
begin
 if v_actor is null or not (
  public.has_vdc_permission('manage_research_enumerator_assignments',p_vdc_id)
  or exists(select 1 from public.research_enumerator_assignments a
   join public.research_participant_consents c on c.fieldwork_authorization_id=a.fieldwork_authorization_id
    and c.study_id=a.study_id and c.vdc_id=a.vdc_id
   where c.id=p_consent_id and c.vdc_id=p_vdc_id and a.enumerator_user_id=v_actor and a.status='active')
 ) then raise exception using errcode='42501',message='RESEARCH_WITHDRAWAL_NOT_AUTHORISED'; end if;
 if p_scope not in ('future_collection_only','future_and_existing_data_review')
  or p_channel not in ('participant','guardian','authorized_representative') then
  raise exception using errcode='22023',message='RESEARCH_WITHDRAWAL_INPUT_INVALID';
 end if;
 select * into v_consent from public.research_participant_consents
 where id=p_consent_id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='42501',message='RESEARCH_CONSENT_NOT_FOUND'; end if;
 if v_consent.consent_decision<>'agreed' or v_consent.withdrawn_at is not null then
  raise exception using errcode='22023',message='RESEARCH_CONSENT_NOT_ACTIVE'; end if;
 update public.research_participant_consents
 set withdrawn_at=now(),withdrawal_scope=p_scope,withdrawal_channel=p_channel,updated_at=now()
 where id=p_consent_id and vdc_id=p_vdc_id;
 insert into public.research_participant_consent_events(vdc_id,consent_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_consent_id,v_actor,'withdrawal_recorded',jsonb_build_object('scope',p_scope,'channel',p_channel));
 return p_consent_id;
end;$function$;

revoke all on function public.research_manage_enumerator_assignment(uuid,uuid,uuid,uuid,date,date,text,text,text,text) from public,anon,authenticated;
grant execute on function public.research_manage_enumerator_assignment(uuid,uuid,uuid,uuid,date,date,text,text,text,text) to authenticated;
revoke all on function public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text) from public,anon,authenticated;
grant execute on function public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text) to authenticated;
revoke all on function public.research_withdraw_participant_consent(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_withdraw_participant_consent(uuid,uuid,text,text) to authenticated;

commit;

````

## 20261209085146 — 202612090007_research_assigned_fieldwork_read_scope.sql

Source: hosted preview project migration ledger. Stored statement payload; character count: 1743.

````sql
-- Permit active assigned enumerators to read only the fieldwork authorization
-- and safeguards needed for their own approved consent workflow.
begin;

drop policy if exists research_fieldwork_authorizations_read on public.research_fieldwork_authorizations;
create policy research_fieldwork_authorizations_read on public.research_fieldwork_authorizations
for select to authenticated using (
 public.has_vdc_permission('request_research_fieldwork',vdc_id)
 or public.has_vdc_permission('authorize_research_fieldwork',vdc_id)
 or public.has_vdc_permission('audit_research_history',vdc_id)
 or exists(select 1 from public.research_enumerator_assignments a
  where a.vdc_id=research_fieldwork_authorizations.vdc_id
   and a.fieldwork_authorization_id=research_fieldwork_authorizations.id
   and a.enumerator_user_id=auth.uid() and a.status='active'
   and current_date between a.assignment_start and a.assignment_end)
);

drop policy if exists research_fieldwork_authorization_events_read on public.research_fieldwork_authorization_events;
create policy research_fieldwork_authorization_events_read on public.research_fieldwork_authorization_events
for select to authenticated using (
 public.has_vdc_permission('request_research_fieldwork',vdc_id)
 or public.has_vdc_permission('authorize_research_fieldwork',vdc_id)
 or public.has_vdc_permission('audit_research_history',vdc_id)
 or exists(select 1 from public.research_enumerator_assignments a
  where a.vdc_id=research_fieldwork_authorization_events.vdc_id
   and a.fieldwork_authorization_id=research_fieldwork_authorization_events.authorization_id
   and a.enumerator_user_id=auth.uid() and a.status='active'
   and current_date between a.assignment_start and a.assignment_end)
);

commit;

````

## 20261209090349 — 202612090008_research_instrument_registry_approval.sql

Source: hosted preview project migration ledger. Stored statement payload; character count: 11607.

````sql
-- Versioned questionnaire/instrument registry with independent Chairperson approval.
-- This migration does NOT enable respondent response submission.
begin;

insert into public.permissions(permission_code,permission_name,description)
values
 ('manage_research_instruments','Manage Research Instruments','Create and version questionnaire instruments for approved VDC studies.'),
 ('approve_research_instruments','Approve Research Instruments','Independently approve questionnaire instruments before any field use.')
on conflict(permission_code) do nothing;

insert into public.role_permissions(role_id,permission_id)
select r.id,p.id from public.roles r cross join public.permissions p
where (r.role_code='secretary_general' and p.permission_code='manage_research_instruments')
   or (r.role_code='chairperson' and p.permission_code='approve_research_instruments')
on conflict do nothing;

create table if not exists public.research_instruments (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 instrument_code text not null,
 instrument_version text not null,
 title text not null,
 purpose text not null,
 question_schema jsonb not null,
 status text not null default 'draft' check(status in ('draft','submitted','approved','rejected','retired')),
 created_by uuid not null references auth.users(id),
 approved_by uuid references auth.users(id),
 approved_at timestamptz,
 approval_note text,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(id,vdc_id),
 unique(vdc_id,study_id,instrument_code,instrument_version),
 foreign key(study_id,vdc_id) references public.research_studies(id,vdc_id) on delete restrict,
 check(instrument_code ~ '^[A-Z0-9][A-Z0-9_-]{2,39}$'),
 check(length(btrim(instrument_version)) between 1 and 40),
 check(length(btrim(title)) between 3 and 160),
 check(length(btrim(purpose)) between 10 and 2000),
 check(jsonb_typeof(question_schema)='array' and jsonb_array_length(question_schema) between 1 and 100),
 check((status='approved' and approved_by is not null and approved_at is not null)
    or status<>'approved')
);

create table if not exists public.research_instrument_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 instrument_id uuid not null,
 actor_user_id uuid not null references auth.users(id),
 event_type text not null check(event_type in ('instrument_created','instrument_submitted','instrument_approved','instrument_rejected','instrument_retired')),
 event_data jsonb not null default '{}'::jsonb check(jsonb_typeof(event_data)='object'),
 occurred_at timestamptz not null default now(),
 foreign key(instrument_id,vdc_id) references public.research_instruments(id,vdc_id) on delete restrict
);

create index if not exists research_instruments_study_idx on public.research_instruments(vdc_id,study_id,status);
create index if not exists research_instrument_events_idx on public.research_instrument_events(vdc_id,instrument_id,occurred_at desc);

alter table public.research_instruments enable row level security;
alter table public.research_instrument_events enable row level security;
drop policy if exists research_instruments_read on public.research_instruments;
create policy research_instruments_read on public.research_instruments
 for select to authenticated using (
  public.has_vdc_permission('manage_research_instruments',vdc_id)
  or public.has_vdc_permission('approve_research_instruments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
drop policy if exists research_instrument_events_read on public.research_instrument_events;
create policy research_instrument_events_read on public.research_instrument_events
 for select to authenticated using (
  public.has_vdc_permission('manage_research_instruments',vdc_id)
  or public.has_vdc_permission('approve_research_instruments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
revoke all on public.research_instruments,public.research_instrument_events from public,anon,authenticated;
grant select on public.research_instruments,public.research_instrument_events to authenticated;

create or replace function public.research_instrument_event_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_INSTRUMENT_HISTORY_IS_APPEND_ONLY';
end;$function$;
revoke all on function public.research_instrument_event_immutable() from public,anon,authenticated;
drop trigger if exists research_instrument_events_immutable on public.research_instrument_events;
create trigger research_instrument_events_immutable
before update or delete on public.research_instrument_events
for each row execute function public.research_instrument_event_immutable();

create or replace function public.research_validate_question_schema(p_schema jsonb)
returns boolean language plpgsql immutable set search_path=''
as $function$
declare q jsonb; qid text; qtype text; seen text[]:='{}'; opts jsonb;
begin
 if p_schema is null or jsonb_typeof(p_schema)<>'array'
  or jsonb_array_length(p_schema) not between 1 and 100 then return false; end if;
 for q in select value from jsonb_array_elements(p_schema) loop
  if jsonb_typeof(q)<>'object' then return false; end if;
  qid:=q->>'id'; qtype:=q->>'type';
  if qid is null or qid !~ '^[a-z][a-z0-9_]{1,39}$' or qid=any(seen) then return false; end if;
  if qtype not in ('text','integer','decimal','boolean','single_choice','multi_choice','date') then return false; end if;
  if jsonb_typeof(q->'required')<>'boolean' then return false; end if;
  if qtype in ('single_choice','multi_choice') then
   opts:=q->'options';
   if jsonb_typeof(opts)<>'array' or jsonb_array_length(opts) not between 2 and 30 then return false; end if;
   if exists(select 1 from jsonb_array_elements(opts) o where jsonb_typeof(o)<>'string' or length(btrim(o#>>'{}')) not between 1 and 100) then return false; end if;
  end if;
  seen:=array_append(seen,qid);
 end loop;
 return true;
exception when others then return false;
end;$function$;
revoke all on function public.research_validate_question_schema(jsonb) from public,anon,authenticated;

create or replace function public.research_create_instrument(
 p_vdc_id uuid,p_study_id uuid,p_code text,p_version text,p_title text,p_purpose text,p_question_schema jsonb
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_instruments',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_INSTRUMENT_MANAGEMENT_NOT_AUTHORISED'; end if;
 if p_code is null or p_code !~ '^[A-Z0-9][A-Z0-9_-]{2,39}$'
  or p_version is null or length(btrim(p_version)) not between 1 and 40
  or p_title is null or length(btrim(p_title)) not between 3 and 160
  or p_purpose is null or length(btrim(p_purpose)) not between 10 and 2000
  or not public.research_validate_question_schema(p_question_schema) then
  raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_DEFINITION_INVALID'; end if;
 if not exists(select 1 from public.research_studies s where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='approved') then
  raise exception using errcode='42501',message='RESEARCH_STUDY_NOT_APPROVED'; end if;
 insert into public.research_instruments(vdc_id,study_id,instrument_code,instrument_version,title,purpose,question_schema,created_by)
 values(p_vdc_id,p_study_id,p_code,btrim(p_version),btrim(p_title),btrim(p_purpose),p_question_schema,v_actor)
 returning id into v_id;
 insert into public.research_instrument_events(vdc_id,instrument_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_id,v_actor,'instrument_created',jsonb_build_object('code',p_code,'version',btrim(p_version),'question_count',jsonb_array_length(p_question_schema)));
 return v_id;
end;$function$;

create or replace function public.research_submit_instrument(p_vdc_id uuid,p_instrument_id uuid)
returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_item public.research_instruments%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_instruments',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_INSTRUMENT_MANAGEMENT_NOT_AUTHORISED'; end if;
 select * into v_item from public.research_instruments where id=p_instrument_id and vdc_id=p_vdc_id for update;
 if not found or v_item.status<>'draft' then raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_NOT_DRAFT'; end if;
 update public.research_instruments set status='submitted',updated_at=now() where id=p_instrument_id and vdc_id=p_vdc_id;
 insert into public.research_instrument_events(vdc_id,instrument_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_instrument_id,v_actor,'instrument_submitted','{}'::jsonb);
 return p_instrument_id;
end;$function$;

create or replace function public.research_decide_instrument(p_vdc_id uuid,p_instrument_id uuid,p_decision text,p_note text default null)
returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_item public.research_instruments%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('approve_research_instruments',p_vdc_id)
  or public.has_vdc_permission('manage_research_instruments',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_INSTRUMENT_APPROVAL_NOT_AUTHORISED_OR_ROLE_CONFLICT'; end if;
 if p_decision is null or p_decision not in ('approve','reject') or (p_decision='reject' and length(btrim(coalesce(p_note,''))) not between 5 and 2000)
  or (p_decision='approve' and p_note is not null and length(p_note)>2000) then
  raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_DECISION_INVALID'; end if;
 select * into v_item from public.research_instruments where id=p_instrument_id and vdc_id=p_vdc_id for update;
 if not found or v_item.status<>'submitted' or v_item.created_by=v_actor then
  raise exception using errcode='42501',message='INDEPENDENT_INSTRUMENT_APPROVAL_REQUIRED'; end if;
 update public.research_instruments set status=case p_decision when 'approve' then 'approved' else 'rejected' end,
  approved_by=case when p_decision='approve' then v_actor else null end,
  approved_at=case when p_decision='approve' then now() else null end,
  approval_note=nullif(btrim(coalesce(p_note,'')),''),updated_at=now()
 where id=p_instrument_id and vdc_id=p_vdc_id;
 insert into public.research_instrument_events(vdc_id,instrument_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_instrument_id,v_actor,case p_decision when 'approve' then 'instrument_approved' else 'instrument_rejected' end,
  jsonb_build_object('note',nullif(btrim(coalesce(p_note,'')),'')));
 return p_instrument_id;
end;$function$;

revoke all on function public.research_create_instrument(uuid,uuid,text,text,text,text,jsonb) from public,anon,authenticated;
revoke all on function public.research_submit_instrument(uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_decide_instrument(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_create_instrument(uuid,uuid,text,text,text,text,jsonb) to authenticated;
grant execute on function public.research_submit_instrument(uuid,uuid) to authenticated;
grant execute on function public.research_decide_instrument(uuid,uuid,text,text) to authenticated;

commit;

````

## 20261209091838 — research_instrument_question_labels

Source: hosted preview project migration ledger. Stored statement payload; character count: 1681.

````sql
-- Add clear human-readable wording to each question in a versioned instrument.
-- Follow-on migration: migration 008 is already deployed.
begin;
create or replace function public.research_validate_question_schema(p_schema jsonb)
returns boolean language plpgsql immutable set search_path=''
as $function$
declare q jsonb; qid text; qtype text; seen text[]:='{}'; opts jsonb; qlabel text;
begin
 if p_schema is null or jsonb_typeof(p_schema)<>'array'
  or jsonb_array_length(p_schema) not between 1 and 100 then return false; end if;
 for q in select value from jsonb_array_elements(p_schema) loop
  if jsonb_typeof(q)<>'object' then return false; end if;
  qid:=q->>'id'; qtype:=q->>'type'; qlabel:=q->>'label';
  if qid is null or qid !~ '^[a-z][a-z0-9_]{1,39}$' or qid=any(seen) then return false; end if;
  if qlabel is null or length(btrim(qlabel)) not between 3 and 300 then return false; end if;
  if qtype not in ('text','integer','decimal','boolean','single_choice','multi_choice','date') then return false; end if;
  if jsonb_typeof(q->'required')<>'boolean' then return false; end if;
  if qtype in ('single_choice','multi_choice') then
   opts:=q->'options';
   if jsonb_typeof(opts)<>'array' or jsonb_array_length(opts) not between 2 and 30 then return false; end if;
   if exists(select 1 from jsonb_array_elements(opts) o where jsonb_typeof(o)<>'string' or length(btrim(o#>>'{}')) not between 1 and 100) then return false; end if;
  end if;
  seen:=array_append(seen,qid);
 end loop;
 return true;
exception when others then return false;
end;$function$;
revoke all on function public.research_validate_question_schema(jsonb) from public,anon,authenticated;
commit;

````

## 20261209164251 — research_governance_admin_record_hardening

Source: hosted preview project migration ledger. Stored statement payload; character count: 6066.

````sql
-- Add a bounded Secretary General administrative decision record path.
-- Harden governance audit linkage and append-only history. No collective
-- resolution, questionnaire approval, or fieldwork authorisation is granted.
begin;

alter table public.research_governance_decisions
  add column if not exists decision_class text not null default 'collective',
  add column if not exists authority_basis text,
  add column if not exists decision_scope text,
  add column if not exists recorded_by uuid references auth.users(id) on delete restrict,
  add column if not exists recorded_at timestamptz;

alter table public.research_governance_decisions
  drop constraint if exists research_governance_decisions_status_check;
alter table public.research_governance_decisions
  add constraint research_governance_decisions_status_check
  check (status in ('draft','submitted','endorsed','rejected','superseded','recorded'));

alter table public.research_governance_decisions
  drop constraint if exists research_governance_decisions_decision_class_check;
alter table public.research_governance_decisions
  add constraint research_governance_decisions_decision_class_check
  check (decision_class in ('administrative','collective'));

alter table public.research_governance_decisions
  drop constraint if exists research_governance_decisions_recorded_state_check;
alter table public.research_governance_decisions
  add constraint research_governance_decisions_recorded_state_check
  check (
    (status <> 'recorded')
    or (
      decision_class = 'administrative'
      and recorded_by is not null
      and recorded_at is not null
      and length(btrim(coalesce(authority_basis,''))) between 10 and 2000
      and length(btrim(coalesce(decision_scope,''))) between 5 and 2000
    )
  );

create unique index if not exists research_governance_decisions_id_vdc_uidx
  on public.research_governance_decisions(id,vdc_id);

alter table public.research_governance_events
  drop constraint if exists research_governance_events_decision_id_fkey;
alter table public.research_governance_events
  drop constraint if exists research_governance_events_decision_vdc_fkey;
alter table public.research_governance_events
  add constraint research_governance_events_decision_vdc_fkey
  foreign key (decision_id,vdc_id)
  references public.research_governance_decisions(id,vdc_id)
  on delete restrict;

alter table public.research_governance_events
  drop constraint if exists research_governance_events_event_type_check;
alter table public.research_governance_events
  add constraint research_governance_events_event_type_check
  check (event_type in ('created','updated','submitted','endorsed','rejected','superseded','administrative_recorded'));

create or replace function public.research_governance_reject_event_mutation()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  raise exception using errcode='55000',message='RESEARCH_GOVERNANCE_EVENT_LOG_IS_APPEND_ONLY';
end;
$function$;

revoke all on function public.research_governance_reject_event_mutation() from public,anon,authenticated;
drop trigger if exists research_governance_events_immutable on public.research_governance_events;
create trigger research_governance_events_immutable
before update or delete on public.research_governance_events
for each row execute function public.research_governance_reject_event_mutation();

create or replace function public.research_governance_record_admin_decision(
  p_vdc_id uuid,
  p_decision_code text,
  p_title text,
  p_decision_text text,
  p_authority_basis text,
  p_decision_scope text,
  p_rationale text default null,
  p_evidence jsonb default '[]'::jsonb,
  p_effective_from date default null,
  p_effective_until date default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := auth.uid();
  v_id uuid;
begin
  if v_actor is null
    or not public.has_vdc_permission('manage_research_governance',p_vdc_id) then
    raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_ADMIN_RECORD_NOT_AUTHORISED';
  end if;

  if p_decision_code is null or p_decision_code !~ '^[A-Z0-9][A-Z0-9_-]{1,39}$'
    or p_title is null or length(btrim(p_title)) not between 3 and 180
    or p_decision_text is null or length(btrim(p_decision_text)) not between 10 and 10000
    or p_authority_basis is null or length(btrim(p_authority_basis)) not between 10 and 2000
    or p_decision_scope is null or length(btrim(p_decision_scope)) not between 5 and 2000
    or coalesce(jsonb_typeof(p_evidence),'null') <> 'array'
    or (p_effective_from is not null and p_effective_until is not null and p_effective_until < p_effective_from) then
    raise exception using errcode='22023',message='RESEARCH_GOVERNANCE_ADMIN_RECORD_INPUT_INVALID';
  end if;

  insert into public.research_governance_decisions(
    vdc_id,decision_code,title,decision_text,rationale,evidence,
    status,decision_class,authority_basis,decision_scope,
    proposed_by,recorded_by,recorded_at,effective_from,effective_until
  )
  values(
    p_vdc_id,p_decision_code,btrim(p_title),btrim(p_decision_text),
    nullif(btrim(p_rationale),''),p_evidence,
    'recorded','administrative',btrim(p_authority_basis),btrim(p_decision_scope),
    v_actor,v_actor,now(),p_effective_from,p_effective_until
  )
  returning id into v_id;

  insert into public.research_governance_events(
    vdc_id,decision_id,actor_user_id,event_type,event_data
  )
  values(
    p_vdc_id,v_id,v_actor,'administrative_recorded',
    jsonb_build_object(
      'decision_code',p_decision_code,
      'authority_basis',btrim(p_authority_basis),
      'decision_scope',btrim(p_decision_scope)
    )
  );

  return v_id;
end;
$function$;

revoke all on function public.research_governance_record_admin_decision(
  uuid,text,text,text,text,text,text,jsonb,date,date
) from public,anon,authenticated;
grant execute on function public.research_governance_record_admin_decision(
  uuid,text,text,text,text,text,text,jsonb,date,date
) to authenticated;

commit;
````

## 20261209170333 — research_admin_authority_enforcement_202612090011

Source: hosted preview project migration ledger. Stored statement payload; character count: 13154.

````sql
-- VDC-scoped, independently approved authority for administrative research records.
-- Free-text authority_basis is no longer sufficient. This migration does not
-- authorise collective resolutions, questionnaire approval, or fieldwork.
begin;

create table if not exists public.research_governance_authorities (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  action_code text not null check (action_code = 'record_research_admin_decision'),
  granted_by uuid not null references auth.users(id) on delete restrict,
  delegated_to uuid not null references auth.users(id) on delete restrict,
  authority_reference text not null check (length(btrim(authority_reference)) between 3 and 200),
  authority_basis text not null check (length(btrim(authority_basis)) between 10 and 2000),
  decision_scope text not null check (length(btrim(decision_scope)) between 5 and 2000),
  starts_on date not null,
  ends_on date not null,
  status text not null default 'pending_approval'
    check (status in ('pending_approval','active','rejected','revoked','expired')),
  approved_by uuid references auth.users(id) on delete restrict,
  approved_at timestamptz,
  rejection_reason text,
  revoked_by uuid references auth.users(id) on delete restrict,
  revoked_at timestamptz,
  revocation_reason text,
  created_at timestamptz not null default now(),
  check (delegated_to <> granted_by),
  check (ends_on >= starts_on),
  check ((status <> 'active') or (approved_by is not null and approved_at is not null)),
  check ((status <> 'revoked') or (revoked_by is not null and revoked_at is not null))
);

create index if not exists research_governance_authorities_active_idx
on public.research_governance_authorities(vdc_id,delegated_to,action_code,status,starts_on,ends_on);

alter table public.research_governance_authorities enable row level security;
drop policy if exists research_governance_authorities_read on public.research_governance_authorities;
create policy research_governance_authorities_read on public.research_governance_authorities
for select to authenticated using (
  public.has_vdc_permission('manage_delegations',vdc_id)
  or public.has_vdc_permission('manage_research_governance',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);

create table if not exists public.research_governance_authority_events (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  authority_id uuid not null references public.research_governance_authorities(id) on delete restrict,
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  event_type text not null check(event_type in ('proposed','approved','rejected','revoked')),
  event_data jsonb not null default '{}'::jsonb check(jsonb_typeof(event_data)='object'),
  occurred_at timestamptz not null default now()
);
create unique index if not exists research_governance_authorities_id_vdc_uidx
on public.research_governance_authorities(id,vdc_id);
alter table public.research_governance_authority_events
  drop constraint if exists research_governance_authority_events_authority_id_fkey;
alter table public.research_governance_authority_events
  add constraint research_governance_authority_events_authority_vdc_fkey
  foreign key(authority_id,vdc_id)
  references public.research_governance_authorities(id,vdc_id) on delete restrict;

alter table public.research_governance_authority_events enable row level security;
create policy research_governance_authority_events_read on public.research_governance_authority_events
for select to authenticated using (
  public.has_vdc_permission('manage_delegations',vdc_id)
  or public.has_vdc_permission('manage_research_governance',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);

create or replace function public.research_governance_authority_event_immutable()
returns trigger language plpgsql set search_path=''
as $$ begin
 raise exception using errcode='55000',message='RESEARCH_GOVERNANCE_AUTHORITY_EVENTS_APPEND_ONLY';
end; $$;
create trigger research_governance_authority_events_immutable
before update or delete on public.research_governance_authority_events
for each row execute function public.research_governance_authority_event_immutable();

create or replace function public.research_governance_authority_propose(
 p_vdc_id uuid,p_delegated_to uuid,p_authority_reference text,p_authority_basis text,
 p_decision_scope text,p_starts_on date,p_ends_on date
) returns uuid language plpgsql security definer set search_path=''
as $$
declare a uuid:=auth.uid(); id_out uuid;
begin
 if a is null or not public.has_vdc_permission('manage_delegations',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_AUTHORITY_PROPOSAL_NOT_AUTHORISED';
 end if;
 if p_delegated_to is null or p_delegated_to=a
  or length(btrim(coalesce(p_authority_reference,''))) not between 3 and 200
  or length(btrim(coalesce(p_authority_basis,''))) not between 10 and 2000
  or length(btrim(coalesce(p_decision_scope,''))) not between 5 and 2000
  or p_starts_on is null or p_ends_on is null or p_ends_on<p_starts_on then
  raise exception using errcode='22023',message='RESEARCH_AUTHORITY_INPUT_INVALID';
 end if;
 insert into public.research_governance_authorities(
  vdc_id,action_code,granted_by,delegated_to,authority_reference,authority_basis,
  decision_scope,starts_on,ends_on
 ) values(p_vdc_id,'record_research_admin_decision',a,p_delegated_to,
  btrim(p_authority_reference),btrim(p_authority_basis),btrim(p_decision_scope),p_starts_on,p_ends_on)
 returning id into id_out;
 insert into public.research_governance_authority_events(vdc_id,authority_id,actor_user_id,event_type)
 values(p_vdc_id,id_out,a,'proposed');
 return id_out;
end; $$;

create or replace function public.research_governance_authority_decide(
 p_vdc_id uuid,p_authority_id uuid,p_approve boolean,p_reason text default null
) returns uuid language plpgsql security definer set search_path=''
as $$
declare a uuid:=auth.uid(); proposer uuid; delegate uuid; state text;
begin
 if a is null or not public.has_vdc_permission('manage_delegations',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_AUTHORITY_DECISION_NOT_AUTHORISED';
 end if;
 select granted_by,delegated_to,status into proposer,delegate,state
 from public.research_governance_authorities
 where id=p_authority_id and vdc_id=p_vdc_id for update;
 if not found or state<>'pending_approval' then
  raise exception using errcode='22023',message='RESEARCH_AUTHORITY_NOT_PENDING';
 end if;
 if a=proposer or a=delegate then
  raise exception using errcode='42501',message='RESEARCH_AUTHORITY_SEPARATION_OF_DUTIES_REQUIRED';
 end if;
 if not p_approve and length(btrim(coalesce(p_reason,'')))<5 then
  raise exception using errcode='22023',message='RESEARCH_AUTHORITY_REJECTION_REASON_REQUIRED';
 end if;
 update public.research_governance_authorities set
  status=case when p_approve then 'active' else 'rejected' end,
  approved_by=case when p_approve then a else null end,
  approved_at=case when p_approve then now() else null end,
  rejection_reason=case when p_approve then null else btrim(p_reason) end
 where id=p_authority_id and vdc_id=p_vdc_id;
 insert into public.research_governance_authority_events(vdc_id,authority_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_authority_id,a,case when p_approve then 'approved' else 'rejected' end,
  jsonb_build_object('reason',nullif(btrim(p_reason),'')));
 return p_authority_id;
end; $$;

create or replace function public.research_governance_authority_revoke(
 p_vdc_id uuid,p_authority_id uuid,p_reason text
) returns uuid language plpgsql security definer set search_path=''
as $$
declare a uuid:=auth.uid();
begin
 if a is null or not public.has_vdc_permission('manage_delegations',p_vdc_id)
  or length(btrim(coalesce(p_reason,'')))<5 then
  raise exception using errcode='42501',message='RESEARCH_AUTHORITY_REVOCATION_NOT_AUTHORISED';
 end if;
 update public.research_governance_authorities set status='revoked',revoked_by=a,
  revoked_at=now(),revocation_reason=btrim(p_reason)
 where id=p_authority_id and vdc_id=p_vdc_id and status='active';
 if not found then raise exception using errcode='22023',message='ACTIVE_RESEARCH_AUTHORITY_NOT_FOUND'; end if;
 insert into public.research_governance_authority_events(vdc_id,authority_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_authority_id,a,'revoked',jsonb_build_object('reason',btrim(p_reason)));
 return p_authority_id;
end; $$;

-- Disable the old free-text-only entry point. Clients must migrate to the
-- authority-id version; a cited string alone can never confer authority.
create or replace function public.research_governance_record_admin_decision(
 p_vdc_id uuid,p_decision_code text,p_title text,p_decision_text text,
 p_authority_basis text,p_decision_scope text,p_rationale text default null,
 p_evidence jsonb default '[]'::jsonb,p_effective_from date default null,p_effective_until date default null
) returns uuid language plpgsql security definer set search_path=''
as $$ begin
 raise exception using errcode='42501',message='RESEARCH_ADMIN_RECORD_REQUIRES_VERIFIED_AUTHORITY_ID';
end; $$;

create or replace function public.research_governance_record_admin_decision_v2(
 p_vdc_id uuid,p_authority_id uuid,p_decision_code text,p_title text,p_decision_text text,
 p_rationale text default null,p_evidence jsonb default '[]'::jsonb,
 p_effective_from date default null,p_effective_until date default null
) returns uuid language plpgsql security definer set search_path=''
as $$
declare a uuid:=auth.uid(); authority_row public.research_governance_authorities%rowtype; id_out uuid;
begin
 if a is null or not public.has_vdc_permission('manage_research_governance',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_ADMIN_RECORD_NOT_AUTHORISED';
 end if;
 select * into authority_row from public.research_governance_authorities
 where id=p_authority_id and vdc_id=p_vdc_id for share;
 if not found or authority_row.status<>'active' or authority_row.action_code<>'record_research_admin_decision'
  or authority_row.delegated_to<>a or current_date not between authority_row.starts_on and authority_row.ends_on
  or authority_row.approved_by is null or authority_row.approved_by in (authority_row.granted_by,authority_row.delegated_to) then
  raise exception using errcode='42501',message='RESEARCH_ADMIN_RECORD_AUTHORITY_NOT_VALID';
 end if;
 if p_decision_code is null or p_decision_code !~ '^[A-Z0-9][A-Z0-9_-]{1,39}$'
  or p_title is null or length(btrim(p_title)) not between 3 and 180
  or p_decision_text is null or length(btrim(p_decision_text)) not between 10 and 10000
  or coalesce(jsonb_typeof(p_evidence),'null')<>'array'
  or (p_effective_from is not null and p_effective_until is not null and p_effective_until<p_effective_from) then
  raise exception using errcode='22023',message='RESEARCH_GOVERNANCE_ADMIN_RECORD_INPUT_INVALID';
 end if;
 insert into public.research_governance_decisions(
  vdc_id,decision_code,title,decision_text,rationale,evidence,status,decision_class,
  authority_basis,decision_scope,proposed_by,recorded_by,recorded_at,effective_from,effective_until
 ) values(
  p_vdc_id,p_decision_code,btrim(p_title),btrim(p_decision_text),nullif(btrim(p_rationale),''),
  p_evidence,'recorded','administrative',
  authority_row.authority_reference||': '||authority_row.authority_basis,
  authority_row.decision_scope,a,a,now(),p_effective_from,p_effective_until
 ) returning id into id_out;
 insert into public.research_governance_events(vdc_id,decision_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,id_out,a,'administrative_recorded',
  jsonb_build_object('authority_id',p_authority_id,'authority_reference',authority_row.authority_reference));
 return id_out;
end; $$;

revoke all on public.research_governance_authorities,public.research_governance_authority_events from anon,authenticated;
grant select on public.research_governance_authorities,public.research_governance_authority_events to authenticated;
revoke all on function public.research_governance_authority_propose(uuid,uuid,text,text,text,date,date) from public,anon;
revoke all on function public.research_governance_authority_decide(uuid,uuid,boolean,text) from public,anon;
revoke all on function public.research_governance_authority_revoke(uuid,uuid,text) from public,anon;
revoke all on function public.research_governance_record_admin_decision_v2(uuid,uuid,text,text,text,text,jsonb,date,date) from public,anon;
grant execute on function public.research_governance_authority_propose(uuid,uuid,text,text,text,date,date) to authenticated;
grant execute on function public.research_governance_authority_decide(uuid,uuid,boolean,text) to authenticated;
grant execute on function public.research_governance_authority_revoke(uuid,uuid,text) to authenticated;
grant execute on function public.research_governance_record_admin_decision_v2(uuid,uuid,text,text,text,text,jsonb,date,date) to authenticated;

commit;

````

## 20261209172121 — research_delegate_capability_scope

Source: hosted preview project migration ledger. Stored statement payload; character count: 3492.

````sql
-- Allow only an independently approved, active VDC member to use their
-- explicitly granted research-administration capability. No broad role permission.
begin;
create or replace function public.research_governance_record_admin_decision_v2(
 p_vdc_id uuid,p_authority_id uuid,p_decision_code text,p_title text,p_decision_text text,
 p_rationale text default null,p_evidence jsonb default '[]'::jsonb,
 p_effective_from date default null,p_effective_until date default null
) returns uuid language plpgsql security definer set search_path=''
as $$
declare a uuid:=auth.uid(); authority_row public.research_governance_authorities%rowtype; id_out uuid;
begin
 if a is null then
  raise exception using errcode='42501',message='RESEARCH_GOVERNANCE_ADMIN_RECORD_NOT_AUTHORISED';
 end if;
 -- The approved authority is the narrowly-scoped capability. Still require
 -- the delegate to be an active, approved member of this exact VDC.
 if not exists (
  select 1 from public.members m
  join public.user_accounts ua on ua.member_id=m.id
  where m.user_id=a and m.vdc_id=p_vdc_id and m.status='approved'
    and ua.account_status='active'
 ) then
  raise exception using errcode='42501',message='RESEARCH_ADMIN_DELEGATE_NOT_ACTIVE_VDC_MEMBER';
 end if;
 select * into authority_row from public.research_governance_authorities
 where id=p_authority_id and vdc_id=p_vdc_id for share;
 if not found or authority_row.status<>'active' or authority_row.action_code<>'record_research_admin_decision'
  or authority_row.delegated_to<>a or current_date not between authority_row.starts_on and authority_row.ends_on
  or authority_row.approved_by is null or authority_row.approved_by in (authority_row.granted_by,authority_row.delegated_to) then
  raise exception using errcode='42501',message='RESEARCH_ADMIN_RECORD_AUTHORITY_NOT_VALID';
 end if;
 if p_decision_code is null or p_decision_code !~ '^[A-Z0-9][A-Z0-9_-]{1,39}$'
  or p_title is null or length(btrim(p_title)) not between 3 and 180
  or p_decision_text is null or length(btrim(p_decision_text)) not between 10 and 10000
  or coalesce(jsonb_typeof(p_evidence),'null')<>'array'
  or (p_effective_from is not null and p_effective_until is not null and p_effective_until<p_effective_from) then
  raise exception using errcode='22023',message='RESEARCH_GOVERNANCE_ADMIN_RECORD_INPUT_INVALID';
 end if;
 insert into public.research_governance_decisions(
  vdc_id,decision_code,title,decision_text,rationale,evidence,status,decision_class,
  authority_basis,decision_scope,proposed_by,recorded_by,recorded_at,effective_from,effective_until
 ) values(
  p_vdc_id,p_decision_code,btrim(p_title),btrim(p_decision_text),nullif(btrim(p_rationale),''),
  p_evidence,'recorded','administrative',
  authority_row.authority_reference||': '||authority_row.authority_basis,
  authority_row.decision_scope,a,a,now(),p_effective_from,p_effective_until
 ) returning id into id_out;
 insert into public.research_governance_events(vdc_id,decision_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,id_out,a,'administrative_recorded',
  jsonb_build_object('authority_id',p_authority_id,'authority_reference',authority_row.authority_reference));
 return id_out;
end; $$;

revoke all on function public.research_governance_record_admin_decision_v2(uuid,uuid,text,text,text,text,jsonb,date,date) from public,anon;
grant execute on function public.research_governance_record_admin_decision_v2(uuid,uuid,text,text,text,text,jsonb,date,date) to authenticated;
commit;

````

## 20261209173116 — research_delegate_authority_read_scope

Source: hosted preview project migration ledger. Stored statement payload; character count: 1343.

````sql
-- Allow the named delegate to inspect only their own VDC-scoped authority.
-- This enables the delegate UI to discover its authority ID without exposing
-- other officers' delegations. Audit-event visibility follows the same scope.
begin;
drop policy if exists research_governance_authorities_read on public.research_governance_authorities;
create policy research_governance_authorities_read on public.research_governance_authorities
for select to authenticated using (
  delegated_to = auth.uid()
  or public.has_vdc_permission('manage_delegations',vdc_id)
  or public.has_vdc_permission('manage_research_governance',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);
drop policy if exists research_governance_authority_events_read on public.research_governance_authority_events;
create policy research_governance_authority_events_read on public.research_governance_authority_events
for select to authenticated using (
  exists (
    select 1 from public.research_governance_authorities a
    where a.id=authority_id and a.vdc_id=research_governance_authority_events.vdc_id
      and a.delegated_to=auth.uid()
  )
  or public.has_vdc_permission('manage_delegations',vdc_id)
  or public.has_vdc_permission('manage_research_governance',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);
commit;

````

## 20261214035625 — research_instrument_consent_relational_binding_recovery

Source: hosted preview project migration ledger. Stored statement payload; character count: 25644.

````sql
-- Relational instrument binding and append-only consent lifecycle safeguards.
-- Additive only. No respondent-response tables or collection endpoints are created.
begin;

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
revoke all on function public.research_instrument_content_digest(text,text,text,text,jsonb) from public,anon,authenticated;

alter table public.research_instruments add column if not exists content_digest text;
update public.research_instruments
 set content_digest=public.research_instrument_content_digest(instrument_code,instrument_version,title,purpose,question_schema)
 where content_digest is null;
alter table public.research_instruments alter column content_digest set not null;
alter table public.research_instruments
 add constraint research_instruments_digest_format_check
 check(content_digest ~ '^[0-9a-f]{64}$');
create unique index if not exists research_instruments_binding_uq
 on public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest);

create or replace function public.research_create_instrument(
 p_vdc_id uuid,p_study_id uuid,p_code text,p_version text,p_title text,p_purpose text,p_question_schema jsonb
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_id uuid; v_digest text;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_instruments',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_INSTRUMENT_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_code is null or length(p_code) not between 3 and 40 or p_code !~ '^[A-Z0-9]' or p_code ~ '[^A-Z0-9_-]'
  or p_version is null or length(btrim(p_version)) not between 1 and 40
  or p_title is null or length(btrim(p_title)) not between 3 and 160
  or p_purpose is null or length(btrim(p_purpose)) not between 10 and 2000
  or not public.research_validate_question_schema(p_question_schema) then
  raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_DEFINITION_INVALID';
 end if;
 if not exists(select 1 from public.research_studies s where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='approved') then
  raise exception using errcode='42501',message='RESEARCH_STUDY_NOT_APPROVED';
 end if;
 v_digest:=public.research_instrument_content_digest(p_code,btrim(p_version),btrim(p_title),btrim(p_purpose),p_question_schema);
 insert into public.research_instruments(vdc_id,study_id,instrument_code,instrument_version,title,purpose,question_schema,content_digest,created_by)
 values(p_vdc_id,p_study_id,p_code,btrim(p_version),btrim(p_title),btrim(p_purpose),p_question_schema,v_digest,v_actor)
 returning id into v_id;
 insert into public.research_instrument_events(vdc_id,instrument_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_id,v_actor,'instrument_created',jsonb_build_object('code',p_code,'version',btrim(p_version),'question_count',jsonb_array_length(p_question_schema),'content_digest',v_digest));
 return v_id;
end;$function$;
revoke all on function public.research_create_instrument(uuid,uuid,text,text,text,text,jsonb) from public,anon,authenticated;
grant execute on function public.research_create_instrument(uuid,uuid,text,text,text,text,jsonb) to authenticated;

create or replace function public.research_instrument_approved_content_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if old.status in ('approved','retired') and (
  new.vdc_id is distinct from old.vdc_id or
  new.study_id is distinct from old.study_id or
  new.instrument_code is distinct from old.instrument_code or
  new.instrument_version is distinct from old.instrument_version or
  new.title is distinct from old.title or
  new.purpose is distinct from old.purpose or
  new.question_schema is distinct from old.question_schema or
  new.content_digest is distinct from old.content_digest or
  new.created_by is distinct from old.created_by or
  new.approved_by is distinct from old.approved_by or
  new.approved_at is distinct from old.approved_at
 ) then
  raise exception using errcode='55000',message='APPROVED_RESEARCH_INSTRUMENT_CONTENT_IS_IMMUTABLE';
 end if;
 if old.status='approved' and new.status not in ('approved','retired') then
  raise exception using errcode='55000',message='APPROVED_RESEARCH_INSTRUMENT_CANNOT_BE_UNAPPROVED';
 end if;
 if old.status='retired' and new.status<>'retired' then
  raise exception using errcode='55000',message='RETIRED_RESEARCH_INSTRUMENT_CANNOT_BE_REACTIVATED';
 end if;
 return new;
end;$function$;
revoke all on function public.research_instrument_approved_content_immutable() from public,anon,authenticated;
drop trigger if exists research_instrument_approved_content_immutable on public.research_instruments;
create trigger research_instrument_approved_content_immutable
before update on public.research_instruments
for each row execute function public.research_instrument_approved_content_immutable();

create or replace function public.research_decide_instrument(
 p_vdc_id uuid,p_instrument_id uuid,p_decision text,p_note text default null
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_item public.research_instruments%rowtype; v_digest text;
begin
 if v_actor is null or not public.has_vdc_permission('approve_research_instruments',p_vdc_id)
  or public.has_vdc_permission('manage_research_instruments',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_INSTRUMENT_APPROVAL_NOT_AUTHORISED_OR_ROLE_CONFLICT';
 end if;
 if p_decision is null or p_decision not in ('approve','reject')
  or (p_decision='reject' and length(btrim(coalesce(p_note,''))) not between 5 and 2000)
  or (p_decision='approve' and p_note is not null and length(p_note)>2000) then
  raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_DECISION_INVALID';
 end if;
 select * into v_item from public.research_instruments
 where id=p_instrument_id and vdc_id=p_vdc_id for update;
 if not found or v_item.status<>'submitted' or v_item.created_by=v_actor then
  raise exception using errcode='42501',message='INDEPENDENT_INSTRUMENT_APPROVAL_REQUIRED';
 end if;
 v_digest:=public.research_instrument_content_digest(
  v_item.instrument_code,v_item.instrument_version,v_item.title,v_item.purpose,v_item.question_schema);
 update public.research_instruments
 set status=case p_decision when 'approve' then 'approved' else 'rejected' end,
  content_digest=v_digest,
  approved_by=case when p_decision='approve' then v_actor else null end,
  approved_at=case when p_decision='approve' then now() else null end,
  approval_note=nullif(btrim(coalesce(p_note,'')),''),
  updated_at=now()
 where id=p_instrument_id and vdc_id=p_vdc_id;
 insert into public.research_instrument_events(vdc_id,instrument_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_instrument_id,v_actor,
  case p_decision when 'approve' then 'instrument_approved' else 'instrument_rejected' end,
  jsonb_build_object('note',nullif(btrim(coalesce(p_note,'')),''),'content_digest',case when p_decision='approve' then v_digest else null end));
 return p_instrument_id;
end;$function$;
revoke all on function public.research_decide_instrument(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_decide_instrument(uuid,uuid,text,text) to authenticated;

alter table public.research_fieldwork_authorizations
 add column if not exists instrument_id uuid,
 add column if not exists instrument_version text,
 add column if not exists instrument_digest text;

alter table public.research_fieldwork_authorizations
 add constraint research_fieldwork_instrument_binding_all_or_none
 check (
  (instrument_id is null and instrument_version is null and instrument_digest is null)
  or
  (instrument_id is not null and instrument_version is not null and instrument_digest is not null and length(instrument_digest)=64 and instrument_digest !~ '[^0-9a-f]'));
alter table public.research_fieldwork_authorizations
 add constraint research_fieldwork_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

create or replace function public.research_request_fieldwork(
 p_vdc_id uuid,p_study_id uuid,p_request_no text,
 p_fieldwork_start date,p_fieldwork_end date,p_safeguards jsonb
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid(); v_id uuid; v_study public.research_studies%rowtype;
 v_instrument public.research_instruments%rowtype; v_instrument_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('request_research_fieldwork',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_FIELDWORK_REQUEST_NOT_AUTHORISED';
 end if;
 if p_request_no is null or p_request_no !~ '^[A-Z0-9][A-Z0-9_-]{2,39}$'
  or p_fieldwork_start is null or p_fieldwork_end is null or p_fieldwork_end<p_fieldwork_start
  or jsonb_typeof(p_safeguards)<>'object'
  or exists(select 1 from unnest(array['ethics_clearance_ref','consent_protocol_ref','approved_instrument_ref','enumerator_plan_ref','safety_plan_ref']) as required(key)
   where length(btrim(coalesce(p_safeguards->>required.key,'')))<3) then
  raise exception using errcode='22023',message='RESEARCH_FIELDWORK_SAFEGUARDS_INCOMPLETE';
 end if;
 begin
  v_instrument_id:=(p_safeguards->>'approved_instrument_ref')::uuid;
 exception when others then
  raise exception using errcode='22023',message='APPROVED_INSTRUMENT_ID_MUST_BE_A_VALID_UUID';
 end;
 select * into v_study from public.research_studies
 where id=p_study_id and vdc_id=p_vdc_id and status='approved' for update;
 if not found then raise exception using errcode='22023',message='RESEARCH_STUDY_NOT_APPROVED'; end if;
 if (v_study.start_date is not null and p_fieldwork_start<v_study.start_date)
  or (v_study.end_date is not null and p_fieldwork_end>v_study.end_date) then
  raise exception using errcode='22023',message='FIELDWORK_DATES_OUTSIDE_APPROVED_STUDY';
 end if;
 select * into v_instrument from public.research_instruments
 where id=v_instrument_id and vdc_id=p_vdc_id and study_id=p_study_id
  and status='approved' and approved_by is not null and approved_by<>created_by
  and content_digest=public.research_instrument_content_digest(instrument_code,instrument_version,title,purpose,question_schema)
 for update;
 if not found then
  raise exception using errcode='22023',message='APPROVED_INSTRUMENT_NOT_FOUND_FOR_THIS_VDC_AND_STUDY';
 end if;
 insert into public.research_fieldwork_authorizations(
  vdc_id,study_id,instrument_id,instrument_version,instrument_digest,
  request_no,fieldwork_start,fieldwork_end,safeguards,requested_by
 ) values (
  p_vdc_id,p_study_id,v_instrument.id,v_instrument.instrument_version,v_instrument.content_digest,
  upper(btrim(p_request_no)),p_fieldwork_start,p_fieldwork_end,p_safeguards,v_actor
 ) returning id into v_id;
 insert into public.research_fieldwork_authorization_events(vdc_id,authorization_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_id,v_actor,'requested',
  jsonb_build_object('study_id',p_study_id,'request_no',upper(btrim(p_request_no)),
   'instrument_id',v_instrument.id,'instrument_version',v_instrument.instrument_version,'instrument_digest',v_instrument.content_digest));
 return v_id;
end;$function$;

create or replace function public.research_decide_fieldwork(
 p_vdc_id uuid,p_authorization_id uuid,p_authorize boolean,p_note text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_request public.research_fieldwork_authorizations%rowtype;
 v_instrument public.research_instruments%rowtype; v_digest text;
begin
 if v_actor is null or not public.has_vdc_permission('authorize_research_fieldwork',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_FIELDWORK_DECISION_NOT_AUTHORISED';
 end if;
 if p_authorize is null or (not p_authorize and length(btrim(coalesce(p_note,'')))<5)
  or length(coalesce(p_note,''))>2000 then
  raise exception using errcode='22023',message='FIELDWORK_DECISION_NOTE_REQUIRED';
 end if;
 select * into v_request from public.research_fieldwork_authorizations
 where id=p_authorization_id and vdc_id=p_vdc_id and status='pending_review' for update;
 if not found then raise exception using errcode='22023',message='FIELDWORK_REQUEST_NOT_PENDING'; end if;
 if v_request.requested_by=v_actor then
  raise exception using errcode='42501',message='FIELDWORK_SELF_AUTHORIZATION_NOT_ALLOWED';
 end if;
 if p_authorize then
  select * into v_instrument from public.research_instruments
  where id=v_request.instrument_id and vdc_id=v_request.vdc_id and study_id=v_request.study_id
   and instrument_version=v_request.instrument_version and content_digest=v_request.instrument_digest
   and status='approved' and approved_by is not null and approved_by<>created_by
  for update;
  if not found then
   raise exception using errcode='22023',message='BOUND_APPROVED_INSTRUMENT_CHANGED_OR_RETIRED';
  end if;
  v_digest:=public.research_instrument_content_digest(
   v_instrument.instrument_code,v_instrument.instrument_version,v_instrument.title,v_instrument.purpose,v_instrument.question_schema);
  if v_digest<>v_request.instrument_digest then
   raise exception using errcode='22023',message='BOUND_APPROVED_INSTRUMENT_DIGEST_MISMATCH';
  end if;
 end if;
 update public.research_fieldwork_authorizations
 set status=case when p_authorize then 'authorized' else 'rejected' end,
  decided_by=v_actor,decided_at=now(),
  decision_note=case when p_authorize then nullif(btrim(p_note),'') else null end,
  rejection_reason=case when not p_authorize then btrim(p_note) else null end
 where id=p_authorization_id and vdc_id=p_vdc_id;
 insert into public.research_fieldwork_authorization_events(vdc_id,authorization_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_authorization_id,v_actor,case when p_authorize then 'authorized' else 'rejected' end,
  jsonb_build_object('note',case when p_authorize then nullif(btrim(p_note),'') else null end,
   'reason',case when not p_authorize then btrim(p_note) else null end,
   'instrument_id',v_request.instrument_id,'instrument_version',v_request.instrument_version,'instrument_digest',v_request.instrument_digest));
 return p_authorization_id;
end;$function$;
revoke all on function public.research_request_fieldwork(uuid,uuid,text,date,date,jsonb) from public,anon,authenticated;
revoke all on function public.research_decide_fieldwork(uuid,uuid,boolean,text) from public,anon,authenticated;
grant execute on function public.research_request_fieldwork(uuid,uuid,text,date,date,jsonb) to authenticated;
grant execute on function public.research_decide_fieldwork(uuid,uuid,boolean,text) to authenticated;

alter table public.research_participant_consents
 add column if not exists instrument_id uuid,
 add column if not exists instrument_version text,
 add column if not exists instrument_digest text;

alter table public.research_participant_consents
 add constraint research_consent_instrument_binding_all_or_none
 check (
  (instrument_id is null and instrument_version is null and instrument_digest is null)
  or
  (instrument_id is not null and instrument_version is not null and instrument_digest is not null and length(instrument_digest)=64)
 );
alter table public.research_participant_consents
 add constraint research_consent_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

alter table public.research_participant_consents
 drop constraint if exists research_participant_consents_vdc_id_study_id_participant_r_key;
create unique index if not exists research_participant_consents_one_active_agreement
 on public.research_participant_consents(vdc_id,study_id,participant_ref)
 where consent_decision='agreed' and withdrawn_at is null;

create or replace function public.research_consent_history_guard()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if tg_op='DELETE' then
  raise exception using errcode='55000',message='RESEARCH_CONSENT_HISTORY_CANNOT_BE_DELETED';
 end if;
 if old.withdrawn_at is not null
  or old.consent_decision<>'agreed'
  or old.withdrawal_scope is not null
  or old.withdrawal_channel is not null
  or new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.fieldwork_authorization_id is distinct from old.fieldwork_authorization_id
  or new.instrument_id is distinct from old.instrument_id
  or new.instrument_version is distinct from old.instrument_version
  or new.instrument_digest is distinct from old.instrument_digest
  or new.participant_ref is distinct from old.participant_ref
  or new.consent_protocol_ref is distinct from old.consent_protocol_ref
  or new.consent_version is distinct from old.consent_version
  or new.consent_decision is distinct from old.consent_decision
  or new.consent_method is distinct from old.consent_method
  or new.consented_at is distinct from old.consented_at
  or new.recorded_by is distinct from old.recorded_by
  or new.created_at is distinct from old.created_at
  or new.withdrawn_at is null
  or new.withdrawal_scope not in ('future_collection_only','future_and_existing_data_review')
  or new.withdrawal_channel not in ('participant','guardian','authorized_representative')
  or new.updated_at is distinct from new.withdrawn_at then
  raise exception using errcode='55000',message='RESEARCH_CONSENT_RECORD_IS_IMMUTABLE_EXCEPT_ONE_WAY_WITHDRAWAL';
 end if;
 return new;
end;$function$;
revoke all on function public.research_consent_history_guard() from public,anon,authenticated;
drop trigger if exists research_participant_consent_history_guard on public.research_participant_consents;
create trigger research_participant_consent_history_guard
before update or delete on public.research_participant_consents
for each row execute function public.research_consent_history_guard();

create or replace function public.research_record_participant_consent(
 p_vdc_id uuid,p_study_id uuid,p_authorization_id uuid,p_participant_ref text,
 p_protocol_ref text,p_consent_version text,p_decision text,p_method text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid(); v_auth public.research_fieldwork_authorizations%rowtype;
 v_instrument public.research_instruments%rowtype; v_id uuid; v_participant_ref text;
begin
 if v_actor is null or p_participant_ref is null or length(p_participant_ref) not between 6 and 64
  or p_participant_ref !~ '^[A-Z0-9]' or p_participant_ref ~ '[^A-Z0-9_-]' 
  or p_protocol_ref is null or length(btrim(p_protocol_ref)) not between 3 and 160
  or p_consent_version is null or length(btrim(p_consent_version)) not between 1 and 40
  or p_decision not in ('agreed','declined')
  or p_method not in ('written','verbal','accessible_format') then
  raise exception using errcode='22023',message='RESEARCH_CONSENT_INPUT_INVALID';
 end if;
 if not exists(select 1 from public.research_enumerator_assignments a
  where a.vdc_id=p_vdc_id and a.study_id=p_study_id and a.fieldwork_authorization_id=p_authorization_id
   and a.enumerator_user_id=v_actor and a.status='active'
   and current_date between a.assignment_start and a.assignment_end)
  and not public.has_vdc_permission('manage_research_enumerator_assignments',p_vdc_id) then
  raise exception using errcode='42501',message='ENUMERATOR_NOT_CURRENTLY_ASSIGNED_TO_THIS_FIELDWORK';
 end if;
 select * into v_auth from public.research_fieldwork_authorizations
 where id=p_authorization_id and vdc_id=p_vdc_id and study_id=p_study_id
  and status='authorized' and current_date between fieldwork_start and fieldwork_end
 for update;
 if not found then raise exception using errcode='42501',message='RESEARCH_FIELDWORK_NOT_CURRENTLY_AUTHORIZED'; end if;
 if coalesce(v_auth.safeguards->>'consent_protocol_ref','')<>btrim(p_protocol_ref) then
  raise exception using errcode='22023',message='CONSENT_PROTOCOL_REFERENCE_MISMATCH';
 end if;
 select * into v_instrument from public.research_instruments
 where id=v_auth.instrument_id and vdc_id=p_vdc_id and study_id=p_study_id
  and instrument_version=v_auth.instrument_version and content_digest=v_auth.instrument_digest
  and status='approved' and approved_by is not null and approved_by<>created_by
 for update;
 if not found or public.research_instrument_content_digest(
  v_instrument.instrument_code,v_instrument.instrument_version,v_instrument.title,v_instrument.purpose,v_instrument.question_schema
 )<>v_auth.instrument_digest then
  raise exception using errcode='42501',message='FIELDWORK_INSTRUMENT_BINDING_NOT_VALID';
 end if;
 if not exists(select 1 from public.research_studies s
  where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='approved') then
  raise exception using errcode='42501',message='RESEARCH_STUDY_NOT_APPROVED';
 end if;
 v_participant_ref:=upper(btrim(p_participant_ref));
 perform pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(p_vdc_id::text||':'||p_study_id::text||':'||v_participant_ref,0));
 if exists(select 1 from public.research_participant_consents
  where vdc_id=p_vdc_id and study_id=p_study_id and participant_ref=v_participant_ref
   and consent_decision='agreed' and withdrawn_at is null) then
  raise exception using errcode='23505',message='PARTICIPANT_ALREADY_HAS_ACTIVE_CONSENT';
 end if;
 insert into public.research_participant_consents(
  vdc_id,study_id,fieldwork_authorization_id,instrument_id,instrument_version,instrument_digest,
  participant_ref,consent_protocol_ref,consent_version,consent_decision,consent_method,recorded_by
 ) values (
  p_vdc_id,p_study_id,p_authorization_id,v_auth.instrument_id,v_auth.instrument_version,v_auth.instrument_digest,
  v_participant_ref,btrim(p_protocol_ref),btrim(p_consent_version),p_decision,p_method,v_actor
 ) returning id into v_id;
 insert into public.research_participant_consent_events(vdc_id,consent_id,actor_user_id,event_type,event_data)
 values(v_auth.vdc_id,v_id,v_actor,
  case when p_decision='agreed' then 'consent_agreed' else 'consent_declined' end,
  jsonb_build_object('protocol_ref',btrim(p_protocol_ref),'consent_version',btrim(p_consent_version),
   'method',p_method,'instrument_id',v_auth.instrument_id,'instrument_version',v_auth.instrument_version,
   'instrument_digest',v_auth.instrument_digest));
 return v_id;
end;$function$;

create or replace function public.research_withdraw_participant_consent(
 p_vdc_id uuid,p_consent_id uuid,p_scope text,p_channel text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_consent public.research_participant_consents%rowtype;
begin
 if v_actor is null or not (
  public.has_vdc_permission('manage_research_enumerator_assignments',p_vdc_id)
  or exists(select 1 from public.research_enumerator_assignments a
   join public.research_participant_consents c on c.fieldwork_authorization_id=a.fieldwork_authorization_id
    and c.study_id=a.study_id and c.vdc_id=a.vdc_id
   where c.id=p_consent_id and c.vdc_id=p_vdc_id and a.enumerator_user_id=v_actor and a.status='active')
 ) then raise exception using errcode='42501',message='RESEARCH_WITHDRAWAL_NOT_AUTHORISED'; end if;
 if p_scope not in ('future_collection_only','future_and_existing_data_review')
  or p_channel not in ('participant','guardian','authorized_representative') then
  raise exception using errcode='22023',message='RESEARCH_WITHDRAWAL_INPUT_INVALID';
 end if;
 select * into v_consent from public.research_participant_consents
 where id=p_consent_id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='42501',message='RESEARCH_CONSENT_NOT_FOUND'; end if;
 if v_consent.consent_decision<>'agreed' or v_consent.withdrawn_at is not null then
  raise exception using errcode='22023',message='RESEARCH_CONSENT_NOT_ACTIVE'; end if;
 update public.research_participant_consents
 set withdrawn_at=now(),withdrawal_scope=p_scope,withdrawal_channel=p_channel,updated_at=now()
 where id=p_consent_id and vdc_id=p_vdc_id;
 insert into public.research_participant_consent_events(vdc_id,consent_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_consent_id,v_actor,'withdrawal_recorded',jsonb_build_object('scope',p_scope,'channel',p_channel));
 return p_consent_id;
end;$function$;

revoke all on function public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text) from public,anon,authenticated;
revoke all on function public.research_withdraw_participant_consent(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text) to authenticated;
grant execute on function public.research_withdraw_participant_consent(uuid,uuid,text,text) to authenticated;

commit;

````

## 20261214035629 — research_indicator_catalogue_schema

Source: hosted preview project migration ledger. Stored statement payload; character count: 15661.

````sql
-- VDC-scoped statistical indicator catalogue foundation.
-- Schema-only slice: no role grants, authoring RPCs, calculations, responses or publication.
begin;

insert into public.permissions(permission_code, permission_name, description)
values
 ('manage_research_indicators','Manage Research Indicator Drafts',
  'Create and maintain draft VDC statistical indicator definitions; does not grant review or publication authority.'),
 ('review_research_indicators','Review Research Indicator Definitions',
  'Independently review and decide submitted VDC statistical indicator definitions.')
on conflict (permission_code) do nothing;

create table if not exists public.research_indicator_definitions (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 indicator_code text not null,
 owner_scope text not null default 'vdc'
  check (owner_scope='vdc'),
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 retired_at timestamptz,
 unique (id,vdc_id),
 unique (vdc_id,indicator_code),
 check (indicator_code ~ '^[A-Z][A-Z0-9_]{2,49}$'),
 check (retired_at is null or retired_at>=created_at)
);

create table if not exists public.research_indicator_versions (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 indicator_id uuid not null,
 version_no integer not null check (version_no>0),
 title text not null,
 domain_code text not null,
 definition_text text not null,
 unit_code text not null,
 numerator_definition text not null,
 denominator_definition text,
 population_definition text not null,
 reference_period text not null,
 geography_level text not null default 'vdc',
 disaggregation_schema jsonb not null default '[]'::jsonb
  check (jsonb_typeof(disaggregation_schema)='array'),
 missing_value_rules jsonb not null default '{}'::jsonb
  check (jsonb_typeof(missing_value_rules)='object'),
 quality_rules jsonb not null default '{}'::jsonb
  check (jsonb_typeof(quality_rules)='object'),
 disclosure_rules jsonb not null default '{}'::jsonb
  check (jsonb_typeof(disclosure_rules)='object'),
 methodology_ref text,
 formula_spec jsonb not null default '{}'::jsonb
  check (jsonb_typeof(formula_spec)='object'),
 definition_digest text,
 status text not null default 'draft'
  check (status in ('draft','submitted','approved','rejected','retired')),
 created_by uuid not null references auth.users(id) on delete restrict,
 submitted_at timestamptz,
 reviewed_by uuid references auth.users(id) on delete restrict,
 reviewed_at timestamptz,
 review_note text,
 supersedes_version_id uuid,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique (id,vdc_id),
 unique (id,vdc_id,indicator_id),
 unique (indicator_id,version_no),
 foreign key (indicator_id,vdc_id)
  references public.research_indicator_definitions(id,vdc_id) on delete restrict,
 foreign key (supersedes_version_id,vdc_id)
  references public.research_indicator_versions(id,vdc_id) on delete restrict,
 check (length(btrim(title)) between 3 and 180),
 check (domain_code ~ '^[a-z][a-z0-9_]{1,39}$'),
 check (length(btrim(definition_text)) between 10 and 5000),
 check (unit_code ~ '^[a-z][a-z0-9_]{1,39}$'),
 check (length(btrim(numerator_definition)) between 5 and 2000),
 check (denominator_definition is null or length(btrim(denominator_definition)) between 5 and 2000),
 check (length(btrim(population_definition)) between 5 and 2000),
 check (length(btrim(reference_period)) between 2 and 120),
 check (geography_level in ('vdc','community','ward','district','region')),
 check (definition_digest is null or definition_digest ~ '^[0-9a-f]{64}$'),
 check (
  (status='draft' and submitted_at is null and reviewed_by is null and reviewed_at is null)
  or (status='submitted' and submitted_at is not null and reviewed_by is null and reviewed_at is null)
  or (status in ('approved','rejected') and submitted_at is not null and reviewed_by is not null and reviewed_at is not null)
  or (status='retired' and submitted_at is not null)
 ),
 check (status='draft' or definition_digest is not null),
 check (reviewed_by is null or reviewed_by<>created_by),
 check (supersedes_version_id is null or supersedes_version_id<>id)
);

create index if not exists research_indicator_definitions_vdc_idx
 on public.research_indicator_definitions(vdc_id,created_at desc);
create index if not exists research_indicator_versions_scope_status_idx
 on public.research_indicator_versions(vdc_id,indicator_id,status,version_no desc);

create table if not exists public.research_indicator_source_bindings (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 indicator_version_id uuid not null,
 instrument_id uuid not null,
 study_id uuid not null,
 instrument_version text not null,
 instrument_digest text not null,
 question_id text not null,
 source_role text not null
  check (source_role in ('numerator','denominator','disaggregation','context')),
 created_at timestamptz not null default now(),
 foreign key (indicator_version_id,vdc_id)
  references public.research_indicator_versions(id,vdc_id) on delete restrict,
 foreign key (instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
  references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
  on delete restrict,
 unique (indicator_version_id,source_role,instrument_id,question_id),
 check (question_id ~ '^[a-z][a-z0-9_]{1,39}$'),
 check (instrument_digest ~ '^[0-9a-f]{64}$')
);

create index if not exists research_indicator_source_bindings_version_idx
 on public.research_indicator_source_bindings(vdc_id,indicator_version_id);
create index if not exists research_indicator_source_bindings_instrument_idx
 on public.research_indicator_source_bindings(vdc_id,instrument_id,instrument_version);

create table if not exists public.research_indicator_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 indicator_id uuid not null,
 indicator_version_id uuid,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 event_type text not null
  check (event_type in ('definition_created','version_created','version_updated',
   'version_submitted','version_approved','version_rejected','version_retired')),
 event_data jsonb not null default '{}'::jsonb
  check (jsonb_typeof(event_data)='object'),
 occurred_at timestamptz not null default now(),
 foreign key (indicator_id,vdc_id)
  references public.research_indicator_definitions(id,vdc_id) on delete restrict,
 foreign key (indicator_version_id,vdc_id,indicator_id)
  references public.research_indicator_versions(id,vdc_id,indicator_id) on delete restrict
);

create index if not exists research_indicator_events_scope_time_idx
 on public.research_indicator_events(vdc_id,indicator_id,occurred_at desc);

create or replace function public.research_indicator_reject_event_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_INDICATOR_EVENT_LOG_IS_APPEND_ONLY';
end;
$function$;
revoke all on function public.research_indicator_reject_event_mutation() from public,anon,authenticated;
drop trigger if exists research_indicator_events_immutable on public.research_indicator_events;
create trigger research_indicator_events_immutable
 before update or delete on public.research_indicator_events
 for each row execute function public.research_indicator_reject_event_mutation();

create or replace function public.research_indicator_version_guard()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if tg_op='DELETE' then
  raise exception using errcode='55000',message='RESEARCH_INDICATOR_VERSIONS_CANNOT_BE_DELETED';
 end if;
 if old.status in ('submitted','approved','retired') and (
  new.vdc_id is distinct from old.vdc_id
  or new.indicator_id is distinct from old.indicator_id
  or new.version_no is distinct from old.version_no
  or new.title is distinct from old.title
  or new.domain_code is distinct from old.domain_code
  or new.definition_text is distinct from old.definition_text
  or new.unit_code is distinct from old.unit_code
  or new.numerator_definition is distinct from old.numerator_definition
  or new.denominator_definition is distinct from old.denominator_definition
  or new.population_definition is distinct from old.population_definition
  or new.reference_period is distinct from old.reference_period
  or new.geography_level is distinct from old.geography_level
  or new.disaggregation_schema is distinct from old.disaggregation_schema
  or new.missing_value_rules is distinct from old.missing_value_rules
  or new.quality_rules is distinct from old.quality_rules
  or new.disclosure_rules is distinct from old.disclosure_rules
  or new.methodology_ref is distinct from old.methodology_ref
  or new.formula_spec is distinct from old.formula_spec
  or new.definition_digest is distinct from old.definition_digest
  or new.created_by is distinct from old.created_by
  or new.supersedes_version_id is distinct from old.supersedes_version_id
 ) then
  raise exception using errcode='55000',message='SUBMITTED_OR_FINAL_INDICATOR_VERSION_CONTENT_IS_IMMUTABLE';
 end if;
 if old.status='approved' and new.status not in ('approved','retired') then
  raise exception using errcode='55000',message='APPROVED_INDICATOR_VERSION_CANNOT_BE_REOPENED';
 end if;
 if old.status='retired' and new.status<>'retired' then
  raise exception using errcode='55000',message='RETIRED_INDICATOR_VERSION_CANNOT_BE_REACTIVATED';
 end if;
 return new;
end;
$function$;
revoke all on function public.research_indicator_version_guard() from public,anon,authenticated;
drop trigger if exists research_indicator_versions_guard on public.research_indicator_versions;
create trigger research_indicator_versions_guard
 before update or delete on public.research_indicator_versions
 for each row execute function public.research_indicator_version_guard();

create or replace function public.research_indicator_source_binding_guard()
returns trigger language plpgsql set search_path=''
as $function$
declare
 v_status text;
 v_instrument public.research_instruments%rowtype;
 v_question_count integer;
begin
 select status into v_status
 from public.research_indicator_versions
 where id=new.indicator_version_id and vdc_id=new.vdc_id;
 if not found then
  raise exception using errcode='23503',message='INDICATOR_VERSION_VDC_SCOPE_MISMATCH';
 end if;
 if v_status<>'draft' then
  raise exception using errcode='55000',message='INDICATOR_SOURCES_CAN_ONLY_BE_BOUND_TO_DRAFT_VERSIONS';
 end if;

 select * into v_instrument
 from public.research_instruments
 where id=new.instrument_id and vdc_id=new.vdc_id and study_id=new.study_id
  and instrument_version=new.instrument_version and content_digest=new.instrument_digest
  and status='approved'
 for key share;
 if not found then
  raise exception using errcode='23503',message='SOURCE_MUST_REFERENCE_EXACT_APPROVED_INSTRUMENT_VERSION';
 end if;

 if public.research_instrument_content_digest(
  v_instrument.instrument_code,v_instrument.instrument_version,
  v_instrument.title,v_instrument.purpose,v_instrument.question_schema
 )<>new.instrument_digest then
  raise exception using errcode='23514',message='SOURCE_INSTRUMENT_DIGEST_MISMATCH';
 end if;

 select count(*) into v_question_count
 from jsonb_array_elements(v_instrument.question_schema) as q(value)
 where q.value->>'id'=new.question_id;
 if v_question_count<>1 then
  raise exception using errcode='23514',message='SOURCE_QUESTION_ID_NOT_FOUND_OR_NOT_UNIQUE';
 end if;
 return new;
end;
$function$;
revoke all on function public.research_indicator_source_binding_guard() from public,anon,authenticated;
drop trigger if exists research_indicator_source_binding_validate on public.research_indicator_source_bindings;
create trigger research_indicator_source_binding_validate
 before insert or update on public.research_indicator_source_bindings
 for each row execute function public.research_indicator_source_binding_guard();

create or replace function public.research_indicator_source_binding_immutable()
returns trigger language plpgsql set search_path=''
as $function$
declare v_status text;
begin
 if tg_op='DELETE' then
  select status into v_status from public.research_indicator_versions
   where id=old.indicator_version_id and vdc_id=old.vdc_id;
 else
  select status into v_status from public.research_indicator_versions
   where id=old.indicator_version_id and vdc_id=old.vdc_id;
 end if;
 if v_status is distinct from 'draft' then
  raise exception using errcode='55000',message='SUBMITTED_INDICATOR_SOURCE_BINDINGS_ARE_IMMUTABLE';
 end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$function$;
revoke all on function public.research_indicator_source_binding_immutable() from public,anon,authenticated;
drop trigger if exists research_indicator_source_binding_immutable on public.research_indicator_source_bindings;
create trigger research_indicator_source_binding_immutable
 before update or delete on public.research_indicator_source_bindings
 for each row execute function public.research_indicator_source_binding_immutable();

alter table public.research_indicator_definitions enable row level security;
alter table public.research_indicator_versions enable row level security;
alter table public.research_indicator_source_bindings enable row level security;
alter table public.research_indicator_events enable row level security;

drop policy if exists research_indicator_definitions_read on public.research_indicator_definitions;
create policy research_indicator_definitions_read on public.research_indicator_definitions
 for select to authenticated using (
  public.has_vdc_permission('manage_research_indicators',vdc_id)
  or public.has_vdc_permission('review_research_indicators',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
drop policy if exists research_indicator_versions_read on public.research_indicator_versions;
create policy research_indicator_versions_read on public.research_indicator_versions
 for select to authenticated using (
  public.has_vdc_permission('manage_research_indicators',vdc_id)
  or public.has_vdc_permission('review_research_indicators',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
drop policy if exists research_indicator_source_bindings_read on public.research_indicator_source_bindings;
create policy research_indicator_source_bindings_read on public.research_indicator_source_bindings
 for select to authenticated using (
  public.has_vdc_permission('manage_research_indicators',vdc_id)
  or public.has_vdc_permission('review_research_indicators',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
drop policy if exists research_indicator_events_read on public.research_indicator_events;
create policy research_indicator_events_read on public.research_indicator_events
 for select to authenticated using (
  public.has_vdc_permission('manage_research_indicators',vdc_id)
  or public.has_vdc_permission('review_research_indicators',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );

revoke all on public.research_indicator_definitions,
 public.research_indicator_versions,public.research_indicator_source_bindings,
 public.research_indicator_events from public,anon,authenticated;
grant select on public.research_indicator_definitions,
 public.research_indicator_versions,public.research_indicator_source_bindings,
 public.research_indicator_events to authenticated;

commit;

````

## 20261214035631 — research_indicator_catalogue_workflow

Source: hosted preview project migration ledger. Stored statement payload; character count: 22552.

````sql
-- Permission-gated authoring and independent review RPCs for the indicator catalogue.
-- No role grants are assigned; governance must separately assign the reviewer capability.
begin;

alter table public.research_indicator_events
 drop constraint if exists research_indicator_events_event_type_check;
alter table public.research_indicator_events
 add constraint research_indicator_events_event_type_check
 check (event_type in ('definition_created','version_created','version_updated',
  'source_bound','source_unbound','version_submitted','version_approved','version_rejected','version_retired'));

create or replace function public.research_indicator_definition_digest(p_version_id uuid,p_vdc_id uuid)
returns text
language sql stable set search_path=''
as $function$
 select encode(extensions.digest(convert_to(
  jsonb_build_object(
   'digest_format','torro-bah-indicator-definition-v1',
   'vdc_id',v.vdc_id,
   'indicator_id',v.indicator_id,
   'version_no',v.version_no,
   'title',v.title,
   'domain_code',v.domain_code,
   'definition_text',v.definition_text,
   'unit_code',v.unit_code,
   'numerator_definition',v.numerator_definition,
   'denominator_definition',v.denominator_definition,
   'population_definition',v.population_definition,
   'reference_period',v.reference_period,
   'geography_level',v.geography_level,
   'disaggregation_schema',v.disaggregation_schema,
   'missing_value_rules',v.missing_value_rules,
   'quality_rules',v.quality_rules,
   'disclosure_rules',v.disclosure_rules,
   'methodology_ref',v.methodology_ref,
   'formula_spec',v.formula_spec,
   'sources',coalesce((
    select jsonb_agg(jsonb_build_object(
      'instrument_id',b.instrument_id,
      'study_id',b.study_id,
      'instrument_version',b.instrument_version,
      'instrument_digest',b.instrument_digest,
      'question_id',b.question_id,
      'source_role',b.source_role
     ) order by b.source_role,b.instrument_id,b.question_id)
    from public.research_indicator_source_bindings b
    where b.indicator_version_id=v.id and b.vdc_id=v.vdc_id
   ),'[]'::jsonb)
  )::text,'UTF8'),'sha256'),'hex')
 from public.research_indicator_versions v
 where v.id=p_version_id and v.vdc_id=p_vdc_id;
$function$;
revoke all on function public.research_indicator_definition_digest(uuid,uuid) from public,anon,authenticated;

create or replace function public.research_indicator_create_draft(
 p_vdc_id uuid,p_indicator_code text,p_title text,p_domain_code text,
 p_definition_text text,p_unit_code text,p_numerator_definition text,
 p_denominator_definition text,p_population_definition text,p_reference_period text,
 p_geography_level text,p_disaggregation_schema jsonb,p_missing_value_rules jsonb,
 p_quality_rules jsonb,p_disclosure_rules jsonb,p_methodology_ref text,p_formula_spec jsonb
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_indicator uuid; v_version uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_DRAFT_CREATE_NOT_AUTHORISED';
 end if;
 if p_indicator_code is null or p_indicator_code !~ '^[A-Z][A-Z0-9_]{2,49}$'
  or p_title is null or length(btrim(p_title)) not between 3 and 180
  or p_domain_code is null or p_domain_code !~ '^[a-z][a-z0-9_]{1,39}$'
  or p_definition_text is null or length(btrim(p_definition_text)) not between 10 and 5000
  or p_unit_code is null or p_unit_code !~ '^[a-z][a-z0-9_]{1,39}$'
  or p_numerator_definition is null or length(btrim(p_numerator_definition)) not between 5 and 2000
  or (p_denominator_definition is not null and length(btrim(p_denominator_definition)) not between 5 and 2000)
  or p_population_definition is null or length(btrim(p_population_definition)) not between 5 and 2000
  or p_reference_period is null or length(btrim(p_reference_period)) not between 2 and 120
  or p_geography_level is null or p_geography_level not in ('vdc','community','ward','district','region')
  or coalesce(jsonb_typeof(p_disaggregation_schema),'null')<>'array'
  or coalesce(jsonb_typeof(p_missing_value_rules),'null')<>'object'
  or coalesce(jsonb_typeof(p_quality_rules),'null')<>'object'
  or coalesce(jsonb_typeof(p_disclosure_rules),'null')<>'object'
  or coalesce(jsonb_typeof(p_formula_spec),'null')<>'object'
  or exists(select 1 from jsonb_object_keys(coalesce(p_formula_spec,'{}'::jsonb)) as keys(key)
    where lower(key) in ('sql','query','script','code','expression','function','javascript','plpgsql')) then
  raise exception using errcode='22023',message='INDICATOR_DEFINITION_INPUT_INVALID';
 end if;

 insert into public.research_indicator_definitions(vdc_id,indicator_code,created_by)
 values(p_vdc_id,p_indicator_code,v_actor) returning id into v_indicator;

 insert into public.research_indicator_versions(
  vdc_id,indicator_id,version_no,title,domain_code,definition_text,unit_code,
  numerator_definition,denominator_definition,population_definition,reference_period,
  geography_level,disaggregation_schema,missing_value_rules,quality_rules,disclosure_rules,
  methodology_ref,formula_spec,created_by
 ) values (
  p_vdc_id,v_indicator,1,btrim(p_title),p_domain_code,btrim(p_definition_text),p_unit_code,
  btrim(p_numerator_definition),nullif(btrim(p_denominator_definition),''),btrim(p_population_definition),
  btrim(p_reference_period),p_geography_level,p_disaggregation_schema,p_missing_value_rules,
  p_quality_rules,p_disclosure_rules,nullif(btrim(p_methodology_ref),''),p_formula_spec,v_actor
 ) returning id into v_version;

 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_indicator,v_version,v_actor,'definition_created',
  jsonb_build_object('indicator_code',p_indicator_code,'version_no',1));
 return v_version;
end;
$function$;

create or replace function public.research_indicator_update_draft(
 p_vdc_id uuid,p_version_id uuid,p_title text,p_domain_code text,
 p_definition_text text,p_unit_code text,p_numerator_definition text,
 p_denominator_definition text,p_population_definition text,p_reference_period text,
 p_geography_level text,p_disaggregation_schema jsonb,p_missing_value_rules jsonb,
 p_quality_rules jsonb,p_disclosure_rules jsonb,p_methodology_ref text,p_formula_spec jsonb
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid();
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_DRAFT_UPDATE_NOT_AUTHORISED';
 end if;
 if p_title is null or length(btrim(p_title)) not between 3 and 180
  or p_domain_code is null or p_domain_code !~ '^[a-z][a-z0-9_]{1,39}$'
  or p_definition_text is null or length(btrim(p_definition_text)) not between 10 and 5000
  or p_unit_code is null or p_unit_code !~ '^[a-z][a-z0-9_]{1,39}$'
  or p_numerator_definition is null or length(btrim(p_numerator_definition)) not between 5 and 2000
  or (p_denominator_definition is not null and length(btrim(p_denominator_definition)) not between 5 and 2000)
  or p_population_definition is null or length(btrim(p_population_definition)) not between 5 and 2000
  or p_reference_period is null or length(btrim(p_reference_period)) not between 2 and 120
  or p_geography_level is null or p_geography_level not in ('vdc','community','ward','district','region')
  or coalesce(jsonb_typeof(p_disaggregation_schema),'null')<>'array'
  or coalesce(jsonb_typeof(p_missing_value_rules),'null')<>'object'
  or coalesce(jsonb_typeof(p_quality_rules),'null')<>'object'
  or coalesce(jsonb_typeof(p_disclosure_rules),'null')<>'object'
  or coalesce(jsonb_typeof(p_formula_spec),'null')<>'object'
  or exists(select 1 from jsonb_object_keys(coalesce(p_formula_spec,'{}'::jsonb)) as keys(key)
    where lower(key) in ('sql','query','script','code','expression','function','javascript','plpgsql')) then
  raise exception using errcode='22023',message='INDICATOR_DEFINITION_INPUT_INVALID';
 end if;

 update public.research_indicator_versions
 set title=btrim(p_title),domain_code=p_domain_code,definition_text=btrim(p_definition_text),
  unit_code=p_unit_code,numerator_definition=btrim(p_numerator_definition),
  denominator_definition=nullif(btrim(p_denominator_definition),''),population_definition=btrim(p_population_definition),
  reference_period=btrim(p_reference_period),geography_level=p_geography_level,
  disaggregation_schema=p_disaggregation_schema,missing_value_rules=p_missing_value_rules,
  quality_rules=p_quality_rules,disclosure_rules=p_disclosure_rules,
  methodology_ref=nullif(btrim(p_methodology_ref),''),formula_spec=p_formula_spec,
  updated_at=now()
 where id=p_version_id and vdc_id=p_vdc_id and status='draft';
 if not found then
  raise exception using errcode='55000',message='INDICATOR_VERSION_NOT_FOUND_OR_NOT_DRAFT';
 end if;
 update public.research_indicator_versions
 set definition_digest=null where id=p_version_id and vdc_id=p_vdc_id;
 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type)
 select p_vdc_id,indicator_id,id,v_actor,'version_updated'
 from public.research_indicator_versions where id=p_version_id and vdc_id=p_vdc_id;
 return p_version_id;
end;
$function$;

create or replace function public.research_indicator_bind_source(
 p_vdc_id uuid,p_version_id uuid,p_instrument_id uuid,p_study_id uuid,
 p_instrument_version text,p_instrument_digest text,p_question_id text,p_source_role text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_id uuid; v_indicator uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_SOURCE_BIND_NOT_AUTHORISED';
 end if;
 select indicator_id into v_indicator from public.research_indicator_versions
 where id=p_version_id and vdc_id=p_vdc_id and status='draft' for update;
 if not found then raise exception using errcode='55000',message='INDICATOR_VERSION_NOT_FOUND_OR_NOT_DRAFT'; end if;
 insert into public.research_indicator_source_bindings(
  vdc_id,indicator_version_id,instrument_id,study_id,instrument_version,instrument_digest,question_id,source_role
 ) values (
  p_vdc_id,p_version_id,p_instrument_id,p_study_id,p_instrument_version,p_instrument_digest,p_question_id,p_source_role
 ) returning id into v_id;
 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_indicator,p_version_id,v_actor,'source_bound',
  jsonb_build_object('instrument_id',p_instrument_id,'instrument_version',p_instrument_version,
   'question_id',p_question_id,'source_role',p_source_role));
 return v_id;
end;
$function$;

create or replace function public.research_indicator_unbind_source(
 p_vdc_id uuid,p_source_binding_id uuid
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_binding public.research_indicator_source_bindings%rowtype;
 v_indicator uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_SOURCE_UNBIND_NOT_AUTHORISED';
 end if;
 select * into v_binding from public.research_indicator_source_bindings
 where id=p_source_binding_id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='22023',message='INDICATOR_SOURCE_BINDING_NOT_FOUND'; end if;
 select indicator_id into v_indicator from public.research_indicator_versions
 where id=v_binding.indicator_version_id and vdc_id=p_vdc_id and status='draft' for update;
 if not found then raise exception using errcode='55000',message='INDICATOR_SOURCES_CAN_ONLY_BE_CHANGED_IN_DRAFT'; end if;
 delete from public.research_indicator_source_bindings where id=p_source_binding_id and vdc_id=p_vdc_id;
 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_indicator,v_binding.indicator_version_id,v_actor,'source_unbound',
  jsonb_build_object('instrument_id',v_binding.instrument_id,'question_id',v_binding.question_id,'source_role',v_binding.source_role));
 return p_source_binding_id;
end;
$function$;

create or replace function public.research_indicator_submit(
 p_vdc_id uuid,p_version_id uuid
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_item public.research_indicator_versions%rowtype;
 v_digest text; v_sources integer;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_SUBMIT_NOT_AUTHORISED';
 end if;
 select * into v_item from public.research_indicator_versions
 where id=p_version_id and vdc_id=p_vdc_id and status='draft' for update;
 if not found then raise exception using errcode='22023',message='INDICATOR_DRAFT_NOT_FOUND'; end if;
 select count(*) into v_sources from public.research_indicator_source_bindings
 where vdc_id=p_vdc_id and indicator_version_id=p_version_id;
 if v_sources=0 or not exists(select 1 from public.research_indicator_source_bindings
   where vdc_id=p_vdc_id and indicator_version_id=p_version_id and source_role='numerator')
  or (v_item.denominator_definition is not null and not exists(
   select 1 from public.research_indicator_source_bindings
   where vdc_id=p_vdc_id and indicator_version_id=p_version_id and source_role='denominator')) then
  raise exception using errcode='22023',message='INDICATOR_REQUIRES_NUMERATOR_AND_DENOMINATOR_SOURCE_BINDINGS';
 end if;
 v_digest:=public.research_indicator_definition_digest(p_version_id,p_vdc_id);
 if v_digest is null or v_digest !~ '^[0-9a-f]{64}$' then
  raise exception using errcode='22023',message='INDICATOR_DEFINITION_DIGEST_COULD_NOT_BE_COMPUTED';
 end if;
 update public.research_indicator_versions
 set status='submitted',submitted_at=now(),definition_digest=v_digest,updated_at=now()
 where id=p_version_id and vdc_id=p_vdc_id and status='draft';
 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_item.indicator_id,p_version_id,v_actor,'version_submitted',
  jsonb_build_object('definition_digest',v_digest,'source_binding_count',v_sources));
 return p_version_id;
end;
$function$;

create or replace function public.research_indicator_decide(
 p_vdc_id uuid,p_version_id uuid,p_decision text,p_note text default null
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_item public.research_indicator_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  or public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_REVIEW_NOT_AUTHORISED_OR_ROLE_CONFLICT';
 end if;
 if p_decision not in ('approve','reject')
  or (p_decision='reject' and length(btrim(coalesce(p_note,''))) not between 5 and 2000)
  or (p_note is not null and length(p_note)>2000) then
  raise exception using errcode='22023',message='INDICATOR_REVIEW_DECISION_INVALID';
 end if;
 select * into v_item from public.research_indicator_versions
 where id=p_version_id and vdc_id=p_vdc_id and status='submitted' for update;
 if not found then raise exception using errcode='22023',message='INDICATOR_VERSION_NOT_PENDING_REVIEW'; end if;
 if v_item.created_by=v_actor then
  raise exception using errcode='42501',message='INDICATOR_SELF_REVIEW_NOT_ALLOWED';
 end if;
 if public.research_indicator_definition_digest(p_version_id,p_vdc_id)<>v_item.definition_digest then
  raise exception using errcode='23514',message='INDICATOR_DEFINITION_DIGEST_MISMATCH';
 end if;
 update public.research_indicator_versions
 set status=case p_decision when 'approve' then 'approved' else 'rejected' end,
  reviewed_by=v_actor,reviewed_at=now(),review_note=nullif(btrim(coalesce(p_note,'')),''),
  updated_at=now()
 where id=p_version_id and vdc_id=p_vdc_id;
 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_item.indicator_id,p_version_id,v_actor,
  case p_decision when 'approve' then 'version_approved' else 'version_rejected' end,
  jsonb_build_object('note',nullif(btrim(coalesce(p_note,'')),''),'definition_digest',v_item.definition_digest));
 return p_version_id;
end;
$function$;

create or replace function public.research_indicator_create_revision(
 p_vdc_id uuid,p_source_version_id uuid
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_source public.research_indicator_versions%rowtype;
 v_next integer; v_new uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_REVISION_CREATE_NOT_AUTHORISED';
 end if;
 select * into v_source from public.research_indicator_versions
 where id=p_source_version_id and vdc_id=p_vdc_id and status in ('approved','rejected') for update;
 if not found then raise exception using errcode='22023',message='INDICATOR_SOURCE_VERSION_NOT_REVISIONABLE'; end if;
 perform 1 from public.research_indicator_definitions
 where id=v_source.indicator_id and vdc_id=p_vdc_id for update;
 select coalesce(max(version_no),0)+1 into v_next
 from public.research_indicator_versions
 where indicator_id=v_source.indicator_id and vdc_id=p_vdc_id;
 insert into public.research_indicator_versions(
  vdc_id,indicator_id,version_no,title,domain_code,definition_text,unit_code,
  numerator_definition,denominator_definition,population_definition,reference_period,
  geography_level,disaggregation_schema,missing_value_rules,quality_rules,disclosure_rules,
  methodology_ref,formula_spec,created_by,supersedes_version_id
 ) values (
  p_vdc_id,v_source.indicator_id,v_next,v_source.title,v_source.domain_code,v_source.definition_text,
  v_source.unit_code,v_source.numerator_definition,v_source.denominator_definition,
  v_source.population_definition,v_source.reference_period,v_source.geography_level,
  v_source.disaggregation_schema,v_source.missing_value_rules,v_source.quality_rules,
  v_source.disclosure_rules,v_source.methodology_ref,v_source.formula_spec,v_actor,v_source.id
 ) returning id into v_new;
 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_source.indicator_id,v_new,v_actor,'version_created',
  jsonb_build_object('version_no',v_next,'supersedes_version_id',v_source.id));
 return v_new;
end;
$function$;

create or replace function public.research_indicator_retire(
 p_vdc_id uuid,p_version_id uuid,p_note text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_item public.research_indicator_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  or public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_RETIRE_NOT_AUTHORISED_OR_ROLE_CONFLICT';
 end if;
 if p_note is null or length(btrim(p_note)) not between 5 and 2000 then
  raise exception using errcode='22023',message='INDICATOR_RETIRE_REASON_REQUIRED';
 end if;
 select * into v_item from public.research_indicator_versions
 where id=p_version_id and vdc_id=p_vdc_id and status='approved' for update;
 if not found then raise exception using errcode='22023',message='APPROVED_INDICATOR_VERSION_NOT_FOUND'; end if;
 update public.research_indicator_versions
 set status='retired',review_note=btrim(p_note),updated_at=now()
 where id=p_version_id and vdc_id=p_vdc_id;
 update public.research_indicator_definitions
 set retired_at=coalesce(retired_at,now())
 where id=v_item.indicator_id and vdc_id=p_vdc_id;
 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_item.indicator_id,p_version_id,v_actor,'version_retired',jsonb_build_object('reason',btrim(p_note)));
 return p_version_id;
end;
$function$;

revoke all on function public.research_indicator_create_draft(uuid,text,text,text,text,text,text,text,text,text,text,jsonb,jsonb,jsonb,jsonb,text,jsonb) from public,anon,authenticated;
revoke all on function public.research_indicator_update_draft(uuid,uuid,text,text,text,text,text,text,text,text,text,jsonb,jsonb,jsonb,jsonb,text,jsonb) from public,anon,authenticated;
revoke all on function public.research_indicator_bind_source(uuid,uuid,uuid,uuid,text,text,text,text) from public,anon,authenticated;
revoke all on function public.research_indicator_unbind_source(uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_indicator_submit(uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_indicator_decide(uuid,uuid,text,text) from public,anon,authenticated;
revoke all on function public.research_indicator_create_revision(uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_indicator_retire(uuid,uuid,text) from public,anon,authenticated;

grant execute on function public.research_indicator_create_draft(uuid,text,text,text,text,text,text,text,text,text,text,jsonb,jsonb,jsonb,jsonb,text,jsonb) to authenticated;
grant execute on function public.research_indicator_update_draft(uuid,uuid,text,text,text,text,text,text,text,text,text,jsonb,jsonb,jsonb,jsonb,text,jsonb) to authenticated;
grant execute on function public.research_indicator_bind_source(uuid,uuid,uuid,uuid,text,text,text,text) to authenticated;
grant execute on function public.research_indicator_unbind_source(uuid,uuid) to authenticated;
grant execute on function public.research_indicator_submit(uuid,uuid) to authenticated;
grant execute on function public.research_indicator_decide(uuid,uuid,text,text) to authenticated;
grant execute on function public.research_indicator_create_revision(uuid,uuid) to authenticated;
grant execute on function public.research_indicator_retire(uuid,uuid,text) to authenticated;

commit;

````

