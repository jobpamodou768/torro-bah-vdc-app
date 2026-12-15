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
 v_device_manager uuid:='1a000000-0000-4000-8000-000000000014';
 v_manager_member uuid:='c0000000-0000-4000-8000-000000000014';
 v_manager_role uuid:='b0000000-0000-4000-8000-000000000014';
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
 -- Create a separate synthetic device-manager identity and role. This deliberately
 -- avoids granting device-management permission to the Secretary General role.
 insert into public.roles(id,role_code,is_active)
 values(v_manager_role,'research_device_manager',true)
 on conflict do nothing;
 insert into auth.users(id) values(v_device_manager) on conflict do nothing;
 insert into public.members(id,user_id,status,vdc_id)
 values(v_manager_member,v_device_manager,'approved',v_vdc)
 on conflict do nothing;
 insert into public.user_accounts(id,member_id,account_status)
 values(v_device_manager,v_manager_member,'active')
 on conflict(id) do nothing;
 insert into public.member_role_assignments(
  id,member_id,role_id,vdc_id,is_active,start_date,end_date
 ) values(
  'd0000000-0000-4000-8000-000000000017',v_manager_member,v_manager_role,
  v_vdc,true,current_date,null
 ) on conflict do nothing;
 insert into public.role_permissions(role_id,permission_id)
 select v_manager_role,p.id from public.permissions p
 where p.permission_code='manage_research_devices'
 on conflict do nothing;

 insert into public.role_permissions(role_id,permission_id)
 select v_role,p.id from public.permissions p
 where p.permission_code='collect_research'
 on conflict do nothing;

 -- Secretary General retains assignment management but receives no device
 -- management permission in this synthetic role matrix.
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 if public.has_vdc_permission('manage_research_devices',v_vdc)
  or not public.has_vdc_permission('manage_research_enumerator_assignments',v_vdc) then
  raise exception 'DEVICE_MANAGER_PERMISSION_LEAK_TO_SECRETARY_GENERAL';
 end if;
 perform set_config('request.jwt.claim.sub',v_device_manager::text,true);
 if not public.has_vdc_permission('manage_research_devices',v_vdc)
  or public.has_vdc_permission('collect_research',v_vdc) then
  raise exception 'DEVICE_MANAGER_PERMISSION_SCOPE_INVALID';
 end if;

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

 -- The Secretary General has assignment-management permission only and
 -- must not approve devices without the separate device-manager permission.
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_failed:=false;
 begin
  perform public.research_decide_device_registration(v_vdc,v_device,'approve','Unauthorised SG attempt');
 exception when others then
  if sqlerrm='DEVICE_MANAGEMENT_NOT_AUTHORISED' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed then raise exception 'DEVICE_ENROLMENT_RUNTIME_SECRETARY_GENERAL_GRANTED_DEVICE_ACCESS'; end if;

 -- The separately assigned synthetic device manager may independently approve.
 perform set_config('request.jwt.claim.sub',v_device_manager::text,true);
 v_result:=public.research_decide_device_registration(v_vdc,v_device,'approve','Synthetic device-manager approval');
 if v_result<>v_device
  or (select status from public.research_device_registrations where id=v_device)<>'active'
  or (select approved_by from public.research_device_registrations where id=v_device)<>v_device_manager then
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

 -- Only the separate device manager may approve the successor key.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_failed:=false;
 begin
  perform public.research_decide_device_key_rotation(
   v_vdc,v_device,v_rotation_version,'approve','Unauthorised SG key approval attempt'
  );
 exception when others then
  if sqlerrm='DEVICE_MANAGEMENT_NOT_AUTHORISED' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed then raise exception 'DEVICE_KEY_ROTATION_SECRETARY_GENERAL_GRANTED_DEVICE_ACCESS'; end if;
 perform set_config('request.jwt.claim.sub',v_device_manager::text,true);
 v_result:=public.research_decide_device_key_rotation(
  v_vdc,v_device,v_rotation_version,'approve','Synthetic device-manager approval'
 );
 if v_result<>v_rotation_key_id
  or (select status from public.research_device_key_versions where id=v_rotation_key_id)<>'approved'
  or (select approved_by from public.research_device_key_versions where id=v_rotation_key_id)<>v_device_manager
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

 -- Store a synthetic receipt only; this table contains no respondent answers.
 insert into public.research_device_sync_batches(
  id,vdc_id,device_registration_id,user_id,assignment_id,study_id,
  interview_id,batch_id,payload_sha256,saved_count,new_revision,receipt_data
 ) values(
  'e2000000-0000-4000-8000-000000000199',v_vdc,v_device,v_user,v_assignment,v_study,
  'e2000000-0000-4000-8000-000000000198',
  'e2000000-0000-4000-8000-000000000197',
  extensions.digest(convert_to('synthetic-receipt-only','UTF8'),'sha256'),
  1,1,'{"synthetic":true,"answers_stored":false}'::jsonb
 );

end;
$test$;

-- Resolve synthetic identities while the test still runs as the database owner;
-- the authenticated role must not query other members to discover its own JWT.
select set_config('test.auditor_user_id',(
 select m.user_id::text from public.members m
 join public.member_role_assignments a on a.member_id=m.id
 join public.roles r on r.id=a.role_id
 where r.role_code='auditor' and a.vdc_id='20000000-0000-4000-8000-000000000002'
 limit 1
),true);
select set_config('test.cross_vdc_user_id',(
 select m.user_id::text from public.members m
 join public.member_role_assignments a on a.member_id=m.id
 where m.id='c0000000-0000-4000-8000-000000000008'
 limit 1
),true);

-- Exercise the actual RLS policies under the authenticated database role,
-- rather than merely changing JWT claims while running as the postgres owner.
set local role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
do $rls_owner$
begin
 if (select count(*) from public.research_device_registrations)<>1
  or (select count(*) from public.research_device_sync_batches)<>1
  or (select count(*) from public.research_device_events)=0 then
  raise exception 'DEVICE_RLS_OWNER_SCOPE_FAILED';
 end if;
end;
$rls_owner$;

-- Secretary General may manage enumerator assignments but cannot inspect
-- another user's device records or receipts without device-manager permission.
select set_config('request.jwt.claim.sub','1a000000-0000-4000-8000-000000000010',true);
do $rls_secretary$
begin
 if (select count(*) from public.research_device_registrations)<>0
  or (select count(*) from public.research_device_events)<>0
  or (select count(*) from public.research_device_sync_batches)<>0 then
  raise exception 'DEVICE_RLS_SECRETARY_GENERAL_SCOPE_LEAK';
 end if;
end;
$rls_secretary$;

-- Device manager can read scoped device history/receipts but has no collection permission.
select set_config('request.jwt.claim.sub','1a000000-0000-4000-8000-000000000014',true);
do $rls_manager$
begin
 if (select count(*) from public.research_device_registrations)<>1
  or (select count(*) from public.research_device_sync_batches)<>1
  or (select count(*) from public.research_device_events)=0 then
  raise exception 'DEVICE_RLS_MANAGER_SCOPE_FAILED';
 end if;
end;
$rls_manager$;

-- Auditor retains read-only VDC-scoped visibility.
select set_config('request.jwt.claim.sub',current_setting('test.auditor_user_id'),true);
do $rls_auditor$
begin
 if (select count(*) from public.research_device_registrations)<>1
  or (select count(*) from public.research_device_sync_batches)<>1
  or (select count(*) from public.research_device_events)=0 then
  raise exception 'DEVICE_RLS_AUDITOR_SCOPE_FAILED';
 end if;
end;
$rls_auditor$;

-- An officer from a different VDC cannot see the first VDC's device history.
select set_config('request.jwt.claim.sub',current_setting('test.cross_vdc_user_id'),true);
do $rls_cross_vdc$
begin
 if (select count(*) from public.research_device_registrations)<>0
  or (select count(*) from public.research_device_events)<>0
  or (select count(*) from public.research_device_sync_batches)<>0 then
  raise exception 'DEVICE_RLS_CROSS_VDC_ISOLATION_FAILED';
 end if;
end;
$rls_cross_vdc$;

reset role;
rollback;
