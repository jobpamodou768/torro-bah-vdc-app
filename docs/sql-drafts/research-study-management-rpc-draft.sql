-- DRAFT ONLY — study management RPC layer; not a production migration.
-- Requires the research schema draft, key-envelope lifecycle draft and existing VDC permission engine.
-- Study creation/configuration is RPC-only. Direct table writes are revoked.

begin;

create table public.research_study_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 event_type text not null check (event_type in
  ('study_created','study_updated','instrument_attached','study_activated','study_paused','study_completed','study_archived','enumerator_assigned')),
 event_data jsonb not null default '{}'::jsonb check (jsonb_typeof(event_data)='object'),
 created_at timestamptz not null default now(),
 foreign key (study_id,vdc_id) references public.research_studies(id,vdc_id) on delete restrict
);

create index research_study_events_vdc_study_time_idx
 on public.research_study_events(vdc_id,study_id,created_at desc);

alter table public.research_study_events enable row level security;
create policy research_study_events_read on public.research_study_events
 for select to authenticated using (
  public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );

create trigger research_study_events_immutable
 before update or delete on public.research_study_events
 for each row execute function public.research_reject_event_mutation();

revoke all on public.research_study_events from public,anon,authenticated;
grant select on public.research_study_events to authenticated;
-- Keep configuration visible only through VDC-scoped RLS; writes use RPCs.
revoke insert,update,delete on public.research_studies from authenticated;
grant select on public.research_studies to authenticated;
revoke insert,update,delete on public.research_study_instruments from authenticated;
grant select on public.research_study_instruments to authenticated;
revoke insert,update,delete on public.research_assignments from authenticated;
grant select on public.research_assignments to authenticated;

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
 if auth.uid() is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 return query
 select s.id,s.study_code,s.title,s.purpose,s.methodology,s.start_date,s.end_date,
  s.status,s.created_by,s.created_at,s.updated_at
 from public.research_studies s
 where s.vdc_id=p_vdc_id
 order by s.created_at desc,s.id;
end;
$function$;

create or replace function public.research_create_study(
 p_vdc_id uuid,p_study_code text,p_title text,p_purpose text,
 p_methodology text default null,p_start_date date default null,p_end_date date default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare v_actor uuid := auth.uid(); v_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_study_code is null or p_study_code !~ '^[A-Z0-9][A-Z0-9_-]{2,39}$'
  or p_title is null or length(btrim(p_title)) not between 3 and 160
  or p_purpose is null or length(btrim(p_purpose)) not between 10 and 4000
  or (p_methodology is not null and length(p_methodology)>4000)
  or (p_start_date is not null and p_end_date is not null and p_end_date<p_start_date) then
  raise exception using errcode='22023',message='RESEARCH_STUDY_INPUT_INVALID';
 end if;
 insert into public.research_studies(vdc_id,study_code,title,purpose,methodology,start_date,end_date,created_by)
 values(p_vdc_id,p_study_code,btrim(p_title),btrim(p_purpose),nullif(btrim(p_methodology),''),
  p_start_date,p_end_date,v_actor) returning id into v_id;
 insert into public.research_study_events(vdc_id,study_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_id,v_actor,'study_created',
  jsonb_build_object('study_code',p_study_code,'title',btrim(p_title)));
 return v_id;
end;
$function$;

create or replace function public.research_update_study(
 p_vdc_id uuid,p_study_id uuid,p_title text,p_purpose text,
 p_methodology text default null,p_start_date date default null,p_end_date date default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare v_actor uuid := auth.uid(); v_status text;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_title is null or length(btrim(p_title)) not between 3 and 160
  or p_purpose is null or length(btrim(p_purpose)) not between 10 and 4000
  or (p_methodology is not null and length(p_methodology)>4000)
  or (p_start_date is not null and p_end_date is not null and p_end_date<p_start_date) then
  raise exception using errcode='22023',message='RESEARCH_STUDY_INPUT_INVALID';
 end if;
 select s.status into v_status from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='P0002',message='RESEARCH_STUDY_NOT_FOUND'; end if;
 if v_status not in ('draft','paused') then
  raise exception using errcode='55000',message='STUDY_MUST_BE_DRAFT_OR_PAUSED_TO_EDIT';
 end if;
 update public.research_studies set title=btrim(p_title),purpose=btrim(p_purpose),
  methodology=nullif(btrim(p_methodology),''),start_date=p_start_date,end_date=p_end_date,updated_at=now()
 where id=p_study_id and vdc_id=p_vdc_id;
 insert into public.research_study_events(vdc_id,study_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_study_id,v_actor,'study_updated',
  jsonb_build_object('title',btrim(p_title),'start_date',p_start_date,'end_date',p_end_date));
end;
$function$;

create or replace function public.research_attach_study_instrument(
 p_vdc_id uuid,p_study_id uuid,p_questionnaire_version_id uuid,p_is_required boolean default true
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare v_actor uuid := auth.uid(); v_status text; v_questionnaire_id uuid; v_link_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 select s.status into v_status from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='P0002',message='RESEARCH_STUDY_NOT_FOUND'; end if;
 if v_status not in ('draft','paused') then
  raise exception using errcode='55000',message='STUDY_MUST_BE_DRAFT_OR_PAUSED_TO_CONFIGURE';
 end if;
 select qv.questionnaire_id into v_questionnaire_id
 from public.research_questionnaire_versions qv
 where qv.id=p_questionnaire_version_id and qv.vdc_id=p_vdc_id and qv.status='published';
 if not found then
  raise exception using errcode='22023',message='PUBLISHED_QUESTIONNAIRE_VERSION_REQUIRED';
 end if;
 insert into public.research_study_instruments(vdc_id,study_id,questionnaire_id,questionnaire_version_id,is_required)
 values(p_vdc_id,p_study_id,v_questionnaire_id,p_questionnaire_version_id,coalesce(p_is_required,true))
 returning id into v_link_id;
 insert into public.research_study_events(vdc_id,study_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_study_id,v_actor,'instrument_attached',
  jsonb_build_object('questionnaire_version_id',p_questionnaire_version_id,'is_required',coalesce(p_is_required,true)));
 return v_link_id;
end;
$function$;

create or replace function public.research_assign_enumerator(
 p_vdc_id uuid,p_study_id uuid,p_assigned_to uuid,
 p_starts_at timestamptz default null,p_ends_at timestamptz default null,
 p_assignment_scope jsonb default '{}'::jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := auth.uid();
 v_study_status text;
 v_assignment_id uuid;
 v_member_id uuid;
 v_active_devices integer;
 v_latest_key_version_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_assigned_to is null or p_assignment_scope is null
  or jsonb_typeof(p_assignment_scope)<>'object' or pg_column_size(p_assignment_scope)>8000
  or (p_starts_at is not null and p_ends_at is not null and p_ends_at<p_starts_at) then
  raise exception using errcode='22023',message='RESEARCH_ASSIGNMENT_INPUT_INVALID';
 end if;
 select s.status into v_study_status
 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id
 for share;
 if not found or v_study_status<>'active' then
  raise exception using errcode='55000',message='ACTIVE_RESEARCH_STUDY_REQUIRED';
 end if;
 if not exists (
  select 1 from public.research_study_instruments si
  join public.research_questionnaire_versions qv
   on qv.id=si.questionnaire_version_id and qv.vdc_id=si.vdc_id
  where si.vdc_id=p_vdc_id and si.study_id=p_study_id and qv.status='published'
 ) then
  raise exception using errcode='55000',message='PUBLISHED_STUDY_INSTRUMENT_REQUIRED';
 end if;
 select m.id into v_member_id
 from public.user_accounts ua
 join public.members m on m.id=ua.member_id
 where ua.id=p_assigned_to and ua.account_status='active'
  and m.user_id=ua.id and m.vdc_id=p_vdc_id and m.status='approved';
 if not found then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_VDC_MEMBER_REQUIRED';
 end if;
 select count(*) into v_active_devices
 from public.research_device_registrations d
 where d.vdc_id=p_vdc_id and d.user_id=p_assigned_to and d.status='active';
 if v_active_devices=0 then
  raise exception using errcode='55000',message='ACTIVE_RESEARCH_DEVICE_REQUIRED_BEFORE_ASSIGNMENT';
 end if;
 select k.id into v_latest_key_version_id
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.status in ('staging','active')
 order by k.key_version desc
 limit 1
 for share;
 if found and not exists (
  select 1 from public.research_study_key_envelopes e
  where e.key_version_id=v_latest_key_version_id
   and e.device_registration_id in (
    select d.id from public.research_device_registrations d
    where d.vdc_id=p_vdc_id and d.user_id=p_assigned_to and d.status='active'
   )
 ) then
  raise exception using errcode='55000',message='LATEST_STUDY_KEY_ENVELOPE_REQUIRED_FOR_ASSIGNEE';
 end if;
 if exists (
  select 1 from public.research_assignments a
  where a.vdc_id=p_vdc_id and a.study_id=p_study_id
   and a.assigned_to=p_assigned_to and a.status='active'
   and coalesce(a.starts_at,'-infinity'::timestamptz)<=coalesce(p_ends_at,'infinity'::timestamptz)
   and coalesce(p_starts_at,'-infinity'::timestamptz)<=coalesce(a.ends_at,'infinity'::timestamptz)
 ) then
  raise exception using errcode='23505',message='OVERLAPPING_ACTIVE_RESEARCH_ASSIGNMENT_EXISTS';
 end if;
 insert into public.research_assignments(
  vdc_id,study_id,assigned_to,assigned_by,status,starts_at,ends_at,assignment_scope
 ) values (
  p_vdc_id,p_study_id,p_assigned_to,v_actor,'active',p_starts_at,p_ends_at,p_assignment_scope
 ) returning id into v_assignment_id;
 insert into public.research_study_events(vdc_id,study_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_study_id,v_actor,'enumerator_assigned',
  jsonb_build_object('assignment_id',v_assignment_id,'assigned_to',p_assigned_to,
   'starts_at',p_starts_at,'ends_at',p_ends_at));
 return v_assignment_id;
end;
$function$;

create or replace function public.research_transition_study(
 p_vdc_id uuid,p_study_id uuid,p_new_status text,p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare v_actor uuid := auth.uid(); v_old_status text; v_event text;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_reason is not null and length(p_reason)>2000 then
  raise exception using errcode='22023',message='STUDY_TRANSITION_REASON_TOO_LONG';
 end if;
 select s.status into v_old_status from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='P0002',message='RESEARCH_STUDY_NOT_FOUND'; end if;
 if not (
  (v_old_status='draft' and p_new_status in ('active','archived'))
  or (v_old_status='active' and p_new_status in ('paused','completed'))
  or (v_old_status='paused' and p_new_status in ('active','completed','archived'))
  or (v_old_status='completed' and p_new_status='archived')
 ) then raise exception using errcode='55000',message='RESEARCH_STUDY_TRANSITION_NOT_ALLOWED'; end if;
 if p_new_status='active' and not exists(
  select 1 from public.research_study_instruments si
  join public.research_questionnaire_versions qv
   on qv.id=si.questionnaire_version_id and qv.vdc_id=si.vdc_id
  where si.study_id=p_study_id and si.vdc_id=p_vdc_id and qv.status='published'
 ) then raise exception using errcode='55000',message='STUDY_REQUIRES_PUBLISHED_INSTRUMENT'; end if;
 v_event:=case p_new_status when 'active' then 'study_activated'
  when 'paused' then 'study_paused' when 'completed' then 'study_completed'
  else 'study_archived' end;
 update public.research_studies set status=p_new_status,updated_at=now()
 where id=p_study_id and vdc_id=p_vdc_id;
 insert into public.research_study_events(vdc_id,study_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_study_id,v_actor,v_event,
  jsonb_build_object('from',v_old_status,'to',p_new_status,'reason',nullif(btrim(p_reason),'')));
end;
$function$;

alter table public.research_studies enable row level security;
alter table public.research_study_instruments enable row level security;

revoke all on function public.research_list_studies(uuid) from public,anon,authenticated;
revoke all on function public.research_create_study(uuid,text,text,text,text,date,date) from public,anon,authenticated;
revoke all on function public.research_update_study(uuid,uuid,text,text,text,date,date) from public,anon,authenticated;
revoke all on function public.research_attach_study_instrument(uuid,uuid,uuid,boolean) from public,anon,authenticated;
revoke all on function public.research_transition_study(uuid,uuid,text,text) from public,anon,authenticated;
revoke all on function public.research_assign_enumerator(uuid,uuid,uuid,timestamptz,timestamptz,jsonb) from public,anon,authenticated;
grant execute on function public.research_list_studies(uuid) to authenticated;
grant execute on function public.research_create_study(uuid,text,text,text,text,date,date) to authenticated;
grant execute on function public.research_update_study(uuid,uuid,text,text,text,date,date) to authenticated;
grant execute on function public.research_attach_study_instrument(uuid,uuid,uuid,boolean) to authenticated;
grant execute on function public.research_transition_study(uuid,uuid,text,text) to authenticated;
grant execute on function public.research_assign_enumerator(uuid,uuid,uuid,timestamptz,timestamptz,jsonb) to authenticated;

commit;
