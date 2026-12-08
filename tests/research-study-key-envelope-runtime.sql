-- Synthetic study-key envelope lifecycle exercise. Runs after the sync
-- concurrency fixture exists in the disposable PostgreSQL CI database.
-- Entire test is rolled back; no live or respondent data is involved.

begin;

do $key_envelope_test$
declare
  v_fixture record;
  v_approver uuid := gen_random_uuid();
  v_approver_member uuid := gen_random_uuid();
  v_approver_role uuid := gen_random_uuid();
  v_recovery_request uuid;
  v_envelope jsonb;
  v_recovery_envelope jsonb;
  v_recovery_returned jsonb;
  v_bad_envelope jsonb;
  v_key_one uuid;
  v_key_two uuid;
  v_replacement_device uuid := gen_random_uuid();
  v_replacement_envelope jsonb;
  v_returned jsonb;
  v_failed boolean;
begin
  select * into v_fixture
  from research_sync_test.fixture
  where fixture_key='single-race';
  if not found then raise exception 'KEY_ENVELOPE_FIXTURE_NOT_FOUND'; end if;

  insert into public.permissions(id,permission_code,permission_name)
  values ('a0000000-0000-4000-8000-000000000011','manage_research','Manage Research')
  on conflict (permission_code) do update set id=excluded.id,permission_name=excluded.permission_name;
  insert into public.role_permissions(role_id,permission_id)
  select distinct a.role_id,p.id
  from public.member_role_assignments a
  join public.members m on m.id=a.member_id
  join public.permissions p on p.permission_code='manage_research'
  where m.user_id=v_fixture.actor_user_id
    and m.vdc_id=v_fixture.vdc_id
    and m.status='approved'
    and a.vdc_id=v_fixture.vdc_id
    and a.is_active=true
  on conflict do nothing;

  -- A second, distinct synthetic manager is required to approve recovery.
  insert into auth.users(id) values (v_approver);
  insert into public.members(id,full_name,status,user_id,vdc_id)
  values (v_approver_member,'Synthetic independent recovery approver','approved',v_approver,v_fixture.vdc_id);
  insert into public.roles(id,role_code,role_name,is_active)
  values (v_approver_role,'research_recovery_approver_'||substr(v_approver::text,1,8),
   'Synthetic Research Recovery Approver',true);
  insert into public.user_accounts(id,member_id,account_status)
  values (v_approver,v_approver_member,'active');
  insert into public.member_role_assignments(
   id,member_id,role_id,start_date,end_date,is_active,vdc_id
  ) values (gen_random_uuid(),v_approver_member,v_approver_role,current_date,null,true,v_fixture.vdc_id);
  insert into public.role_permissions(role_id,permission_id)
  select v_approver_role,id from public.permissions where permission_code='manage_research'
  on conflict do nothing;

  perform set_config('request.jwt.claim.sub',v_fixture.actor_user_id::text,false);
  perform set_config('app.test_allowed_vdc',v_fixture.vdc_id::text,true);
  perform set_config('app.test_allowed_permissions','manage_research,collect_research',true);
  if auth.uid() is distinct from v_fixture.actor_user_id
     or not public.has_vdc_permission('manage_research',v_fixture.vdc_id) then
    raise exception 'KEY_ENVELOPE_MANAGER_PERMISSION_FIXTURE_FAILED';
  end if;

  v_envelope:=jsonb_build_object(
    'recipientDeviceRegistrationId',v_fixture.device_id::text,
    'recipientKeyFingerprint',repeat('c',64),
    'algorithm','ECDH-P256-HKDF-SHA256-AES-KW-256',
    'keyAlgorithm','AES-GCM-256',
    'vdcId',v_fixture.vdc_id::text,
    'studyId',(select study_id::text from public.research_interviews where id=v_fixture.interview_id),
    'keyVersion',1,
    'ephemeralPublicKeyJwk',jsonb_build_object(
      'kty','EC','crv','P-256',
      'x',repeat('A',43),'y',repeat('B',43)
    ),
    'hkdfSalt',repeat('C',43),
    'wrappedStudyKey',repeat('D',54)
  );
  v_recovery_envelope:=jsonb_build_object(
    'algorithm','AES-KW-256-RECOVERY-CODE-V1',
    'keyAlgorithm','AES-GCM-256',
    'vdcId',v_fixture.vdc_id::text,
    'studyId',(select study_id::text from public.research_interviews where id=v_fixture.interview_id),
    'keyVersion',1,
    'wrappedStudyKey',repeat('E',54)
  );

  v_key_one:=public.research_register_study_key_version(
    v_fixture.vdc_id,
    (select study_id from public.research_interviews where id=v_fixture.interview_id),
    1,jsonb_build_array(v_envelope),v_recovery_envelope
  );
  v_recovery_request:=public.research_request_study_key_recovery(
    v_fixture.vdc_id,
    (select study_id from public.research_interviews where id=v_fixture.interview_id),
    1,'Synthetic replacement-device recovery acceptance test'
  );
  v_failed:=false;
  begin
    perform public.research_approve_study_key_recovery(v_recovery_request);
  exception when others then
    if sqlerrm='STUDY_KEY_RECOVERY_SELF_APPROVAL_FORBIDDEN' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'STUDY_KEY_RECOVERY_SELF_APPROVAL_WAS_ALLOWED'; end if;
  v_failed:=false;
  begin
    perform public.research_get_study_key_recovery_envelope(
      v_fixture.vdc_id,
      (select study_id from public.research_interviews where id=v_fixture.interview_id),
      1,v_recovery_request
    );
  exception when others then
    if sqlerrm='STUDY_KEY_RECOVERY_APPROVAL_REQUIRED_OR_ALREADY_USED' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'UNAPPROVED_RECOVERY_ENVELOPE_WAS_RETRIEVED'; end if;

  perform set_config('request.jwt.claim.sub',v_approver::text,false);
  perform public.research_approve_study_key_recovery(v_recovery_request);
  v_failed:=false;
  begin
    perform public.research_get_study_key_recovery_envelope(
      v_fixture.vdc_id,
      (select study_id from public.research_interviews where id=v_fixture.interview_id),
      1,v_recovery_request
    );
  exception when others then
    if sqlerrm='STUDY_KEY_RECOVERY_APPROVAL_REQUIRED_OR_ALREADY_USED' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'APPROVER_COULD_RETRIEVE_REQUESTED_RECOVERY_ENVELOPE'; end if;
  perform set_config('request.jwt.claim.sub',v_fixture.actor_user_id::text,false);
  v_recovery_returned:=public.research_get_study_key_recovery_envelope(
    v_fixture.vdc_id,
    (select study_id from public.research_interviews where id=v_fixture.interview_id),
    1,v_recovery_request
  );
  if v_recovery_returned is distinct from v_recovery_envelope
     or v_recovery_returned ? 'recoveryCode' then
    raise exception 'KEY_RECOVERY_ENVELOPE_NOT_PERSISTED_SAFELY';
  end if;
  v_failed:=false;
  begin
    perform public.research_get_study_key_recovery_envelope(
      v_fixture.vdc_id,
      (select study_id from public.research_interviews where id=v_fixture.interview_id),
      1,v_recovery_request
    );
  exception when others then
    if sqlerrm='STUDY_KEY_RECOVERY_APPROVAL_REQUIRED_OR_ALREADY_USED' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'STUDY_KEY_RECOVERY_REQUEST_REUSED'; end if;
  if not exists (
    select 1 from public.research_study_key_envelopes
    where study_key_version_id=v_key_one
      and device_registration_id=v_fixture.device_id
      and recipient_key_fingerprint=repeat('c',64)
  ) then raise exception 'KEY_ENVELOPE_VERSION_ONE_NOT_STORED'; end if;

  v_returned:=public.research_get_my_study_key_envelope(
    v_fixture.vdc_id,
    (select study_id from public.research_interviews where id=v_fixture.interview_id),
    v_fixture.device_id,1
  );
  if v_returned is distinct from v_envelope then
    raise exception 'KEY_ENVELOPE_VERSION_ONE_RETRIEVAL_MISMATCH';
  end if;

  v_envelope:=jsonb_set(v_envelope,'{keyVersion}','2'::jsonb);
  v_recovery_envelope:=jsonb_set(v_recovery_envelope,'{keyVersion}','2'::jsonb);
  v_key_two:=public.research_register_study_key_version(
    v_fixture.vdc_id,
    (select study_id from public.research_interviews where id=v_fixture.interview_id),
    2,jsonb_build_array(v_envelope),v_recovery_envelope
  );
  if not exists (
    select 1 from public.research_study_key_versions
    where id=v_key_one and status='retired' and retired_at is not null
  ) or not exists (
    select 1 from public.research_study_key_versions
    where id=v_key_two and status='active'
  ) then raise exception 'KEY_ENVELOPE_ROTATION_STATE_INVALID'; end if;

  v_returned:=public.research_get_my_study_key_envelope(
    v_fixture.vdc_id,
    (select study_id from public.research_interviews where id=v_fixture.interview_id),
    v_fixture.device_id,2
  );
  if v_returned->>'keyVersion'<>'2' then
    raise exception 'ACTIVE_KEY_VERSION_TWO_NOT_RETRIEVED';
  end if;

  v_returned:=public.research_get_my_study_key_envelope(
    v_fixture.vdc_id,
    (select study_id from public.research_interviews where id=v_fixture.interview_id),
    v_fixture.device_id,1
  );
  if v_returned->>'keyVersion'<>'1' then
    raise exception 'RETIRED_KEY_NOT_AVAILABLE_FOR_HISTORICAL_DECRYPTION';
  end if;

  -- Recovery creates a fresh envelope for a newly approved device without
  -- exposing the recovery code or raw data key to PostgreSQL.
  insert into public.research_device_registrations(
    id,vdc_id,user_id,device_label,platform,key_algorithm,public_key_jwk,
    public_key_fingerprint,proof_algorithm,proof_signing_public_key_jwk,
    proof_signing_fingerprint,key_version,assurance_level,status,
    proof_verified_at,approved_by,approved_at,approval_reason
  ) values (
    v_replacement_device,v_fixture.vdc_id,v_fixture.actor_user_id,
    'Synthetic replacement device','pwa','ECDH-P256',
    '{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}',
    repeat('f',64),'ECDSA-P256-SHA256',
    '{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}',
    repeat('e',64),1,'browser_non_hardware','active',
    now(),v_fixture.actor_user_id,now(),'Synthetic recovery approval'
  );
  v_replacement_envelope:=jsonb_build_object(
    'recipientDeviceRegistrationId',v_replacement_device::text,
    'recipientKeyFingerprint',repeat('f',64),
    'algorithm','ECDH-P256-HKDF-SHA256-AES-KW-256',
    'keyAlgorithm','AES-GCM-256',
    'vdcId',v_fixture.vdc_id::text,
    'studyId',(select study_id::text from public.research_interviews where id=v_fixture.interview_id),
    'keyVersion',1,
    'ephemeralPublicKeyJwk',jsonb_build_object(
      'kty','EC','crv','P-256','x',repeat('F',43),'y',repeat('G',43)
    ),
    'hkdfSalt',repeat('H',43),
    'wrappedStudyKey',repeat('I',54)
  );
  perform public.research_add_study_key_envelope(
    v_fixture.vdc_id,
    (select study_id from public.research_interviews where id=v_fixture.interview_id),
    1,v_replacement_envelope
  );
  v_returned:=public.research_get_my_study_key_envelope(
    v_fixture.vdc_id,
    (select study_id from public.research_interviews where id=v_fixture.interview_id),
    v_replacement_device,1
  );
  if v_returned is distinct from v_replacement_envelope then
    raise exception 'RECOVERED_REPLACEMENT_DEVICE_ENVELOPE_RETRIEVAL_FAILED';
  end if;

  perform public.research_revoke_study_key_version(
    v_fixture.vdc_id,
    (select study_id from public.research_interviews where id=v_fixture.interview_id),
    1,'Synthetic key compromise/revocation test'
  );
  v_failed:=false;
  begin
    perform public.research_get_my_study_key_envelope(
      v_fixture.vdc_id,
      (select study_id from public.research_interviews where id=v_fixture.interview_id),
      v_fixture.device_id,1
    );
  exception when others then
    if sqlerrm='ACTIVE_STUDY_KEY_NOT_FOUND' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'REVOKED_KEY_ENVELOPE_WAS_RETRIEVED'; end if;

  -- Extra top-level data (including any attempt to smuggle plaintext key
  -- material) is rejected, and the attempted version registration rolls back.
  v_bad_envelope:=v_envelope || jsonb_build_object('plaintextStudyKey','not-allowed');
  v_bad_envelope:=jsonb_set(v_bad_envelope,'{keyVersion}','3'::jsonb);
  v_failed:=false;
  begin
    v_recovery_envelope:=jsonb_set(v_recovery_envelope,'{keyVersion}','3'::jsonb);
    perform public.research_register_study_key_version(
      v_fixture.vdc_id,
      (select study_id from public.research_interviews where id=v_fixture.interview_id),
      3,jsonb_build_array(v_bad_envelope),v_recovery_envelope
    );
  exception when others then
    if sqlerrm='STUDY_KEY_ENVELOPE_FIELDS_INVALID' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'KEY_ENVELOPE_EXTRA_FIELDS_ACCEPTED'; end if;
  if exists (
    select 1 from public.research_study_key_versions
    where vdc_id=v_fixture.vdc_id
      and study_id=(select study_id from public.research_interviews where id=v_fixture.interview_id)
      and key_version=3
  ) then raise exception 'INVALID_KEY_ENVELOPE_PARTIALLY_COMMITTED'; end if;

  -- Key-version metadata and envelope history cannot be rewritten.
  v_failed:=false;
  begin
    update public.research_study_key_versions set status='active' where id=v_key_one;
  exception when others then
    if sqlerrm='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'REVOKED_KEY_VERSION_REACTIVATED'; end if;

  v_failed:=false;
  begin
    update public.research_study_key_versions
    set recovery_envelope=recovery_envelope || jsonb_build_object('tampered',true)
    where id=v_key_two;
  exception when others then
    if sqlerrm='STUDY_KEY_VERSION_METADATA_IMMUTABLE' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'STUDY_KEY_RECOVERY_ENVELOPE_MUTATED'; end if;

  v_failed:=false;
  begin
    update public.research_study_key_envelopes
    set envelope=envelope || jsonb_build_object('tampered',true)
    where study_key_version_id=v_key_two;
  exception when others then
    if sqlerrm='STUDY_KEY_HISTORY_IS_APPEND_ONLY' then v_failed:=true;
    else raise; end if;
  end;
  if not v_failed then raise exception 'STUDY_KEY_ENVELOPE_HISTORY_MUTATED'; end if;

  if not exists (
    select 1 from public.research_study_key_events
    where study_key_version_id=v_key_one and event_type='key_version_retired'
  ) or not exists (
    select 1 from public.research_study_key_events
    where study_key_version_id=v_key_one and event_type='key_version_revoked'
  ) or not exists (
    select 1 from public.research_study_key_events
    where study_key_version_id=v_key_two and event_type='envelope_retrieved'
  ) then raise exception 'STUDY_KEY_LIFECYCLE_AUDIT_MISSING'; end if;
end;
$key_envelope_test$;

rollback;
