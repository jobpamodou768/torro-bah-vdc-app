-- Signed, replay-safe Research response batch acceptance.
-- Only the Edge gateway can issue/consume sync challenges or write response rows.
begin;

create or replace function public.research_issue_device_sync_challenge(
 p_actor_user_id uuid,p_vdc_id uuid,p_device_id uuid,p_interview_id uuid,
 p_expected_revision integer,p_batch_id uuid,p_payload_sha256 bytea,
 p_nonce bytea,p_expires_at timestamptz
) returns table(challenge_id uuid,issued_at timestamptz)
language plpgsql security definer set search_path=''
as $function$
declare
 v_device public.research_device_registrations%rowtype;
 v_interview public.research_interviews%rowtype;
 v_challenge uuid;
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_SYNC_GATEWAY_ONLY';
 end if;
 if p_actor_user_id is null or p_vdc_id is null or p_device_id is null
  or p_interview_id is null or p_expected_revision is null or p_expected_revision<1
  or p_batch_id is null or p_payload_sha256 is null or octet_length(p_payload_sha256)<>32
  or p_nonce is null or octet_length(p_nonce)<>32
  or p_expires_at is null or p_expires_at<=now()
  or p_expires_at>now()+interval '2 minutes' then
  raise exception using errcode='22023',message='DEVICE_SYNC_CHALLENGE_INPUT_INVALID';
 end if;
 perform set_config('request.jwt.claim.sub',p_actor_user_id::text,true);
 if not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED';
 end if;

 select * into v_device from public.research_device_registrations d
 where d.id=p_device_id and d.vdc_id=p_vdc_id and d.user_id=p_actor_user_id
  and d.status='active' and d.proof_verified_at is not null and d.approved_by is not null
 for update;
 if not found then raise exception using errcode='42501',message='ACTIVE_APPROVED_DEVICE_REQUIRED'; end if;

 select * into v_interview from public.research_interviews i
 where i.id=p_interview_id and i.vdc_id=p_vdc_id
  and i.enumerator_user_id=p_actor_user_id and i.device_registration_id=p_device_id
  and i.assignment_id=v_device.assignment_id and i.study_id=v_device.study_id
  and i.fieldwork_authorization_id=v_device.fieldwork_authorization_id
  and i.status='draft' and i.revision_number=p_expected_revision
 for update;
 if not found then raise exception using errcode='40001',message='INTERVIEW_REVISION_OR_SCOPE_CONFLICT'; end if;

 if not exists(
  select 1 from public.research_enumerator_assignments a
  join public.research_fieldwork_authorizations f
   on f.id=a.fieldwork_authorization_id and f.vdc_id=a.vdc_id and f.study_id=a.study_id
  join public.research_studies s on s.id=a.study_id and s.vdc_id=a.vdc_id
  join public.research_instruments ins
   on ins.id=f.instrument_id and ins.vdc_id=f.vdc_id and ins.study_id=f.study_id
    and ins.instrument_version=f.instrument_version and ins.content_digest=f.instrument_digest
  join public.user_accounts ua on ua.id=a.enumerator_user_id
  join public.members m on m.id=ua.member_id and m.user_id=ua.id
  join public.research_participant_consents c
   on c.id=v_interview.consent_id and c.vdc_id=a.vdc_id
    and c.study_id=a.study_id and c.fieldwork_authorization_id=f.id
    and c.instrument_id=ins.id and c.instrument_version=ins.instrument_version
    and c.instrument_digest=ins.content_digest
  where a.id=v_device.assignment_id and a.vdc_id=p_vdc_id
   and a.study_id=v_device.study_id and a.fieldwork_authorization_id=v_device.fieldwork_authorization_id
   and a.enumerator_user_id=p_actor_user_id and a.status='active'
   and current_date between a.assignment_start and a.assignment_end
   and f.status='authorized' and current_date between f.fieldwork_start and f.fieldwork_end
   and s.status in ('approved','active')
   and ins.status='approved' and ins.approved_by is not null and ins.approved_by<>ins.created_by
   and ins.content_digest=public.research_instrument_content_digest(
    ins.instrument_code,ins.instrument_version,ins.title,ins.purpose,ins.question_schema)
   and public.research_validate_capture_instrument_schema(ins.question_schema)
   and c.consent_decision='agreed' and c.withdrawn_at is null
   and ua.account_status='active' and m.status='approved' and m.vdc_id=p_vdc_id
 ) then raise exception using errcode='42501',message='ACTIVE_FIELDWORK_CONSENT_AND_INSTRUMENT_REQUIRED'; end if;

 if exists(select 1 from public.research_device_sync_batches b
  where b.device_registration_id=p_device_id and b.batch_id=p_batch_id) then
  raise exception using errcode='23505',message='SYNC_BATCH_ALREADY_ACCEPTED';
 end if;
 if (select count(*) from public.research_device_sync_challenges c
  where c.device_registration_id=p_device_id and c.created_at>now()-interval '1 hour')>=60 then
  raise exception using errcode='54000',message='DEVICE_SYNC_RATE_LIMITED';
 end if;

 insert into public.research_device_sync_challenges(
  vdc_id,user_id,device_registration_id,assignment_id,study_id,interview_id,
  expected_revision,batch_id,nonce_sha256,payload_sha256,expires_at
 ) values(
  p_vdc_id,p_actor_user_id,p_device_id,v_device.assignment_id,v_device.study_id,
  p_interview_id,p_expected_revision,p_batch_id,extensions.digest(p_nonce,'sha256'),
  p_payload_sha256,p_expires_at
 ) returning id into v_challenge;

 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,event_data
 ) values(p_vdc_id,p_device_id,p_actor_user_id,'sync_challenge_issued',
  jsonb_build_object('challenge_id',v_challenge,'interview_id',p_interview_id,
   'batch_id',p_batch_id,'expected_revision',p_expected_revision,
   'payload_sha256',encode(p_payload_sha256,'hex')));

 return query select v_challenge,now();
end;
$function$;

create or replace function public.research_accept_device_sync_batch(
 p_actor_user_id uuid,p_challenge_id uuid,p_nonce_sha256 bytea,
 p_payload_sha256 bytea,p_answers jsonb
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_challenge public.research_device_sync_challenges%rowtype;
 v_device public.research_device_registrations%rowtype;
 v_interview public.research_interviews%rowtype;
 v_auth public.research_fieldwork_authorizations%rowtype;
 v_instrument public.research_instruments%rowtype;
 v_answer jsonb;
 v_question jsonb;
 v_question_id text;
 v_status text;
 v_value jsonb;
 v_type text;
 v_count integer;
 v_new_revision integer;
 v_saved integer:=0;
 v_receipt jsonb;
 v_existing public.research_device_sync_batches%rowtype;
 v_keys text[];
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_SYNC_GATEWAY_ONLY';
 end if;
 if p_actor_user_id is null or p_challenge_id is null
  or p_nonce_sha256 is null or octet_length(p_nonce_sha256)<>32
  or p_payload_sha256 is null or octet_length(p_payload_sha256)<>32
  or p_answers is null or jsonb_typeof(p_answers)<>'array'
  or jsonb_array_length(p_answers) not between 1 and 100 then
  raise exception using errcode='22023',message='SYNC_BATCH_INPUT_INVALID';
 end if;

 select * into v_challenge from public.research_device_sync_challenges c
 where c.id=p_challenge_id and c.user_id=p_actor_user_id
 for update;
 if not found then raise exception using errcode='42501',message='SYNC_CHALLENGE_INVALID'; end if;
 perform set_config('request.jwt.claim.sub',p_actor_user_id::text,true);
 if not public.has_vdc_permission('collect_research',v_challenge.vdc_id) then
  raise exception using errcode='42501',message='ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED';
 end if;

 -- Exact retry is acknowledged only after the first transaction committed.
 select * into v_existing from public.research_device_sync_batches b
 where b.device_registration_id=v_challenge.device_registration_id
  and b.batch_id=v_challenge.batch_id;
 if found then
  if v_existing.payload_sha256=p_payload_sha256
   and v_existing.payload_sha256=v_challenge.payload_sha256 then
   return v_existing.receipt_data || jsonb_build_object('idempotent_retry',true);
  end if;
  raise exception using errcode='23505',message='SYNC_BATCH_ID_PAYLOAD_CONFLICT';
 end if;

 if v_challenge.consumed_at is not null or v_challenge.expires_at<=now()
  or v_challenge.expires_at-v_challenge.created_at>interval '2 minutes'
  or v_challenge.nonce_sha256<>p_nonce_sha256
  or v_challenge.payload_sha256<>p_payload_sha256 then
  raise exception using errcode='42501',message='SYNC_CHALLENGE_INVALID_OR_PAYLOAD_MISMATCH';
 end if;

 select * into v_device from public.research_device_registrations d
 where d.id=v_challenge.device_registration_id and d.vdc_id=v_challenge.vdc_id
  and d.user_id=p_actor_user_id and d.study_id=v_challenge.study_id
  and d.assignment_id=v_challenge.assignment_id and d.status='active'
  and d.proof_verified_at is not null and d.approved_by is not null
 for update;
 if not found then raise exception using errcode='42501',message='ACTIVE_APPROVED_DEVICE_REQUIRED'; end if;

 select * into v_interview from public.research_interviews i
 where i.id=v_challenge.interview_id and i.vdc_id=v_challenge.vdc_id
  and i.enumerator_user_id=p_actor_user_id
  and i.device_registration_id=v_device.id and i.assignment_id=v_device.assignment_id
  and i.study_id=v_device.study_id and i.fieldwork_authorization_id=v_device.fieldwork_authorization_id
  and i.status='draft' and i.revision_number=v_challenge.expected_revision
 for update;
 if not found then raise exception using errcode='40001',message='INTERVIEW_REVISION_OR_SCOPE_CONFLICT'; end if;

 select * into v_auth from public.research_fieldwork_authorizations f
 where f.id=v_interview.fieldwork_authorization_id and f.vdc_id=v_interview.vdc_id
  and f.study_id=v_interview.study_id and f.status='authorized'
  and current_date between f.fieldwork_start and f.fieldwork_end
 for update;
 if not found then raise exception using errcode='42501',message='FIELDWORK_AUTHORIZATION_REVOKED_OR_EXPIRED'; end if;

 select * into v_instrument from public.research_instruments i
 where i.id=v_interview.instrument_id and i.vdc_id=v_interview.vdc_id
  and i.study_id=v_interview.study_id and i.instrument_version=v_interview.instrument_version
  and i.content_digest=v_interview.instrument_digest
  and i.status='approved' and i.approved_by is not null and i.approved_by<>i.created_by
 for update;
 if not found
  or v_auth.instrument_id<>v_instrument.id
  or v_auth.instrument_version<>v_instrument.instrument_version
  or v_auth.instrument_digest<>v_instrument.content_digest
  or v_instrument.content_digest<>public.research_instrument_content_digest(
   v_instrument.instrument_code,v_instrument.instrument_version,v_instrument.title,
   v_instrument.purpose,v_instrument.question_schema)
  or not public.research_validate_capture_instrument_schema(v_instrument.question_schema) then
  raise exception using errcode='42501',message='EXACT_APPROVED_CAPTURE_INSTRUMENT_REQUIRED';
 end if;

 if not exists(select 1 from public.research_studies s
  where s.id=v_interview.study_id and s.vdc_id=v_interview.vdc_id
   and s.status in ('approved','active'))
  or not exists(select 1 from public.research_enumerator_assignments a
   join public.user_accounts ua on ua.id=a.enumerator_user_id
   join public.members m on m.id=ua.member_id and m.user_id=ua.id
   where a.id=v_device.assignment_id and a.vdc_id=v_device.vdc_id
    and a.study_id=v_device.study_id
    and a.fieldwork_authorization_id=v_device.fieldwork_authorization_id
    and a.enumerator_user_id=p_actor_user_id and a.status='active'
    and current_date between a.assignment_start and a.assignment_end
    and ua.account_status='active' and m.status='approved' and m.vdc_id=v_device.vdc_id) then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_ENUMERATOR_ASSIGNMENT_REQUIRED';
 end if;

 if not exists(select 1 from public.research_participant_consents c
  where c.id=v_interview.consent_id and c.vdc_id=v_interview.vdc_id
   and c.study_id=v_interview.study_id
   and c.fieldwork_authorization_id=v_interview.fieldwork_authorization_id
   and c.instrument_id=v_interview.instrument_id
   and c.instrument_version=v_interview.instrument_version
   and c.instrument_digest=v_interview.instrument_digest
   and c.participant_ref=v_interview.participant_ref
   and c.consent_decision='agreed' and c.withdrawn_at is null) then
  raise exception using errcode='42501',message='ACTIVE_AGREED_PARTICIPANT_CONSENT_REQUIRED';
 end if;

 select array_agg(q->>'id') into v_keys
 from jsonb_array_elements(v_instrument.question_schema) q;
 if exists(
  select 1 from public.research_responses r
  where r.interview_id=v_interview.id and r.last_revision>v_challenge.expected_revision
 ) then raise exception using errcode='40001',message='RESPONSE_REVISION_CONFLICT'; end if;

 for v_answer in select value from jsonb_array_elements(p_answers) loop
  if jsonb_typeof(v_answer)<>'object'
   or exists(select 1 from jsonb_object_keys(v_answer) k
    where k not in ('question_id','answer_status','answer_value')) then
   raise exception using errcode='22023',message='UNEXPECTED_RESPONSE_FIELDS';
  end if;
  v_question_id:=v_answer->>'question_id';
  v_status:=v_answer->>'answer_status';
  v_value:=v_answer->'answer_value';
  if v_question_id is null or v_question_id<>all(v_keys)
   or v_status not in ('answered','skipped','not_applicable')
   or (v_status='answered' and (v_value is null or v_value='null'::jsonb))
   or (v_status<>'answered' and v_value is not null and v_value<>'null'::jsonb) then
   raise exception using errcode='22023',message='RESPONSE_ANSWER_SHAPE_INVALID';
  end if;
  if exists(select 1 from jsonb_array_elements(p_answers) x
   where x->>'question_id'=v_question_id
   group by x->>'question_id' having count(*)>1) then
   raise exception using errcode='22023',message='DUPLICATE_RESPONSE_QUESTION';
  end if;
  select q into v_question from jsonb_array_elements(v_instrument.question_schema) q
   where q->>'id'=v_question_id;
  v_type:=v_question->>'type';
  if v_status='answered' then
   if (v_type='text' and jsonb_typeof(v_value)<>'string')
    or (v_type='integer' and (jsonb_typeof(v_value)<>'number' or (v_value#>>'{}') !~ '^-?[0-9]+$'))
    or (v_type='decimal' and jsonb_typeof(v_value)<>'number')
    or (v_type='boolean' and jsonb_typeof(v_value)<>'boolean')
    or (v_type='single_choice' and (jsonb_typeof(v_value)<>'string'
      or not exists(select 1 from jsonb_array_elements(v_question->'options') o where o#>>'{}'=v_value#>>'{}')))
    or (v_type='multi_choice' and (jsonb_typeof(v_value)<>'array'
      or exists(select 1 from jsonb_array_elements(v_value) x
       where jsonb_typeof(x)<>'string' or not exists(
        select 1 from jsonb_array_elements(v_question->'options') o where o#>>'{}'=x#>>'{}'))))
    or (v_type='date' and (jsonb_typeof(v_value)<>'string' or (v_value#>>'{}') !~ '^\\d{4}-\\d{2}-\\d{2}$')) then
    raise exception using errcode='22023',message='RESPONSE_VALUE_TYPE_INVALID';
   end if;
  end if;
  insert into public.research_responses(
   vdc_id,interview_id,question_id,answer_status,answer_value,last_revision,updated_at
  ) values(
   v_interview.vdc_id,v_interview.id,v_question_id,v_status,
   case when v_status='answered' then v_value else null end,
   v_challenge.expected_revision+1,now()
  )
  on conflict(interview_id,question_id) do update
   set answer_status=excluded.answer_status,answer_value=excluded.answer_value,
    last_revision=excluded.last_revision,updated_at=excluded.updated_at
   where public.research_responses.last_revision<=v_challenge.expected_revision;
  if not found then raise exception using errcode='40001',message='RESPONSE_REVISION_CONFLICT'; end if;
  v_saved:=v_saved+1;
 end loop;

 v_new_revision:=v_challenge.expected_revision+1;
 update public.research_interviews
 set revision_number=v_new_revision,updated_at=now()
 where id=v_interview.id and vdc_id=v_interview.vdc_id
  and revision_number=v_challenge.expected_revision and status='draft';
 if not found then raise exception using errcode='40001',message='INTERVIEW_REVISION_CONFLICT'; end if;

 update public.research_device_sync_challenges set consumed_at=now()
 where id=v_challenge.id and consumed_at is null;
 if not found then raise exception using errcode='40001',message='SYNC_CHALLENGE_ALREADY_CONSUMED'; end if;

 v_receipt:=jsonb_build_object(
  'receipt_version',1,'challenge_id',v_challenge.id,'batch_id',v_challenge.batch_id,
  'interview_id',v_interview.id,'device_id',v_device.id,'saved_count',v_saved,
  'previous_revision',v_challenge.expected_revision,'new_revision',v_new_revision,
  'payload_sha256',encode(v_challenge.payload_sha256,'hex'),
  'accepted_at',now(),'status','accepted'
 );
 insert into public.research_device_sync_batches(
  vdc_id,device_registration_id,user_id,assignment_id,study_id,interview_id,
  batch_id,payload_sha256,saved_count,new_revision,receipt_data
 ) values(
  v_challenge.vdc_id,v_device.id,p_actor_user_id,v_device.assignment_id,
  v_device.study_id,v_interview.id,v_challenge.batch_id,v_challenge.payload_sha256,
  v_saved,v_new_revision,v_receipt
 );
 insert into public.research_interview_events(
  vdc_id,interview_id,actor_user_id,event_type,event_data
 ) values(v_interview.vdc_id,v_interview.id,p_actor_user_id,'response_batch_accepted',
  jsonb_build_object('batch_id',v_challenge.batch_id,'saved_count',v_saved,
   'previous_revision',v_challenge.expected_revision,'new_revision',v_new_revision,
   'payload_sha256',encode(v_challenge.payload_sha256,'hex')));
 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,event_data
 ) values(v_challenge.vdc_id,v_device.id,p_actor_user_id,'sync_batch_accepted',v_receipt);

 return v_receipt;
end;
$function$;

revoke all on function public.research_issue_device_sync_challenge(uuid,uuid,uuid,uuid,integer,uuid,bytea,bytea,timestamptz)
 from public,anon,authenticated;
grant execute on function public.research_issue_device_sync_challenge(uuid,uuid,uuid,uuid,integer,uuid,bytea,bytea,timestamptz)
 to service_role;
revoke all on function public.research_accept_device_sync_batch(uuid,uuid,bytea,bytea,jsonb)
 from public,anon,authenticated;
grant execute on function public.research_accept_device_sync_batch(uuid,uuid,bytea,bytea,jsonb)
 to service_role;

grant execute on function public.has_vdc_permission(text,uuid) to service_role;

commit;
