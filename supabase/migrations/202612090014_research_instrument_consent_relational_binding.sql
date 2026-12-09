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
  (instrument_id is not null and instrument_version is not null and length(instrument_digest)=64 and instrument_digest !~ '[^0-9a-f]'));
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
  (instrument_id is not null and instrument_version is not null and instrument_digest ~ '^[0-9a-f]{64}$')
 );
alter table public.research_participant_consents
 add constraint research_consent_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

alter table public.research_participant_consents
 drop constraint if exists research_participant_consents_vdc_id_study_id_participant_ref_key;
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
  or new.withdrawal_scope is null
  or new.withdrawal_channel is null then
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
)
 );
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
  (instrument_id is not null and instrument_version is not null and instrument_digest ~ '^[0-9a-f]{64}$')
 );
alter table public.research_participant_consents
 add constraint research_consent_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

alter table public.research_participant_consents
 drop constraint if exists research_participant_consents_vdc_id_study_id_participant_ref_key;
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
  or new.withdrawal_scope is null
  or new.withdrawal_channel is null then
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
 if v_actor is null or v_participant_ref is null or v_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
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
)
 );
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
  (instrument_id is not null and instrument_version is not null and instrument_digest ~ '^[0-9a-f]{64}$')
 );
alter table public.research_participant_consents
 add constraint research_consent_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

alter table public.research_participant_consents
 drop constraint if exists research_participant_consents_vdc_id_study_id_participant_ref_key;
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
  or new.withdrawal_scope is null
  or new.withdrawal_channel is null then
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
 if v_actor is null or v_participant_ref is null or v_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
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
)
 );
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
  (instrument_id is not null and instrument_version is not null and instrument_digest ~ '^[0-9a-f]{64}$')
 );
alter table public.research_participant_consents
 add constraint research_consent_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

alter table public.research_participant_consents
 drop constraint if exists research_participant_consents_vdc_id_study_id_participant_ref_key;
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
  or new.withdrawal_scope is null
  or new.withdrawal_channel is null then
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
 if v_actor is null or v_participant_ref is null or v_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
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
)
 );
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
  (instrument_id is not null and instrument_version is not null and instrument_digest ~ '^[0-9a-f]{64}$')
 );
alter table public.research_participant_consents
 add constraint research_consent_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

alter table public.research_participant_consents
 drop constraint if exists research_participant_consents_vdc_id_study_id_participant_ref_key;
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
  or new.withdrawal_scope is null
  or new.withdrawal_channel is null then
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
 if v_actor is null or v_participant_ref is null or v_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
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
)
 );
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
  (instrument_id is not null and instrument_version is not null and instrument_digest ~ '^[0-9a-f]{64}$')
 );
alter table public.research_participant_consents
 add constraint research_consent_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

alter table public.research_participant_consents
 drop constraint if exists research_participant_consents_vdc_id_study_id_participant_ref_key;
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
  or new.withdrawal_scope is null
  or new.withdrawal_channel is null then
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
 if v_actor is null or v_participant_ref is null or v_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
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
)
 );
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
  (instrument_id is not null and instrument_version is not null and instrument_digest ~ '^[0-9a-f]{64}$')
 );
alter table public.research_participant_consents
 add constraint research_consent_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

alter table public.research_participant_consents
 drop constraint if exists research_participant_consents_vdc_id_study_id_participant_ref_key;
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
  or new.withdrawal_scope is null
  or new.withdrawal_channel is null then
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
 if v_actor is null or v_participant_ref is null or v_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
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
)
 );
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
  (instrument_id is not null and instrument_version is not null and instrument_digest ~ '^[0-9a-f]{64}$')
 );
alter table public.research_participant_consents
 add constraint research_consent_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

alter table public.research_participant_consents
 drop constraint if exists research_participant_consents_vdc_id_study_id_participant_ref_key;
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
  or new.withdrawal_scope is null
  or new.withdrawal_channel is null then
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
 if v_actor is null or p_participant_ref is null or p_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}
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
)
 );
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
  (instrument_id is not null and instrument_version is not null and instrument_digest ~ '^[0-9a-f]{64}$')
 );
alter table public.research_participant_consents
 add constraint research_consent_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

alter table public.research_participant_consents
 drop constraint if exists research_participant_consents_vdc_id_study_id_participant_ref_key;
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
  or new.withdrawal_scope is null
  or new.withdrawal_channel is null then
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
 if v_actor is null or v_participant_ref is null or v_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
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
)
 );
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
  (instrument_id is not null and instrument_version is not null and instrument_digest ~ '^[0-9a-f]{64}$')
 );
alter table public.research_participant_consents
 add constraint research_consent_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

alter table public.research_participant_consents
 drop constraint if exists research_participant_consents_vdc_id_study_id_participant_ref_key;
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
  or new.withdrawal_scope is null
  or new.withdrawal_channel is null then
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
 if v_actor is null or v_participant_ref is null or v_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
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
)
 );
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
  (instrument_id is not null and instrument_version is not null and instrument_digest ~ '^[0-9a-f]{64}$')
 );
alter table public.research_participant_consents
 add constraint research_consent_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

alter table public.research_participant_consents
 drop constraint if exists research_participant_consents_vdc_id_study_id_participant_ref_key;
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
  or new.withdrawal_scope is null
  or new.withdrawal_channel is null then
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
 if v_actor is null or v_participant_ref is null or v_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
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
)
 );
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
  (instrument_id is not null and instrument_version is not null and instrument_digest ~ '^[0-9a-f]{64}$')
 );
alter table public.research_participant_consents
 add constraint research_consent_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

alter table public.research_participant_consents
 drop constraint if exists research_participant_consents_vdc_id_study_id_participant_ref_key;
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
  or new.withdrawal_scope is null
  or new.withdrawal_channel is null then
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
 if v_actor is null or v_participant_ref is null or v_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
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
)
 );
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
  (instrument_id is not null and instrument_version is not null and instrument_digest ~ '^[0-9a-f]{64}$')
 );
alter table public.research_participant_consents
 add constraint research_consent_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

alter table public.research_participant_consents
 drop constraint if exists research_participant_consents_vdc_id_study_id_participant_ref_key;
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
  or new.withdrawal_scope is null
  or new.withdrawal_channel is null then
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
 if v_actor is null or v_participant_ref is null or v_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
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
)
 );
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
  (instrument_id is not null and instrument_version is not null and instrument_digest ~ '^[0-9a-f]{64}$')
 );
alter table public.research_participant_consents
 add constraint research_consent_instrument_exact_fk
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
 references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
 on delete restrict;

alter table public.research_participant_consents
 drop constraint if exists research_participant_consents_vdc_id_study_id_participant_ref_key;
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
  or new.withdrawal_scope is null
  or new.withdrawal_channel is null then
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
 if v_actor is null or v_participant_ref is null or v_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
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
