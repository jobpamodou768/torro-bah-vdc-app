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
