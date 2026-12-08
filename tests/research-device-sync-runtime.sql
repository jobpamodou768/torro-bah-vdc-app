-- Device-bound sync database runtime exercise.
-- Runs only after the full Research drafts and the sync hardening draft in the
-- disposable GitHub Actions PostgreSQL database. Synthetic records only.
-- This validates the database transaction and authorization layer. It does
-- NOT test Edge P-256 signature verification; that remains a separate gate.

begin;

do $seed$
declare
  v_actor constant uuid := '10000000-0000-4000-8000-000000000001';
  v_recovery_approver uuid := gen_random_uuid();
  v_recovery_approver_member uuid := gen_random_uuid();
  v_recovery_approver_role uuid := gen_random_uuid();
  v_vdc constant uuid := '20000000-0000-4000-8000-000000000002';
  v_role constant uuid := 'b0000000-0000-4000-8000-000000000001';
  v_study constant uuid := 'e1000000-0000-4000-8000-000000000001';
  v_questionnaire constant uuid := 'e1000000-0000-4000-8000-000000000002';
  v_version constant uuid := 'e1000000-0000-4000-8000-000000000003';
  v_question constant uuid := 'e1000000-0000-4000-8000-000000000004';
  v_protected_question constant uuid := 'e1000000-0000-4000-8000-000000000015';
  v_sensitive_question constant uuid := 'e1000000-0000-4000-8000-000000000016';
  v_unanswered_sensitive_question constant uuid := 'e1000000-0000-4000-8000-000000000017';
  v_assignment constant uuid := 'e1000000-0000-4000-8000-000000000005';
  v_interview constant uuid := 'e1000000-0000-4000-8000-000000000006';
  v_device constant uuid := 'e1000000-0000-4000-8000-000000000007';
  v_batch_one constant uuid := 'e1000000-0000-4000-8000-000000000008';
  v_batch_two constant uuid := 'e1000000-0000-4000-8000-000000000009';
  v_batch_three constant uuid := 'e1000000-0000-4000-8000-000000000010';
  v_batch_bad constant uuid := 'e1000000-0000-4000-8000-000000000012';
  v_batch_four constant uuid := 'e1000000-0000-4000-8000-000000000014';
  v_batch_five constant uuid := 'e1000000-0000-4000-8000-000000000013';
  v_batch_encrypted constant uuid := 'e1000000-0000-4000-8000-000000000018';
  v_batch_bad_consent constant uuid := 'e1000000-0000-4000-8000-000000000019';
  v_payload_one bytea := convert_to('[{"answer_status":"answered","answer_value":true,"question_id":"e1000000-0000-4000-8000-000000000004"}]','UTF8');
  v_payload_two bytea := convert_to('[{"answer_status":"answered","answer_value":false,"question_id":"e1000000-0000-4000-8000-000000000004"}]','UTF8');
  v_payload_bad bytea := convert_to('[{"question_id":"e1000000-0000-4000-8000-000000000004","answer_value":true,"actor_user_id":"spoofed"}]','UTF8');
  v_ciphertext bytea;
  v_ciphertext_base64 text;
  v_encrypted_payload bytea;
  v_bad_consent_payload bytea;
  v_encrypted_issue record;
  v_encrypted_result record;
  v_issue record;
  v_bad_issue record;
  v_result record;
  v_failed boolean;
  v_i integer;
  v_key_id uuid;
  v_key_envelope jsonb;
  v_recovery_envelope jsonb;
  v_returned_envelope jsonb;
  v_returned_recovery_envelope jsonb;
  v_recovery_request uuid;
  v_key_failed boolean;
begin
  -- Give one synthetic, approved member the collect_research permission.
  insert into public.permissions(id,permission_code,permission_name)
  values ('a0000000-0000-4000-8000-000000000010','collect_research','Collect Research')
  on conflict (permission_code) do update set id=excluded.id,permission_name=excluded.permission_name;
  insert into public.role_permissions(role_id,permission_id)
  values (v_role,'a0000000-0000-4000-8000-000000000010')
  on conflict do nothing;
  -- The key registry requires independent research-management authority.
  insert into public.permissions(id,permission_code,permission_name)
  values ('a0000000-0000-4000-8000-000000000011','manage_research','Manage Research')
  on conflict (permission_code) do update set id=excluded.id,permission_name=excluded.permission_name;
  insert into public.role_permissions(role_id,permission_id)
  select v_role,p.id from public.permissions p
  where p.permission_code='manage_research'
  on conflict do nothing;

  insert into auth.users(id) values (v_recovery_approver);
  insert into public.members(id,full_name,status,user_id,vdc_id)
  values (v_recovery_approver_member,'Synthetic independent recovery approver',
   'approved',v_recovery_approver,v_vdc);
  insert into public.roles(id,role_code,role_name,is_active)
  values (v_recovery_approver_role,
   'sync_recovery_approver_'||substr(v_recovery_approver::text,1,8),
   'Synthetic Recovery Approver',true);
  insert into public.user_accounts(id,member_id,account_status)
  values (v_recovery_approver,v_recovery_approver_member,'active');
  insert into public.member_role_assignments(
   id,member_id,role_id,start_date,end_date,is_active,vdc_id
  ) values (gen_random_uuid(),v_recovery_approver_member,v_recovery_approver_role,
   current_date,null,true,v_vdc);
  insert into public.role_permissions(role_id,permission_id)
  select v_recovery_approver_role,p.id from public.permissions p
  where p.permission_code='manage_research'
  on conflict do nothing;

  insert into public.research_studies(id,vdc_id,study_code,title,purpose,status,created_by)
  values (v_study,v_vdc,'SYNC-RUNTIME-ONLY','Synthetic sync runtime test',
    'Validate device-bound database sync with synthetic data','active',v_actor);
  insert into public.research_questionnaires(id,vdc_id,questionnaire_code,title,category,created_by)
  values (v_questionnaire,v_vdc,'SYNC-RUNTIME-ONLY','Synthetic sync questionnaire','runtime_test',v_actor);
  insert into public.research_questionnaire_versions(
    id,vdc_id,questionnaire_id,version_number,status,consent_text,created_by
  ) values (
    v_version,v_vdc,v_questionnaire,1,'draft',
    'Synthetic consent text for isolated runtime testing.',v_actor
  );
  insert into public.research_study_instruments(
    vdc_id,study_id,questionnaire_id,questionnaire_version_id,is_required
  ) values (v_vdc,v_study,v_questionnaire,v_version,true);
  insert into public.research_questions(
    id,vdc_id,questionnaire_version_id,question_code,question_text,response_type,
    is_required,is_sensitive,storage_classification
  ) values (
    v_question,v_vdc,v_version,'SYNC_BOOL','Synthetic yes/no answer','boolean',
    false,false,'aggregate_safe'
  );
  insert into public.research_questions(
    id,vdc_id,questionnaire_version_id,question_code,question_text,response_type,
    is_required,is_sensitive,sensitivity_reason,storage_classification
  ) values
  (
    v_protected_question,v_vdc,v_version,'SYNC_PROTECTED_TEXT',
    'Synthetic protected answer','short_text',false,false,null,'protected_encrypted'
  ),
  (
    v_sensitive_question,v_vdc,v_version,'SYNC_SENSITIVE_TEXT',
    'Synthetic sensitive answer','short_text',false,true,
    'Synthetic CI-only sensitivity classification','sensitive_encrypted'
  ),
  (
    v_unanswered_sensitive_question,v_vdc,v_version,'SYNC_SENSITIVE_SKIP',
    'Synthetic unanswered sensitive question','short_text',false,true,
    'Synthetic CI-only sensitivity classification','sensitive_encrypted'
  );
  insert into public.research_assignments(
    id,vdc_id,study_id,assigned_to,assigned_by,status
  ) values (v_assignment,v_vdc,v_study,v_actor,v_actor,'active');
  insert into public.research_interviews(
    id,vdc_id,study_id,questionnaire_version_id,assignment_id,
    respondent_type,consent_given,consent_at,consent_method,status,
    enumerator_user_id,client_submission_id,revision_number
  ) values (
    v_interview,v_vdc,v_study,v_version,v_assignment,
    'individual',true,now(),'verbal','draft',
    v_actor,'e1000000-0000-4000-8000-000000000011',1
  );
  insert into public.research_device_registrations(
    id,vdc_id,user_id,device_label,platform,key_algorithm,public_key_jwk,
    public_key_fingerprint,proof_algorithm,proof_signing_public_key_jwk,
    proof_signing_fingerprint,key_version,assurance_level,status,
    proof_verified_at,approved_by,approved_at,approval_reason
  ) values (
    v_device,v_vdc,v_actor,'Synthetic runtime device','pwa','ECDH-P256',
    '{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}',
    repeat('a',64),'ECDSA-P256-SHA256',
    '{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}',
    repeat('b',64),1,'browser_non_hardware','active',
    now(),v_actor,now(),'Synthetic test approval'
  );

  -- Exercise server-side key-envelope registration, device-scoped retrieval,
  -- sequential rotation and revocation using synthetic public-key material.
  perform set_config('request.jwt.claim.sub',v_actor::text,true);
  perform set_config('app.test_allowed_vdc',v_vdc::text,true);
  perform set_config('app.test_allowed_permissions','collect_research,manage_research',true);
  v_key_envelope:=jsonb_build_object(
    'recipientDeviceRegistrationId',v_device::text,
    'recipientKeyFingerprint',repeat('a',64),
    'algorithm','ECDH-P256-HKDF-SHA256-AES-KW-256',
    'keyAlgorithm','AES-GCM-256',
    'vdcId',v_vdc::text,
    'studyId',v_study::text,
    'keyVersion',1,
    'ephemeralPublicKeyJwk',jsonb_build_object(
      'kty','EC','crv','P-256','x',repeat('A',43),'y',repeat('B',43)
    ),
    'hkdfSalt',repeat('C',43),
    'wrappedStudyKey',repeat('D',54)
  );
  v_recovery_envelope:=jsonb_build_object(
    'algorithm','AES-KW-256-RECOVERY-CODE-V1',
    'keyAlgorithm','AES-GCM-256',
    'vdcId',v_vdc::text,
    'studyId',v_study::text,
    'keyVersion',1,
    'wrappedStudyKey',repeat('E',54)
  );
  v_key_id:=public.research_register_study_key_version(
    v_vdc,v_study,1,jsonb_build_array(v_key_envelope),v_recovery_envelope
  );
  v_recovery_request:=public.research_request_study_key_recovery(
    v_vdc,v_study,1,'Synthetic device sync recovery runtime test'
  );
  v_failed:=false;
  begin
    perform public.research_approve_study_key_recovery(v_recovery_request);
  exception when others then
    if sqlerrm='STUDY_KEY_RECOVERY_SELF_APPROVAL_FORBIDDEN' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'SYNC_RUNTIME_RECOVERY_SELF_APPROVAL_ALLOWED'; end if;
  perform set_config('request.jwt.claim.sub',v_recovery_approver::text,true);
  perform public.research_approve_study_key_recovery(v_recovery_request);
  perform set_config('request.jwt.claim.sub',v_actor::text,true);
  v_returned_recovery_envelope:=public.research_get_study_key_recovery_envelope(
    v_vdc,v_study,1,v_recovery_request
  );
  if v_returned_recovery_envelope is distinct from v_recovery_envelope
     or v_returned_recovery_envelope ? 'recoveryCode' then
    raise exception 'SYNC_RUNTIME_RECOVERY_ENVELOPE_PERSISTENCE_FAILED';
  end if;
  v_returned_envelope:=public.research_get_my_study_key_envelope(
    v_vdc,v_study,v_device,1
  );
  if v_returned_envelope<>v_key_envelope then
    raise exception 'SYNC_RUNTIME_STUDY_KEY_ENVELOPE_RETRIEVAL_MISMATCH';
  end if;

  -- A second key version automatically retires the previous distribution.
  v_key_envelope:=jsonb_set(v_key_envelope,'{keyVersion}','2'::jsonb);
  v_recovery_envelope:=jsonb_set(v_recovery_envelope,'{keyVersion}','2'::jsonb);
  perform public.research_register_study_key_version(
    v_vdc,v_study,2,jsonb_build_array(v_key_envelope),v_recovery_envelope
  );
  if not exists (
    select 1 from public.research_study_key_versions
    where id=v_key_id and status='retired' and retired_at is not null
  ) then raise exception 'SYNC_RUNTIME_STUDY_KEY_ROTATION_DID_NOT_RETIRE_OLD_VERSION'; end if;
  v_returned_envelope:=public.research_get_my_study_key_envelope(
    v_vdc,v_study,v_device,1
  );
  if v_returned_envelope->>'keyVersion'<>'1' then
    raise exception 'SYNC_RUNTIME_RETIRED_STUDY_KEY_HISTORICAL_RETRIEVAL_FAILED';
  end if;

  perform public.research_revoke_study_key_version(
    v_vdc,v_study,2,'Synthetic key rotation revocation test'
  );
  v_key_failed:=false;
  begin
    perform public.research_get_my_study_key_envelope(v_vdc,v_study,v_device,2);
  exception when others then
    if sqlerrm='ACTIVE_STUDY_KEY_NOT_FOUND' then v_key_failed:=true;
    else raise; end if;
  end;
  if not v_key_failed then raise exception 'SYNC_RUNTIME_REVOKED_STUDY_KEY_STILL_DISTRIBUTED'; end if;
  if not exists (
    select 1 from public.research_study_key_events
    where study_key_version_id in (
      select id from public.research_study_key_versions
      where vdc_id=v_vdc and study_id=v_study and key_version=2
    ) and event_type='key_version_revoked'
  ) then raise exception 'SYNC_RUNTIME_STUDY_KEY_REVOCATION_NOT_AUDITED'; end if;

  perform set_config('request.jwt.claim.role','service_role',true);

  -- A correctly signed/digest-bound batch with an undeclared answer field
  -- must fail the database schema contract, not merely the digest check.
  select * into v_bad_issue
  from public.research_issue_device_sync_challenge(
    v_actor,v_vdc,v_device,v_interview,1,v_batch_bad,
    extensions.digest(v_payload_bad,'sha256')
  );
  v_failed:=false;
  begin
    perform * from public.research_accept_device_sync_batch(
      v_actor,v_bad_issue.challenge_id,v_bad_issue.nonce,v_payload_bad
    );
  exception when others then
    if sqlerrm='UNEXPECTED_RESPONSE_FIELDS' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'SYNC_RUNTIME_UNEXPECTED_RESPONSE_FIELDS_ACCEPTED'; end if;
  if (select revision_number from public.research_interviews where id=v_interview)<>1
     or exists (select 1 from public.research_responses where interview_id=v_interview) then
    raise exception 'SYNC_RUNTIME_INVALID_SHAPE_PARTIALLY_COMMITTED';
  end if;
  if not exists (
    select 1 from public.research_device_sync_challenges
    where id=v_bad_issue.challenge_id and consumed_at is null
  ) then raise exception 'SYNC_RUNTIME_INVALID_SHAPE_CONSUMED_CHALLENGE'; end if;

  -- Five failed proof attempts invalidate the challenge and remain auditable.
  for v_i in 1..4 loop
    perform public.research_record_device_sync_failure(
      v_actor,v_bad_issue.challenge_id,'invalid_signature'
    );
  end loop;
  if not exists (
    select 1 from public.research_device_sync_challenges
    where id=v_bad_issue.challenge_id and failed_attempt_count=4 and consumed_at is null
  ) then raise exception 'SYNC_RUNTIME_FAILURE_COUNTER_EARLY_LOCKOUT'; end if;
  perform public.research_record_device_sync_failure(
    v_actor,v_bad_issue.challenge_id,'invalid_signature'
  );
  if not exists (
    select 1 from public.research_device_sync_challenges
    where id=v_bad_issue.challenge_id and failed_attempt_count=5 and consumed_at is not null
  ) then raise exception 'SYNC_RUNTIME_FIVE_FAILURE_LOCKOUT_MISSING'; end if;

  -- First valid challenge: nonce is returned to the trusted caller, but only
  -- its SHA-256 digest may be stored in the database.
  select * into v_issue
  from public.research_issue_device_sync_challenge(
    v_actor,v_vdc,v_device,v_interview,1,v_batch_one,
    extensions.digest(v_payload_one,'sha256')
  );
  if v_issue.challenge_id is null or octet_length(v_issue.nonce)<>32 then
    raise exception 'SYNC_RUNTIME_CHALLENGE_ISSUE_FAILED';
  end if;
  if not exists (
    select 1 from public.research_device_sync_challenges c
    where c.id=v_issue.challenge_id
      and c.nonce_sha256=extensions.digest(v_issue.nonce,'sha256')
      and c.payload_sha256=extensions.digest(v_payload_one,'sha256')
      and c.consumed_at is null
  ) then raise exception 'SYNC_RUNTIME_NONCE_HASH_OR_BINDING_FAILED'; end if;

  select * into v_result
  from public.research_accept_device_sync_batch(
    v_actor,v_issue.challenge_id,v_issue.nonce,v_payload_one
  );
  if v_result.saved_count<>1 or v_result.new_revision<>2 then
    raise exception 'SYNC_RUNTIME_FIRST_ACCEPT_FAILED';
  end if;
  if not exists (
    select 1 from public.research_responses r
    where r.interview_id=v_interview and r.question_id=v_question
      and r.answer_value='true'::jsonb
  ) then raise exception 'SYNC_RUNTIME_RESPONSE_NOT_STORED'; end if;
  if not exists (
    select 1 from public.research_device_sync_challenges c
    where c.id=v_issue.challenge_id and c.consumed_at is not null
  ) then raise exception 'SYNC_RUNTIME_CHALLENGE_NOT_CONSUMED'; end if;

  -- A consumed challenge cannot be replayed, even with the same nonce and payload.
  v_failed:=false;
  begin
    perform * from public.research_accept_device_sync_batch(
      v_actor,v_issue.challenge_id,v_issue.nonce,v_payload_one
    );
  exception when others then
    if sqlerrm='SYNC_CHALLENGE_INVALID_OR_CONSUMED' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'SYNC_RUNTIME_CONSUMED_CHALLENGE_REPLAYED'; end if;

  -- Exact retry returns the original batch and must not increment revision.
  select * into v_issue
  from public.research_issue_device_sync_challenge(
    v_actor,v_vdc,v_device,v_interview,1,v_batch_one,
    extensions.digest(v_payload_one,'sha256')
  );
  if v_issue.already_committed is not true
     or v_issue.saved_count<>1 or v_issue.new_revision<>2
     or v_issue.challenge_id is not null then
    raise exception 'SYNC_RUNTIME_EXACT_RETRY_FAILED';
  end if;
  if (select revision_number from public.research_interviews where id=v_interview)<>2 then
    raise exception 'SYNC_RUNTIME_RETRY_CHANGED_REVISION';
  end if;

  -- A different payload must not be accepted under a challenge for the first
  -- payload. Failure must roll back without consuming the challenge.
  select * into v_issue
  from public.research_issue_device_sync_challenge(
    v_actor,v_vdc,v_device,v_interview,2,v_batch_two,
    extensions.digest(v_payload_two,'sha256')
  );
  v_failed:=false;
  begin
    perform * from public.research_accept_device_sync_batch(
      v_actor,v_issue.challenge_id,v_issue.nonce,v_payload_one
    );
  exception when others then
    if sqlerrm='SYNC_PAYLOAD_DIGEST_MISMATCH' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'SYNC_RUNTIME_MUTATED_PAYLOAD_WAS_ACCEPTED'; end if;
  if not exists (
    select 1 from public.research_device_sync_challenges c
    where c.id=v_issue.challenge_id and c.consumed_at is null
  ) then raise exception 'SYNC_RUNTIME_FAILED_PAYLOAD_CONSUMED_CHALLENGE'; end if;

  -- Correct payload succeeds after the rejected mutation attempt.
  select * into v_result
  from public.research_accept_device_sync_batch(
    v_actor,v_issue.challenge_id,v_issue.nonce,v_payload_two
  );
  if v_result.saved_count<>1 or v_result.new_revision<>3 then
    raise exception 'SYNC_RUNTIME_SECOND_ACCEPT_FAILED';
  end if;

  -- Exercise ciphertext-only protected/sensitive answers through the same
  -- signed, device-bound batch path. The fixture ciphertext is synthetic.
  v_ciphertext:=decode('5231'||repeat('00',12)||repeat('11',32),'hex');
  v_ciphertext_base64:=encode(v_ciphertext,'base64');
  v_encrypted_payload:=convert_to(jsonb_build_array(
    jsonb_build_object(
      'question_id',v_protected_question::text,'answer_status','answered',
      'ciphertext_base64',v_ciphertext_base64,'key_version','1',
      'sensitive_consent_confirmed',false,'consent_purpose',null,'consent_scope',null
    ),
    jsonb_build_object(
      'question_id',v_sensitive_question::text,'answer_status','answered',
      'ciphertext_base64',v_ciphertext_base64,'key_version','1',
      'sensitive_consent_confirmed',true,
      'consent_purpose','Synthetic approved research purpose',
      'consent_scope','Restricted synthetic research team'
    ),
    jsonb_build_object(
      'question_id',v_unanswered_sensitive_question::text,
      'answer_status','prefer_not_to_answer'
    )
  )::text,'UTF8');
  v_bad_consent_payload:=convert_to(jsonb_build_array(
    jsonb_build_object(
      'question_id',v_sensitive_question::text,'answer_status','answered',
      'ciphertext_base64',v_ciphertext_base64,'key_version','1',
      'sensitive_consent_confirmed',false,'consent_purpose',null,'consent_scope',null
    )
  )::text,'UTF8');

  select * into v_encrypted_issue
  from public.research_issue_device_sync_challenge(
    v_actor,v_vdc,v_device,v_interview,3,v_batch_bad_consent,
    extensions.digest(v_bad_consent_payload,'sha256')
  );
  v_failed:=false;
  begin
    perform * from public.research_accept_device_sync_batch(
      v_actor,v_encrypted_issue.challenge_id,v_encrypted_issue.nonce,v_bad_consent_payload
    );
  exception when others then
    if sqlerrm='SPECIFIC_SENSITIVE_DATA_CONSENT_REQUIRED' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'SYNC_RUNTIME_SENSITIVE_CONSENT_BYPASS'; end if;
  if exists (
    select 1 from public.research_sensitive_responses
    where interview_id=v_interview and question_id=v_sensitive_question
  ) or (select revision_number from public.research_interviews where id=v_interview)<>3 then
    raise exception 'SYNC_RUNTIME_BAD_SENSITIVE_CONSENT_PARTIALLY_COMMITTED';
  end if;

  select * into v_encrypted_issue
  from public.research_issue_device_sync_challenge(
    v_actor,v_vdc,v_device,v_interview,3,v_batch_encrypted,
    extensions.digest(v_encrypted_payload,'sha256')
  );
  select * into v_encrypted_result
  from public.research_accept_device_sync_batch(
    v_actor,v_encrypted_issue.challenge_id,v_encrypted_issue.nonce,v_encrypted_payload
  );
  if v_encrypted_result.saved_count<>3 or v_encrypted_result.new_revision<>4 then
    raise exception 'SYNC_RUNTIME_ENCRYPTED_BATCH_ACCEPT_FAILED';
  end if;
  if (select count(*) from public.research_sensitive_responses
      where interview_id=v_interview
       and question_id in (v_protected_question,v_sensitive_question))<>2 then
    raise exception 'SYNC_RUNTIME_ENCRYPTED_RESPONSES_NOT_STORED';
  end if;
  if exists (
    select 1 from public.research_responses
    where interview_id=v_interview
     and question_id in (v_protected_question,v_sensitive_question)
  ) then raise exception 'SYNC_RUNTIME_ENCRYPTED_PLAINTEXT_ROW_CREATED'; end if;
  if not exists (
    select 1 from public.research_sensitive_responses
    where interview_id=v_interview and question_id=v_protected_question
     and key_version='1' and consent_confirmed=false
     and consent_purpose is null and consent_scope is null
     and substring(ciphertext from 1 for 2)=decode('5231','hex')
  ) then raise exception 'SYNC_RUNTIME_PROTECTED_CIPHERTEXT_OR_METADATA_INVALID'; end if;
  if not exists (
    select 1 from public.research_sensitive_responses
    where interview_id=v_interview and question_id=v_sensitive_question
     and key_version='1' and consent_confirmed=true
     and consent_purpose='Synthetic approved research purpose'
     and consent_scope='Restricted synthetic research team'
  ) then raise exception 'SYNC_RUNTIME_SENSITIVE_CONSENT_NOT_STORED'; end if;
  if not exists (
    select 1 from public.research_responses
    where interview_id=v_interview and question_id=v_unanswered_sensitive_question
     and answer_status='prefer_not_to_answer' and answer_value is null
  ) then raise exception 'SYNC_RUNTIME_UNANSWERED_SENSITIVE_STATUS_NOT_STORED'; end if;

  -- Expired challenges must not be accepted.
  select * into v_issue
  from public.research_issue_device_sync_challenge(
    v_actor,v_vdc,v_device,v_interview,4,v_batch_three,
    extensions.digest(v_payload_one,'sha256')
  );
  update public.research_device_sync_challenges
  set expires_at=now()-interval '1 second'
  where id=v_issue.challenge_id;
  v_failed:=false;
  begin
    perform * from public.research_accept_device_sync_batch(
      v_actor,v_issue.challenge_id,v_issue.nonce,v_payload_one
    );
  exception when others then
    if sqlerrm='SYNC_CHALLENGE_EXPIRED' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'SYNC_RUNTIME_EXPIRED_CHALLENGE_ACCEPTED'; end if;

  -- Current permission is checked again at acceptance, not only when the
  -- challenge was issued. Restore it after confirming the denial.
  select * into v_issue
  from public.research_issue_device_sync_challenge(
    v_actor,v_vdc,v_device,v_interview,4,v_batch_four,
    extensions.digest(v_payload_one,'sha256')
  );
  delete from public.role_permissions
  where role_id=v_role and permission_id='a0000000-0000-4000-8000-000000000010';
  v_failed:=false;
  begin
    perform * from public.research_accept_device_sync_batch(
      v_actor,v_issue.challenge_id,v_issue.nonce,v_payload_one
    );
  exception when others then
    if sqlerrm='ACTIVE_RESEARCH_PERMISSION_REQUIRED' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'SYNC_RUNTIME_PERMISSION_REMOVAL_NOT_ENFORCED'; end if;
  insert into public.role_permissions(role_id,permission_id)
  values (v_role,'a0000000-0000-4000-8000-000000000010')
  on conflict do nothing;

  -- The per-device challenge issuance cap is 10 within 10 minutes.
  -- Seven challenges already exist; issue three more, then verify the eleventh
  -- is refused. The last issued challenge is retained for revocation testing.
  for v_i in 1..3 loop
    select * into v_issue
    from public.research_issue_device_sync_challenge(
      v_actor,v_vdc,v_device,v_interview,4,gen_random_uuid(),
      extensions.digest(v_payload_one,'sha256')
    );
    if v_issue.challenge_id is null then
      raise exception 'SYNC_RUNTIME_RATE_LIMIT_FIXTURE_CHALLENGE_MISSING';
    end if;
  end loop;
  v_failed:=false;
  begin
    perform * from public.research_issue_device_sync_challenge(
      v_actor,v_vdc,v_device,v_interview,4,v_batch_five,
      extensions.digest(v_payload_one,'sha256')
    );
  exception when others then
    if sqlerrm='SYNC_CHALLENGE_RATE_LIMITED' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'SYNC_RUNTIME_CHALLENGE_RATE_LIMIT_NOT_ENFORCED'; end if;

  -- Device revocation after challenge issuance must block the acceptance.
  update public.research_device_registrations
  set status='revoked',revoked_by=v_actor,revoked_at=now(),
      revocation_reason='Synthetic runtime revocation test'
  where id=v_device;
  v_failed:=false;
  begin
    perform * from public.research_accept_device_sync_batch(
      v_actor,v_issue.challenge_id,v_issue.nonce,v_payload_one
    );
  exception when others then
    if sqlerrm='ACTIVE_APPROVED_DEVICE_REQUIRED' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'SYNC_RUNTIME_REVOKED_DEVICE_ACCEPTED'; end if;

  if (select revision_number from public.research_interviews where id=v_interview)<>4 then
    raise exception 'SYNC_RUNTIME_FAILED_CASE_CHANGED_REVISION';
  end if;
  if not exists (
    select 1 from public.research_device_events
    where device_registration_id=v_device
      and event_type='sync_challenge_issued'
  ) then raise exception 'SYNC_RUNTIME_CHALLENGE_AUDIT_MISSING'; end if;
  if not exists (
    select 1 from public.research_device_events
    where device_registration_id=v_device
      and event_type='sync_batch_accepted'
  ) then raise exception 'SYNC_RUNTIME_ACCEPT_AUDIT_MISSING'; end if;
  if not exists (
    select 1 from public.research_device_events
    where device_registration_id=v_device
      and event_type='sync_batch_retry'
  ) then raise exception 'SYNC_RUNTIME_RETRY_AUDIT_MISSING'; end if;
  if (select count(*) from public.research_device_events
      where device_registration_id=v_device and event_type='operation_denied'
        and reason_code='invalid_signature')<>5 then
    raise exception 'SYNC_RUNTIME_FAILED_PROOF_AUDIT_MISSING';
  end if;
end;
$seed$;

rollback;
