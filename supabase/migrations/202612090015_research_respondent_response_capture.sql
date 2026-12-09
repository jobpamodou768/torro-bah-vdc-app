-- Secure, online-only respondent response capture.
-- All writes pass through a trusted RPC; no direct client table writes.
-- No offline/device-sync or personally identifying response fields are introduced.
begin;

create table if not exists public.research_response_submissions (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 fieldwork_authorization_id uuid not null,
 enumerator_user_id uuid not null references auth.users(id),
 consent_id uuid not null,
 participant_ref text not null,
 instrument_id uuid not null,
 instrument_version text not null,
 instrument_digest text not null check(instrument_digest ~ '^[0-9a-f]{64}$'),
 idempotency_key text not null check(idempotency_key ~ '^[A-Za-z0-9_-]{16,128}$'),
 payload_digest text not null check(payload_digest ~ '^[0-9a-f]{64}$'),
 submitted_at timestamptz not null default now(),
 unique(id,vdc_id),
 unique(vdc_id,study_id,enumerator_user_id,idempotency_key),
 foreign key(study_id,vdc_id) references public.research_studies(id,vdc_id) on delete restrict,
 foreign key(fieldwork_authorization_id,vdc_id) references public.research_fieldwork_authorizations(id,vdc_id) on delete restrict,
 foreign key(consent_id,vdc_id) references public.research_participant_consents(id,vdc_id) on delete restrict,
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
  references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest) on delete restrict,
 check(participant_ref ~ '^[A-Z0-9][A-Z0-9_-]{5,63}$')
);

create table if not exists public.research_response_answers (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 submission_id uuid not null,
 question_id text not null check(question_id ~ '^[a-z][a-z0-9_]{1,39}$'),
 question_label text not null check(length(btrim(question_label)) between 3 and 300),
 question_type text not null check(question_type in ('text','integer','decimal','boolean','single_choice','multi_choice','date')),
 answer_value jsonb not null,
 created_at timestamptz not null default now(),
 unique(submission_id,question_id),
 foreign key(submission_id,vdc_id) references public.research_response_submissions(id,vdc_id) on delete restrict,
 check(jsonb_typeof(answer_value)<>'null')
);

create table if not exists public.research_response_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 submission_id uuid not null,
 actor_user_id uuid not null references auth.users(id),
 event_type text not null check(event_type in ('response_submitted')),
 event_data jsonb not null default '{}'::jsonb check(jsonb_typeof(event_data)='object'),
 occurred_at timestamptz not null default now(),
 foreign key(submission_id,vdc_id) references public.research_response_submissions(id,vdc_id) on delete restrict
);

create index if not exists research_response_submissions_study_idx
 on public.research_response_submissions(vdc_id,study_id,submitted_at desc);
create index if not exists research_response_submissions_consent_idx
 on public.research_response_submissions(vdc_id,consent_id);
create index if not exists research_response_answers_submission_idx
 on public.research_response_answers(vdc_id,submission_id);

-- An active assigned enumerator may read only the exact approved instrument
-- attached to their current authorization, so the questionnaire can be rendered.
drop policy if exists research_instruments_read on public.research_instruments;
create policy research_instruments_read on public.research_instruments
 for select to authenticated using (
  public.has_vdc_permission('manage_research_instruments',vdc_id)
  or public.has_vdc_permission('approve_research_instruments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or exists(select 1 from public.research_fieldwork_authorizations fw
   join public.research_enumerator_assignments a
    on a.vdc_id=fw.vdc_id and a.study_id=fw.study_id
    and a.fieldwork_authorization_id=fw.id
   where fw.vdc_id=research_instruments.vdc_id
    and fw.instrument_id=research_instruments.id
    and fw.instrument_version=research_instruments.instrument_version
    and fw.instrument_digest=research_instruments.content_digest
    and fw.status='authorized'
    and current_date between fw.fieldwork_start and fw.fieldwork_end
    and a.enumerator_user_id=auth.uid() and a.status='active'
    and current_date between a.assignment_start and a.assignment_end)
 );

alter table public.research_response_submissions enable row level security;
alter table public.research_response_answers enable row level security;
alter table public.research_response_events enable row level security;

drop policy if exists research_response_submissions_read on public.research_response_submissions;
create policy research_response_submissions_read on public.research_response_submissions
 for select to authenticated using (
  public.has_vdc_permission('audit_research_history',vdc_id)
  or exists(select 1 from public.research_enumerator_assignments a
   where a.vdc_id=research_response_submissions.vdc_id
    and a.study_id=research_response_submissions.study_id
    and a.fieldwork_authorization_id=research_response_submissions.fieldwork_authorization_id
    and a.enumerator_user_id=auth.uid() and a.status='active'
    and current_date between a.assignment_start and a.assignment_end
    and exists(select 1 from public.research_fieldwork_authorizations fw
     where fw.id=a.fieldwork_authorization_id and fw.vdc_id=a.vdc_id and fw.status='authorized'
      and current_date between fw.fieldwork_start and fw.fieldwork_end)
    and exists(select 1 from public.research_participant_consents c
     where c.id=research_response_submissions.consent_id and c.vdc_id=research_response_submissions.vdc_id
      and c.withdrawn_at is null and c.consent_decision='agreed'))
 );
drop policy if exists research_response_answers_read on public.research_response_answers;
create policy research_response_answers_read on public.research_response_answers
 for select to authenticated using (
  public.has_vdc_permission('audit_research_history',vdc_id)
  or exists(select 1 from public.research_response_submissions s
   join public.research_enumerator_assignments a
    on a.vdc_id=s.vdc_id and a.study_id=s.study_id
    and a.fieldwork_authorization_id=s.fieldwork_authorization_id
   where s.id=research_response_answers.submission_id
    and s.vdc_id=research_response_answers.vdc_id
    and s.enumerator_user_id=auth.uid() and a.enumerator_user_id=auth.uid()
    and a.status='active' and current_date between a.assignment_start and a.assignment_end
    and exists(select 1 from public.research_fieldwork_authorizations fw
     where fw.id=a.fieldwork_authorization_id and fw.vdc_id=a.vdc_id and fw.status='authorized'
      and current_date between fw.fieldwork_start and fw.fieldwork_end)
    and exists(select 1 from public.research_participant_consents c
     where c.id=s.consent_id and c.vdc_id=s.vdc_id
      and c.withdrawn_at is null and c.consent_decision='agreed'))
 );
drop policy if exists research_response_events_read on public.research_response_events;
create policy research_response_events_read on public.research_response_events
 for select to authenticated using (
  public.has_vdc_permission('audit_research_history',vdc_id)
  or exists(select 1 from public.research_response_submissions s
   join public.research_enumerator_assignments a
    on a.vdc_id=s.vdc_id and a.study_id=s.study_id
    and a.fieldwork_authorization_id=s.fieldwork_authorization_id
   where s.id=research_response_events.submission_id
    and s.vdc_id=research_response_events.vdc_id
    and s.enumerator_user_id=auth.uid() and a.enumerator_user_id=auth.uid()
    and a.status='active' and current_date between a.assignment_start and a.assignment_end
    and exists(select 1 from public.research_fieldwork_authorizations fw
     where fw.id=a.fieldwork_authorization_id and fw.vdc_id=a.vdc_id and fw.status='authorized'
      and current_date between fw.fieldwork_start and fw.fieldwork_end)
    and exists(select 1 from public.research_participant_consents c
     where c.id=s.consent_id and c.vdc_id=s.vdc_id
      and c.withdrawn_at is null and c.consent_decision='agreed'))
 );

revoke all on public.research_response_submissions,public.research_response_answers,public.research_response_events from public,anon,authenticated;
grant select on public.research_response_submissions,public.research_response_answers,public.research_response_events to authenticated;

create or replace function public.research_response_event_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_RESPONSE_HISTORY_IS_APPEND_ONLY';
end;$function$;
revoke all on function public.research_response_event_immutable() from public,anon,authenticated;
drop trigger if exists research_response_events_immutable on public.research_response_events;
create trigger research_response_events_immutable
before update or delete on public.research_response_events
for each row execute function public.research_response_event_immutable();

create or replace function public.research_response_answer_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_RESPONSE_ANSWERS_ARE_IMMUTABLE';
end;$function$;
revoke all on function public.research_response_answer_immutable() from public,anon,authenticated;
drop trigger if exists research_response_answers_immutable on public.research_response_answers;
create trigger research_response_answers_immutable
before update or delete on public.research_response_answers
for each row execute function public.research_response_answer_immutable();

create or replace function public.research_submit_response(
 p_vdc_id uuid,p_fieldwork_authorization_id uuid,p_consent_id uuid,
 p_answers jsonb,p_idempotency_key text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_auth public.research_fieldwork_authorizations%rowtype;
 v_assignment public.research_enumerator_assignments%rowtype;
 v_consent public.research_participant_consents%rowtype;
 v_instrument public.research_instruments%rowtype;
 v_study public.research_studies%rowtype;
 v_member_id uuid;
 v_existing public.research_response_submissions%rowtype;
 v_submission_id uuid;
 v_payload_digest text;
 v_question jsonb;
 v_answer jsonb;
 v_question_id text;
 v_question_type text;
 v_label text;
 v_required boolean;
 v_options jsonb;
 v_key text;
 v_count integer:=0;
begin
 if v_actor is null then
  raise exception using errcode='42501',message='AUTHENTICATED_ENUMERATOR_REQUIRED';
 end if;
 if p_vdc_id is null or p_fieldwork_authorization_id is null or p_consent_id is null
  or p_idempotency_key is null or p_idempotency_key !~ '^[A-Za-z0-9_-]{16,128}$'
  or p_answers is null or jsonb_typeof(p_answers)<>'object'
  or octet_length(p_answers::text)>65536 then
  raise exception using errcode='22023',message='RESEARCH_RESPONSE_INPUT_INVALID';
 end if;

 v_payload_digest:=encode(extensions.digest(convert_to(p_answers::text,'UTF8'),'sha256'),'hex');

 -- Serialize retries using the VDC/study/actor/key scope. This closes the
 -- concurrent duplicate-submission race before checking the existing receipt.
 perform pg_advisory_xact_lock(hashtextextended(
  concat(p_vdc_id::text,':',coalesce((select a.study_id::text from public.research_fieldwork_authorizations a
   where a.id=p_fieldwork_authorization_id and a.vdc_id=p_vdc_id),'unknown'),':',v_actor::text,':',p_idempotency_key),0));

 -- A byte-for-byte-equivalent retry returns the original receipt, even if
 -- fieldwork was subsequently closed. It never creates a second submission.
 select * into v_existing from public.research_response_submissions
 where vdc_id=p_vdc_id and enumerator_user_id=v_actor
  and study_id=(select a.study_id from public.research_fieldwork_authorizations a where a.id=p_fieldwork_authorization_id and a.vdc_id=p_vdc_id)
  and idempotency_key=p_idempotency_key;
 if found then
  if v_existing.payload_digest<>v_payload_digest or v_existing.consent_id<>p_consent_id
   or v_existing.fieldwork_authorization_id<>p_fieldwork_authorization_id then
   raise exception using errcode='23505',message='IDEMPOTENCY_KEY_REUSED_WITH_DIFFERENT_RESPONSE';
  end if;
  return v_existing.id;
 end if;

 -- Lock order: authorization -> assignment -> consent -> instrument.
 -- Revocation/suspension/withdrawal functions lock their corresponding row.
 select * into v_auth from public.research_fieldwork_authorizations
 where id=p_fieldwork_authorization_id and vdc_id=p_vdc_id
  and status='authorized' and current_date between fieldwork_start and fieldwork_end
 for update;
 if not found then
  raise exception using errcode='42501',message='RESEARCH_FIELDWORK_NOT_CURRENTLY_AUTHORIZED';
 end if;

 -- Recheck current account and VDC membership status; an assignment alone
 -- must not preserve collection access after account/membership deactivation.
 select m.id into v_member_id
 from public.user_accounts ua
 join public.members m on m.id=ua.member_id
 where ua.id=v_actor and ua.account_status='active'
  and m.user_id=ua.id and m.status='approved' and m.vdc_id=p_vdc_id
 for share of ua,m;
 if not found then
  raise exception using errcode='42501',message='ENUMERATOR_ACCOUNT_OR_VDC_MEMBERSHIP_NOT_ACTIVE';
 end if;

 select * into v_assignment from public.research_enumerator_assignments
 where vdc_id=p_vdc_id and study_id=v_auth.study_id
  and fieldwork_authorization_id=v_auth.id and enumerator_user_id=v_actor
  and status='active' and current_date between assignment_start and assignment_end
 for update;
 if not found then
  raise exception using errcode='42501',message='ENUMERATOR_NOT_CURRENTLY_ASSIGNED';
 end if;

 select * into v_consent from public.research_participant_consents
 where id=p_consent_id and vdc_id=p_vdc_id and study_id=v_auth.study_id
  and fieldwork_authorization_id=v_auth.id and consent_decision='agreed'
  and withdrawn_at is null
 for update;
 if not found then
  raise exception using errcode='42501',message='ACTIVE_PARTICIPANT_CONSENT_REQUIRED';
 end if;

 if v_auth.instrument_id is null or v_consent.instrument_id is distinct from v_auth.instrument_id
  or v_consent.instrument_version is distinct from v_auth.instrument_version
  or v_consent.instrument_digest is distinct from v_auth.instrument_digest then
  raise exception using errcode='42501',message='CONSENT_AND_AUTHORIZATION_INSTRUMENT_BINDING_MISMATCH';
 end if;

 select * into v_instrument from public.research_instruments
 where id=v_auth.instrument_id and vdc_id=p_vdc_id and study_id=v_auth.study_id
  and instrument_version=v_auth.instrument_version and content_digest=v_auth.instrument_digest
  and status='approved' and approved_by is not null and approved_by<>created_by
 for update;
 if not found then
  raise exception using errcode='42501',message='APPROVED_BOUND_INSTRUMENT_REQUIRED';
 end if;
 if public.research_instrument_content_digest(v_instrument.instrument_code,v_instrument.instrument_version,
   v_instrument.title,v_instrument.purpose,v_instrument.question_schema)<>v_instrument.content_digest then
  raise exception using errcode='22023',message='INSTRUMENT_CONTENT_DIGEST_MISMATCH';
 end if;

 select * into v_study from public.research_studies
 where id=v_auth.study_id and vdc_id=p_vdc_id and status='approved';
 if not found then
  raise exception using errcode='42501',message='RESEARCH_STUDY_NOT_APPROVED';
 end if;

 -- Every submitted key must exist in the approved questionnaire.
 for v_key in select jsonb_object_keys(p_answers) loop
  if not exists(select 1 from jsonb_array_elements(v_instrument.question_schema) q
   where q->>'id'=v_key) then
   raise exception using errcode='22023',message='UNKNOWN_RESEARCH_QUESTION_ID';
  end if;
 end loop;

 -- Validate required values, type, and choice options against the approved
 -- questionnaire. Values are stored as JSON, never coerced from client text.
 for v_question in select value from jsonb_array_elements(v_instrument.question_schema) loop
  v_question_id:=v_question->>'id';
  v_question_type:=v_question->>'type';
  v_label:=v_question->>'label';
  v_required:=(v_question->>'required')::boolean;
  v_options:=v_question->'options';
  v_answer:=p_answers->v_question_id;

  if v_answer is null or jsonb_typeof(v_answer)='null' then
   if v_required then
    raise exception using errcode='22023',message='REQUIRED_RESEARCH_ANSWER_MISSING';
   end if;
   continue;
  end if;

  if v_question_type='text' then
   if jsonb_typeof(v_answer)<>'string' or length(v_answer#>>'{}')>4000
    or (v_required and length(btrim(v_answer#>>'{}'))=0) then
    raise exception using errcode='22023',message='RESEARCH_ANSWER_TYPE_INVALID';
   end if;
  elsif v_question_type='integer' then
   if jsonb_typeof(v_answer)<>'number' or (v_answer#>>'{}') !~ '^-?(0|[1-9][0-9]*)$' then
    raise exception using errcode='22023',message='RESEARCH_ANSWER_TYPE_INVALID';
   end if;
  elsif v_question_type='decimal' then
   if jsonb_typeof(v_answer)<>'number' then
    raise exception using errcode='22023',message='RESEARCH_ANSWER_TYPE_INVALID';
   end if;
  elsif v_question_type='boolean' then
   if jsonb_typeof(v_answer)<>'boolean' then
    raise exception using errcode='22023',message='RESEARCH_ANSWER_TYPE_INVALID';
   end if;
  elsif v_question_type='single_choice' then
   if jsonb_typeof(v_answer)<>'string' or not exists(
    select 1 from jsonb_array_elements(v_options) o where o#>>'{}'=v_answer#>>'{}') then
    raise exception using errcode='22023',message='RESEARCH_ANSWER_CHOICE_INVALID';
   end if;
  elsif v_question_type='multi_choice' then
   if jsonb_typeof(v_answer)<>'array' or jsonb_array_length(v_answer)>30
    or (v_required and jsonb_array_length(v_answer)=0)
    or exists(select 1 from jsonb_array_elements(v_answer) a
      where jsonb_typeof(a)<>'string' or not exists(
       select 1 from jsonb_array_elements(v_options) o where o#>>'{}'=a#>>'{}'))
    or (select count(*) from jsonb_array_elements(v_answer))<>
       (select count(distinct a#>>'{}') from jsonb_array_elements(v_answer) a) then
    raise exception using errcode='22023',message='RESEARCH_ANSWER_CHOICE_INVALID';
   end if;
  elsif v_question_type='date' then
   if jsonb_typeof(v_answer)<>'string' or (v_answer#>>'{}') !~ '^([0-9]{4})-([0-9]{2})-([0-9]{2})$' then
    raise exception using errcode='22023',message='RESEARCH_ANSWER_DATE_INVALID';
   end if;
   begin
    perform (v_answer#>>'{}')::date;
   exception when others then
    raise exception using errcode='22023',message='RESEARCH_ANSWER_DATE_INVALID';
   end;
  else
   raise exception using errcode='22023',message='UNSUPPORTED_RESEARCH_QUESTION_TYPE';
  end if;
  v_count:=v_count+1;
 end loop;

 insert into public.research_response_submissions(
  vdc_id,study_id,fieldwork_authorization_id,enumerator_user_id,consent_id,
  participant_ref,instrument_id,instrument_version,instrument_digest,
  idempotency_key,payload_digest
 ) values(
  p_vdc_id,v_auth.study_id,v_auth.id,v_actor,v_consent.id,
  v_consent.participant_ref,v_instrument.id,v_instrument.instrument_version,v_instrument.content_digest,
  p_idempotency_key,v_payload_digest
 ) returning id into v_submission_id;

 insert into public.research_response_answers(
  vdc_id,submission_id,question_id,question_label,question_type,answer_value
 )
 select p_vdc_id,v_submission_id,q->>'id',q->>'label',q->>'type',p_answers->(q->>'id')
 from jsonb_array_elements(v_instrument.question_schema) q
 where p_answers ? (q->>'id') and jsonb_typeof(p_answers->(q->>'id'))<>'null';

 insert into public.research_response_events(vdc_id,submission_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_submission_id,v_actor,'response_submitted',
  jsonb_build_object('study_id',v_auth.study_id,'instrument_version',v_instrument.instrument_version,
   'instrument_digest',v_instrument.content_digest,'answer_count',v_count,'payload_digest',v_payload_digest));

 return v_submission_id;
end;$function$;

revoke all on function public.research_submit_response(uuid,uuid,uuid,jsonb,text) from public,anon,authenticated;
grant execute on function public.research_submit_response(uuid,uuid,uuid,jsonb,text) to authenticated;

commit;
