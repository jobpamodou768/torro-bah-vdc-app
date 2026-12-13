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

 -- Synthetic VDC-approved device manager assignment for this test only.
 -- Production role_permissions remain unchanged until the VDC approves them.
 insert into public.role_permissions(role_id,permission_id)
 select 'b0000000-0000-4000-8000-000000000011',p.id
 from public.permissions p
 where p.permission_code='manage_research_devices'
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

 -- Revocation must retire the active key and abort any approved successor.
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_result:=public.research_decide_device_registration(
  v_vdc,v_device,'revoke','Synthetic key lifecycle revocation'
 );
 if v_result<>v_device
  or (select status from public.research_device_registrations where id=v_device)<>'revoked'
  or (select status from public.research_device_key_versions
   where device_registration_id=v_device and key_version=1)<>'retired'
  or (select status from public.research_device_key_versions
   where id=v_rotation_key_id)<>'aborted'
  or (select count(*) from public.research_device_key_versions
   where device_registration_id=v_device and status='active')<>0 then
  raise exception 'DEVICE_REVOCATION_DID_NOT_RETIRE_OR_ABORT_KEYS';
 end if;

 -- A revoked registration cannot stage or activate a successor key.
 perform set_config('request.jwt.claim.role','service_role',true);
 v_failed:=false;
 begin
  perform * from public.research_stage_device_key_rotation(
   v_user,v_device,1,
   '{"kty":"EC","crv":"P-256","x":"SSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSSS","y":"TTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTTT"}'::jsonb,
   repeat('6',64),
   '{"kty":"EC","crv":"P-256","x":"UUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUUU","y":"VVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVVV"}'::jsonb,
   repeat('7',64),decode(repeat('45',32),'hex'),now()+interval '4 minutes'
  );
 exception when others then
  if sqlerrm='ACTIVE_DEVICE_KEY_VERSION_REQUIRED' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed then raise exception 'REVOKED_DEVICE_STAGED_NEW_KEY'; end if;

 v_failed:=false;
 begin
  perform * from public.research_activate_device_key_rotation(
   v_user,v_device,1,2,repeat('a',64),0,repeat('b',64)
  );
 exception when others then
  if sqlerrm='ACTIVE_DEVICE_KEY_VERSION_REQUIRED' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed then raise exception 'REVOKED_DEVICE_ACTIVATED_SUCCESSOR_KEY'; end if;

 -- Even a device manager cannot approve a revoked registration back to active.
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_failed:=false;
 begin
  perform public.research_decide_device_registration(
   v_vdc,v_device,'approve','Attempt to restore revoked device'
  );
 exception when others then
  if sqlerrm='VERIFIED_DEVICE_PROOF_REQUIRED_BEFORE_APPROVAL' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed or (select status from public.research_device_registrations
  where id=v_device)<>'revoked' then
  raise exception 'REVOKED_DEVICE_REGISTRATION_REACTIVATED';
 end if;

end;
$test$;

rollback;
