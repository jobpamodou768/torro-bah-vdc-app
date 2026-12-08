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
