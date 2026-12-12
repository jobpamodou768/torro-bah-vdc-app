-- Explicit NULL rejection for Research consent decisions and withdrawal metadata.
-- Depends on 202612090014_research_instrument_consent_relational_binding.sql.
-- No respondent-response storage or capture capability is introduced.
begin;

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
  or p_decision is null or p_decision not in ('agreed','declined')
  or p_method is null or p_method not in ('written','verbal','accessible_format') then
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
 if p_scope is null or p_scope not in ('future_collection_only','future_and_existing_data_review')
  or p_channel is null or p_channel not in ('participant','guardian','authorized_representative') then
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
  or new.withdrawal_scope is null
  or new.withdrawal_scope not in ('future_collection_only','future_and_existing_data_review')
  or new.withdrawal_channel is null
  or new.withdrawal_channel not in ('participant','guardian','authorized_representative')
  or new.updated_at is distinct from new.withdrawn_at then
  raise exception using errcode='55000',message='RESEARCH_CONSENT_RECORD_IS_IMMUTABLE_EXCEPT_ONE_WAY_WITHDRAWAL';
 end if;
 return new;
end;$function$;

revoke all on function public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text) from public,anon,authenticated;
revoke all on function public.research_withdraw_participant_consent(uuid,uuid,text,text) from public,anon,authenticated;
revoke all on function public.research_consent_history_guard() from public,anon,authenticated;
grant execute on function public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text) to authenticated;
grant execute on function public.research_withdraw_participant_consent(uuid,uuid,text,text) to authenticated;

commit;
