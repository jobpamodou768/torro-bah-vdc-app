-- Synthetic study-key recovery and replacement-device runtime exercise.
-- Runs only in disposable PostgreSQL CI and rolls back all fixtures.
begin;

do $key_recovery_test$
declare
 v_fixture record;
 v_study_id uuid;
 v_key_id uuid;
 v_device_id uuid := gen_random_uuid();
 v_initial_envelope jsonb;
 v_recovery_envelope jsonb;
 v_replacement_envelope jsonb;
 v_returned jsonb;
 v_failed boolean;
begin
 select * into v_fixture from research_sync_test.fixture
 where fixture_key='single-race';
 if not found then raise exception 'KEY_RECOVERY_FIXTURE_NOT_FOUND'; end if;
 select study_id into v_study_id from public.research_interviews
 where id=v_fixture.interview_id;

 insert into public.permissions(id,permission_code,permission_name)
 values ('a0000000-0000-4000-8000-000000000011','manage_research','Manage Research')
 on conflict (permission_code) do update set id=excluded.id,permission_name=excluded.permission_name;
 insert into public.role_permissions(role_id,permission_id)
 select distinct a.role_id,p.id
 from public.member_role_assignments a
 join public.members m on m.id=a.member_id
 join public.permissions p on p.permission_code='manage_research'
 where m.user_id=v_fixture.actor_user_id and m.vdc_id=v_fixture.vdc_id
  and m.status='approved' and a.vdc_id=v_fixture.vdc_id and a.is_active=true
 on conflict do nothing;

 perform set_config('request.jwt.claim.sub',v_fixture.actor_user_id::text,true);

 v_initial_envelope:=jsonb_build_object(
  'recipientDeviceRegistrationId',v_fixture.device_id::text,
  'recipientKeyFingerprint',repeat('c',64),
  'algorithm','ECDH-P256-HKDF-SHA256-AES-KW-256',
  'keyAlgorithm','AES-GCM-256',
  'vdcId',v_fixture.vdc_id::text,
  'studyId',v_study_id::text,
  'keyVersion',1,
  'ephemeralPublicKeyJwk',jsonb_build_object(
   'kty','EC','crv','P-256','x',repeat('A',43),'y',repeat('B',43)
  ),
  'hkdfSalt',repeat('C',43),
  'wrappedStudyKey',repeat('D',54)
 );
 v_key_id:=public.research_register_study_key_version(
  v_fixture.vdc_id,v_study_id,1,jsonb_build_array(v_initial_envelope)
 );

 v_recovery_envelope:=jsonb_build_object(
  'algorithm','AES-KW-256-RECOVERY-CODE-V1',
  'keyAlgorithm','AES-GCM-256',
  'vdcId',v_fixture.vdc_id::text,
  'studyId',v_study_id::text,
  'keyVersion',1,
  'wrappedStudyKey',repeat('E',54)
 );
 perform public.research_register_study_key_recovery_envelope(
  v_fixture.vdc_id,v_study_id,1,v_recovery_envelope
 );
 v_returned:=public.research_get_study_key_recovery_envelope(
  v_fixture.vdc_id,v_study_id,1
 );
 if v_returned is distinct from v_recovery_envelope
  or v_returned ? 'recoveryCode' then
  raise exception 'KEY_RECOVERY_ENVELOPE_RETRIEVAL_OR_SECRET_STORAGE_FAILURE';
 end if;

 -- A replacement device is approved independently and gets its own envelope
 -- after local recovery with the user's offline recovery code.
 insert into public.research_device_registrations(
  id,vdc_id,user_id,device_label,platform,key_algorithm,public_key_jwk,
  public_key_fingerprint,proof_algorithm,proof_signing_public_key_jwk,
  proof_signing_fingerprint,key_version,assurance_level,status,
  proof_verified_at,approved_by,approved_at,approval_reason
 ) values (
  v_device_id,v_fixture.vdc_id,v_fixture.actor_user_id,'Synthetic recovery device',
  'pwa','ECDH-P256',
  '{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}',
  repeat('d',64),'ECDSA-P256-SHA256',
  '{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}',
  repeat('e',64),1,'browser_non_hardware','active',
  now(),v_fixture.actor_user_id,now(),'Synthetic recovery fixture'
 );

 v_replacement_envelope:=jsonb_build_object(
  'recipientDeviceRegistrationId',v_device_id::text,
  'recipientKeyFingerprint',repeat('d',64),
  'algorithm','ECDH-P256-HKDF-SHA256-AES-KW-256',
  'keyAlgorithm','AES-GCM-256',
  'vdcId',v_fixture.vdc_id::text,
  'studyId',v_study_id::text,
  'keyVersion',1,
  'ephemeralPublicKeyJwk',jsonb_build_object(
   'kty','EC','crv','P-256','x',repeat('F',43),'y',repeat('G',43)
  ),
  'hkdfSalt',repeat('H',43),
  'wrappedStudyKey',repeat('I',54)
 );
 perform public.research_add_study_key_envelope(
  v_fixture.vdc_id,v_study_id,1,v_replacement_envelope
 );
 if not exists (
  select 1 from public.research_study_key_envelopes
  where study_key_version_id=v_key_id
   and device_registration_id=v_device_id
   and envelope=v_replacement_envelope
 ) then raise exception 'REPLACEMENT_DEVICE_ENVELOPE_NOT_STORED'; end if;

 v_returned:=public.research_get_my_study_key_envelope(
  v_fixture.vdc_id,v_study_id,v_device_id,1
 );
 if v_returned is distinct from v_replacement_envelope then
  raise exception 'REPLACEMENT_DEVICE_ENVELOPE_RETRIEVAL_FAILED';
 end if;

 -- Recovery envelope history is immutable and key revocation blocks recovery.
 v_failed:=false;
 begin
  update public.research_study_key_recovery_envelopes
  set recovery_envelope=recovery_envelope || jsonb_build_object('tampered',true)
  where study_key_version_id=v_key_id;
 exception when others then
  if sqlerrm='STUDY_KEY_HISTORY_IS_APPEND_ONLY' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed then raise exception 'RECOVERY_ENVELOPE_HISTORY_MUTATED'; end if;

 perform public.research_revoke_study_key_version(
  v_fixture.vdc_id,v_study_id,1,'Synthetic recovery revocation test'
 );
 v_failed:=false;
 begin
  perform public.research_get_study_key_recovery_envelope(v_fixture.vdc_id,v_study_id,1);
 exception when others then
  if sqlerrm='RECOVERABLE_STUDY_KEY_VERSION_NOT_FOUND' then v_failed:=true;
  else raise; end if;
 end;
 if not v_failed then raise exception 'REVOKED_RECOVERY_ENVELOPE_RETRIEVED'; end if;

 if not exists (
  select 1 from public.research_study_key_events
  where study_key_version_id=v_key_id and event_type='recovery_envelope_registered'
 ) or not exists (
  select 1 from public.research_study_key_events
  where study_key_version_id=v_key_id and event_type='recovery_envelope_retrieved'
 ) or not exists (
  select 1 from public.research_study_key_events
  where study_key_version_id=v_key_id and event_type='envelope_added'
 ) then raise exception 'KEY_RECOVERY_LIFECYCLE_AUDIT_MISSING'; end if;
end;
$key_recovery_test$;

rollback;
