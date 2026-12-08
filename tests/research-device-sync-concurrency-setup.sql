-- Persistent synthetic fixture for the two-session sync acceptance race.
-- The disposable PostgreSQL job is destroyed after CI; no live data is used.
create schema research_sync_test;
create table research_sync_test.fixture (
  fixture_key text primary key,
  actor_user_id uuid not null,
  vdc_id uuid not null,
  device_id uuid not null,
  interview_id uuid not null,
  challenge_id uuid not null,
  nonce bytea not null,
  payload bytea not null,
  client_batch_id uuid not null
);

do $setup$
declare
  v_actor constant uuid := '10000000-0000-4000-8000-000000000001';
  v_vdc constant uuid := '20000000-0000-4000-8000-000000000002';
  v_role constant uuid := 'b0000000-0000-4000-8000-000000000001';
  v_study constant uuid := 'e2000000-0000-4000-8000-000000000001';
  v_questionnaire constant uuid := 'e2000000-0000-4000-8000-000000000002';
  v_version constant uuid := 'e2000000-0000-4000-8000-000000000003';
  v_question constant uuid := 'e2000000-0000-4000-8000-000000000004';
  v_assignment constant uuid := 'e2000000-0000-4000-8000-000000000005';
  v_interview constant uuid := 'e2000000-0000-4000-8000-000000000006';
  v_device constant uuid := 'e2000000-0000-4000-8000-000000000007';
  v_batch constant uuid := 'e2000000-0000-4000-8000-000000000008';
  v_payload bytea := convert_to('[{"answer_status":"answered","answer_value":true,"question_id":"e2000000-0000-4000-8000-000000000004"}]','UTF8');
  v_issue record;
begin
  insert into public.permissions(id,permission_code,permission_name)
  values ('a0000000-0000-4000-8000-000000000010','collect_research','Collect Research')
  on conflict (permission_code) do update set id=excluded.id,permission_name=excluded.permission_name;
  insert into public.role_permissions(role_id,permission_id)
  values (v_role,'a0000000-0000-4000-8000-000000000010')
  on conflict do nothing;

  insert into public.research_studies(id,vdc_id,study_code,title,purpose,status,created_by)
  values (v_study,v_vdc,'SYNC-CONCURRENCY-ONLY','Synthetic sync concurrency test',
    'Validate concurrent device-bound acceptance','active',v_actor);
  insert into public.research_questionnaires(id,vdc_id,questionnaire_code,title,category,created_by)
  values (v_questionnaire,v_vdc,'SYNC-CONCURRENCY-ONLY','Synthetic concurrency questionnaire','runtime_test',v_actor);
  insert into public.research_questionnaire_versions(
    id,vdc_id,questionnaire_id,version_number,status,consent_text,created_by
  ) values (
    v_version,v_vdc,v_questionnaire,1,'draft',
    'Synthetic consent text for concurrency test.',v_actor
  );
  insert into public.research_study_instruments(
    vdc_id,study_id,questionnaire_id,questionnaire_version_id,is_required
  ) values (v_vdc,v_study,v_questionnaire,v_version,true);
  insert into public.research_questions(
    id,vdc_id,questionnaire_version_id,question_code,question_text,response_type,
    is_required,is_sensitive,storage_classification
  ) values (
    v_question,v_vdc,v_version,'SYNC_RACE_BOOL','Synthetic race answer','boolean',
    false,false,'aggregate_safe'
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
    v_actor,'e2000000-0000-4000-8000-000000000009',1
  );
  insert into public.research_device_registrations(
    id,vdc_id,user_id,device_label,platform,key_algorithm,public_key_jwk,
    public_key_fingerprint,proof_algorithm,proof_signing_public_key_jwk,
    proof_signing_fingerprint,key_version,assurance_level,status,
    proof_verified_at,approved_by,approved_at,approval_reason
  ) values (
    v_device,v_vdc,v_actor,'Synthetic concurrency device','pwa','ECDH-P256',
    '{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}',
    repeat('c',64),'ECDSA-P256-SHA256',
    '{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}',
    repeat('d',64),1,'browser_non_hardware','active',
    now(),v_actor,now(),'Synthetic concurrency approval'
  );

  perform set_config('request.jwt.claim.role','service_role',true);
  select * into v_issue
  from public.research_issue_device_sync_challenge(
    v_actor,v_vdc,v_device,v_interview,1,v_batch,
    extensions.digest(v_payload,'sha256')
  );
  if v_issue.challenge_id is null or v_issue.already_committed then
    raise exception 'SYNC_CONCURRENCY_CHALLENGE_SETUP_FAILED';
  end if;

  insert into research_sync_test.fixture values (
    'single-race',v_actor,v_vdc,v_device,v_interview,
    v_issue.challenge_id,v_issue.nonce,v_payload,v_batch
  );
end;
$setup$;
