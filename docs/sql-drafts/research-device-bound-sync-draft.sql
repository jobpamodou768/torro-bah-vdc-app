-- DESIGN DRAFT ONLY — DO NOT EXECUTE OR DEPLOY.
-- Device-bound offline sync acceptance contract for the Research module.
-- Preconditions: load the reviewed research schema/RPC drafts into a disposable
-- Supabase-compatible database only. No live project has the research schema.
--
-- Trust boundary:
-- 1) The Edge Function validates the Supabase JWT with Auth getUser().
-- 2) It derives actor_user_id from that verified JWT (never from request JSON).
-- 3) It validates RFC 8785 JCS canonical UTF-8 payload bytes and P-256 signature.
-- 4) It calls these service_role-only RPCs using its server-held service key.
-- 5) These RPCs re-check membership, permission, device, assignment and revision.
--
-- pgcrypto must be installed in schema extensions (Supabase default).
-- This patch is intentionally separate from supabase/migrations.

begin;

create table public.research_device_sync_challenges (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 device_registration_id uuid not null,
 device_proof_fingerprint text not null check (device_proof_fingerprint ~ '^[a-f0-9]{64}$'),
 interview_id uuid not null,
 assignment_id uuid not null,
 questionnaire_version_id uuid not null,
 expected_revision integer not null check (expected_revision > 0),
 client_batch_id uuid not null,
 payload_sha256 bytea not null check (octet_length(payload_sha256)=32),
 nonce_sha256 bytea not null check (octet_length(nonce_sha256)=32),
 failed_attempt_count integer not null default 0 check (failed_attempt_count between 0 and 5),
 expires_at timestamptz not null,
 consumed_at timestamptz,
 created_at timestamptz not null default now(),
 foreign key (device_registration_id,vdc_id)
  references public.research_device_registrations(id,vdc_id) on delete restrict,
 foreign key (interview_id,vdc_id)
  references public.research_interviews(id,vdc_id) on delete restrict,
 foreign key (assignment_id,vdc_id)
  references public.research_assignments(id,vdc_id) on delete restrict,
 foreign key (questionnaire_version_id,vdc_id)
  references public.research_questionnaire_versions(id,vdc_id) on delete restrict
);

create index research_device_sync_challenges_pending_idx
 on public.research_device_sync_challenges(expires_at)
 where consumed_at is null;
create index research_device_sync_challenges_interview_idx
 on public.research_device_sync_challenges(interview_id,created_at desc);

alter table public.research_device_sync_challenges enable row level security;
revoke all on public.research_device_sync_challenges from public,anon,authenticated;
grant all on public.research_device_sync_challenges to service_role;
-- The trusted Edge gateway reads the approved device's public signing key and
-- lifecycle state before verifying a signature. No client receives this grant.
grant select on public.research_device_registrations to service_role;

-- Preserve existing lifecycle event types and extend the append-only device
-- audit ledger to record successful sync challenges, accepted batches and
-- exact idempotent retries.
alter table public.research_device_events
 drop constraint if exists research_device_events_event_type_check;
alter table public.research_device_events
 add constraint research_device_events_event_type_check
 check (event_type in (
  'enrolment_requested','proof_verified','proof_failed','approval_granted',
  'approval_denied','suspended','reactivated','revoked','operation_denied',
  'sync_challenge_issued','sync_batch_accepted','sync_batch_retry'
 ));

-- Preserve the existing 32-character MD5 compatibility fingerprint for
-- historical rows. Device sync uses the separate 32-byte payload_sha256 field
-- as its authoritative integrity and idempotency digest; never reinterpret old
-- MD5 values as SHA-256 or force a rewrite of existing response history.

alter table public.research_response_batches
 add column if not exists device_registration_id uuid;
alter table public.research_response_batches
 add column if not exists protocol_version text;
alter table public.research_response_batches
 add column if not exists payload_sha256 bytea;
alter table public.research_response_batches
 add constraint research_response_batches_payload_sha256_check
 check (payload_sha256 is null or octet_length(payload_sha256)=32);
alter table public.research_response_batches
 add constraint research_response_batches_device_registration_fk
 foreign key (device_registration_id,vdc_id)
 references public.research_device_registrations(id,vdc_id) on delete restrict;
alter table public.research_response_batches
 add constraint research_response_batches_device_protocol_check
 check (
  (device_registration_id is null and protocol_version is null and payload_sha256 is null)
  or
  (device_registration_id is not null
   and protocol_version='research-device-sync-v1'
   and payload_sha256 is not null)
 );

create or replace function public.research_sync_actor_is_authorised(
 p_actor_user_id uuid, p_vdc_id uuid
)
returns boolean
language plpgsql security definer
set search_path = ''
as $function$
declare
 v_authorised boolean;
begin
 -- Row locks keep account, membership, role assignment and permission grants
 -- from being revoked between this check and the response transaction commit.
 select true into v_authorised
 from public.user_accounts ua
 join public.members m on m.id=ua.member_id
 join public.member_role_assignments mra
  on mra.member_id=m.id and mra.vdc_id=m.vdc_id
 join public.roles r on r.id=mra.role_id
 join public.role_permissions rp on rp.role_id=r.id
 join public.permissions p on p.id=rp.permission_id
 where ua.id=p_actor_user_id
  and ua.account_status='active'
  and m.user_id=ua.id
  and m.vdc_id=p_vdc_id
  and m.status='approved'
  and mra.is_active
  and r.is_active
  and (mra.start_date is null or mra.start_date<=current_date)
  and (mra.end_date is null or mra.end_date>=current_date)
  and p.permission_code='collect_research'
 for share of ua,m,mra,r,rp,p;
 return coalesce(v_authorised,false);
end;
$function$;

revoke all on function public.research_sync_actor_is_authorised(uuid,uuid)
 from public,anon,authenticated;

-- Durable failure accounting is separate from the acceptance transaction so
-- invalid signatures and rejected submissions remain auditable after rollback.
create or replace function public.research_record_device_sync_failure(
 p_actor_user_id uuid,
 p_challenge_id uuid,
 p_reason_code text
)
returns integer
language plpgsql security definer
set search_path = ''
as $function$
declare
 v_challenge public.research_device_sync_challenges%rowtype;
 v_attempts integer;
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_SYNC_SERVICE_ONLY';
 end if;
 if p_actor_user_id is null or p_challenge_id is null
  or p_reason_code is null
  or p_reason_code not in (
   'nonce_or_payload_mismatch','inactive_device','invalid_signature',
   'database_rejected','challenge_replay','challenge_expired'
  ) then
  raise exception using errcode='22023',message='INVALID_SYNC_FAILURE_RECORD';
 end if;

 select c.* into v_challenge
 from public.research_device_sync_challenges c
 where c.id=p_challenge_id
 for update;
 if not found or v_challenge.actor_user_id<>p_actor_user_id then
  raise exception using errcode='42501',message='SYNC_FAILURE_ACTOR_MISMATCH';
 end if;

 v_attempts:=v_challenge.failed_attempt_count;
 if v_challenge.consumed_at is null and v_challenge.expires_at>now() then
  update public.research_device_sync_challenges
  set failed_attempt_count=least(failed_attempt_count+1,5),
      consumed_at=case when failed_attempt_count+1>=5 then now() else consumed_at end
  where id=v_challenge.id
  returning failed_attempt_count into v_attempts;
 end if;

 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,reason_code,outcome
 ) values (
  v_challenge.vdc_id,v_challenge.device_registration_id,p_actor_user_id,
  'operation_denied',p_reason_code,'denied'
 );

 return v_attempts;
end;
$function$;

revoke all on function public.research_record_device_sync_failure(uuid,uuid,text)
 from public,anon,authenticated;
grant execute on function public.research_record_device_sync_failure(uuid,uuid,text)
 to service_role;

-- Edge calls this after authenticating the JWT and validating request structure.
-- It creates a fresh 32-byte nonce; only its SHA-256 hash is persisted.
create or replace function public.research_issue_device_sync_challenge(
 p_actor_user_id uuid,
 p_vdc_id uuid,
 p_device_registration_id uuid,
 p_interview_id uuid,
 p_expected_revision integer,
 p_client_batch_id uuid,
 p_payload_sha256 bytea
)
returns table(challenge_id uuid, nonce bytea, expires_at timestamptz,
 device_proof_fingerprint text, assignment_id uuid, questionnaire_version_id uuid,
 already_committed boolean, saved_count integer, new_revision integer)
language plpgsql security definer
set search_path = ''
as $function$
declare
 v_device public.research_device_registrations%rowtype;
 v_interview public.research_interviews%rowtype;
 v_nonce bytea;
 v_challenge_id uuid;
 v_expires timestamptz := now()+interval '5 minutes';
 v_recent_count integer;
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_SYNC_SERVICE_ONLY';
 end if;
 if p_actor_user_id is null or p_vdc_id is null or p_device_registration_id is null
  or p_interview_id is null or p_expected_revision is null or p_expected_revision<1
  or p_client_batch_id is null or p_payload_sha256 is null
  or octet_length(p_payload_sha256)<>32 then
  raise exception using errcode='22023',message='INVALID_SYNC_CHALLENGE_REQUEST';
 end if;

 select d.* into v_device
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=p_actor_user_id
 for update;
 if not found or v_device.status<>'active' then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_DEVICE_REQUIRED';
 end if;

 select i.* into v_interview
 from public.research_interviews i
 where i.id=p_interview_id and i.vdc_id=p_vdc_id
 for update;
 if not found or v_interview.enumerator_user_id<>p_actor_user_id
  or v_interview.assignment_id is null
  or v_interview.status='withdrawn' then
  raise exception using errcode='42501',message='ASSIGNED_INTERVIEW_REQUIRED';
 end if;
 if v_interview.consent_given is not true or v_interview.consent_at is null
  or nullif(btrim(coalesce(v_interview.consent_method,'')),'') is null then
  raise exception using errcode='42501',message='INFORMED_CONSENT_REQUIRED';
 end if;

 if not public.research_sync_actor_is_authorised(p_actor_user_id,p_vdc_id) then
  raise exception using errcode='42501',message='ACTIVE_RESEARCH_PERMISSION_REQUIRED';
 end if;

 perform 1
 from public.research_assignments a
 join public.research_studies st on st.id=a.study_id and st.vdc_id=a.vdc_id
 where a.id=v_interview.assignment_id and a.vdc_id=p_vdc_id
  and a.study_id=v_interview.study_id and a.assigned_to=p_actor_user_id
  and a.status='active' and st.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of a,st;
 if not found then
  raise exception using errcode='42501',message='ACTIVE_ASSIGNMENT_REQUIRED';
 end if;

 -- Exact retry after a successful commit returns the recorded result without
 -- creating a new challenge or incrementing the interview revision again.
 if v_interview.revision_number<>p_expected_revision then
  return query
   select null::uuid,null::bytea,null::timestamptz,
    v_device.proof_signing_fingerprint,v_interview.assignment_id,
    v_interview.questionnaire_version_id,true,b.saved_count,b.new_revision
   from public.research_response_batches b
   where b.interview_id=v_interview.id
    and b.client_batch_id=p_client_batch_id
    and b.vdc_id=p_vdc_id
    and b.created_by=p_actor_user_id
    and b.expected_revision=p_expected_revision
    and b.device_registration_id=v_device.id
    and b.protocol_version='research-device-sync-v1'
    and b.payload_sha256=p_payload_sha256;
  if found then
   insert into public.research_device_events(
    vdc_id,device_registration_id,actor_user_id,event_type,reason_code,outcome
   ) values (
    p_vdc_id,v_device.id,p_actor_user_id,'sync_batch_retry',
    'exact_idempotent_retry','success'
   );
   return;
  end if;
  raise exception using errcode='40001',message='REVISION_CONFLICT';
 end if;

 if v_interview.status not in ('draft','returned') then
  raise exception using errcode='55000',message='INTERVIEW_IS_LOCKED';
 end if;

 -- Bound challenge issuance per device to limit online proof-guessing and
 -- prevent an authenticated client from creating an unbounded challenge queue.
 select count(*) into v_recent_count
 from public.research_device_sync_challenges c
 where c.device_registration_id=v_device.id
  and c.created_at>now()-interval '10 minutes';
 if v_recent_count>=10 then
  raise exception using errcode='53300',message='SYNC_CHALLENGE_RATE_LIMITED';
 end if;

 v_nonce := extensions.gen_random_bytes(32);
 insert into public.research_device_sync_challenges(
  vdc_id,actor_user_id,device_registration_id,device_proof_fingerprint,
  interview_id,assignment_id,questionnaire_version_id,expected_revision,
  client_batch_id,payload_sha256,nonce_sha256,expires_at
 ) values (
  p_vdc_id,p_actor_user_id,v_device.id,v_device.proof_signing_fingerprint,
  v_interview.id,v_interview.assignment_id,v_interview.questionnaire_version_id,
  p_expected_revision,p_client_batch_id,p_payload_sha256,
  extensions.digest(v_nonce,'sha256'),v_expires
 ) returning id into v_challenge_id;

 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,reason_code,outcome
 ) values (
  p_vdc_id,v_device.id,p_actor_user_id,'sync_challenge_issued',
  'device_bound_batch_challenge','success'
 );

 return query select v_challenge_id,v_nonce,v_expires,
  v_device.proof_signing_fingerprint,v_interview.assignment_id,
  v_interview.questionnaire_version_id,false,null::integer,null::integer;
end;
$function$;

-- Edge must verify ECDSA-P256/SHA-256 over the domain-separated canonical
-- challenge message before invoking this function. Only the trusted Edge
-- Function has service_role credentials. The RPC independently verifies the
-- nonce and exact payload digest, then commits all database effects atomically.
create or replace function public.research_accept_device_sync_batch(
 p_actor_user_id uuid,
 p_challenge_id uuid,
 p_nonce bytea,
 p_canonical_payload bytea
)
returns table(saved_count integer,new_revision integer)
language plpgsql security definer
set search_path = ''
as $function$
declare
 v_challenge public.research_device_sync_challenges%rowtype;
 v_device public.research_device_registrations%rowtype;
 v_interview public.research_interviews%rowtype;
 v_payload jsonb;
 v_item jsonb;
 v_question_id uuid;
 v_answer_status text;
 v_answer_value jsonb;
 v_storage_classification text;
 v_ciphertext bytea;
 v_ciphertext_base64 text;
 v_key_version integer;
 v_sensitive_consent boolean;
 v_consent_purpose text;
 v_consent_scope text;
 v_saved integer:=0;
 v_rows integer:=0;
 v_sha bytea;
 v_fingerprint text;
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_SYNC_SERVICE_ONLY';
 end if;
 if p_actor_user_id is null or p_challenge_id is null
  or p_nonce is null or octet_length(p_nonce)<>32
  or p_canonical_payload is null or octet_length(p_canonical_payload)=0
  or octet_length(p_canonical_payload)>2097152 then
  raise exception using errcode='22023',message='INVALID_DEVICE_SYNC_PAYLOAD';
 end if;

 select c.* into v_challenge
 from public.research_device_sync_challenges c
 where c.id=p_challenge_id
 for update;
 if not found then raise exception using errcode='P0002',message='SYNC_CHALLENGE_NOT_FOUND'; end if;
 if v_challenge.actor_user_id<>p_actor_user_id
  or v_challenge.consumed_at is not null then
  raise exception using errcode='42501',message='SYNC_CHALLENGE_INVALID_OR_CONSUMED';
 end if;
 if v_challenge.expires_at<=now() then
  -- Raising rolls back; expiry is enforced by the predicate and a cleanup job
  -- may later mark expired rows. Never update then raise expecting persistence.
  raise exception using errcode='55000',message='SYNC_CHALLENGE_EXPIRED';
 end if;
 if extensions.digest(p_nonce,'sha256')<>v_challenge.nonce_sha256 then
  raise exception using errcode='42501',message='SYNC_NONCE_MISMATCH';
 end if;

 v_sha:=extensions.digest(p_canonical_payload,'sha256');
 if v_sha<>v_challenge.payload_sha256 then
  raise exception using errcode='22000',message='SYNC_PAYLOAD_DIGEST_MISMATCH';
 end if;
 -- Retain the legacy 32-character MD5 field for compatibility only.
 -- payload_sha256 remains the authoritative SHA-256 integrity digest.
 v_fingerprint:=md5(convert_from(p_canonical_payload,'UTF8'));
 begin
  v_payload:=convert_from(p_canonical_payload,'UTF8')::jsonb;
 exception when others then
  raise exception using errcode='22023',message='SYNC_PAYLOAD_INVALID_JSON';
 end;
 if jsonb_typeof(v_payload) is distinct from 'array' then
  raise exception using errcode='22023',message='SYNC_RESPONSES_MUST_BE_ARRAY';
 end if;
 if jsonb_array_length(v_payload)=0 then
  raise exception using errcode='22023',message='SYNC_RESPONSES_MUST_BE_NONEMPTY_ARRAY';
 end if;
 -- Bound database work independently of the HTTP byte-size limit.
 if jsonb_array_length(v_payload)>500 then
  raise exception using errcode='22023',message='SYNC_RESPONSE_COUNT_EXCEEDED';
 end if;

 select d.* into v_device
 from public.research_device_registrations d
 where d.id=v_challenge.device_registration_id
  and d.vdc_id=v_challenge.vdc_id
 for update;
 if not found or v_device.user_id<>p_actor_user_id
  or v_device.status<>'active'
  or v_device.proof_signing_fingerprint<>v_challenge.device_proof_fingerprint then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_DEVICE_REQUIRED';
 end if;


 select i.* into v_interview
 from public.research_interviews i
 where i.id=v_challenge.interview_id and i.vdc_id=v_challenge.vdc_id
 for update;
 if not found or v_interview.enumerator_user_id<>p_actor_user_id
  or v_interview.assignment_id<>v_challenge.assignment_id
  or v_interview.questionnaire_version_id<>v_challenge.questionnaire_version_id
  or v_interview.status not in ('draft','returned') then
  raise exception using errcode='42501',message='INTERVIEW_BINDING_CHANGED';
 end if;
 if v_interview.consent_given is not true or v_interview.consent_at is null
  or nullif(btrim(coalesce(v_interview.consent_method,'')),'') is null then
  raise exception using errcode='42501',message='INFORMED_CONSENT_REQUIRED';
 end if;

 if not public.research_sync_actor_is_authorised(p_actor_user_id,v_challenge.vdc_id) then
  raise exception using errcode='42501',message='ACTIVE_RESEARCH_PERMISSION_REQUIRED';
 end if;
 if v_interview.revision_number<>v_challenge.expected_revision then
  raise exception using errcode='40001',message='REVISION_CONFLICT';
 end if;
 perform 1
 from public.research_assignments a
 join public.research_studies st on st.id=a.study_id and st.vdc_id=a.vdc_id
 where a.id=v_challenge.assignment_id and a.vdc_id=v_challenge.vdc_id
  and a.study_id=v_interview.study_id and a.assigned_to=p_actor_user_id
  and a.status='active' and st.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of a,st;
 if not found then
  raise exception using errcode='42501',message='ACTIVE_ASSIGNMENT_REQUIRED';
 end if;

 if exists (
  select 1 from jsonb_array_elements(v_payload) e(value)
  group by e.value->>'question_id' having count(*)>1
 ) then raise exception using errcode='22023',message='DUPLICATE_QUESTION_IN_BATCH'; end if;

 for v_item in select value from jsonb_array_elements(v_payload)
 loop
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='EACH_RESPONSE_MUST_BE_OBJECT';
  end if;
  -- Only the server may supply actor, tenant, device and workflow metadata.
  if exists (
   select 1 from jsonb_object_keys(v_item) as supplied(key)
   where supplied.key not in (
    'question_id','answer_status','answer_value','ciphertext_base64',
    'key_version','sensitive_consent_confirmed','consent_purpose','consent_scope'
   )
  ) or not (v_item ? 'question_id') then
   raise exception using errcode='22023',message='UNEXPECTED_RESPONSE_FIELDS';
  end if;
  if jsonb_typeof(v_item->'question_id') is distinct from 'string'
   or (v_item ? 'answer_status' and jsonb_typeof(v_item->'answer_status') is distinct from 'string') then
   raise exception using errcode='22023',message='INVALID_RESPONSE_FIELD_TYPE';
  end if;
  begin
   v_question_id:=(v_item->>'question_id')::uuid;
  exception when others then
   raise exception using errcode='22023',message='INVALID_QUESTION_ID';
  end;
  v_answer_status:=coalesce(v_item->>'answer_status','answered');
  if v_answer_status not in ('answered','not_applicable','dont_know','prefer_not_to_answer','skipped') then
   raise exception using errcode='22023',message='INVALID_ANSWER_STATUS';
  end if;
  select q.storage_classification into v_storage_classification
  from public.research_questions q
  where q.id=v_question_id and q.vdc_id=v_interview.vdc_id
   and q.questionnaire_version_id=v_interview.questionnaire_version_id;
  if not found then
   raise exception using errcode='42501',message='QUESTION_NOT_AVAILABLE_FOR_INTERVIEW';
  end if;
  if not public.research_question_is_visible(v_interview.id,v_question_id) then
   raise exception using errcode='22023',message='QUESTION_NOT_VISIBLE_IN_ACTIVE_ROUTE';
  end if;

  if v_storage_classification='aggregate_safe' then
   if exists (
    select 1 from jsonb_object_keys(v_item) as supplied(key)
    where supplied.key not in ('question_id','answer_status','answer_value')
   ) or (v_item ? 'answer_value' and v_answer_status<>'answered') then
    raise exception using errcode='22023',message='AGGREGATE_RESPONSE_FIELDS_INVALID';
   end if;
   v_answer_value:=v_item->'answer_value';
   if v_answer_status='answered' then
    if not (v_item ? 'answer_value') then
     raise exception using errcode='22023',message='ANSWER_VALUE_REQUIRED';
    end if;
    perform public.research_validate_response_value(v_interview.id,v_question_id,v_answer_value);
   else
    v_answer_value:=null;
   end if;
   insert into public.research_responses(
    vdc_id,interview_id,questionnaire_version_id,question_id,
    answer_value,answer_status,answered_by,answered_at
   ) values (
    v_interview.vdc_id,v_interview.id,v_interview.questionnaire_version_id,
    v_question_id,v_answer_value,v_answer_status,p_actor_user_id,now()
   )
   on conflict (interview_id,question_id) do update
    set answer_value=excluded.answer_value,
     answer_status=excluded.answer_status,
     answered_by=excluded.answered_by,answered_at=excluded.answered_at
    where public.research_responses.vdc_id=excluded.vdc_id;
   get diagnostics v_rows=row_count;
   if v_rows<>1 then raise exception using errcode='23505',message='RESPONSE_ROW_CONFLICT'; end if;

  elsif v_storage_classification in ('protected_encrypted','sensitive_encrypted') then
   if exists (
    select 1 from jsonb_object_keys(v_item) as supplied(key)
    where supplied.key not in (
     'question_id','answer_status','ciphertext_base64','key_version',
     'sensitive_consent_confirmed','consent_purpose','consent_scope'
    )
   ) or (v_item ? 'answer_value') then
    raise exception using errcode='22023',message='ENCRYPTED_RESPONSE_FIELDS_INVALID';
   end if;
   if v_answer_status='answered' then
    if jsonb_typeof(v_item->'ciphertext_base64') is distinct from 'string'
     or jsonb_typeof(v_item->'key_version') is distinct from 'string'
     or coalesce(v_item->>'key_version','') !~ '^[1-9][0-9]{0,8}$' then
     raise exception using errcode='22023',message='INVALID_ENCRYPTED_PAYLOAD';
    end if;
    v_key_version:=(v_item->>'key_version')::integer;
    v_ciphertext_base64:=v_item->>'ciphertext_base64';
    begin
     v_ciphertext:=decode(v_ciphertext_base64,'base64');
    exception when others then
     raise exception using errcode='22023',message='INVALID_ENCRYPTED_PAYLOAD';
    end;
    if octet_length(v_ciphertext)<32 or octet_length(v_ciphertext)>2097152
     or substring(v_ciphertext from 1 for 2)<>decode('5231','hex') then
     raise exception using errcode='22023',message='ENCRYPTED_PAYLOAD_SIZE_OR_FORMAT_INVALID';
    end if;

    if v_storage_classification='sensitive_encrypted' then
     if jsonb_typeof(v_item->'sensitive_consent_confirmed') is distinct from 'boolean'
      or (v_item->>'sensitive_consent_confirmed')::boolean is distinct from true
      or jsonb_typeof(v_item->'consent_purpose') is distinct from 'string'
      or jsonb_typeof(v_item->'consent_scope') is distinct from 'string'
      or nullif(btrim(v_item->>'consent_purpose'),'') is null
      or nullif(btrim(v_item->>'consent_scope'),'') is null
      or length(btrim(v_item->>'consent_purpose'))>1000
      or length(btrim(v_item->>'consent_scope'))>1000 then
      raise exception using errcode='22023',message='SPECIFIC_SENSITIVE_DATA_CONSENT_REQUIRED';
     end if;
     v_sensitive_consent:=true;
     v_consent_purpose:=btrim(v_item->>'consent_purpose');
     v_consent_scope:=btrim(v_item->>'consent_scope');
    else
     if (v_item ? 'sensitive_consent_confirmed'
       and jsonb_typeof(v_item->'sensitive_consent_confirmed') is distinct from 'boolean')
      or coalesce((v_item->>'sensitive_consent_confirmed')::boolean,false) is distinct from false
      or (v_item ? 'consent_purpose' and v_item->'consent_purpose'<>'null'::jsonb)
      or (v_item ? 'consent_scope' and v_item->'consent_scope'<>'null'::jsonb) then
      raise exception using errcode='22023',message='SENSITIVE_CONSENT_NOT_APPLICABLE_TO_PROTECTED_ANSWER';
     end if;
     v_sensitive_consent:=false;
     v_consent_purpose:=null;
     v_consent_scope:=null;
    end if;

    perform 1 from public.research_study_key_versions k
    join public.research_study_key_envelopes e
     on e.study_key_version_id=k.id and e.vdc_id=k.vdc_id and e.study_id=k.study_id
    where k.vdc_id=v_interview.vdc_id and k.study_id=v_interview.study_id
     and k.key_version=v_key_version and k.status in ('active','retired')
     and e.device_registration_id=v_device.id
     and e.recipient_key_fingerprint=v_device.public_key_fingerprint
     and e.envelope->>'recipientKeyFingerprint'=v_device.public_key_fingerprint
    for share of k;
    if not found then
     raise exception using errcode='42501',message='ACTIVE_DEVICE_STUDY_KEY_ENVELOPE_REQUIRED';
    end if;

    delete from public.research_responses
    where interview_id=v_interview.id and question_id=v_question_id
     and vdc_id=v_interview.vdc_id;
    insert into public.research_sensitive_responses(
     vdc_id,interview_id,questionnaire_version_id,question_id,
     ciphertext,encryption_algorithm,key_version,consent_purpose,consent_scope,
     consent_confirmed,consent_confirmed_at,captured_by,captured_at
    ) values (
     v_interview.vdc_id,v_interview.id,v_interview.questionnaire_version_id,
     v_question_id,v_ciphertext,'AES-256-GCM',v_key_version::text,
     v_consent_purpose,v_consent_scope,v_sensitive_consent,
     case when v_sensitive_consent then now() else null end,p_actor_user_id,now()
    )
    on conflict (interview_id,question_id) do update
     set ciphertext=excluded.ciphertext,
      encryption_algorithm=excluded.encryption_algorithm,
      key_version=excluded.key_version,
      consent_purpose=excluded.consent_purpose,
      consent_scope=excluded.consent_scope,
      consent_confirmed=excluded.consent_confirmed,
      consent_confirmed_at=excluded.consent_confirmed_at,
      captured_by=excluded.captured_by,captured_at=excluded.captured_at
     where public.research_sensitive_responses.vdc_id=excluded.vdc_id
      and public.research_sensitive_responses.captured_by=p_actor_user_id;
    get diagnostics v_rows=row_count;
    if v_rows<>1 then
     raise exception using errcode='42501',message='ENCRYPTED_RESPONSE_UPDATE_NOT_AUTHORISED';
    end if;
   else
    -- A non-answer status carries no ciphertext and no sensitive consent data.
    if v_item ? 'ciphertext_base64' or v_item ? 'key_version'
     or v_item ? 'sensitive_consent_confirmed'
     or v_item ? 'consent_purpose' or v_item ? 'consent_scope' then
     raise exception using errcode='22023',message='NONANSWER_ENCRYPTED_FIELDS_MUST_BE_OMITTED';
    end if;
    delete from public.research_sensitive_responses
    where interview_id=v_interview.id and question_id=v_question_id
     and vdc_id=v_interview.vdc_id and captured_by=p_actor_user_id;
    if exists (
     select 1 from public.research_sensitive_responses
     where interview_id=v_interview.id and question_id=v_question_id
      and vdc_id=v_interview.vdc_id
    ) then
     raise exception using errcode='42501',message='ENCRYPTED_RESPONSE_UPDATE_NOT_AUTHORISED';
    end if;
    insert into public.research_responses(
     vdc_id,interview_id,questionnaire_version_id,question_id,
     answer_value,answer_status,answered_by,answered_at
    ) values (
     v_interview.vdc_id,v_interview.id,v_interview.questionnaire_version_id,
     v_question_id,null,v_answer_status,p_actor_user_id,now()
    )
    on conflict (interview_id,question_id) do update
     set answer_value=null,answer_status=excluded.answer_status,
      answered_by=excluded.answered_by,answered_at=excluded.answered_at
     where public.research_responses.vdc_id=excluded.vdc_id;
    get diagnostics v_rows=row_count;
    if v_rows<>1 then raise exception using errcode='23505',message='RESPONSE_ROW_CONFLICT'; end if;
   end if;
  else
   raise exception using errcode='22023',message='QUESTION_STORAGE_CLASSIFICATION_INVALID';
  end if;
  v_saved:=v_saved+1;
 end loop;

 update public.research_interviews
 set revision_number=revision_number+1,updated_at=now()
 where id=v_interview.id and vdc_id=v_interview.vdc_id;

 insert into public.research_response_batches(
  vdc_id,interview_id,client_batch_id,payload_fingerprint,expected_revision,
  saved_count,new_revision,created_by,device_registration_id,protocol_version,payload_sha256
 ) values (
  v_interview.vdc_id,v_interview.id,v_challenge.client_batch_id,v_fingerprint,
  v_challenge.expected_revision,v_saved,v_interview.revision_number+1,
  p_actor_user_id,v_device.id,'research-device-sync-v1',v_sha
 );

 update public.research_device_sync_challenges
 set consumed_at=now()
 where id=v_challenge.id and consumed_at is null;
 if not found then raise exception using errcode='40001',message='SYNC_CHALLENGE_RACE'; end if;

 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,reason_code,outcome
 ) values (
  v_challenge.vdc_id,v_device.id,p_actor_user_id,'sync_batch_accepted',
  'signed_response_batch_accepted','success'
 );

 return query select v_saved,v_interview.revision_number+1;
end;
$function$;

revoke all on function public.research_issue_device_sync_challenge(uuid,uuid,uuid,uuid,integer,uuid,bytea)
 from public,anon,authenticated;
grant execute on function public.research_issue_device_sync_challenge(uuid,uuid,uuid,uuid,integer,uuid,bytea)
 to service_role;
revoke all on function public.research_accept_device_sync_batch(uuid,uuid,bytea,bytea)
 from public,anon,authenticated;
revoke all on function public.research_record_device_sync_failure(uuid,uuid,text)
 from public,anon,authenticated;
grant execute on function public.research_accept_device_sync_batch(uuid,uuid,bytea,bytea)
 to service_role;
grant execute on function public.research_record_device_sync_failure(uuid,uuid,text)
 to service_role;

-- Close direct client table-write paths as well as unbound RPCs. RLS and
-- explicit table privileges are separate controls; neither is substituted for
-- the service-only Edge acceptance route.
revoke insert,update,delete,truncate on table
 public.research_interviews,
 public.research_responses,
 public.research_sensitive_responses,
 public.research_response_batches,
 public.research_device_sync_challenges
 from public,anon,authenticated;

-- Close the old unbound authenticated write routes. No fieldwork release is
-- possible until the complete signed Edge route and negative grant tests pass.
revoke execute on function public.research_save_response_batch(uuid,integer,uuid,jsonb)
 from public,anon,authenticated;
revoke execute on function public.research_save_encrypted_response(uuid,integer,uuid,uuid,text,text,boolean,text,text)
 from public,anon,authenticated;
-- Older single-answer sensitive RPC is also an unbound response write path.
revoke execute on function public.research_save_sensitive_response(uuid,uuid,text,text,text,text,boolean)
 from public,anon,authenticated;

commit;
notify pgrst, 'reload schema';

-- RELEASE GATES:
-- A) The companion Edge Function draft verifies JWT via Auth getUser(),
--    computes JCS bytes/digest, verifies P-256 ECDSA over the bound challenge,
--    and calls only these service_role RPCs. It still requires runtime and
--    adversarial tests; the SQL layer does not verify ECDSA.
-- B) Verify the direct INSERT/UPDATE grants, RLS and every alternate write
--    RPC so no unbound response-write route can bypass the Edge gateway.
-- C) Test on disposable Supabase/PostgreSQL: challenge expiry, nonce replay,
--    payload mutation, signature failure, concurrent accept, device revocation,
--    permission removal, assignment expiry/revocation, stale revision, exact
--    idempotent retry, cross-VDC IDs, malformed/oversize payload and sensitive
--    question rejection.
-- D) Implement and test wrapped study-key envelopes, revocation, recovery and
--    rotation before enabling protected/sensitive field collection.
-- E) Never run this file on either connected Preview project or production.
