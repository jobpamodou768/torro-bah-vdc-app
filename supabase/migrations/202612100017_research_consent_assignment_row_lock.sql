-- Serialize consent capture against enumerator assignment suspension/revocation.
begin;

create or replace function public.research_record_participant_consent(
 p_vdc_id uuid,p_study_id uuid,p_authorization_id uuid,p_participant_ref text,
 p_protocol_ref text,p_consent_version text,p_decision text,p_method text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid(); v_auth public.research_fieldwork_authorizations%rowtype;
 v_instrument public.research_instruments%rowtype; v_assignment public.research_enumerator_assignments%rowtype;
 v_id uuid; v_participant_ref text;
begin
 if v_actor is null or p_participant_ref is null or length(p_participant_ref) not between 6 and 64
  or p_participant_ref !~ '^[A-Z0-9]' or p_participant_ref ~ '[^A-Z0-9_-]'
  or p_protocol_ref is null or length(btrim(p_protocol_ref)) not between 3 and 160
  or p_consent_version is null or length(btrim(p_consent_version)) not between 1 and 40
  or p_decision is null or p_decision not in ('agreed','declined')
  or p_method is null or p_method not in ('written','verbal','accessible_format') then
  raise exception using errcode='22023',message='RESEARCH_CONSENT_INPUT_INVALID';
 end if;
 -- Lock the exact enumerator assignment before locking fieldwork authorization.
 -- Assignment-management transitions lock this row FOR UPDATE, so this shared
 -- lock prevents suspension/revocation racing between eligibility and consent insert.
 if not public.has_vdc_permission('manage_research_enumerator_assignments',p_vdc_id) then
  select * into v_assignment from public.research_enumerator_assignments a
  where a.vdc_id=p_vdc_id and a.study_id=p_study_id and a.fieldwork_authorization_id=p_authorization_id
   and a.enumerator_user_id=v_actor and a.status='active'
   and current_date between a.assignment_start and a.assignment_end
  for share;
  if not found then
   raise exception using errcode='42501',message='ENUMERATOR_NOT_CURRENTLY_ASSIGNED_TO_THIS_FIELDWORK';
  end if;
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

revoke all on function public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text) from public,anon,authenticated;
grant execute on function public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text) to authenticated;

commit;
