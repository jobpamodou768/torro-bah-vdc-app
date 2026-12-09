-- Informed-consent and participant-withdrawal safeguards.
-- Pseudonymous references only; no names, contact details, addresses, or free-text participant notes.
begin;

insert into public.permissions(permission_code,permission_name,description)
values
 ('manage_research_consent','Record and manage research consent','Record participant consent decisions and withdrawals for an assigned, currently authorized fieldwork study.')
on conflict(permission_code) do nothing;

create table if not exists public.research_participant_consents (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 fieldwork_authorization_id uuid not null,
 participant_ref text not null,
 consent_protocol_ref text not null,
 consent_version text not null,
 consent_decision text not null check(consent_decision in ('agreed','declined')),
 consent_method text not null check(consent_method in ('written','verbal','accessible_format')),
 consented_at timestamptz not null default now(),
 recorded_by uuid not null,
 withdrawn_at timestamptz,
 withdrawal_scope text check(withdrawal_scope in ('future_collection_only','future_and_existing_data_review')),
 withdrawal_channel text check(withdrawal_channel in ('participant','guardian','authorized_representative')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(id,vdc_id),
 unique(vdc_id,study_id,participant_ref),
 foreign key(study_id,vdc_id) references public.research_studies(id,vdc_id),
 foreign key(fieldwork_authorization_id,vdc_id) references public.research_fieldwork_authorizations(id,vdc_id),
 check(participant_ref ~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'),
 check(length(btrim(consent_protocol_ref)) between 3 and 160),
 check(length(btrim(consent_version)) between 1 and 40),
 check((withdrawn_at is null and withdrawal_scope is null and withdrawal_channel is null)
    or (withdrawn_at is not null and withdrawal_scope is not null and withdrawal_channel is not null))
);

create table if not exists public.research_participant_consent_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 consent_id uuid not null,
 actor_user_id uuid not null,
 event_type text not null check(event_type in ('consent_agreed','consent_declined','withdrawal_recorded')),
 event_data jsonb not null default '{}'::jsonb,
 occurred_at timestamptz not null default now(),
 foreign key(consent_id,vdc_id) references public.research_participant_consents(id,vdc_id) on delete restrict
);

alter table public.research_participant_consents enable row level security;
alter table public.research_participant_consent_events enable row level security;

drop policy if exists research_participant_consents_read on public.research_participant_consents;
create policy research_participant_consents_read on public.research_participant_consents
 for select to authenticated using (
  public.has_vdc_permission('manage_research_consent',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );

drop policy if exists research_participant_consent_events_read on public.research_participant_consent_events;
create policy research_participant_consent_events_read on public.research_participant_consent_events
 for select to authenticated using (
  public.has_vdc_permission('manage_research_consent',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );

revoke all on public.research_participant_consents,public.research_participant_consent_events from public,anon,authenticated;
grant select on public.research_participant_consents,public.research_participant_consent_events to authenticated;

create or replace function public.research_consent_event_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_CONSENT_EVENT_LOG_IS_APPEND_ONLY';
end;$function$;
revoke all on function public.research_consent_event_immutable() from public,anon,authenticated;
drop trigger if exists research_participant_consent_events_immutable on public.research_participant_consent_events;
create trigger research_participant_consent_events_immutable
before update or delete on public.research_participant_consent_events
for each row execute function public.research_consent_event_immutable();

create or replace function public.research_record_participant_consent(
 p_vdc_id uuid,p_study_id uuid,p_authorization_id uuid,p_participant_ref text,
 p_protocol_ref text,p_consent_version text,p_decision text,p_method text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_auth public.research_fieldwork_authorizations%rowtype;
 v_study public.research_studies%rowtype;
 v_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_consent',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_CONSENT_NOT_AUTHORISED';
 end if;
 if p_participant_ref is null or p_participant_ref !~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'
  or p_protocol_ref is null or length(btrim(p_protocol_ref)) not between 3 and 160
  or p_consent_version is null or length(btrim(p_consent_version)) not between 1 and 40
  or p_decision not in ('agreed','declined')
  or p_method not in ('written','verbal','accessible_format') then
  raise exception using errcode='22023',message='RESEARCH_CONSENT_INPUT_INVALID';
 end if;
 select * into v_auth from public.research_fieldwork_authorizations
 where id=p_authorization_id and vdc_id=p_vdc_id and study_id=p_study_id
  and status='authorized' and current_date between fieldwork_start and fieldwork_end
 for update;
 if not found then
  raise exception using errcode='42501',message='RESEARCH_FIELDWORK_NOT_CURRENTLY_AUTHORIZED';
 end if;
 if coalesce(v_auth.safeguards->>'consent_protocol_ref','')<>btrim(p_protocol_ref) then
  raise exception using errcode='22023',message='CONSENT_PROTOCOL_REFERENCE_MISMATCH';
 end if;
 select * into v_study from public.research_studies
 where id=p_study_id and vdc_id=p_vdc_id and status='approved';
 if not found then raise exception using errcode='42501',message='RESEARCH_STUDY_NOT_APPROVED'; end if;
 if exists(select 1 from public.research_participant_consents
   where vdc_id=p_vdc_id and study_id=p_study_id and participant_ref=upper(btrim(p_participant_ref))) then
  raise exception using errcode='23505',message='PARTICIPANT_CONSENT_REFERENCE_ALREADY_EXISTS';
 end if;
 insert into public.research_participant_consents(
  vdc_id,study_id,fieldwork_authorization_id,participant_ref,
  consent_protocol_ref,consent_version,consent_decision,consent_method,recorded_by
 ) values (
  p_vdc_id,p_study_id,p_authorization_id,upper(btrim(p_participant_ref)),
  btrim(p_protocol_ref),btrim(p_consent_version),p_decision,p_method,v_actor
 ) returning id into v_id;
 insert into public.research_participant_consent_events(
  vdc_id,consent_id,actor_user_id,event_type,event_data
 ) values (
  p_vdc_id,v_id,v_actor,case when p_decision='agreed' then 'consent_agreed' else 'consent_declined' end,
  jsonb_build_object('protocol_ref',btrim(p_protocol_ref),'consent_version',btrim(p_consent_version),'method',p_method)
 );
 return v_id;
end;$function$;

create or replace function public.research_withdraw_participant_consent(
 p_vdc_id uuid,p_consent_id uuid,p_scope text,p_channel text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_consent public.research_participant_consents%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_consent',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_WITHDRAWAL_NOT_AUTHORISED';
 end if;
 if p_scope not in ('future_collection_only','future_and_existing_data_review')
  or p_channel not in ('participant','guardian','authorized_representative') then
  raise exception using errcode='22023',message='RESEARCH_WITHDRAWAL_INPUT_INVALID';
 end if;
 select * into v_consent from public.research_participant_consents
 where id=p_consent_id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='42501',message='RESEARCH_CONSENT_NOT_FOUND'; end if;
 if v_consent.consent_decision<>'agreed' or v_consent.withdrawn_at is not null then
  raise exception using errcode='22023',message='RESEARCH_CONSENT_NOT_ACTIVE';
 end if;
 update public.research_participant_consents
 set withdrawn_at=now(),withdrawal_scope=p_scope,withdrawal_channel=p_channel,updated_at=now()
 where id=p_consent_id and vdc_id=p_vdc_id;
 insert into public.research_participant_consent_events(
  vdc_id,consent_id,actor_user_id,event_type,event_data
 ) values (
  p_vdc_id,p_consent_id,v_actor,'withdrawal_recorded',
  jsonb_build_object('scope',p_scope,'channel',p_channel)
 );
 return p_consent_id;
end;$function$;

revoke all on function public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text) from public,anon,authenticated;
revoke all on function public.research_withdraw_participant_consent(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text) to authenticated;
grant execute on function public.research_withdraw_participant_consent(uuid,uuid,text,text) to authenticated;

commit;
