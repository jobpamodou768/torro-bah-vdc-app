# Preview ledger SQL supplement — part 3

> **ARCHIVAL EVIDENCE ONLY — NOT A MIGRATION FILE.** These statements were read from the hosted Supabase migration ledger. Do not execute this document, replay it, or copy its SQL blocks into `supabase/migrations/`. It is not a canonical migration chain. Review each statement against the live schema and repository history before any future forward-only change. No hosted database was modified by this export.

## 20261214035950 — revoke_research_authority_trigger_execute

Source: hosted preview project migration ledger. Stored statement payload; character count: 350.

````sql
-- Trigger-only function: callers must not invoke it directly through RPC.
-- PostgreSQL checks EXECUTE when CREATE TRIGGER is issued; trigger execution
-- itself does not require granting EXECUTE to application roles.
begin;

revoke all on function public.research_governance_authority_event_immutable()
  from public, anon, authenticated;

commit;

````

## 20261214035951 — revoke_member_role_trigger_execute

Source: hosted preview project migration ledger. Stored statement payload; character count: 263.

````sql
-- This function is invoked only by the member_role_assignments trigger.
-- It should not be callable directly through PostgREST or by API roles.
begin;

revoke all on function public.validate_member_role_assignment()
  from public, anon, authenticated;

commit;

````

## 20261214035952 — research_consent_null_input_validation

Source: hosted preview project migration ledger. Stored statement payload; character count: 9146.

````sql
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

````

## 20261214035954 — research_authority_null_decision_validation

Source: hosted preview project migration ledger. Stored statement payload; character count: 2251.

````sql
-- Reject NULL and oversized authority-decision inputs explicitly.
-- Keeps the existing VDC scope and independent approval rules unchanged.
begin;

create or replace function public.research_governance_authority_decide(
 p_vdc_id uuid,p_authority_id uuid,p_approve boolean,p_reason text default null
) returns uuid language plpgsql security definer set search_path=''
as $$
declare a uuid:=auth.uid(); proposer uuid; delegate uuid; state text;
begin
 if a is null or not public.has_vdc_permission('manage_delegations',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_AUTHORITY_DECISION_NOT_AUTHORISED';
 end if;
 if p_approve is null
  or (not p_approve and length(btrim(coalesce(p_reason,''))) not between 5 and 2000)
  or (p_approve and p_reason is not null and length(p_reason)>2000) then
  raise exception using errcode='22023',message='RESEARCH_AUTHORITY_DECISION_INPUT_INVALID';
 end if;
 select granted_by,delegated_to,status into proposer,delegate,state
 from public.research_governance_authorities
 where id=p_authority_id and vdc_id=p_vdc_id for update;
 if not found or state<>'pending_approval' then
  raise exception using errcode='22023',message='RESEARCH_AUTHORITY_NOT_PENDING';
 end if;
 if a=proposer or a=delegate then
  raise exception using errcode='42501',message='RESEARCH_AUTHORITY_SEPARATION_OF_DUTIES_REQUIRED';
 end if;
 update public.research_governance_authorities set
  status=case when p_approve then 'active' else 'rejected' end,
  approved_by=case when p_approve then a else null end,
  approved_at=case when p_approve then now() else null end,
  rejection_reason=case when p_approve then null else btrim(p_reason) end
 where id=p_authority_id and vdc_id=p_vdc_id;
 insert into public.research_governance_authority_events(vdc_id,authority_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_authority_id,a,case when p_approve then 'approved' else 'rejected' end,
  jsonb_build_object('reason',nullif(btrim(p_reason),'')));
 return p_authority_id;
end; $$;

revoke all on function public.research_governance_authority_decide(uuid,uuid,boolean,text) from public,anon;
grant execute on function public.research_governance_authority_decide(uuid,uuid,boolean,text) to authenticated;

commit;

````

## 20261214035955 — research_consent_withdrawal_live_assignment_guard

Source: hosted preview project migration ledger. Stored statement payload; character count: 3408.

````sql
-- Require enumerators to have a live assignment and live fieldwork authority
-- when recording a participant's consent withdrawal.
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

````

## 20261214035957 — research_consent_assignment_row_lock

Source: hosted preview project migration ledger. Stored statement payload; character count: 5233.

````sql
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

````

## 20261214035958 — research_withdrawal_assignment_lock_order

Source: hosted preview project migration ledger. Stored statement payload; character count: 3536.

````sql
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

````

## 20261214040000 — research_consent_read_scope_current_authorization

Source: hosted preview project migration ledger. Stored statement payload; character count: 6655.

````sql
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

````

## 20261214040001 — pin_officer_vacancy_rpc_search_path

Source: hosted preview project migration ledger. Stored statement payload; character count: 422.

````sql
-- Pin the remaining officer-vacancy SECURITY DEFINER RPCs to an empty
-- search_path. Their object references are schema-qualified in the function
-- bodies, so they do not need public or pg_temp on the execution path.
begin;

alter function public.publish_vdc_officer_vacancy(uuid)
  set search_path = '';

alter function public.review_vdc_officer_position_application(uuid, text, text)
  set search_path = '';

commit;

````

## 20261214040453 — research_indicator_separation_of_duties

Source: hosted preview project migration ledger. Stored statement payload; character count: 526.

````sql
insert into public.role_permissions (role_id, permission_id)
select r.id, p.id
from public.roles r
join public.permissions p on p.permission_code = 'manage_research_indicators'
where r.role_code = 'secretary_general'
on conflict (role_id, permission_id) do nothing;

insert into public.role_permissions (role_id, permission_id)
select r.id, p.id
from public.roles r
join public.permissions p on p.permission_code = 'review_research_indicators'
where r.role_code = 'chairperson'
on conflict (role_id, permission_id) do nothing;
````

## 20261214040709 — 202612130001_research_indicator_separation_of_duties

Source: hosted preview project migration ledger. Stored statement payload; character count: 526.

````sql
insert into public.role_permissions (role_id, permission_id)
select r.id, p.id
from public.roles r
join public.permissions p on p.permission_code = 'manage_research_indicators'
where r.role_code = 'secretary_general'
on conflict (role_id, permission_id) do nothing;

insert into public.role_permissions (role_id, permission_id)
select r.id, p.id
from public.roles r
join public.permissions p on p.permission_code = 'review_research_indicators'
where r.role_code = 'chairperson'
on conflict (role_id, permission_id) do nothing;
````

## 20261214041751 — research_device_enrolment_rate_limit_serialization

Source: hosted preview project migration ledger. Stored statement payload; character count: 16564.

````sql
-- Device enrolment challenge, proof completion, independent approval and revocation.
-- Only the trusted Edge gateway may start or complete cryptographic enrolment.
-- The VDC's authorised device manager independently approves or rejects devices.
begin;

-- Device approval is a distinct capability from enumerator assignment
-- management. The Secretary General receives this capability by default.
insert into public.permissions(permission_code,permission_name,description)
values ('manage_research_devices','Manage Research Devices',
 'Independently approve, reject and revoke cryptographically registered research devices.')
on conflict(permission_code) do nothing;

-- Do not assign device-management authority to an officer role automatically.
-- The VDC must approve the exact role/permission assignment separately.

create or replace function public.research_start_device_enrolment(
 p_actor_user_id uuid,p_vdc_id uuid,p_study_id uuid,
 p_authorization_id uuid,p_assignment_id uuid,
 p_device_label text,p_platform text,
 p_agreement_public_jwk jsonb,p_agreement_fingerprint text,
 p_signing_public_jwk jsonb,p_signing_fingerprint text,
 p_nonce bytea,p_expires_at timestamptz
) returns table(device_id uuid,challenge_id uuid)
language plpgsql security definer set search_path=''
as $function$
declare
 v_device_id uuid;
 v_challenge_id uuid;
 v_existing public.research_device_registrations%rowtype;
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_ENROLMENT_GATEWAY_ONLY';
 end if;
 if p_actor_user_id is null or p_vdc_id is null or p_study_id is null
  or p_authorization_id is null or p_assignment_id is null
  or p_nonce is null or octet_length(p_nonce)<>32
  or p_agreement_public_jwk is null or jsonb_typeof(p_agreement_public_jwk)<>'object'
  or p_signing_public_jwk is null or jsonb_typeof(p_signing_public_jwk)<>'object'
  or p_agreement_fingerprint is null or p_agreement_fingerprint !~ '^[0-9a-f]{64}$'
  or p_signing_fingerprint is null or p_signing_fingerprint !~ '^[0-9a-f]{64}$'
  or p_device_label is null or length(btrim(p_device_label)) not between 2 and 100
  or p_platform is null or p_platform not in ('pwa','android','ios','desktop','other')
  or p_expires_at is null or p_expires_at<=now()
  or p_expires_at>now()+interval '5 minutes' then
  raise exception using errcode='22023',message='DEVICE_ENROLMENT_INPUT_INVALID';
 end if;

 if not exists(
  select 1 from public.research_enumerator_assignments a
  join public.research_fieldwork_authorizations f
   on f.id=a.fieldwork_authorization_id and f.vdc_id=a.vdc_id and f.study_id=a.study_id
  join public.research_studies s on s.id=a.study_id and s.vdc_id=a.vdc_id
  join public.research_instruments i
   on i.id=f.instrument_id and i.vdc_id=f.vdc_id and i.study_id=f.study_id
    and i.instrument_version=f.instrument_version and i.content_digest=f.instrument_digest
  join public.user_accounts ua on ua.id=a.enumerator_user_id
  join public.members m on m.id=ua.member_id and m.user_id=ua.id
  where a.id=p_assignment_id and a.vdc_id=p_vdc_id and a.study_id=p_study_id
   and a.fieldwork_authorization_id=p_authorization_id
   and a.enumerator_user_id=p_actor_user_id and a.status='active'
   and current_date between a.assignment_start and a.assignment_end
   and f.status='authorized' and current_date between f.fieldwork_start and f.fieldwork_end
   and s.status in ('approved','active')
   and i.status='approved' and i.approved_by is not null and i.approved_by<>i.created_by
   and i.content_digest=public.research_instrument_content_digest(
    i.instrument_code,i.instrument_version,i.title,i.purpose,i.question_schema)
   and ua.account_status='active' and m.status='approved' and m.vdc_id=p_vdc_id
 ) then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_FIELDWORK_ASSIGNMENT_REQUIRED';
 end if;

 -- Serialize enrolment starts per user and VDC so concurrent requests cannot
 -- race past the five-challenges-per-hour limit.
 perform pg_catalog.pg_advisory_xact_lock(
  pg_catalog.hashtextextended(p_actor_user_id::text || ':' || p_vdc_id::text, 0)
 );

 if (select count(*) from public.research_device_enrolment_challenges c
  where c.user_id=p_actor_user_id and c.vdc_id=p_vdc_id
   and c.created_at>now()-interval '1 hour')>=5 then
  raise exception using errcode='54000',message='DEVICE_ENROLMENT_RATE_LIMITED';
 end if;

 select d.* into v_existing
 from public.research_device_registrations d
 where d.vdc_id=p_vdc_id and d.user_id=p_actor_user_id
  and d.study_id=p_study_id and d.assignment_id=p_assignment_id
  and d.public_key_fingerprint=p_agreement_fingerprint
  and d.proof_signing_fingerprint=p_signing_fingerprint
 for update;

 if found then
  if v_existing.status<>'pending_proof' then
   raise exception using errcode='55000',message='DEVICE_KEY_ALREADY_REGISTERED';
  end if;
  v_device_id:=v_existing.id;
  update public.research_device_registrations
  set device_label=btrim(p_device_label),platform=p_platform,updated_at=now()
  where id=v_device_id;
 else
  if exists(
   select 1 from public.research_device_registrations d
   where d.vdc_id=p_vdc_id and d.user_id=p_actor_user_id
    and d.study_id=p_study_id and d.assignment_id=p_assignment_id
    and (d.public_key_fingerprint=p_agreement_fingerprint
      or d.proof_signing_fingerprint=p_signing_fingerprint)
  ) then
   raise exception using errcode='55000',message='DEVICE_KEY_ALREADY_REGISTERED';
  end if;
  insert into public.research_device_registrations(
   vdc_id,user_id,study_id,fieldwork_authorization_id,assignment_id,
   device_label,platform,key_algorithm,public_key_jwk,public_key_fingerprint,
   proof_algorithm,proof_signing_public_key_jwk,proof_signing_fingerprint,
   key_version,assurance_level,status
  ) values(
   p_vdc_id,p_actor_user_id,p_study_id,p_authorization_id,p_assignment_id,
   btrim(p_device_label),p_platform,'ECDH-P256',p_agreement_public_jwk,p_agreement_fingerprint,
   'ECDSA-P256-SHA256',p_signing_public_jwk,p_signing_fingerprint,
   1,'browser_non_hardware','pending_proof'
  ) returning id into v_device_id;
 end if;

 if exists(
  select 1 from public.research_device_enrolment_challenges c
  where c.device_registration_id=v_device_id and c.consumed_at is null
   and c.expires_at>now()
 ) then
  raise exception using errcode='55000',message='DEVICE_ENROLMENT_CHALLENGE_ALREADY_ACTIVE';
 end if;

 insert into public.research_device_enrolment_challenges(
  vdc_id,user_id,study_id,assignment_id,device_registration_id,
  signing_fingerprint,agreement_fingerprint,nonce_sha256,expires_at
 ) values(
  p_vdc_id,p_actor_user_id,p_study_id,p_assignment_id,v_device_id,
  p_signing_fingerprint,p_agreement_fingerprint,extensions.digest(p_nonce,'sha256'),p_expires_at
 ) returning id into v_challenge_id;

 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,event_data
 ) values(
  p_vdc_id,v_device_id,p_actor_user_id,'registration_requested',
  jsonb_build_object('challenge_id',v_challenge_id,
   'signing_fingerprint',p_signing_fingerprint,
   'agreement_fingerprint',p_agreement_fingerprint)
 );

 return query select v_device_id,v_challenge_id;
end;
$function$;
revoke all on function public.research_start_device_enrolment(uuid,uuid,uuid,uuid,uuid,text,text,jsonb,text,jsonb,text,bytea,timestamptz)
 from public,anon,authenticated;
grant execute on function public.research_start_device_enrolment(uuid,uuid,uuid,uuid,uuid,text,text,jsonb,text,jsonb,text,bytea,timestamptz)
 to service_role;

create or replace function public.research_complete_device_enrolment_proof(
 p_challenge_id uuid,p_actor_user_id uuid,p_nonce_sha256 bytea,
 p_signing_fingerprint text,p_agreement_fingerprint text,
 p_verification_reference text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_challenge public.research_device_enrolment_challenges%rowtype;
 v_device public.research_device_registrations%rowtype;
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_PROOF_GATEWAY_ONLY';
 end if;
 if p_actor_user_id is null or p_nonce_sha256 is null or octet_length(p_nonce_sha256)<>32
  or p_signing_fingerprint is null or p_agreement_fingerprint is null
  or p_verification_reference is null
  or p_signing_fingerprint !~ '^[0-9a-f]{64}$'
  or p_agreement_fingerprint !~ '^[0-9a-f]{64}$'
  or p_verification_reference !~ '^[0-9a-f]{64}$' then
  raise exception using errcode='22023',message='DEVICE_PROOF_INPUT_INVALID';
 end if;

 select * into v_challenge
 from public.research_device_enrolment_challenges c
 where c.id=p_challenge_id and c.user_id=p_actor_user_id
  and c.consumed_at is null and c.expires_at>now()
  and c.expires_at<=c.created_at+interval '5 minutes'
  and c.nonce_sha256=p_nonce_sha256
  and c.signing_fingerprint=p_signing_fingerprint
  and c.agreement_fingerprint=p_agreement_fingerprint
 for update;
 if not found or v_challenge.device_registration_id is null then
  raise exception using errcode='42501',message='DEVICE_ENROLMENT_CHALLENGE_INVALID';
 end if;

 select * into v_device
 from public.research_device_registrations d
 where d.id=v_challenge.device_registration_id
  and d.vdc_id=v_challenge.vdc_id and d.user_id=v_challenge.user_id
  and d.study_id=v_challenge.study_id and d.assignment_id=v_challenge.assignment_id
  and d.status='pending_proof'
  and d.proof_signing_fingerprint=p_signing_fingerprint
  and d.public_key_fingerprint=p_agreement_fingerprint
 for update;
 if not found then
  raise exception using errcode='42501',message='DEVICE_ENROLMENT_DEVICE_BINDING_INVALID';
 end if;

 if not exists(
  select 1 from public.research_enumerator_assignments a
  join public.research_fieldwork_authorizations f
   on f.id=a.fieldwork_authorization_id and f.vdc_id=a.vdc_id and f.study_id=a.study_id
  join public.research_studies s on s.id=a.study_id and s.vdc_id=a.vdc_id
  join public.research_instruments i
   on i.id=f.instrument_id and i.vdc_id=f.vdc_id and i.study_id=f.study_id
    and i.instrument_version=f.instrument_version and i.content_digest=f.instrument_digest
  join public.user_accounts ua on ua.id=a.enumerator_user_id
  join public.members m on m.id=ua.member_id and m.user_id=ua.id
  where a.id=v_challenge.assignment_id and a.vdc_id=v_challenge.vdc_id
   and a.study_id=v_challenge.study_id and a.enumerator_user_id=p_actor_user_id
   and a.status='active' and current_date between a.assignment_start and a.assignment_end
   and f.id=v_device.fieldwork_authorization_id and f.status='authorized'
   and current_date between f.fieldwork_start and f.fieldwork_end
   and s.status in ('approved','active')
   and i.status='approved' and i.approved_by is not null and i.approved_by<>i.created_by
   and i.content_digest=public.research_instrument_content_digest(
    i.instrument_code,i.instrument_version,i.title,i.purpose,i.question_schema)
   and ua.account_status='active' and m.status='approved' and m.vdc_id=v_challenge.vdc_id
 ) then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_FIELDWORK_ASSIGNMENT_REQUIRED';
 end if;

 update public.research_device_registrations
 set status='pending_approval',proof_verified_at=now(),
  proof_verification_reference=p_verification_reference,updated_at=now()
 where id=v_device.id and status='pending_proof';

 update public.research_device_enrolment_challenges
 set consumed_at=now()
 where id=v_challenge.id and consumed_at is null;

 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,event_data
 ) values(
  v_device.vdc_id,v_device.id,p_actor_user_id,'proof_verified',
  jsonb_build_object('challenge_id',v_challenge.id,
   'signing_fingerprint',p_signing_fingerprint,
   'agreement_fingerprint',p_agreement_fingerprint,
   'verification_reference',p_verification_reference)
 );
 return v_device.id;
end;
$function$;
revoke all on function public.research_complete_device_enrolment_proof(uuid,uuid,bytea,text,text,text)
 from public,anon,authenticated;
grant execute on function public.research_complete_device_enrolment_proof(uuid,uuid,bytea,text,text,text)
 to service_role;

create or replace function public.research_decide_device_registration(
 p_vdc_id uuid,p_device_id uuid,p_decision text,p_reason text default null
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_device public.research_device_registrations%rowtype;
 v_event text;
begin
 if v_actor is null or not public.has_vdc_permission(
  'manage_research_devices',p_vdc_id
 ) then
  raise exception using errcode='42501',message='DEVICE_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_decision is null or p_decision not in ('approve','reject','revoke') then
  raise exception using errcode='22023',message='DEVICE_DECISION_INVALID';
 end if;
 if (p_decision in ('reject','revoke')
  and length(btrim(coalesce(p_reason,''))) not between 5 and 1000)
  or (p_decision='approve' and length(coalesce(p_reason,''))>1000) then
  raise exception using errcode='22023',message='DEVICE_DECISION_REASON_REQUIRED';
 end if;

 select * into v_device
 from public.research_device_registrations d
 where d.id=p_device_id and d.vdc_id=p_vdc_id
 for update;
 if not found then
  raise exception using errcode='22023',message='DEVICE_REGISTRATION_NOT_FOUND';
 end if;
 if v_device.user_id=v_actor then
  raise exception using errcode='42501',message='DEVICE_SELF_APPROVAL_NOT_ALLOWED';
 end if;

 if p_decision='approve' then
  if v_device.status<>'pending_approval' or v_device.proof_verified_at is null then
   raise exception using errcode='55000',message='VERIFIED_DEVICE_PROOF_REQUIRED_BEFORE_APPROVAL';
  end if;
  if not exists(
   select 1 from public.research_enumerator_assignments a
   join public.research_fieldwork_authorizations f
    on f.id=a.fieldwork_authorization_id and f.vdc_id=a.vdc_id and f.study_id=a.study_id
   join public.research_studies s on s.id=a.study_id and s.vdc_id=a.vdc_id
   join public.research_instruments i
    on i.id=f.instrument_id and i.vdc_id=f.vdc_id and i.study_id=f.study_id
     and i.instrument_version=f.instrument_version and i.content_digest=f.instrument_digest
   where a.id=v_device.assignment_id and a.vdc_id=p_vdc_id
    and a.enumerator_user_id=v_device.user_id and a.study_id=v_device.study_id
    and a.status='active' and current_date between a.assignment_start and a.assignment_end
    and f.id=v_device.fieldwork_authorization_id and f.status='authorized'
    and current_date between f.fieldwork_start and f.fieldwork_end
    and s.status in ('approved','active')
    and i.status='approved' and i.approved_by is not null and i.approved_by<>i.created_by
    and i.content_digest=public.research_instrument_content_digest(
     i.instrument_code,i.instrument_version,i.title,i.purpose,i.question_schema)
  ) then
   raise exception using errcode='42501',message='ACTIVE_FIELDWORK_ASSIGNMENT_REQUIRED_FOR_DEVICE_APPROVAL';
  end if;
  update public.research_device_registrations
  set status='active',approved_by=v_actor,approved_at=now(),
   approval_reason=nullif(btrim(p_reason),''),updated_at=now()
  where id=p_device_id and vdc_id=p_vdc_id;
  v_event:='approval_granted';
 elsif p_decision='reject' then
  if v_device.status not in ('pending_proof','pending_approval') then
   raise exception using errcode='55000',message='DEVICE_NOT_PENDING_DECISION';
  end if;
  update public.research_device_registrations
  set status='rejected',approval_reason=btrim(p_reason),updated_at=now()
  where id=p_device_id and vdc_id=p_vdc_id;
  v_event:='approval_rejected';
 else
  if v_device.status<>'active' then
   raise exception using errcode='55000',message='ONLY_ACTIVE_DEVICE_CAN_BE_REVOKED';
  end if;
  update public.research_device_registrations
  set status='revoked',revoked_by=v_actor,revoked_at=now(),
   revocation_reason=btrim(p_reason),updated_at=now()
  where id=p_device_id and vdc_id=p_vdc_id;
  v_event:='device_revoked';
 end if;

 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,event_data
 ) values(
  p_vdc_id,p_device_id,v_actor,v_event,
  jsonb_build_object('decision',p_decision,'reason',nullif(btrim(coalesce(p_reason,'')),''))
 );
 return p_device_id;
end;
$function$;
revoke all on function public.research_decide_device_registration(uuid,uuid,text,text)
 from public,anon,authenticated;
grant execute on function public.research_decide_device_registration(uuid,uuid,text,text)
 to authenticated;

commit;

````

## 20261214055401 — minimise_public_membership_card_verification

Source: hosted preview project migration ledger. Stored statement payload; character count: 1439.

````sql
-- Public QR verification returns only the details needed to confirm a card.
-- Do not expose the member's internal membership status separately: the
-- verification_status already communicates whether the card is valid.
drop function if exists public.verify_vdc_membership_card(text);

create function public.verify_vdc_membership_card(card_token text)
returns table(
  card_serial text,
  vdc_name text,
  member_name text,
  membership_number text,
  verification_status text,
  issued_at timestamptz
)
language sql
stable
security definer
set search_path to ''
as $function$
  select ci.card_serial,
         v.vdc_name,
         m.full_name,
         m.membership_id,
         case when ci.status = 'active' and m.status = 'approved'
              then 'VALID' else 'NOT VALID' end,
         ci.issued_at
    from public.membership_card_issues ci
    join public.members m on m.id = ci.member_id
    join public.vdcs v on v.id = ci.vdc_id
   where ci.verification_token::text = btrim(card_token)
   limit 1;
$function$;

revoke all on function public.verify_vdc_membership_card(text)
  from public, anon, authenticated;
grant execute on function public.verify_vdc_membership_card(text)
  to anon, authenticated;

comment on function public.verify_vdc_membership_card(text) is
  'Public QR card verification. Returns only card identity and validity fields; internal membership status is not disclosed.';

notify pgrst, 'reload schema';
````

## 20261214062235 — optimize_auth_rls_initplans

Source: hosted preview project migration ledger. Stored statement payload; character count: 2846.

````sql
-- Resolve the Supabase auth_rls_initplan warnings without changing policy logic.
-- Only the 17 policies identified by the advisor are touched. Wrapping auth.uid()
-- in a scalar SELECT evaluates it once per statement rather than once per row.
begin;

do $migration$
declare
  p record;
  v_using text;
  v_check text;
  v_roles text;
begin
  for p in
    select *
    from pg_policies
    where schemaname = 'public'
      and (tablename, policyname) in (
        ('financial_approvals','financial_approvals_insert'),
        ('members','members_select_own_linked_record'),
        ('research_device_events','research_device_events_read'),
        ('research_device_key_versions','research_device_key_versions_read'),
        ('research_device_registrations','research_device_registrations_read'),
        ('research_device_sync_batches','research_device_sync_batches_read'),
        ('research_enumerator_assignment_events','research_enumerator_assignment_events_read'),
        ('research_enumerator_assignments','research_enumerator_assignments_read'),
        ('research_fieldwork_authorization_events','research_fieldwork_authorization_events_read'),
        ('research_fieldwork_authorizations','research_fieldwork_authorizations_read'),
        ('research_governance_authorities','research_governance_authorities_read'),
        ('research_governance_authority_events','research_governance_authority_events_read'),
        ('research_participant_consent_events','research_participant_consent_events_read'),
        ('research_participant_consents','research_participant_consents_read'),
        ('user_accounts','Users can view own account'),
        ('vdc_custom_positions','vdc_custom_positions_insert'),
        ('vdc_documents','vdc_documents_select')
      )
      and (
        replace(lower(coalesce(qual, '')), '(select auth.uid())', '') like '%auth.uid()%'
        or replace(lower(coalesce(with_check, '')), '(select auth.uid())', '') like '%auth.uid()%'
      )
  loop
    v_using := case when p.qual is null then null
      else replace(p.qual, 'auth.uid()', '(select auth.uid())') end;
    v_check := case when p.with_check is null then null
      else replace(p.with_check, 'auth.uid()', '(select auth.uid())') end;
    select string_agg(quote_ident(role_name::text), ', ' order by role_name::text)
      into v_roles
      from unnest(p.roles) as role_name;

    execute format('drop policy %I on %I.%I',
      p.policyname, p.schemaname, p.tablename);

    execute format(
      'create policy %I on %I.%I as %s for %s to %s%s%s',
      p.policyname, p.schemaname, p.tablename, p.permissive, p.cmd, v_roles,
      case when v_using is null then '' else format(' using (%s)', v_using) end,
      case when v_check is null then '' else format(' with check (%s)', v_check) end
    );
  end loop;

end;
$migration$;

commit;

````

## 20261214063117 — merge_permissive_read_policies

Source: hosted preview project migration ledger. Stored statement payload; character count: 998.

````sql
-- Merge equivalent SELECT policy branches without changing effective access.
begin;

drop policy if exists members_select_own_linked_record on public.members;
drop policy if exists members_vdc_select on public.members;
create policy members_vdc_select
on public.members
as permissive
for select
to authenticated
using (
  has_vdc_permission('view_members'::text, vdc_id)
  or exists (
    select 1
    from public.user_accounts ua
    where ua.id = (select auth.uid())
      and ua.member_id = members.id
      and ua.account_status = 'active'::text
  )
);

drop policy if exists "Users can view own account" on public.user_accounts;
drop policy if exists authorised_officers_can_view_pending_accounts on public.user_accounts;
create policy authorised_officers_can_view_pending_accounts
on public.user_accounts
as permissive
for select
to authenticated
using (
  id = (select auth.uid())
  or (
    account_status = 'pending'::text
    and can_view_pending_user_account(member_id)
  )
);

commit;

````

## 20261214063437 — revoke_legacy_research_admin_rpc

Source: hosted preview project migration ledger. Stored statement payload; character count: 333.

````sql
-- The application uses the authority-ID v2 RPC. The legacy overload is
-- deliberately fail-closed and must not remain callable by API roles.
begin;
revoke all on function public.research_governance_record_admin_decision(
 uuid,text,text,text,text,text,text,jsonb,date,date
) from public, anon, authenticated, service_role;
commit;

````

## 20261214100157 — guard_membership_application_self_review

Source: hosted preview project migration ledger. Stored statement payload; character count: 3658.

````sql
-- Prevent an applicant from acting as their own membership verifier.
-- Preserve proxy submissions (applicant_user_id IS NULL), two-officer approval,
-- VDC role/permission checks, rejection reasons, and row locking.
create or replace function public.record_membership_verification(
  p_application_id uuid,
  p_decision text,
  p_comments text default null
)
returns text
language plpgsql
security definer
set search_path to ''
as $function$
declare
  target_vdc uuid;
  target_applicant_user_id uuid;
  secretary_role boolean;
  chairperson_role boolean;
  selected_officer_role text;
  resulting_status text;
begin
  if auth.uid() is null then
    raise exception 'Sign-in required';
  end if;

  if p_decision not in ('approved','rejected') then
    raise exception 'Decision must be approved or rejected';
  end if;

  if p_decision = 'rejected'
     and nullif(btrim(coalesce(p_comments,'')), '') is null then
    raise exception 'A written reason is required when rejecting an application';
  end if;

  select vdc_id, applicant_user_id
    into target_vdc, target_applicant_user_id
  from public.membership_applications
  where id = p_application_id
    and application_status = 'pending'
  for update;

  if target_vdc is null then
    raise exception 'Pending membership application not found';
  end if;

  if target_applicant_user_id is not null
     and target_applicant_user_id = auth.uid() then
    raise exception 'You cannot verify your own membership application';
  end if;

  secretary_role := public.has_vdc_role('secretary_general', target_vdc);
  chairperson_role := public.has_vdc_role('chairperson', target_vdc);

  if secretary_role and chairperson_role then
    raise exception 'Separate Secretary General and Chairperson accounts are required for verification';
  elsif secretary_role then
    selected_officer_role := 'secretary';
  elsif chairperson_role then
    selected_officer_role := 'chairperson';
  else
    raise exception 'You are not authorised to verify membership applications for this VDC';
  end if;

  if not public.has_vdc_permission('approve_members', target_vdc) then
    raise exception 'Your account does not have the approve_members permission for this VDC';
  end if;

  insert into public.membership_verifications
    (application_id, officer_role, decision, comments, verified_by, verification_method)
  values
    (p_application_id, selected_officer_role, p_decision,
     nullif(btrim(p_comments),''), auth.uid(), 'in_app');

  if p_decision = 'rejected' then
    update public.membership_applications
    set application_status = 'rejected',
        rejection_reason = nullif(btrim(p_comments),''),
        reviewed_by = auth.uid(),
        reviewed_at = now(),
        decision_date = now()
    where id = p_application_id
      and application_status = 'pending';

  elsif exists (
    select 1
    from public.membership_verifications s
    join public.membership_verifications c
      on c.application_id = s.application_id
     and c.verified_by <> s.verified_by
    where s.application_id = p_application_id
      and s.officer_role = 'secretary'
      and s.decision = 'approved'
      and c.officer_role = 'chairperson'
      and c.decision = 'approved'
  ) then
    update public.membership_applications
    set application_status = 'approved',
        reviewed_by = auth.uid(),
        reviewed_at = now(),
        decision_date = now()
    where id = p_application_id
      and application_status = 'pending';
  end if;

  select application_status
    into resulting_status
  from public.membership_applications
  where id = p_application_id;

  return resulting_status;
end;
$function$;

````

## 20261214101455 — revoke_anon_public_schema_object_grants

Source: hosted preview project migration ledger. Stored statement payload; character count: 573.

````sql
-- Remove existing anonymous privileges from VDC public-schema objects.
-- Keep the membership QR verifier as the sole anonymous RPC exception.
-- Default privileges are intentionally handled separately because this
-- database connection cannot alter defaults owned by supabase_admin.
begin;
revoke all privileges on all tables in schema public from anon;
revoke all privileges on all sequences in schema public from anon;
revoke all privileges on all functions in schema public from anon;
grant execute on function public.verify_vdc_membership_card(text) to anon;
commit;
````

## 20261214114441 — research_question_branch_rules

Source: hosted preview project migration ledger. Stored statement payload; character count: 3149.

````sql
-- Ordered, server-validated adaptive questionnaire branching.
-- Branch rules are part of question_schema and therefore part of the immutable
-- instrument digest. This migration creates no response storage or fieldwork path.
begin;

-- Keep the existing, fully featured validator as the base validator. The wrapper
-- removes only the recognised display_if key before invoking it, then validates
-- the branch graph against the normalised stable-option schema.
alter function public.research_validate_question_schema(jsonb)
 rename to research_validate_question_schema_base;
revoke all on function public.research_validate_question_schema_base(jsonb)
 from public,anon,authenticated;

create or replace function public.research_validate_question_schema(p_schema jsonb)
returns boolean
language plpgsql immutable set search_path=''
as $function$
declare
 v_schema jsonb;
 v_base jsonb;
 v_question jsonb;
 v_parent jsonb;
 v_rule jsonb;
 v_seen text[]:='{}';
 v_id text;
 v_parent_id text;
 v_value text;
 v_operator text;
 v_index integer:=0;
begin
 if p_schema is null or jsonb_typeof(p_schema)<>'array'
  or jsonb_array_length(p_schema) not between 1 and 100 then return false; end if;

 v_schema:=public.research_normalize_question_schema(p_schema);
 select coalesce(jsonb_agg(q - 'display_if' order by ordinality),'[]'::jsonb)
 into v_base
 from jsonb_array_elements(v_schema) with ordinality as items(q,ordinality);

 if not public.research_validate_question_schema_base(v_base) then return false; end if;

 for v_question in select value from jsonb_array_elements(v_schema) loop
  v_index:=v_index+1;
  v_id:=v_question->>'id';
  if v_question ? 'display_if' then
   v_rule:=v_question->'display_if';
   if jsonb_typeof(v_rule)<>'object'
    or (select count(*) from jsonb_object_keys(v_rule))<>3
    or exists(select 1 from jsonb_object_keys(v_rule) k
      where k not in ('question_id','operator','value')) then return false; end if;

   v_parent_id:=v_rule->>'question_id';
   v_operator:=v_rule->>'operator';
   v_value:=v_rule->>'value';
   if v_parent_id is null or not (v_parent_id=any(v_seen))
    or v_operator is distinct from 'equals'
    or v_value is null or length(btrim(v_value))=0 then return false; end if;

   select q into v_parent
   from jsonb_array_elements(v_schema) with ordinality as prior(q,ordinality)
   where q->>'id'=v_parent_id and ordinality<v_index;

   if v_parent is null or v_parent->>'type'<>'single_choice'
    or not exists(
      select 1 from jsonb_array_elements(v_parent->'options') as options(option_item)
      where option_item->>'label'=v_value
    ) then return false; end if;
  end if;
  v_seen:=array_append(v_seen,v_id);
 end loop;
 return true;
exception when others then return false;
end;
$function$;

revoke all on function public.research_validate_question_schema(jsonb)
 from public,anon,authenticated;

comment on function public.research_validate_question_schema(jsonb) is
 'Validates complete instrument schema, privacy classification, stable options and ordered display_if branch rules. Branches must reference an earlier single-choice question and one of its labels.';

commit;

````

## 20261214120643 — restrict_vdc_officer_authenticated_table_privileges

Source: hosted preview project migration ledger. Stored statement payload; character count: 755.

````sql
-- Narrow direct API-role privileges for VDC officer workflow tables.
-- RLS policies remain the row-level authority. Protected RPCs perform decisions,
-- report state transitions, and the SECURITY DEFINER trigger appends event history.
begin;

revoke all privileges on table
  public.vdc_custom_positions,
  public.vdc_officer_appointments,
  public.vdc_officer_reports,
  public.vdc_officer_report_events
from anon, authenticated;

grant select, insert on table public.vdc_custom_positions to authenticated;
grant select, insert on table public.vdc_officer_appointments to authenticated;
grant select, insert, update on table public.vdc_officer_reports to authenticated;
grant select on table public.vdc_officer_report_events to authenticated;

commit;

````

