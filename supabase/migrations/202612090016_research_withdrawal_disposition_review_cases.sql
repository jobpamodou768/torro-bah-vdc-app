-- Open an auditable review case when a participant asks for review of
-- previously collected data. This migration does not delete or alter responses.
begin;

create table if not exists public.research_response_disposition_cases (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 consent_id uuid not null,
 study_id uuid not null,
 fieldwork_authorization_id uuid not null,
 participant_ref text not null,
 case_type text not null check(case_type='participant_withdrawal_existing_data_review'),
 status text not null default 'pending_review' check(status='pending_review'),
 opened_by uuid not null references auth.users(id),
 opened_at timestamptz not null default now(),
 unique(vdc_id,consent_id),
 unique(id,vdc_id),
 foreign key(consent_id,vdc_id) references public.research_participant_consents(id,vdc_id) on delete restrict,
 foreign key(study_id,vdc_id) references public.research_studies(id,vdc_id) on delete restrict,
 foreign key(fieldwork_authorization_id,vdc_id) references public.research_fieldwork_authorizations(id,vdc_id) on delete restrict,
 check(participant_ref ~ '^[A-Z0-9][A-Z0-9_-]{5,63}$')
);

create table if not exists public.research_response_disposition_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 case_id uuid not null,
 actor_user_id uuid not null references auth.users(id),
 event_type text not null check(event_type='withdrawal_review_opened'),
 event_data jsonb not null default '{}'::jsonb check(jsonb_typeof(event_data)='object'),
 occurred_at timestamptz not null default now(),
 foreign key(case_id,vdc_id) references public.research_response_disposition_cases(id,vdc_id) on delete restrict
);

create index if not exists research_response_disposition_cases_status_idx
 on public.research_response_disposition_cases(vdc_id,status,opened_at desc);
create index if not exists research_response_disposition_events_case_idx
 on public.research_response_disposition_events(vdc_id,case_id,occurred_at);

alter table public.research_response_disposition_cases enable row level security;
alter table public.research_response_disposition_events enable row level security;

drop policy if exists research_response_disposition_cases_read on public.research_response_disposition_cases;
create policy research_response_disposition_cases_read on public.research_response_disposition_cases
 for select to authenticated using (
  public.has_vdc_permission('audit_research_history',vdc_id)
 );
drop policy if exists research_response_disposition_events_read on public.research_response_disposition_events;
create policy research_response_disposition_events_read on public.research_response_disposition_events
 for select to authenticated using (
  public.has_vdc_permission('audit_research_history',vdc_id)
 );

revoke all on public.research_response_disposition_cases,public.research_response_disposition_events from public,anon,authenticated;
grant select on public.research_response_disposition_cases,public.research_response_disposition_events to authenticated;

create or replace function public.research_response_disposition_case_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_RESPONSE_DISPOSITION_CASE_REQUIRES_APPROVED_WORKFLOW';
end;$function$;
revoke all on function public.research_response_disposition_case_immutable() from public,anon,authenticated;
drop trigger if exists research_response_disposition_cases_immutable on public.research_response_disposition_cases;
create trigger research_response_disposition_cases_immutable
before update or delete on public.research_response_disposition_cases
for each row execute function public.research_response_disposition_case_immutable();

create or replace function public.research_response_disposition_event_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_RESPONSE_DISPOSITION_HISTORY_IS_APPEND_ONLY';
end;$function$;
revoke all on function public.research_response_disposition_event_immutable() from public,anon,authenticated;
drop trigger if exists research_response_disposition_events_immutable on public.research_response_disposition_events;
create trigger research_response_disposition_events_immutable
before update or delete on public.research_response_disposition_events
for each row execute function public.research_response_disposition_event_immutable();

-- Preserve the existing withdrawal authority and one-way consent transition.
-- A request to review existing data opens a case for the Auditor; it never
-- triggers automatic deletion, anonymisation, or mutation of response rows.
create or replace function public.research_withdraw_participant_consent(
 p_vdc_id uuid,p_consent_id uuid,p_scope text,p_channel text
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_consent public.research_participant_consents%rowtype;
 v_case_id uuid;
begin
 if v_actor is null or not (
  public.has_vdc_permission('manage_research_enumerator_assignments',p_vdc_id)
  or exists(select 1 from public.research_enumerator_assignments a
   join public.research_participant_consents c on c.fieldwork_authorization_id=a.fieldwork_authorization_id
    and c.study_id=a.study_id and c.vdc_id=a.vdc_id
   where c.id=p_consent_id and c.vdc_id=p_vdc_id
    and a.enumerator_user_id=v_actor and a.status='active')
 ) then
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

 insert into public.research_participant_consent_events(vdc_id,consent_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_consent_id,v_actor,'withdrawal_recorded',
  jsonb_build_object('scope',p_scope,'channel',p_channel));

 if p_scope='future_and_existing_data_review' then
  insert into public.research_response_disposition_cases(
   vdc_id,consent_id,study_id,fieldwork_authorization_id,participant_ref,
   case_type,status,opened_by
  ) values(
   p_vdc_id,v_consent.id,v_consent.study_id,v_consent.fieldwork_authorization_id,
   v_consent.participant_ref,'participant_withdrawal_existing_data_review','pending_review',v_actor
  ) returning id into v_case_id;

  insert into public.research_response_disposition_events(
   vdc_id,case_id,actor_user_id,event_type,event_data
  ) values(
   p_vdc_id,v_case_id,v_actor,'withdrawal_review_opened',
   jsonb_build_object('consent_id',v_consent.id,'study_id',v_consent.study_id,
    'scope',p_scope,'channel',p_channel,'response_review_required',true)
  );
 end if;
 return p_consent_id;
end;$function$;

revoke all on function public.research_withdraw_participant_consent(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_withdraw_participant_consent(uuid,uuid,text,text) to authenticated;

commit;
