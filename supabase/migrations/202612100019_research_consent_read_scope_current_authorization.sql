-- Limit enumerator consent reads and withdrawals to the enumerator's own
-- records while their exact assignment and fieldwork authorization are current.
begin;

drop policy if exists research_fieldwork_authorizations_read on public.research_fieldwork_authorizations;
create policy research_fieldwork_authorizations_read on public.research_fieldwork_authorizations
for select to authenticated using (
 public.has_vdc_permission('request_research_fieldwork',vdc_id)
 or public.has_vdc_permission('authorize_research_fieldwork',vdc_id)
 or public.has_vdc_permission('audit_research_history',vdc_id)
 or (
  status='authorized'
  and current_date between fieldwork_start and fieldwork_end
  and exists(select 1 from public.research_enumerator_assignments a
   where a.vdc_id=research_fieldwork_authorizations.vdc_id
    and a.fieldwork_authorization_id=research_fieldwork_authorizations.id
    and a.study_id=research_fieldwork_authorizations.study_id
    and a.enumerator_user_id=auth.uid() and a.status='active'
    and current_date between a.assignment_start and a.assignment_end)
 )
);

drop policy if exists research_participant_consents_read on public.research_participant_consents;
create policy research_participant_consents_read on public.research_participant_consents
for select to authenticated using (
 public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
 or public.has_vdc_permission('audit_research_history',vdc_id)
 or (
  recorded_by=auth.uid()
  and exists(select 1
   from public.research_enumerator_assignments a
   join public.research_fieldwork_authorizations f
    on f.id=a.fieldwork_authorization_id
    and f.vdc_id=a.vdc_id
    and f.study_id=a.study_id
   where a.vdc_id=research_participant_consents.vdc_id
    and a.study_id=research_participant_consents.study_id
    and a.fieldwork_authorization_id=research_participant_consents.fieldwork_authorization_id
    and a.enumerator_user_id=auth.uid()
    and a.status='active'
    and current_date between a.assignment_start and a.assignment_end
    and f.status='authorized'
    and current_date between f.fieldwork_start and f.fieldwork_end)
 )
);

drop policy if exists research_participant_consent_events_read on public.research_participant_consent_events;
create policy research_participant_consent_events_read on public.research_participant_consent_events
for select to authenticated using (
 public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
 or public.has_vdc_permission('audit_research_history',vdc_id)
 or (
  actor_user_id=auth.uid()
  and exists(select 1
   from public.research_participant_consents c
   join public.research_enumerator_assignments a
    on a.vdc_id=c.vdc_id and a.study_id=c.study_id
    and a.fieldwork_authorization_id=c.fieldwork_authorization_id
   join public.research_fieldwork_authorizations f
    on f.id=a.fieldwork_authorization_id and f.vdc_id=a.vdc_id
    and f.study_id=a.study_id
   where c.id=research_participant_consent_events.consent_id
    and c.vdc_id=research_participant_consent_events.vdc_id
    and c.recorded_by=auth.uid()
    and a.enumerator_user_id=auth.uid()
    and a.status='active'
    and current_date between a.assignment_start and a.assignment_end
    and f.status='authorized'
    and current_date between f.fieldwork_start and f.fieldwork_end)
 )
);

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

 -- Only the VDC assignment/governance manager may record withdrawal for
 -- another enumerator's record or after fieldwork closes.
 if not public.has_vdc_permission('manage_research_enumerator_assignments',p_vdc_id) then
  if v_consent.recorded_by is distinct from v_actor then
   raise exception using errcode='42501',message='RESEARCH_WITHDRAWAL_NOT_OWN_CONSENT_RECORD';
  end if;

  -- Preserve assignment-then-authorization lock order.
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
