-- Respondent interview/answer schema after relational instrument and consent safeguards.
-- No PII columns are provided. Direct identifiers are rejected by the response
-- schema gate. Writes are RPC/gateway-only; no client table writes are granted.
begin;

create unique index if not exists research_participant_consents_interview_binding_uq
 on public.research_participant_consents(
  id,vdc_id,study_id,fieldwork_authorization_id,instrument_id,
  instrument_version,instrument_digest,participant_ref
 );

create or replace function public.research_validate_capture_instrument_schema(p_schema jsonb)
returns boolean language plpgsql immutable set search_path=''
as $function$
declare q jsonb;
begin
 if not public.research_validate_question_schema(p_schema) then return false; end if;
 for q in select value from jsonb_array_elements(p_schema) loop
  if coalesce(q->>'storage_classification','') not in ('aggregate_safe','restricted')
   or jsonb_typeof(q->'direct_identifier') is distinct from 'boolean'
   or q->'direct_identifier' is distinct from 'false'::jsonb then
   return false;
  end if;
 end loop;
 return true;
exception when others then return false;
end;
$function$;
revoke all on function public.research_validate_capture_instrument_schema(jsonb)
 from public,anon,authenticated;

create table if not exists public.research_interviews (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 fieldwork_authorization_id uuid not null,
 instrument_id uuid not null,
 instrument_version text not null,
 instrument_digest text not null check(instrument_digest ~ '^[0-9a-f]{64}$'),
 assignment_id uuid not null,
 enumerator_user_id uuid not null references auth.users(id) on delete restrict,
 device_registration_id uuid not null,
 consent_id uuid not null,
 participant_ref text not null check(participant_ref ~ '^[A-Z0-9][A-Z0-9_-]{5,63}$'),
 client_interview_id uuid not null,
 revision_number integer not null default 1 check(revision_number>0),
 status text not null default 'draft' check(status in ('draft','submitted','void')),
 started_at timestamptz not null default now(),
 submitted_at timestamptz,
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(id,vdc_id),
 unique(device_registration_id,client_interview_id),
 foreign key(study_id,vdc_id)
  references public.research_studies(id,vdc_id) on delete restrict,
 foreign key(fieldwork_authorization_id,vdc_id)
  references public.research_fieldwork_authorizations(id,vdc_id) on delete restrict,
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
  references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest) on delete restrict,
 foreign key(assignment_id,vdc_id,study_id,fieldwork_authorization_id,enumerator_user_id)
  references public.research_enumerator_assignments
   (id,vdc_id,study_id,fieldwork_authorization_id,enumerator_user_id) on delete restrict,
 foreign key(device_registration_id,vdc_id,enumerator_user_id,study_id,assignment_id)
  references public.research_device_registrations
   (id,vdc_id,user_id,study_id,assignment_id) on delete restrict,
 foreign key(consent_id,vdc_id,study_id,fieldwork_authorization_id,instrument_id,
  instrument_version,instrument_digest,participant_ref)
  references public.research_participant_consents
   (id,vdc_id,study_id,fieldwork_authorization_id,instrument_id,
    instrument_version,instrument_digest,participant_ref) on delete restrict,
 check(created_by=enumerator_user_id),
 check((status='submitted' and submitted_at is not null)
    or (status in ('draft','void') and submitted_at is null))
);
create index if not exists research_interviews_scope_idx
 on public.research_interviews(vdc_id,study_id,assignment_id,created_at desc);
create index if not exists research_interviews_consent_idx
 on public.research_interviews(vdc_id,consent_id,status);

create table if not exists public.research_responses (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 interview_id uuid not null,
 question_id text not null check(question_id ~ '^[a-z][a-z0-9_]{1,39}$'),
 answer_status text not null check(answer_status in ('answered','skipped','not_applicable')),
 answer_value jsonb,
 last_revision integer not null check(last_revision>0),
 updated_at timestamptz not null default now(),
 unique(interview_id,question_id),
 foreign key(interview_id,vdc_id)
  references public.research_interviews(id,vdc_id) on delete restrict,
 check((answer_status='answered' and answer_value is not null)
    or (answer_status in ('skipped','not_applicable') and answer_value is null))
);
create index if not exists research_responses_interview_idx
 on public.research_responses(vdc_id,interview_id);

create table if not exists public.research_interview_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 interview_id uuid not null,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 event_type text not null check(event_type in
  ('interview_created','response_batch_accepted','interview_submitted','interview_voided')),
 event_data jsonb not null default '{}'::jsonb check(jsonb_typeof(event_data)='object'),
 occurred_at timestamptz not null default now(),
 foreign key(interview_id,vdc_id)
  references public.research_interviews(id,vdc_id) on delete restrict
);
create index if not exists research_interview_events_scope_idx
 on public.research_interview_events(vdc_id,interview_id,occurred_at desc);

create or replace function public.research_interview_event_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_INTERVIEW_EVENT_HISTORY_IS_APPEND_ONLY';
end;
$function$;
revoke all on function public.research_interview_event_immutable() from public,anon,authenticated;
drop trigger if exists research_interview_events_immutable on public.research_interview_events;
create trigger research_interview_events_immutable
 before update or delete on public.research_interview_events
 for each row execute function public.research_interview_event_immutable();

alter table public.research_interviews enable row level security;
alter table public.research_responses enable row level security;
alter table public.research_interview_events enable row level security;

drop policy if exists research_interviews_read on public.research_interviews;
create policy research_interviews_read on public.research_interviews
 for select to authenticated using (
  public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or exists(select 1 from public.research_enumerator_assignments a
   where a.id=research_interviews.assignment_id and a.vdc_id=research_interviews.vdc_id
    and a.enumerator_user_id=auth.uid() and a.status='active'
    and current_date between a.assignment_start and a.assignment_end)
 );
drop policy if exists research_responses_read on public.research_responses;
create policy research_responses_read on public.research_responses
 for select to authenticated using (
  exists(select 1 from public.research_interviews i
   where i.id=research_responses.interview_id and i.vdc_id=research_responses.vdc_id
    and (public.has_vdc_permission('manage_research_enumerator_assignments',i.vdc_id)
     or (i.enumerator_user_id=auth.uid() and exists(
      select 1 from public.research_enumerator_assignments a
      where a.id=i.assignment_id and a.vdc_id=i.vdc_id
       and a.enumerator_user_id=auth.uid() and a.status='active'
       and current_date between a.assignment_start and a.assignment_end))))
 );
drop policy if exists research_interview_events_read on public.research_interview_events;
create policy research_interview_events_read on public.research_interview_events
 for select to authenticated using (
  public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or exists(select 1 from public.research_interviews i
   join public.research_enumerator_assignments a
    on a.id=i.assignment_id and a.vdc_id=i.vdc_id
   where i.id=research_interview_events.interview_id and i.vdc_id=research_interview_events.vdc_id
    and i.enumerator_user_id=auth.uid() and a.enumerator_user_id=auth.uid()
    and a.status='active' and current_date between a.assignment_start and a.assignment_end)
 );

revoke all on public.research_interviews,public.research_responses,public.research_interview_events
 from public,anon,authenticated;
grant select on public.research_interviews,public.research_responses,public.research_interview_events
 to authenticated;
grant all on public.research_interviews,public.research_responses,public.research_interview_events
 to service_role;

create or replace function public.research_create_interview(
 p_vdc_id uuid,p_study_id uuid,p_authorization_id uuid,p_assignment_id uuid,
 p_device_id uuid,p_consent_id uuid,p_client_interview_id uuid
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_auth public.research_fieldwork_authorizations%rowtype;
 v_instrument public.research_instruments%rowtype;
 v_consent public.research_participant_consents%rowtype;
 v_device public.research_device_registrations%rowtype;
 v_id uuid;
begin
 if v_actor is null or p_client_interview_id is null then
  raise exception using errcode='42501',message='INTERVIEW_CREATION_NOT_AUTHORISED';
 end if;
 if not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED';
 end if;

 select * into v_auth from public.research_fieldwork_authorizations f
 where f.id=p_authorization_id and f.vdc_id=p_vdc_id and f.study_id=p_study_id
  and f.status='authorized' and current_date between f.fieldwork_start and f.fieldwork_end
 for update;
 if not found then raise exception using errcode='42501',message='RESEARCH_FIELDWORK_NOT_CURRENTLY_AUTHORIZED'; end if;

 if not exists(select 1 from public.research_studies s
  where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('approved','active')) then
  raise exception using errcode='42501',message='RESEARCH_STUDY_NOT_APPROVED_OR_ACTIVE';
 end if;

 select * into v_instrument from public.research_instruments i
 where i.id=v_auth.instrument_id and i.vdc_id=p_vdc_id and i.study_id=p_study_id
  and i.instrument_version=v_auth.instrument_version and i.content_digest=v_auth.instrument_digest
  and i.status='approved' and i.approved_by is not null and i.approved_by<>i.created_by
 for update;
 if not found or v_instrument.content_digest<>public.research_instrument_content_digest(
  v_instrument.instrument_code,v_instrument.instrument_version,v_instrument.title,
  v_instrument.purpose,v_instrument.question_schema)
  or not public.research_validate_capture_instrument_schema(v_instrument.question_schema) then
  raise exception using errcode='42501',message='FIELDWORK_INSTRUMENT_NOT_CAPTURE_READY';
 end if;

 select * into v_device from public.research_device_registrations d
 where d.id=p_device_id and d.vdc_id=p_vdc_id and d.user_id=v_actor
  and d.study_id=p_study_id and d.fieldwork_authorization_id=p_authorization_id
  and d.assignment_id=p_assignment_id and d.status='active'
  and d.proof_verified_at is not null and d.approved_by is not null
 for update;
 if not found then raise exception using errcode='42501',message='ACTIVE_APPROVED_DEVICE_REQUIRED'; end if;

 if not exists(select 1 from public.research_enumerator_assignments a
  join public.user_accounts ua on ua.id=a.enumerator_user_id
  join public.members m on m.id=ua.member_id and m.user_id=ua.id
  where a.id=p_assignment_id and a.vdc_id=p_vdc_id and a.study_id=p_study_id
   and a.fieldwork_authorization_id=p_authorization_id and a.enumerator_user_id=v_actor
   and a.status='active' and current_date between a.assignment_start and a.assignment_end
   and ua.account_status='active' and m.status='approved' and m.vdc_id=p_vdc_id) then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_ENUMERATOR_ASSIGNMENT_REQUIRED';
 end if;

 select * into v_consent from public.research_participant_consents c
 where c.id=p_consent_id and c.vdc_id=p_vdc_id and c.study_id=p_study_id
  and c.fieldwork_authorization_id=p_authorization_id
  and c.instrument_id=v_instrument.id and c.instrument_version=v_instrument.instrument_version
  and c.instrument_digest=v_instrument.content_digest
  and c.consent_decision='agreed' and c.withdrawn_at is null
 for update;
 if not found then raise exception using errcode='42501',message='ACTIVE_AGREED_PARTICIPANT_CONSENT_REQUIRED'; end if;

 select i.id into v_id from public.research_interviews i
 where i.device_registration_id=p_device_id and i.client_interview_id=p_client_interview_id;
 if found then
  if exists(select 1 from public.research_interviews i where i.id=v_id
   and i.vdc_id=p_vdc_id and i.study_id=p_study_id
   and i.fieldwork_authorization_id=p_authorization_id and i.assignment_id=p_assignment_id
   and i.enumerator_user_id=v_actor and i.consent_id=p_consent_id
   and i.instrument_id=v_instrument.id and i.instrument_digest=v_instrument.content_digest) then
   return v_id;
  end if;
  raise exception using errcode='23505',message='CLIENT_INTERVIEW_ID_ALREADY_USED';
 end if;

 insert into public.research_interviews(
  vdc_id,study_id,fieldwork_authorization_id,instrument_id,instrument_version,
  instrument_digest,assignment_id,enumerator_user_id,device_registration_id,
  consent_id,participant_ref,client_interview_id,created_by
 ) values(
  p_vdc_id,p_study_id,p_authorization_id,v_instrument.id,v_instrument.instrument_version,
  v_instrument.content_digest,p_assignment_id,v_actor,p_device_id,
  v_consent.id,v_consent.participant_ref,p_client_interview_id,v_actor
 ) returning id into v_id;

 insert into public.research_interview_events(
  vdc_id,interview_id,actor_user_id,event_type,event_data
 ) values(
  p_vdc_id,v_id,v_actor,'interview_created',
  jsonb_build_object('study_id',p_study_id,'instrument_id',v_instrument.id,
   'instrument_version',v_instrument.instrument_version,
   'instrument_digest',v_instrument.content_digest,'consent_id',v_consent.id,
   'device_registration_id',p_device_id)
 );
 return v_id;
end;
$function$;
revoke all on function public.research_create_interview(uuid,uuid,uuid,uuid,uuid,uuid,uuid)
 from public,anon,authenticated;
grant execute on function public.research_create_interview(uuid,uuid,uuid,uuid,uuid,uuid,uuid)
 to authenticated;

create or replace function public.research_submit_interview(
 p_vdc_id uuid,p_interview_id uuid
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_interview public.research_interviews%rowtype;
 v_instrument public.research_instruments%rowtype;
 v_required_count integer;
 v_answered_count integer;
begin
 if v_actor is null then raise exception using errcode='42501',message='INTERVIEW_SUBMISSION_NOT_AUTHORISED'; end if;
 if not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED';
 end if;
 select * into v_interview from public.research_interviews i
 where i.id=p_interview_id and i.vdc_id=p_vdc_id and i.enumerator_user_id=v_actor
  and i.status='draft' for update;
 if not found then raise exception using errcode='42501',message='DRAFT_INTERVIEW_NOT_FOUND'; end if;

 if not exists(select 1 from public.research_enumerator_assignments a
  join public.research_fieldwork_authorizations f
   on f.id=a.fieldwork_authorization_id and f.vdc_id=a.vdc_id and f.study_id=a.study_id
  where a.id=v_interview.assignment_id and a.vdc_id=p_vdc_id
   and a.enumerator_user_id=v_actor and a.status='active'
   and current_date between a.assignment_start and a.assignment_end
   and f.id=v_interview.fieldwork_authorization_id and f.status='authorized'
   and f.instrument_id=v_interview.instrument_id
   and f.instrument_version=v_interview.instrument_version
   and f.instrument_digest=v_interview.instrument_digest
   and current_date between f.fieldwork_start and f.fieldwork_end
   and exists(select 1 from public.research_studies s
    where s.id=v_interview.study_id and s.vdc_id=p_vdc_id and s.status in ('approved','active'))
   and exists(select 1 from public.research_device_registrations d
    where d.id=v_interview.device_registration_id and d.vdc_id=p_vdc_id
     and d.user_id=v_actor and d.study_id=v_interview.study_id
     and d.assignment_id=v_interview.assignment_id and d.status='active'
     and d.proof_verified_at is not null and d.approved_by is not null)
   and exists(select 1 from public.user_accounts ua
    join public.members m on m.id=ua.member_id and m.user_id=ua.id
    where ua.id=v_actor and ua.account_status='active'
     and m.status='approved' and m.vdc_id=p_vdc_id)) then
  raise exception using errcode='42501',message='ACTIVE_FIELDWORK_ASSIGNMENT_REQUIRED';
 end if;
 if not exists(select 1 from public.research_participant_consents c
  where c.id=v_interview.consent_id and c.vdc_id=p_vdc_id
   and c.consent_decision='agreed' and c.withdrawn_at is null) then
  raise exception using errcode='42501',message='ACTIVE_AGREED_PARTICIPANT_CONSENT_REQUIRED';
 end if;

 select * into v_instrument from public.research_instruments i
 where i.id=v_interview.instrument_id and i.vdc_id=p_vdc_id and i.study_id=v_interview.study_id
  and i.instrument_version=v_interview.instrument_version
  and i.content_digest=v_interview.instrument_digest and i.status='approved'
 for update;
 if not found
  or v_instrument.content_digest<>public.research_instrument_content_digest(
   v_instrument.instrument_code,v_instrument.instrument_version,v_instrument.title,
   v_instrument.purpose,v_instrument.question_schema)
  or not public.research_validate_capture_instrument_schema(v_instrument.question_schema) then
  raise exception using errcode='42501',message='APPROVED_CAPTURE_READY_INSTRUMENT_REQUIRED';
 end if;

 select count(*) into v_required_count
 from jsonb_array_elements(v_instrument.question_schema) q
 where (q->>'required')::boolean;
 select count(*) into v_answered_count
 from public.research_responses r
 join jsonb_array_elements(v_instrument.question_schema) q on q->>'id'=r.question_id
 where r.interview_id=v_interview.id and r.vdc_id=p_vdc_id
  and r.answer_status='answered' and r.last_revision<=v_interview.revision_number
  and (q->>'required')::boolean;
 if v_answered_count<>v_required_count then
  raise exception using errcode='22023',message='REQUIRED_RESEARCH_QUESTIONS_INCOMPLETE';
 end if;

 update public.research_interviews
 set status='submitted',submitted_at=now(),revision_number=revision_number+1,updated_at=now()
 where id=v_interview.id and vdc_id=p_vdc_id;
 insert into public.research_interview_events(
  vdc_id,interview_id,actor_user_id,event_type,event_data
 ) values(
  p_vdc_id,v_interview.id,v_actor,'interview_submitted',
  jsonb_build_object('previous_revision',v_interview.revision_number,
   'new_revision',v_interview.revision_number+1,'required_question_count',v_required_count)
 );
 return v_interview.id;
end;
$function$;
revoke all on function public.research_submit_interview(uuid,uuid)
 from public,anon,authenticated;
grant execute on function public.research_submit_interview(uuid,uuid)
 to authenticated;

commit;
