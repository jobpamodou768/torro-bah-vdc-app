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

-- A decision identifier must be paired with its VDC in every dependent row.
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
