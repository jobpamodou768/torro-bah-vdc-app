-- Synthetic runtime test for the device enrolment lifecycle.
-- This tests database binding and RPC boundaries, not Edge ECDSA verification.
begin;

select set_config('request.jwt.claim.role','service_role',true);

do $test$
declare
 v_vdc uuid:='20000000-0000-4000-8000-000000000002';
 v_user uuid:='10000000-0000-4000-8000-000000000001';
 v_role uuid:='b0000000-0000-4000-8000-000000000001';
 v_sg uuid:='1a000000-0000-4000-8000-000000000010';
 v_chair uuid:='12000000-0000-4000-8000-000000000012';
 v_study uuid:='e2000000-0000-4000-8000-000000000001';
 v_auth uuid:='e2000000-0000-4000-8000-000000000002';
 v_instrument uuid:='e2000000-0000-4000-8000-000000000004';
 v_instrument_digest text;
 v_question_schema jsonb:='[{"id":"question_1","type":"boolean","label":"Synthetic question","required":false,"storage_classification":"aggregate_safe","direct_identifier":false}]'::jsonb;
 v_assignment uuid:='e2000000-0000-4000-8000-000000000003';
 v_nonce bytea:=decode(repeat('ab',32),'hex');
 v_signing_fp text:=repeat('a',64);
 v_agreement_fp text:=repeat('b',64);
 v_device uuid;
 v_challenge uuid;
 v_device_two uuid;
 v_challenge_two uuid;
 v_result uuid;
 v_rotation_key_id uuid;
 v_rotation_challenge uuid;
 v_rotation_version integer;
 v_rotation_nonce bytea:=decode(repeat('ef',32),'hex');
 v_rotation_nonce_sha bytea;
 v_consent uuid;
 v_interview uuid;
 v_sync_challenge uuid;
 v_sync_challenge_two uuid;
 v_sync_challenge_three uuid;
 v_sync_challenge_four uuid;
 v_sync_challenge_five uuid;
 v_sync_batch uuid:='e2000000-0000-4000-8000-000000000099';
 v_sync_batch_two uuid:='e2000000-0000-4000-8000-000000000100';
 v_sync_batch_three uuid:='e2000000-0000-4000-8000-000000000101';
 v_sync_batch_four uuid:='e2000000-0000-4000-8000-000000000102';
 v_sync_batch_five uuid:='e2000000-0000-4000-8000-000000000103';
 v_sync_nonce bytea:=decode(repeat('34',32),'hex');
 v_sync_nonce_two bytea:=decode(repeat('56',32),'hex');
 v_sync_nonce_three bytea:=decode(repeat('78',32),'hex');
 v_sync_nonce_four bytea:=decode(repeat('9a',32),'hex');
 v_sync_nonce_five bytea:=decode(repeat('bc',32),'hex');
 v_sync_answers jsonb:='[{"question_id":"question_1","answer_status":"answered","answer_value":true}]'::jsonb;
 v_sync_payload bytea:=convert_to('[{"answer_status":"answered","answer_value":true,"question_id":"question_1"}]','UTF8');
 v_sync_digest bytea;
 v_sync_receipt jsonb;
 v_failed boolean;
begin
 insert into public.role_permissions(role_id,permission_id)
 select v_role,p.id from public.permissions p
 where p.permission_code='collect_research'
 on conflict do nothing;

 insert into public.research_studies(
  id,vdc_id,study_code,title,purpose,status,created_by
 ) values(
  v_study,v_vdc,'DEVICE-ENROLMENT-RUNTIME','Synthetic device enrolment runtime',
  'Validate gateway-only device enrolment and independent approval using synthetic data.',
  'approved',v_user
 );

 v_instrument_digest:=public.research_instrument_content_digest(
  'DEVICE-INSTRUMENT','1','Synthetic device instrument',
  'Synthetic approved instrument for device lifecycle runtime test.',v_question_schema
 );
 insert into public.research_instruments(
  id,vdc_id,study_id,instrument_code,instrument_version,title,purpose,
  question_schema,status,created_by,approved_by,approved_at,content_digest
 ) values(
  v_instrument,v_vdc,v_study,'DEVICE-INSTRUMENT','1','Synthetic device instrument',
  'Synthetic approved instrument for device lifecycle runtime test.',
  v_question_schema,'approved',v_user,v_chair,now(),v_instrument_digest
 );

 insert into public.research_fieldwork_authorizations(
  id,vdc_id,study_id,instrument_id,instrument_version,instrument_digest,
  request_no,fieldwork_start,fieldwork_end,safeguards,
  status,requested_by,decided_by,decided_at
 ) values(
  v_auth,v_vdc,v_study,v_instrument,'1',v_instrument_digest,
  'DEVICE-ENROLMENT-RUNTIME',current_date,current_date+7,
  '{"ethics_clearance_ref":"SYNTH-ETHICS","consent_protocol_ref":"SYNTH-CONSENT"}'::jsonb,
  'authorized',v_sg,v_chair,now()
 );

 insert into public.research_enumerator_assignments(
  id,vdc_id,study_id,fieldwork_authorization_id,enumerator_user_id,assigned_by,
  assignment_start,assignment_end,training_evidence_ref,safeguarding_check_ref,status
 ) values(
  v_assignment,v_vdc,v_study,v_auth,v_user,v_sg,
  current_date,current_date+7,'SYNTH-TRAINING','SYNTH-SAFEGUARDING','active'
 );

 perform set_config('request.jwt.claim.role','service_role',true);
 select device_id,challenge_id into v_device,v_challenge
 from public.research_start_device_enrolment(
  v_user,v_vdc,v_study,v_auth,v_assignment,'Synthetic test device','pwa',
  '{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}'::jsonb,
  v_agreement_fp,
  '{"kty":"EC","crv":"P-256","x":"CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC","y":"DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD"}'::jsonb,
  v_signing_fp,v_nonce,now()+interval '4 minutes'
 );
 if v_device is null or v_challenge is null then
  raise exception 'DEVICE_ENROLMENT_RUNTIME_START_FAILED';
 end if;
 if not exists(
  select 1 from public.research_device_enrolment_challenges c
  where c.id=v_challenge and c.device_registration_id=v_device
   and c.nonce_sha256=extensions.digest(v_nonce,'sha256')
   and c.consumed_at is null
 ) then raise exception 'DEVICE_ENROLMENT_RUNTIME_CHALLENGE_BINDING_FAILED'; end if;

 -- A wrong nonce must not consume the challenge or advance device status.
 v_failed:=false;
 begin
  perform public.research_complete_device_enrolment_proof(
   v_challenge,v_user,decode(repeat('cd',32),'hex'),
   v_signing_fp,v_agreement_fp,repeat('c',64)
  );
 exception when others then
  if sqlerrm='DEVICE_ENROLMENT_CHALLENGE_INVALID' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed then raise exception 'DEVICE_ENROLMENT_RUNTIME_WRONG_NONCE_ACCEPTED'; end if;
 if (select status from public.research_device_registrations where id=v_device)<>'pending_proof'
  or (select consumed_at from public.research_device_enrolment_challenges where id=v_challenge) is not null then
  raise exception 'DEVICE_ENROLMENT_RUNTIME_FAILED_PROOF_MUTATED_STATE';
 end if;

 -- The database completion RPC trusts only the service-role gateway boundary;
 -- cryptographic signature validity is independently tested by Node WebCrypto.
 v_result:=public.research_complete_device_enrolment_proof(
  v_challenge,v_user,extensions.digest(v_nonce,'sha256'),
  v_signing_fp,v_agreement_fp,repeat('c',64)
 );
 if v_result<>v_device
  or (select status from public.research_device_registrations where id=v_device)<>'pending_approval'
  or (select consumed_at from public.research_device_enrolment_challenges where id=v_challenge) is null then
  raise exception 'DEVICE_ENROLMENT_RUNTIME_PROOF_COMPLETION_FAILED';
 end if;

 -- Challenge replay is rejected after one successful completion.
 v_failed:=false;
 begin
  perform public.research_complete_device_enrolment_proof(
   v_challenge,v_user,extensions.digest(v_nonce,'sha256'),
   v_signing_fp,v_agreement_fp,repeat('c',64)
  );
 exception when others then
  if sqlerrm='DEVICE_ENROLMENT_CHALLENGE_INVALID' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed then raise exception 'DEVICE_ENROLMENT_RUNTIME_CHALLENGE_REPLAYED'; end if;

 -- Independent Secretary General approval is required; the device user cannot
 -- approve their own device, and the audit history records the separate actor.
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_result:=public.research_decide_device_registration(v_vdc,v_device,'approve','Synthetic approval');
 if v_result<>v_device
  or (select status from public.research_device_registrations where id=v_device)<>'active'
  or (select approved_by from public.research_device_registrations where id=v_device)<>v_sg then
  raise exception 'DEVICE_ENROLMENT_RUNTIME_INDEPENDENT_APPROVAL_FAILED';
 end if;

 -- Stage a successor key version, prove possession, and require independent approval.
 -- The approved successor must NOT become active before client-side queue migration exists.
 perform set_config('request.jwt.claim.role','service_role',true);
 select key_version_id,key_version,challenge_id
 into v_rotation_key_id,v_rotation_version,v_rotation_challenge
 from public.research_stage_device_key_rotation(
  v_user,v_device,1,
  '{"kty":"EC","crv":"P-256","x":"KKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKKK","y":"LLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLLL"}'::jsonb,
  repeat('1',64),
  '{"kty":"EC","crv":"P-256","x":"MMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMMM","y":"NNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNNN"}'::jsonb,
  repeat('2',64),v_rotation_nonce,now()+interval '4 minutes'
 );
 if v_rotation_key_id is null or v_rotation_challenge is null or v_rotation_version<>2
  or (select key_version from public.research_device_registrations where id=v_device)<>1
  or (select status from public.research_device_key_versions where id=v_rotation_key_id)<>'pending_proof' then
  raise exception 'DEVICE_KEY_ROTATION_STAGE_FAILED';
 end if;
 v_rotation_nonce_sha:=extensions.digest(v_rotation_nonce,'sha256');
 v_failed:=false;
 begin
  perform public.research_complete_device_key_rotation_proof(
   v_user,v_rotation_challenge,decode(repeat('aa',32),'hex'),
   repeat('1',64),repeat('2',64),repeat('3',64)
  );
 exception when others then
  if sqlerrm='DEVICE_KEY_ROTATION_CHALLENGE_INVALID' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed
  or (select consumed_at from public.research_device_key_rotation_challenges where id=v_rotation_challenge) is not null
  or (select status from public.research_device_key_versions where id=v_rotation_key_id)<>'pending_proof' then
  raise exception 'DEVICE_KEY_ROTATION_WRONG_PROOF_MUTATED_STATE';
 end if;
 v_result:=public.research_complete_device_key_rotation_proof(
  v_user,v_rotation_challenge,v_rotation_nonce_sha,
  repeat('1',64),repeat('2',64),repeat('3',64)
 );
 if v_result<>v_rotation_key_id
  or (select status from public.research_device_key_versions where id=v_rotation_key_id)<>'pending_approval'
  or (select consumed_at from public.research_device_key_rotation_challenges where id=v_rotation_challenge) is null then
  raise exception 'DEVICE_KEY_ROTATION_PROOF_COMPLETION_FAILED';
 end if;

 -- The device owner cannot approve their own successor key.
 insert into public.role_permissions(role_id,permission_id)
 select v_role,p.id from public.permissions p
 where p.permission_code='manage_research_devices' on conflict do nothing;
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claim.sub',v_user::text,true);
 v_failed:=false;
 begin
  perform public.research_decide_device_key_rotation(v_vdc,v_device,v_rotation_version,'approve','Owner self-approval attempt');
 exception when others then
  if sqlerrm='DEVICE_SELF_APPROVAL_NOT_ALLOWED' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed then raise exception 'DEVICE_KEY_ROTATION_SELF_APPROVAL_ALLOWED'; end if;

 -- An independent authorised manager may approve, but activation remains deferred.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_result:=public.research_decide_device_key_rotation(
  v_vdc,v_device,v_rotation_version,'approve','Synthetic independent approval'
 );
 if v_result<>v_rotation_key_id
  or (select status from public.research_device_key_versions where id=v_rotation_key_id)<>'approved'
  or (select approved_by from public.research_device_key_versions where id=v_rotation_key_id)<>v_sg
  or (select key_version from public.research_device_registrations where id=v_device)<>1
  or (select count(*) from public.research_device_key_versions
   where device_registration_id=v_device and status='active')<>1 then
  raise exception 'DEVICE_KEY_ROTATION_APPROVAL_OR_NONACTIVATION_FAILED';
 end if;

 -- A second transition cannot be staged while the approved successor awaits
 -- local migration and activation.
 perform set_config('request.jwt.claim.role','service_role',true);
 v_failed:=false;
 begin
  perform * from public.research_stage_device_key_rotation(
   v_user,v_device,1,
   '{"kty":"EC","crv":"P-256","x":"OOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOOO","y":"PPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPPP"}'::jsonb,
   repeat('4',64),
   '{"kty":"EC","crv":"P-256","x":"QQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQQ","y":"RRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRRR"}'::jsonb,
   repeat('5',64),decode(repeat('23',32),'hex'),now()+interval '4 minutes'
  );
 exception when others then
  if sqlerrm='DEVICE_KEY_ROTATION_ALREADY_PENDING' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed or (select count(*) from public.research_device_key_versions
  where device_registration_id=v_device)<>2 then
  raise exception 'DEVICE_KEY_ROTATION_DUPLICATE_TRANSITION_ALLOWED';
 end if;

 -- Exercise the signed-sync database transaction with synthetic-only data.
 -- The Edge HTTP suite separately verifies the P-256 signature boundary.
 perform set_config('request.jwt.claim.role','service_role',true);
 v_sync_digest:=extensions.digest(v_sync_payload,'sha256');
 insert into public.research_participant_consents(
  id,vdc_id,study_id,fieldwork_authorization_id,instrument_id,instrument_version,
  instrument_digest,participant_ref,consent_protocol_ref,consent_version,
  consent_decision,consent_method,recorded_by
 ) values(
  'e2000000-0000-4000-8000-000000000098',v_vdc,v_study,v_auth,v_instrument,'1',
  v_instrument_digest,'SYNTH-PARTICIPANT-01','SYNTH-CONSENT','1',
  'agreed','written',v_user
 ) returning id into v_consent;
 insert into public.research_interviews(
  id,vdc_id,study_id,fieldwork_authorization_id,instrument_id,instrument_version,
  instrument_digest,assignment_id,enumerator_user_id,device_registration_id,
  consent_id,participant_ref,client_interview_id,revision_number,status,created_by
 ) values(
  'e2000000-0000-4000-8000-000000000097',v_vdc,v_study,v_auth,v_instrument,'1',
  v_instrument_digest,v_assignment,v_user,v_device,v_consent,'SYNTH-PARTICIPANT-01',
  'e2000000-0000-4000-8000-000000000096',1,'draft',v_user
 ) returning id into v_interview;
 -- A registration pointer cannot select an approved-but-not-active successor.
 -- The sync challenge trigger must require a matching active registry row.
 perform set_config('request.jwt.claim.role','service_role',true);
 update public.research_device_registrations set key_version=v_rotation_version where id=v_device;
 v_failed:=false;
 begin
  perform * from public.research_issue_device_sync_challenge(
   v_user,v_vdc,v_device,v_interview,1,v_sync_batch,v_sync_digest,
   v_sync_nonce,now()+interval '90 seconds'
  );
 exception when others then
  if sqlerrm='ACTIVE_DEVICE_KEY_VERSION_REQUIRED' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed
  or exists(select 1 from public.research_device_sync_challenges
   where device_registration_id=v_device and batch_id=v_sync_batch) then
  raise exception 'DEVICE_SYNC_ACCEPTED_UNAPPROVED_KEY_VERSION_POINTER';
 end if;
 update public.research_device_registrations set key_version=1 where id=v_device;

 select challenge_id into v_sync_challenge
 from public.research_issue_device_sync_challenge(
  v_user,v_vdc,v_device,v_interview,1,v_sync_batch,v_sync_digest,
  v_sync_nonce,now()+interval '90 seconds'
 );
 v_sync_receipt:=public.research_accept_device_sync_batch(
  v_user,v_sync_challenge,extensions.digest(v_sync_nonce,'sha256'),
  v_sync_digest,v_sync_answers
 );
 if v_sync_receipt->>'status'<>'accepted'
  or (v_sync_receipt->>'saved_count')::integer<>1
  or (v_sync_receipt->>'new_revision')::integer<>2
  or (select revision_number from public.research_interviews where id=v_interview)<>2
  or not exists(select 1 from public.research_responses
   where interview_id=v_interview and question_id='question_1'
    and answer_status='answered' and answer_value='true'::jsonb and last_revision=2)
  or not exists(select 1 from public.research_device_sync_batches
   where device_registration_id=v_device and batch_id=v_sync_batch) then
  raise exception 'DEVICE_SYNC_RUNTIME_BATCH_NOT_ATOMICALLY_ACCEPTED';
 end if;
 v_sync_receipt:=public.research_accept_device_sync_batch(
  v_user,v_sync_challenge,extensions.digest(v_sync_nonce,'sha256'),
  v_sync_digest,v_sync_answers
 );
 if v_sync_receipt->>'idempotent_retry'<>'true' then
  raise exception 'DEVICE_SYNC_RUNTIME_EXACT_RETRY_NOT_IDEMPOTENT';
 end if;

 -- A changed payload digest cannot consume the original challenge. The exact
 -- original payload remains acceptable only while current authorization holds.
 v_failed:=false;
 begin
  perform public.research_accept_device_sync_batch(
   v_user,v_sync_challenge,extensions.digest(v_sync_nonce,'sha256'),
   extensions.digest(convert_to('[{"answer_status":"answered","answer_value":false,"question_id":"question_1"}]','UTF8'),'sha256'),
   v_sync_answers
  );
 exception when others then
  if sqlerrm='SYNC_BATCH_ID_PAYLOAD_CONFLICT' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed
  or (select consumed_at from public.research_device_sync_challenges where id=v_sync_challenge) is null
  or (select revision_number from public.research_interviews where id=v_interview)<>2 then
  raise exception 'DEVICE_SYNC_RUNTIME_MUTATED_PAYLOAD_NOT_REJECTED';
 end if;

 -- Removing collection permission after challenge issuance must block the
 -- acceptance transaction itself, even if the Edge permission check was stale.
 select challenge_id into v_sync_challenge_two
 from public.research_issue_device_sync_challenge(
  v_user,v_vdc,v_device,v_interview,2,v_sync_batch_two,v_sync_digest,
  v_sync_nonce_two,now()+interval '90 seconds'
 );
 delete from public.role_permissions rp using public.permissions p
 where rp.role_id=v_role and rp.permission_id=p.id
  and p.permission_code='collect_research';
 v_failed:=false;
 begin
  perform public.research_accept_device_sync_batch(
   v_user,v_sync_challenge_two,extensions.digest(v_sync_nonce_two,'sha256'),
   v_sync_digest,v_sync_answers
  );
 exception when others then
  if sqlerrm='ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed
  or (select consumed_at from public.research_device_sync_challenges where id=v_sync_challenge_two) is not null
  or (select revision_number from public.research_interviews where id=v_interview)<>2 then
  raise exception 'DEVICE_SYNC_RUNTIME_PERMISSION_REVOCATION_NOT_ENFORCED';
 end if;
 insert into public.role_permissions(role_id,permission_id)
 select v_role,p.id from public.permissions p
 where p.permission_code='collect_research'
 on conflict do nothing;

 -- Assignment revocation after challenge issuance must block database commit.
 perform set_config('request.jwt.claim.role','service_role',true);
 select challenge_id into v_sync_challenge_four
 from public.research_issue_device_sync_challenge(
  v_user,v_vdc,v_device,v_interview,2,v_sync_batch_four,v_sync_digest,
  v_sync_nonce_four,now()+interval '90 seconds'
 );
 update public.research_enumerator_assignments set status='revoked' where id=v_assignment;
 v_failed:=false;
 begin
  perform public.research_accept_device_sync_batch(
   v_user,v_sync_challenge_four,extensions.digest(v_sync_nonce_four,'sha256'),
   v_sync_digest,v_sync_answers
  );
 exception when others then
  if sqlerrm='ACTIVE_APPROVED_ENUMERATOR_ASSIGNMENT_REQUIRED' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed
  or (select consumed_at from public.research_device_sync_challenges where id=v_sync_challenge_four) is not null
  or (select revision_number from public.research_interviews where id=v_interview)<>2 then
  raise exception 'DEVICE_SYNC_RUNTIME_REVOKED_ASSIGNMENT_ACCEPTED';
 end if;
 update public.research_enumerator_assignments set status='active' where id=v_assignment;

 -- Consent withdrawal after challenge issuance must block database commit.
 select challenge_id into v_sync_challenge_five
 from public.research_issue_device_sync_challenge(
  v_user,v_vdc,v_device,v_interview,2,v_sync_batch_five,v_sync_digest,
  v_sync_nonce_five,now()+interval '90 seconds'
 );
 -- Also issue the device-revocation challenge before the one-way consent
 -- withdrawal, so each independent rejection path can be tested.
 select challenge_id into v_sync_challenge_three
 from public.research_issue_device_sync_challenge(
  v_user,v_vdc,v_device,v_interview,2,v_sync_batch_three,v_sync_digest,
  v_sync_nonce_three,now()+interval '90 seconds'
 );
 update public.research_participant_consents
 set withdrawn_at=now(),withdrawal_scope='future_collection_only',withdrawal_channel='participant'
 where id=v_consent;
 v_failed:=false;
 begin
  perform public.research_accept_device_sync_batch(
   v_user,v_sync_challenge_five,extensions.digest(v_sync_nonce_five,'sha256'),
   v_sync_digest,v_sync_answers
  );
 exception when others then
  if sqlerrm='ACTIVE_AGREED_PARTICIPANT_CONSENT_REQUIRED' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed
  or (select consumed_at from public.research_device_sync_challenges where id=v_sync_challenge_five) is not null
  or (select revision_number from public.research_interviews where id=v_interview)<>2 then
  raise exception 'DEVICE_SYNC_RUNTIME_WITHDRAWN_CONSENT_ACCEPTED';
 end if;
 -- Consent withdrawal is intentionally one-way; keep the synthetic record withdrawn.

 -- The database transaction must reject a device revoked after challenge issuance.
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_result:=public.research_decide_device_registration(v_vdc,v_device,'revoke','Synthetic revocation');
 if v_result<>v_device
  or (select status from public.research_device_registrations where id=v_device)<>'revoked'
  or (select revoked_by from public.research_device_registrations where id=v_device)<>v_sg
  or (select status from public.research_device_key_versions
   where device_registration_id=v_device and key_version=1)<>'retired'
  or (select status from public.research_device_key_versions
   where id=v_rotation_key_id)<>'aborted' then
  raise exception 'DEVICE_ENROLMENT_RUNTIME_REVOCATION_FAILED';
 end if;

 perform set_config('request.jwt.claim.role','service_role',true);
 v_failed:=false;
 begin
  perform public.research_accept_device_sync_batch(
   v_user,v_sync_challenge_three,extensions.digest(v_sync_nonce_three,'sha256'),
   v_sync_digest,v_sync_answers
  );
 exception when others then
  if sqlerrm='ACTIVE_APPROVED_DEVICE_REQUIRED' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed
  or (select consumed_at from public.research_device_sync_challenges where id=v_sync_challenge_three) is not null
  or (select revision_number from public.research_interviews where id=v_interview)<>2
  or exists(select 1 from public.research_device_sync_batches where batch_id=v_sync_batch_three) then
  raise exception 'DEVICE_SYNC_RUNTIME_REVOKED_DEVICE_ACCEPTED';
 end if;

 if (select count(*) from public.research_device_events
  where device_registration_id=v_device
   and event_type in ('registration_requested','proof_verified','approval_granted','device_revoked'))<>4 then
  raise exception 'DEVICE_ENROLMENT_RUNTIME_AUDIT_CHAIN_INCOMPLETE';
 end if;

 -- Expired proof challenges cannot advance a device to pending approval.
 perform set_config('request.jwt.claim.role','service_role',true);
 select device_id,challenge_id into v_device_two,v_challenge_two
 from public.research_start_device_enrolment(
  v_user,v_vdc,v_study,v_auth,v_assignment,'Synthetic expired challenge device','pwa',
  '{"kty":"EC","crv":"P-256","x":"EEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEE","y":"FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF"}'::jsonb,
  repeat('d',64),
  '{"kty":"EC","crv":"P-256","x":"GGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGGG","y":"HHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHHH"}'::jsonb,
  repeat('e',64),decode(repeat('ef',32),'hex'),now()+interval '4 minutes'
 );
 update public.research_device_enrolment_challenges
 set created_at=now()-interval '10 minutes',
     expires_at=now()-interval '1 second'
 where id=v_challenge_two;
 v_failed:=false;
 begin
  perform public.research_complete_device_enrolment_proof(
   v_challenge_two,v_user,extensions.digest(decode(repeat('ef',32),'hex'),'sha256'),
   repeat('e',64),repeat('d',64),repeat('c',64)
  );
 exception when others then
  if sqlerrm='DEVICE_ENROLMENT_CHALLENGE_INVALID' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed
  or (select status from public.research_device_registrations where id=v_device_two)<>'pending_proof'
  or (select consumed_at from public.research_device_enrolment_challenges where id=v_challenge_two) is not null then
  raise exception 'DEVICE_ENROLMENT_EXPIRED_CHALLENGE_ACCEPTED';
 end if;

 -- A retired instrument invalidates future device enrolment for its fieldwork
 -- authorisation; it cannot be silently replaced by a different client schema.
 perform set_config('request.jwt.claim.role','service_role',true);
 update public.research_instruments set status='retired' where id=v_instrument;
 v_failed:=false;
 begin
  perform * from public.research_start_device_enrolment(
   v_user,v_vdc,v_study,v_auth,v_assignment,'Synthetic retired instrument device','pwa',
   '{"kty":"EC","crv":"P-256","x":"EEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEEE","y":"FFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFF"}'::jsonb,
   repeat('f',64),
   '{"kty":"EC","crv":"P-256","x":"IIIIIIIIIIIIIIIIIIIIIIIIIIIIIIIIIIIIIIIIIII","y":"JJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJJ"}'::jsonb,
   repeat('7',64),decode(repeat('12',32),'hex'),now()+interval '4 minutes'
  );
 exception when others then
  if sqlerrm='ACTIVE_APPROVED_FIELDWORK_ASSIGNMENT_REQUIRED' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed then raise exception 'DEVICE_ENROLMENT_RETIRED_INSTRUMENT_ALLOWED'; end if;
end;
$test$;

rollback;
