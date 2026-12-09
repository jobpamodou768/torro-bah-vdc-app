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
