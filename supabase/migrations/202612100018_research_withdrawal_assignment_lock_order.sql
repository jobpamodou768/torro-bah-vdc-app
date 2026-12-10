-- Align consent-withdrawal row-lock ordering with consent capture and assignment management.
begin;

create or replace function public.research_withdraw_participant_consent(
 p_vdc_id uuid,p_consent_id uuid,p_scope text,p_channel text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_consent public.research_participant_consents%rowtype;
 v_authorization public.research_fieldwork_authorizations%rowtype;
 v_assignment public.research_enumerator_assignments%rowtype;
begin
 if v_actor is null then
  raise exception using errcode='42501',message='RESEARCH_WITHDRAWAL_NOT_AUTHORISED';
 end if;
 if p_scope is null or p_scope not in ('future_collection_only','future_and_existing_data_review')
  or p_channel is null or p_channel not in ('participant','guardian','authorized_representative') then
  raise exception using errcode='22023',message='RESEARCH_WITHDRAWAL_INPUT_INVALID';
 end if;

 select * into v_consent from public.research_participant_consents
 where id=p_consent_id and vdc_id=p_vdc_id for update;
 if not found then
  raise exception using errcode='42501',message='RESEARCH_CONSENT_NOT_FOUND';
 end if;
 if v_consent.consent_decision<>'agreed' or v_consent.withdrawn_at is not null then
  raise exception using errcode='22023',message='RESEARCH_CONSENT_NOT_ACTIVE';
 end if;

 -- A designated VDC governance/assignment manager may record a withdrawal
 -- even after fieldwork has stopped, so the participant's rights remain usable.
 -- An enumerator must still have both a current assignment and current
 -- authorization for the exact consent's VDC, study and fieldwork request.
 if not public.has_vdc_permission('manage_research_enumerator_assignments',p_vdc_id) then
  -- Keep lock order consistent with consent capture and assignment management:
  -- assignment first, then authorization. This avoids an assignment/auth lock cycle.
  select * into v_assignment
  from public.research_enumerator_assignments
  where vdc_id=v_consent.vdc_id and study_id=v_consent.study_id
   and fieldwork_authorization_id=v_consent.fieldwork_authorization_id
   and enumerator_user_id=v_actor and status='active'
   and current_date between assignment_start and assignment_end
  for share;
  if not found then
   raise exception using errcode='42501',message='RESEARCH_WITHDRAWAL_ENUMERATOR_ASSIGNMENT_NOT_CURRENT';
  end if;

  select * into v_authorization
  from public.research_fieldwork_authorizations
  where id=v_consent.fieldwork_authorization_id
   and vdc_id=v_consent.vdc_id and study_id=v_consent.study_id
   and status='authorized'
   and current_date between fieldwork_start and fieldwork_end
  for share;
  if not found then
   raise exception using errcode='42501',message='RESEARCH_WITHDRAWAL_FIELDWORK_NOT_CURRENT';
  end if;
 end if;

 update public.research_participant_consents
 set withdrawn_at=now(),withdrawal_scope=p_scope,
  withdrawal_channel=p_channel,updated_at=now()
 where id=p_consent_id and vdc_id=p_vdc_id;
 insert into public.research_participant_consent_events(
  vdc_id,consent_id,actor_user_id,event_type,event_data
 ) values(
  p_vdc_id,p_consent_id,v_actor,'withdrawal_recorded',
  jsonb_build_object('scope',p_scope,'channel',p_channel)
 );
 return p_consent_id;
end;
$function$;

revoke all on function public.research_withdraw_participant_consent(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_withdraw_participant_consent(uuid,uuid,text,text) to authenticated;

commit;
