-- Runtime catalog assertions after both research SQL drafts are loaded.
do $$
declare v_count integer;
begin
  select count(*) into v_count from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relkind='r' and c.relname like 'research\_%' escape '\';
  if not exists (select 1 from information_schema.columns
    where table_schema='public' and table_name='research_response_batches'
      and column_name='expected_revision' and is_nullable='NO') then
    raise exception 'Response batch ledger is missing required expected_revision column';
  end if;
  if not exists (select 1 from information_schema.columns
    where table_schema='public' and table_name='research_questions'
      and column_name='storage_classification' and column_default like '%protected_encrypted%') then
    raise exception 'Question storage classification does not fail closed by default';
  end if;
  if not exists (select 1 from pg_trigger
    where tgrelid='public.research_responses'::regclass
      and tgname='research_plaintext_response_storage_guard' and not tgisinternal) then
    raise exception 'Plaintext response storage guard trigger is missing';
  end if;
  if not exists (select 1 from pg_trigger
    where tgrelid='public.research_sensitive_responses'::regclass
      and tgname='research_encrypted_response_storage_guard' and not tgisinternal) then
    raise exception 'Encrypted response storage guard trigger is missing';
  end if;
  if v_count <> 30 then raise exception 'Expected 30 research tables including external statistics register, found %', v_count; end if;
  select count(*) into v_count from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relkind='r' and c.relname like 'research\_%' escape '\' and c.relrowsecurity;
  if v_count <> 30 then raise exception 'Expected RLS on all 30 research tables, found %', v_count; end if;
  select count(*) into v_count from pg_policies where schemaname='public' and tablename like 'research\_%' escape '\';
  if v_count <> 41 then raise exception 'Expected 41 research policies, found %', v_count; end if;
  select count(*) into v_count from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname like 'research\_%' escape '\';
  if v_count <> 90 then raise exception 'Expected 90 research functions including device-bound encrypted-response RPC and aggregate/statistics helpers, found %', v_count; end if;
  select count(*) into v_count from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname like 'research\_%' escape '\'
    and coalesce(array_to_string(p.proconfig, ','),'') like '%search_path=""%';
  if v_count <> 90 then raise exception 'Expected empty search_path on all 90 research functions, found %', v_count; end if;

  select count(*) into v_count from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname like 'research\_%' escape '\' and p.prosecdef;
  if v_count <> 83 then raise exception 'Expected 83 SECURITY DEFINER research RPC/helper functions, found %', v_count; end if;
  if exists (
    select 1 from pg_class c join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public' and c.relkind='r'
      and c.relname like 'research\_%' escape '\'
      and (has_table_privilege('anon',c.oid,'SELECT')
        or has_table_privilege('anon',c.oid,'INSERT')
        or has_table_privilege('anon',c.oid,'UPDATE')
        or has_table_privilege('anon',c.oid,'DELETE'))
  ) then
    raise exception 'Anonymous role has direct privileges on a research table';
  end if;
  if has_table_privilege('authenticated','public.research_respondents_private','SELECT')
     or has_table_privilege('authenticated','public.research_sensitive_responses','SELECT') then
    raise exception 'Authenticated role has direct read access to a private research table';
  end if;
  if has_table_privilege('authenticated','public.research_interviews','INSERT')
     or has_table_privilege('authenticated','public.research_responses','INSERT') then
    raise exception 'Authenticated role has direct workflow write access';
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public' and p.proname like 'research\_%' escape '\'
      and p.proname not in ('research_guard_published_version','research_reject_event_mutation')
      and has_function_privilege('anon',p.oid,'EXECUTE')) then
    raise exception 'Anonymous role can execute a research RPC or assignment helper';
  end if;
  if has_function_privilege('authenticated','public.research_save_encrypted_response(uuid,integer,uuid,uuid,text,text,boolean,text,text)','EXECUTE')
     or has_function_privilege('anon','public.research_save_encrypted_response(uuid,integer,uuid,uuid,text,text,boolean,text,text)','EXECUTE') then
    raise exception 'Legacy encrypted-response RPC must not be directly callable by clients';
  end if;
  if not has_function_privilege('authenticated','public.research_save_encrypted_response_from_device(uuid,integer,uuid,uuid,text,text,uuid,boolean,text,text)','EXECUTE')
     or has_function_privilege('anon','public.research_save_encrypted_response_from_device(uuid,integer,uuid,uuid,text,text,uuid,boolean,text,text)','EXECUTE') then
    raise exception 'Device-bound encrypted-response RPC has incorrect client ACL';
  end if;
  if has_function_privilege('authenticated','public.research_save_sensitive_response(uuid,uuid,text,text,text,text,boolean)','EXECUTE')
     or has_function_privilege('anon','public.research_save_sensitive_response(uuid,uuid,text,text,text,text,boolean)','EXECUTE') then
    raise exception 'Legacy sensitive-response RPC must not be directly callable by clients';
  end if;
  if not has_function_privilege('authenticated','public.research_save_sensitive_response_from_device(uuid,uuid,text,text,text,text,boolean,uuid)','EXECUTE')
     or has_function_privilege('anon','public.research_save_sensitive_response_from_device(uuid,uuid,text,text,text,text,boolean,uuid)','EXECUTE') then
    raise exception 'Device-bound sensitive-response RPC has incorrect client ACL';
  end if;
  if has_function_privilege('authenticated','public.research_create_private_respondent(uuid,uuid,uuid,uuid,text,text,text,text,text,text,text)','EXECUTE')
     or has_function_privilege('anon','public.research_create_private_respondent(uuid,uuid,uuid,uuid,text,text,text,text,text,text,text)','EXECUTE')
     or has_function_privilege('authenticated','public.research_read_private_respondent(uuid,uuid,text)','EXECUTE')
     or has_function_privilege('anon','public.research_read_private_respondent(uuid,uuid,text)','EXECUTE')
     or has_function_privilege('authenticated','public.research_read_sensitive_response(uuid,text)','EXECUTE')
     or has_function_privilege('anon','public.research_read_sensitive_response(uuid,text)','EXECUTE') then
    raise exception 'Legacy private identity or restricted ciphertext RPC remains directly callable';
  end if;
  if not has_function_privilege('authenticated','public.research_create_private_respondent_from_device(uuid,uuid,uuid,uuid,text,text,text,text,text,text,text,uuid)','EXECUTE')
     or not has_function_privilege('authenticated','public.research_read_private_respondent_from_device(uuid,uuid,text,uuid)','EXECUTE')
     or not has_function_privilege('authenticated','public.research_read_sensitive_response_from_device(uuid,text,uuid)','EXECUTE')
     or has_function_privilege('anon','public.research_create_private_respondent_from_device(uuid,uuid,uuid,uuid,text,text,text,text,text,text,text,uuid)','EXECUTE')
     or has_function_privilege('anon','public.research_read_private_respondent_from_device(uuid,uuid,text,uuid)','EXECUTE')
     or has_function_privilege('anon','public.research_read_sensitive_response_from_device(uuid,text,uuid)','EXECUTE') then
    raise exception 'Device-bound private identity/ciphertext RPC ACLs are incorrect';
  end if;
  if not has_function_privilege('authenticated','public.research_create_study_key_version(uuid,uuid,integer,text)','EXECUTE')
     or not has_function_privilege('authenticated','public.research_store_study_key_envelope(uuid,uuid,integer,uuid,text,jsonb,text,text)','EXECUTE')
     or not has_function_privilege('authenticated','public.research_activate_study_key_version(uuid,uuid,integer,text)','EXECUTE')
     or not has_function_privilege('authenticated','public.research_get_study_key_envelope(uuid,uuid,integer,uuid)','EXECUTE')
     or not has_function_privilege('authenticated','public.research_revoke_study_key_version(uuid,uuid,integer,text)','EXECUTE')
     or has_function_privilege('anon','public.research_create_study_key_version(uuid,uuid,integer,text)','EXECUTE')
     or has_function_privilege('anon','public.research_store_study_key_envelope(uuid,uuid,integer,uuid,text,jsonb,text,text)','EXECUTE')
     or has_function_privilege('anon','public.research_activate_study_key_version(uuid,uuid,integer,text)','EXECUTE')
     or has_function_privilege('anon','public.research_get_study_key_envelope(uuid,uuid,integer,uuid)','EXECUTE')
     or has_function_privilege('anon','public.research_revoke_study_key_version(uuid,uuid,integer,text)','EXECUTE')
     or not has_function_privilege('authenticated','public.research_assign_enumerator(uuid,uuid,uuid,timestamptz,timestamptz,jsonb)','EXECUTE')
     or has_function_privilege('anon','public.research_assign_enumerator(uuid,uuid,uuid,timestamptz,timestamptz,jsonb)','EXECUTE') then
    raise exception 'Study key envelope RPC ACLs are incorrect';
  end if;
  if has_table_privilege('authenticated','public.research_assignments','INSERT')
     or has_table_privilege('authenticated','public.research_assignments','UPDATE')
     or has_table_privilege('authenticated','public.research_assignments','DELETE') then
    raise exception 'Authenticated clients can bypass the audited Research assignment RPC';
  end if;
  if has_table_privilege('authenticated','public.research_study_key_versions','SELECT')
     or has_table_privilege('authenticated','public.research_study_key_versions','INSERT')
     or has_table_privilege('authenticated','public.research_study_key_envelopes','SELECT')
     or has_table_privilege('authenticated','public.research_study_key_envelopes','INSERT') then
    raise exception 'Client roles have direct access to protected study key metadata or envelopes';
  end if;
  if not exists (select 1 from public.permissions where permission_code='manage_research_devices') then
    raise exception 'Research device-management permission catalogue entry is missing';
  end if;
  if has_function_privilege('authenticated','public.research_complete_device_proof(uuid,uuid)','EXECUTE')
     or has_function_privilege('anon','public.research_complete_device_proof(uuid,uuid)','EXECUTE')
     or has_function_privilege('authenticated','public.research_fail_device_proof(uuid,uuid)','EXECUTE')
     or has_function_privilege('anon','public.research_fail_device_proof(uuid,uuid)','EXECUTE') then
    raise exception 'Client roles can execute service-only device proof RPCs';
  end if;
  if not has_function_privilege('service_role','public.research_complete_device_proof(uuid,uuid)','EXECUTE')
     or not has_function_privilege('service_role','public.research_fail_device_proof(uuid,uuid)','EXECUTE') then
    raise exception 'Trusted service role is missing device proof RPC execution';
  end if;
  if has_table_privilege('authenticated','public.research_device_enrolment_challenges','SELECT')
     or has_table_privilege('authenticated','public.research_device_enrolment_challenges','INSERT')
     or has_table_privilege('authenticated','public.research_device_registrations','INSERT')
     or has_table_privilege('authenticated','public.research_device_registrations','UPDATE')
     or has_table_privilege('authenticated','public.research_device_events','INSERT') then
    raise exception 'Authenticated role has direct write or challenge access on device trust tables';
  end if;
  if not exists (select 1 from public.permissions where permission_code='manage_research') then
    raise exception 'Research permission catalogue was not populated';
  end if;
  if has_schema_privilege('anon','research_private','USAGE')
     or has_schema_privilege('authenticated','research_private','USAGE')
     or has_table_privilege('anon','research_private.disclosure_publication_policies','SELECT')
     or has_table_privilege('authenticated','research_private.disclosure_publication_policies','SELECT')
     or has_table_privilege('authenticated','research_private.disclosure_publication_policies','INSERT')
     or has_table_privilege('authenticated','research_private.disclosure_publication_policies','UPDATE') then
    raise exception 'Client roles can access the private disclosure publication policy';
  end if;
  if not exists (
    select 1 from pg_trigger
    where tgrelid='public.research_aggregate_snapshots'::regclass
      and tgname='research_snapshot_publication_policy_gate'
      and not tgisinternal
  ) then
    raise exception 'Aggregate snapshot publication policy gate trigger is missing';
  end if;
  if has_table_privilege('authenticated','public.research_question_exposures','SELECT')
     or has_table_privilege('authenticated','public.research_question_exposures','INSERT')
     or has_table_privilege('anon','public.research_question_exposures','SELECT') then
    raise exception 'Direct access to the question eligibility ledger was granted';
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public' and p.proname='research_capture_question_eligibility'
      and (has_function_privilege('authenticated',p.oid,'EXECUTE')
        or has_function_privilege('anon',p.oid,'EXECUTE'))) then
    raise exception 'Eligibility capture helper is directly executable by client roles';
  end if;
  if not exists (select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public' and p.proname='research_calculate_aggregate_snapshot'
      and has_function_privilege('authenticated',p.oid,'EXECUTE')
      and not has_function_privilege('anon',p.oid,'EXECUTE')) then
    raise exception 'Calculator execute grants are not restricted to authenticated users';
  end if;
end $$;
select 'research PostgreSQL runtime assertions passed' as result;


-- Exercise permission-denied behaviour under the authenticated role.
insert into auth.users(id) values ('10000000-0000-4000-8000-000000000001') on conflict do nothing;
insert into auth.users(id) values ('11000000-0000-4000-8000-000000000011') on conflict do nothing;
insert into auth.users(id) values ('12000000-0000-4000-8000-000000000012') on conflict do nothing;
insert into auth.users(id) values ('13000000-0000-4000-8000-000000000013') on conflict do nothing;
insert into auth.users(id) values ('14000000-0000-4000-8000-000000000014') on conflict do nothing;
insert into auth.users(id) values ('15000000-0000-4000-8000-000000000015') on conflict do nothing;
insert into public.vdcs(id) values ('20000000-0000-4000-8000-000000000002') on conflict do nothing;
insert into public.vdcs(id) values ('21000000-0000-4000-8000-000000000021') on conflict do nothing;
insert into public.members(id,full_name,status,user_id,vdc_id) values
 ('10000000-0000-4000-8000-000000000001','Synthetic enumerator','approved','10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000002'),
 ('11000000-0000-4000-8000-000000000011','Synthetic reviewer','approved','11000000-0000-4000-8000-000000000011','20000000-0000-4000-8000-000000000002'),
 ('14000000-0000-4000-8000-000000000014','Synthetic auditor','approved','14000000-0000-4000-8000-000000000014','20000000-0000-4000-8000-000000000002')
on conflict (id) do nothing;
insert into public.user_accounts(id,member_id,account_status) values
 ('10000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','active'),
 ('11000000-0000-4000-8000-000000000011','11000000-0000-4000-8000-000000000011','active'),
 ('14000000-0000-4000-8000-000000000014','14000000-0000-4000-8000-000000000014','active')
on conflict (id) do nothing;
insert into public.research_device_registrations(
 id,vdc_id,user_id,device_label,platform,key_algorithm,public_key_jwk,public_key_fingerprint,
 proof_algorithm,proof_signing_public_key_jwk,proof_signing_fingerprint,assurance_level,
 status,proof_verified_at,approved_by,approved_at,approval_reason
) values
 ('19000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001','Synthetic enumerator device','pwa','ECDH-P256',jsonb_build_object('kty','EC','crv','P-256','x',repeat('A',43),'y',repeat('B',43)),repeat('a',64),'ECDSA-P256-SHA256',jsonb_build_object('kty','EC','crv','P-256','x',repeat('C',43),'y',repeat('D',43)),repeat('b',64),'unverified','active',now(),'15000000-0000-4000-8000-000000000015',now(),'Synthetic runtime fixture'),
 ('19000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000002','11000000-0000-4000-8000-000000000011','Synthetic reviewer device','pwa','ECDH-P256',jsonb_build_object('kty','EC','crv','P-256','x',repeat('E',43),'y',repeat('F',43)),repeat('c',64),'ECDSA-P256-SHA256',jsonb_build_object('kty','EC','crv','P-256','x',repeat('G',43),'y',repeat('H',43)),repeat('d',64),'unverified','active',now(),'15000000-0000-4000-8000-000000000015',now(),'Synthetic runtime fixture'),
 ('19000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000002','14000000-0000-4000-8000-000000000014','Synthetic auditor device','pwa','ECDH-P256',jsonb_build_object('kty','EC','crv','P-256','x',repeat('I',43),'y',repeat('J',43)),repeat('e',64),'ECDSA-P256-SHA256',jsonb_build_object('kty','EC','crv','P-256','x',repeat('K',43),'y',repeat('L',43)),repeat('f',64),'unverified','active',now(),'15000000-0000-4000-8000-000000000015',now(),'Synthetic runtime fixture')
on conflict (id) do nothing;
insert into public.research_studies(vdc_id,study_code,title,purpose,created_by)
values ('20000000-0000-4000-8000-000000000002','RUNTIME-TEST','Runtime test','Synthetic permission test','10000000-0000-4000-8000-000000000001');
insert into public.research_studies(vdc_id,study_code,title,purpose,created_by)
values ('21000000-0000-4000-8000-000000000021','RUNTIME-OTHER-VDC','Other VDC study','Tenant isolation test','10000000-0000-4000-8000-000000000001');

-- External statistics register: synthetic tenant, geography and append-only checks.
insert into public.research_external_sources(
 vdc_id,source_code,publisher,title,source_type,access_classification,source_url,created_by
) values (
 '20000000-0000-4000-8000-000000000002','EXT-RUNTIME','Synthetic publisher',
 'Synthetic source','official_statistical_agency','public_report_table',
 'https://example.invalid/source','10000000-0000-4000-8000-000000000001'
);

do $external_register_test$
declare v_source uuid; v_observation uuid;
begin
 select id into v_source from public.research_external_sources
 where vdc_id='20000000-0000-4000-8000-000000000002' and source_code='EXT-RUNTIME';

 begin
  insert into public.research_external_observations(
   vdc_id,source_id,indicator_code,indicator_name,original_value,unit,
   geography_level,source_geography_label,reference_period_label,evidence_type,created_by
  ) values (
   '21000000-0000-4000-8000-000000000021',v_source,'CROSS-VDC','Cross tenant',
   '1','count','country','Gambia','2026','official_census',
   '10000000-0000-4000-8000-000000000001'
  );
  raise exception 'External observation accepted a source from another VDC';
 exception when foreign_key_violation then
  null;
 end;

 begin
  insert into public.research_external_observations(
   vdc_id,source_id,indicator_code,indicator_name,numeric_value,unit,
   geography_level,source_geography_label,reference_period_label,evidence_type,
   local_relevance,created_by
  ) values (
   '20000000-0000-4000-8000-000000000002',v_source,'FALSE-LOCAL','False local',
   5,'persons','country','Gambia','2026','official_census',
   'village_geography_verified','10000000-0000-4000-8000-000000000001'
  );
  raise exception 'Non-settlement geography was labelled village-specific';
 exception when check_violation then
  null;
 end;

 insert into public.research_external_observations(
  vdc_id,source_id,indicator_code,indicator_name,numeric_value,unit,
  geography_level,source_geography_label,reference_period_label,evidence_type,created_by
 ) values (
  '20000000-0000-4000-8000-000000000002',v_source,'EXT-TEST','Synthetic external indicator',
  12,'households','district','Lower Baddib','2026','official_census',
  '10000000-0000-4000-8000-000000000001'
 ) returning id into v_observation;

 insert into public.research_external_statistics_events(
  vdc_id,observation_id,event_type,actor_user_id
 ) values (
  '20000000-0000-4000-8000-000000000002',v_observation,'created',
  '10000000-0000-4000-8000-000000000001'
 );

 begin
  update public.research_external_statistics_events
  set reason='tampered' where observation_id=v_observation;
  raise exception 'External statistics event history allowed UPDATE';
 exception when sqlstate '55000' then
  if sqlerrm <> 'EXTERNAL_STATISTICS_EVENT_IMMUTABLE' then raise; end if;
 end;
end $external_register_test$;

set role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false);
do $$
declare v_count integer;
begin
  select count(*) into v_count from public.research_studies
  where study_code='RUNTIME-TEST';
  if v_count <> 0 then raise exception 'RLS exposed a study to an unauthorised authenticated user'; end if;

  begin
    insert into public.research_studies(vdc_id,study_code,title,purpose,created_by)
    values ('20000000-0000-4000-8000-000000000002','RUNTIME-DENIED','Denied test','Should fail','10000000-0000-4000-8000-000000000001');
    raise exception 'RLS allowed an unauthorised authenticated user to create a study';
  exception when insufficient_privilege then
    null;
  end;

  begin
    perform public.research_create_finding(
      '20000000-0000-4000-8000-000000000002',
      '30000000-0000-4000-8000-000000000003',
      'Denied finding','Must not be created',null,null
    );
    raise exception 'Research RPC allowed a user without manage_research permission';
  exception when insufficient_privilege then
    null;
  end;
end $$;
reset role;

-- Prepare a synthetic assigned study and published instrument for authorised-path testing.
update public.research_studies
set status='active'
where study_code='RUNTIME-TEST'
  and vdc_id='20000000-0000-4000-8000-000000000002';

insert into public.research_questionnaires(
  id,vdc_id,questionnaire_code,title,category,created_by
) values (
  '40000000-0000-4000-8000-000000000004',
  '20000000-0000-4000-8000-000000000002',
  'RUNTIME-Q','Runtime questionnaire','population',
  '10000000-0000-4000-8000-000000000001'
);

insert into public.research_questionnaire_versions(
  id,vdc_id,questionnaire_id,version_number,status,consent_text,created_by
) values (
  '50000000-0000-4000-8000-000000000005',
  '20000000-0000-4000-8000-000000000002',
  '40000000-0000-4000-8000-000000000004',
  1,'draft','Synthetic test consent text',
  '10000000-0000-4000-8000-000000000001'
);

insert into public.research_questionnaires(
  id,vdc_id,questionnaire_code,title,category,created_by
) values (
  '41000000-0000-4000-8000-000000000041',
  '21000000-0000-4000-8000-000000000021',
  'RUNTIME-Q-B','Other VDC questionnaire','population',
  '10000000-0000-4000-8000-000000000001'
);

do $$
begin
  begin
    insert into public.research_study_instruments(
      vdc_id,study_id,questionnaire_id,questionnaire_version_id
    ) values (
      '20000000-0000-4000-8000-000000000002',
      (select id from public.research_studies where study_code='RUNTIME-TEST'),
      '41000000-0000-4000-8000-000000000041',
      '50000000-0000-4000-8000-000000000005'
    );
    raise exception 'Composite foreign key allowed a cross-VDC questionnaire link';
  exception when foreign_key_violation then
    null;
  end;
end $$;

insert into public.research_questions(
  id,vdc_id,questionnaire_version_id,question_code,question_text,response_type,is_required
) values (
  '60000000-0000-4000-8000-000000000006',
  '20000000-0000-4000-8000-000000000002',
  '50000000-0000-4000-8000-000000000005',
  'TEST-ANSWER','Synthetic answer','short_text',false
);

insert into public.research_questions(
  id,vdc_id,questionnaire_version_id,question_code,question_text,response_type,is_required
) values (
  '63000000-0000-4000-8000-000000000036',
  '20000000-0000-4000-8000-000000000002',
  '50000000-0000-4000-8000-000000000005',
  'TEST-AGE','Synthetic numeric age','integer',false
);

insert into public.research_questions(
  id,vdc_id,questionnaire_version_id,question_code,question_text,response_type,is_required
) values (
  '62000000-0000-4000-8000-000000000026',
  '20000000-0000-4000-8000-000000000002',
  '50000000-0000-4000-8000-000000000005',
  'TEST-HIDDEN','Synthetic conditionally hidden question','short_text',false
);
insert into public.research_questions(
 id,vdc_id,questionnaire_version_id,question_code,question_text,response_type,is_required,display_order
) values
 ('64000000-0000-4000-8000-000000000046','20000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000005','TEST-MULTI','Synthetic multiple-choice test','multiple_choice',false,40),
 ('65000000-0000-4000-8000-000000000056','20000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000005','TEST-CHOICE','Synthetic single-choice test','single_choice',false,50),
 ('66000000-0000-4000-8000-000000000066','20000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000005','TEST-BOOL','Synthetic boolean test','boolean',false,60),
 ('67000000-0000-4000-8000-000000000076','20000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000005','TEST-DATE','Synthetic date test','date',false,70);
insert into public.research_question_options(
 vdc_id,questionnaire_version_id,question_id,option_code,option_label,display_order
) values
 ('20000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000005','64000000-0000-4000-8000-000000000046','BOREHOLE','Borehole',1),
 ('20000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000005','64000000-0000-4000-8000-000000000046','WELL','Well',2),
 ('20000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000005','64000000-0000-4000-8000-000000000046','PIPE','Pipe',3),
 ('20000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000005','65000000-0000-4000-8000-000000000056','A','Option A',1),
 ('20000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000005','65000000-0000-4000-8000-000000000056','B','Option B',2);
 
-- Only closed categorical/boolean questions explicitly reviewed for aggregation
-- are allowed into plaintext response storage in these synthetic fixtures.
update public.research_questions
set storage_classification='aggregate_safe'
where id in (
 '64000000-0000-4000-8000-000000000046',
 '65000000-0000-4000-8000-000000000056',
 '66000000-0000-4000-8000-000000000066'
);


insert into public.research_question_rules(
  vdc_id,questionnaire_version_id,source_question_id,target_question_id,
  rule_type,operator,comparison_value
) values (
  '20000000-0000-4000-8000-000000000002',
  '50000000-0000-4000-8000-000000000005',
  '66000000-0000-4000-8000-000000000066',
  '62000000-0000-4000-8000-000000000026',
  'hide','equals','true'::jsonb
);

insert into public.research_questions(
  id,vdc_id,questionnaire_version_id,question_code,question_text,
  response_type,is_required,is_sensitive,sensitivity_reason
) values (
  '61000000-0000-4000-8000-000000000016',
  '20000000-0000-4000-8000-000000000002',
  '50000000-0000-4000-8000-000000000005',
  'TEST-SENSITIVE','Optional synthetic sensitive answer',
  'short_text',false,true,'Optional sensitive-data access test'
);

do $publish_runtime_questionnaire$
begin
 perform set_config('app.test_allowed_vdc','20000000-0000-4000-8000-000000000002',true);
 perform set_config('app.test_allowed_permissions','manage_research',true);
 perform public.research_publish_questionnaire_version('50000000-0000-4000-8000-000000000005');
end;
$publish_runtime_questionnaire$;

insert into public.research_study_instruments(
  vdc_id,study_id,questionnaire_id,questionnaire_version_id
) values (
  '20000000-0000-4000-8000-000000000002',
  (select id from public.research_studies where study_code='RUNTIME-TEST'),
  '40000000-0000-4000-8000-000000000004',
  '50000000-0000-4000-8000-000000000005'
);

insert into public.research_assignments(
  vdc_id,study_id,assigned_to,assigned_by,status,starts_at,ends_at
) values (
  '20000000-0000-4000-8000-000000000002',
  (select id from public.research_studies where study_code='RUNTIME-TEST'),
  '10000000-0000-4000-8000-000000000001',
  '10000000-0000-4000-8000-000000000001',
  'active',now()-interval '1 minute',now()+interval '1 hour'
);

-- Exercise staged per-device envelopes, complete assigned-device coverage,
-- retrieval isolation, historical key retention and guarded revocation.
do $study_key_envelope_runtime$
declare
 v_vdc uuid := '20000000-0000-4000-8000-000000000002';
 v_study uuid;
 v_version_one uuid;
 v_version_two uuid;
 v_envelope_id uuid;
 v_assignment_id uuid;
 v_envelope record;
 v_ephemeral jsonb := jsonb_build_object('kty','EC','crv','P-256','x',repeat('A',43),'y',repeat('B',43));
begin
 select id into v_study from public.research_studies where study_code='RUNTIME-TEST';
 perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('app.test_allowed_vdc',v_vdc::text,true);
 perform set_config('app.test_allowed_permissions','manage_research',true);

 begin
  perform public.research_create_study_key_version(v_vdc,v_study,2,'Synthetic skipped version');
  raise exception 'Study key version sequence accepted a skipped version';
 exception when invalid_parameter_value then null;
 end;

 v_version_one:=public.research_create_study_key_version(v_vdc,v_study,1,'Synthetic first key version');
 begin
  perform public.research_store_study_key_envelope(
   v_vdc,v_study,1,'19000000-0000-4000-8000-000000000001',repeat('f',64),
   v_ephemeral,repeat('A',43),repeat('B',54)
  );
  raise exception 'Study key envelope accepted a mismatched recipient fingerprint';
 exception when insufficient_privilege then null;
 end;

 v_envelope_id:=public.research_store_study_key_envelope(
  v_vdc,v_study,1,'19000000-0000-4000-8000-000000000001',repeat('a',64),
  v_ephemeral,repeat('A',43),repeat('B',54)
 );
 if public.research_store_study_key_envelope(
  v_vdc,v_study,1,'19000000-0000-4000-8000-000000000001',repeat('a',64),
  v_ephemeral,repeat('A',43),repeat('B',54)
 ) is distinct from v_envelope_id then
  raise exception 'Idempotent study key envelope retry changed the stored envelope';
 end if;
 perform public.research_activate_study_key_version(v_vdc,v_study,1,'Synthetic initial activation');

 perform set_config('app.test_allowed_permissions','collect_research',true);
 select * into v_envelope from public.research_get_study_key_envelope(
  v_vdc,v_study,1,'19000000-0000-4000-8000-000000000001'
 );
 if v_envelope.wrapped_study_key is distinct from repeat('B',54)
  or v_envelope.recipient_device_registration_id is distinct from '19000000-0000-4000-8000-000000000001'::uuid then
  raise exception 'Study key retrieval returned the wrong device envelope';
 end if;
 begin
  perform * from public.research_get_study_key_envelope(
   v_vdc,v_study,1,'19000000-0000-4000-8000-000000000002'
  );
  raise exception 'A user retrieved another users device envelope';
 exception when insufficient_privilege then null;
 end;

 perform set_config('app.test_allowed_permissions','manage_research',true);
 v_version_two:=public.research_create_study_key_version(v_vdc,v_study,2,'Synthetic rotation');
 perform public.research_store_study_key_envelope(
  v_vdc,v_study,2,'19000000-0000-4000-8000-000000000001',repeat('a',64),
  v_ephemeral,repeat('C',43),repeat('D',54)
 );
 perform public.research_store_study_key_envelope(
  v_vdc,v_study,2,'19000000-0000-4000-8000-000000000002',repeat('c',64),
  v_ephemeral,repeat('E',43),repeat('F',54)
 );
 perform public.research_store_study_key_envelope(
  v_vdc,v_study,2,'19000000-0000-4000-8000-000000000003',repeat('e',64),
  v_ephemeral,repeat('G',43),repeat('H',54)
 );
 perform public.research_activate_study_key_version(v_vdc,v_study,2,'Synthetic second version activation');
 v_assignment_id:=public.research_assign_enumerator(
  v_vdc,v_study,'11000000-0000-4000-8000-000000000011',
  now()-interval '1 minute',now()+interval '1 hour',jsonb_build_object('area','synthetic-test')
 );
 if not exists (
  select 1 from public.research_study_events e
  where e.id is not null and e.vdc_id=v_vdc and e.study_id=v_study
   and e.event_type='enumerator_assigned'
   and e.event_data->>'assignment_id'=v_assignment_id::text
 ) then
  raise exception 'Enumerator assignment was not recorded in the immutable study event ledger';
 end if;
 begin
  perform public.research_assign_enumerator(
   v_vdc,v_study,'11000000-0000-4000-8000-000000000011',
   now()-interval '1 minute',now()+interval '1 hour',jsonb_build_object('area','duplicate')
  );
  raise exception 'Overlapping active enumerator assignment was accepted';
 exception when unique_violation then null;
 end;
 begin
  perform public.research_revoke_study_key_version(v_vdc,v_study,2,'Cannot revoke active key');
  raise exception 'Active study key version was revoked';
 exception when object_not_in_prerequisite_state then null;
 end;
 perform public.research_revoke_study_key_version(v_vdc,v_study,1,'Synthetic unused retired key revocation');
 begin
  perform * from public.research_get_study_key_envelope(
   v_vdc,v_study,1,'19000000-0000-4000-8000-000000000001'
  );
  raise exception 'Revoked study key envelope remained retrievable';
 exception when object_not_in_prerequisite_state then null;
 end;
end;
$study_key_envelope_runtime$;

select set_config('app.research_publish_authorized','on',false);
update public.research_questionnaire_versions
set status='published',immutable_at=now(),
    published_by='10000000-0000-4000-8000-000000000001',published_at=now()
where id='50000000-0000-4000-8000-000000000005';

-- Exercise study creation, instrument attachment, state transitions and audit events.
set role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false);
select set_config('app.test_allowed_permissions','manage_research',false);
select set_config('app.test_allowed_vdc','20000000-0000-4000-8000-000000000002',false);
do $study_management$
declare v_study_id uuid; v_empty_study_id uuid; v_instrument_id uuid; v_event_count integer;
begin
 v_study_id:=public.research_create_study(
  '20000000-0000-4000-8000-000000000002','STUDY-RPC-TEST',
  'Study RPC synthetic test','Synthetic purpose used only to exercise study management.',
  'Synthetic runtime methodology',date '2026-01-01',date '2026-12-31'
 );
 v_empty_study_id:=public.research_create_study(
  '20000000-0000-4000-8000-000000000002','STUDY-NO-INSTRUMENT',
  'Study without instrument','Synthetic purpose to test activation prerequisites.',
  null,null,null
 );
 begin
  perform public.research_transition_study(
   '20000000-0000-4000-8000-000000000002',v_empty_study_id,'active','must be blocked'
  );
  raise exception 'Study activated without a published questionnaire instrument';
 exception when object_not_in_prerequisite_state then null;
 end;
 v_instrument_id:=public.research_attach_study_instrument(
  '20000000-0000-4000-8000-000000000002',v_study_id,
  '50000000-0000-4000-8000-000000000005',true
 );
 if v_instrument_id is null then raise exception 'Published questionnaire attachment failed'; end if;
 perform public.research_transition_study(
  '20000000-0000-4000-8000-000000000002',v_study_id,'active',null
 );
 begin
  perform public.research_update_study(
   '20000000-0000-4000-8000-000000000002',v_study_id,
   'Invalid active edit','This update must be rejected because the study is active.',null,null,null
  );
  raise exception 'Active study configuration was editable without pausing';
 exception when object_not_in_prerequisite_state then null;
 end;
 perform public.research_transition_study(
  '20000000-0000-4000-8000-000000000002',v_study_id,'paused','Synthetic pause'
 );
 perform public.research_update_study(
  '20000000-0000-4000-8000-000000000002',v_study_id,
  'Study RPC synthetic test revised','Updated synthetic purpose used only in runtime tests.',
  'Revised synthetic methodology',date '2026-01-01',date '2026-12-31'
 );
 perform public.research_transition_study(
  '20000000-0000-4000-8000-000000000002',v_study_id,'active',null
 );
 perform public.research_transition_study(
  '20000000-0000-4000-8000-000000000002',v_study_id,'completed',null
 );
 perform public.research_transition_study(
  '20000000-0000-4000-8000-000000000002',v_study_id,'archived',null
 );
 select count(*) into v_event_count from public.research_study_events
 where study_id=v_study_id and vdc_id='20000000-0000-4000-8000-000000000002';
 if v_event_count<>8 then
  raise exception 'Study lifecycle audit trail expected 8 events, found %',v_event_count;
 end if;
 if not exists(select 1 from public.research_studies where id=v_study_id
  and status='archived' and title='Study RPC synthetic test revised') then
  raise exception 'Study lifecycle final state or metadata update is incorrect';
 end if;
end $study_management$;
reset role;

-- Exercise permitted interview creation, response saving, idempotent retry and submission.
set role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false);
select set_config('app.test_allowed_permissions','collect_research',false);
select set_config('app.test_allowed_vdc','20000000-0000-4000-8000-000000000002',false);
do $interview_workflow$
declare
  v_interview_id uuid;
  v_saved integer;
  v_revision integer;
  v_retry_saved integer;
  v_retry_revision integer;
  v_sensitive_response_id uuid;
  v_encrypted_response_id uuid;
  v_encrypted_retry_id uuid;
  v_encrypted_revision integer;
  v_encrypted_retry_revision integer;
  v_ciphertext text;
  v_status text;
begin
  if exists (select 1 from public.research_studies where study_code='RUNTIME-OTHER-VDC') then
    raise exception 'RLS exposed another VDC study to this authenticated user';
  end if;

  begin
    perform public.research_create_finding(
      '21000000-0000-4000-8000-000000000021',
      (select id from public.research_studies where study_code='RUNTIME-OTHER-VDC'),
      'Cross-tenant finding','Must be denied',null,null
    );
    raise exception 'Permission stub allowed a cross-VDC research RPC';
  exception when insufficient_privilege then
    null;
  end;

  begin
    perform public.research_create_finding(
      '20000000-0000-4000-8000-000000000002',
      (select id from public.research_studies where study_code='RUNTIME-TEST'),
      'Collection-only finding','Must be denied',null,null
    );
    raise exception 'collect_research permission incorrectly granted manage_research capability';
  exception when insufficient_privilege then
    null;
  end;

  v_interview_id := public.research_create_interview(
    '20000000-0000-4000-8000-000000000002',
    (select id from public.research_studies where study_code='RUNTIME-TEST'),
    '50000000-0000-4000-8000-000000000005',
    (select id from public.research_assignments
      where study_id=(select id from public.research_studies where study_code='RUNTIME-TEST')
      limit 1),
    'individual',array['farmer']::text[],
    '70000000-0000-4000-8000-000000000007',true,'verbal'
  );

  begin
    perform * from public.research_save_response_batch(
      v_interview_id,1,'81000000-0000-4000-8000-000000000081',
      jsonb_build_array(jsonb_build_object(
        'question_id','60000000-0000-4000-8000-000000000006',
        'answer_status','answered','answer_value','plaintext must be rejected'
      ))
    );
    raise exception 'Protected free-text answer was accepted into plaintext response storage';
  exception when insufficient_privilege then
    null;
  end;

  select b.saved_count,b.new_revision into v_saved,v_revision
  from public.research_save_response_batch(
    v_interview_id,1,'80000000-0000-4000-8000-000000000008',
    jsonb_build_array(
      jsonb_build_object(
        'question_id','66000000-0000-4000-8000-000000000066',
        'answer_status','answered','answer_value',true
      ),
      jsonb_build_object(
        'question_id','65000000-0000-4000-8000-000000000056',
        'answer_status','answered','answer_value','A'
      )
    )
  ) b;

  if v_saved<>2 or v_revision<>2 then
    raise exception 'Response batch did not save exactly two answers at revision 2';
  end if;

  select b.saved_count,b.new_revision into v_retry_saved,v_retry_revision
  from public.research_save_response_batch(
    v_interview_id,1,'80000000-0000-4000-8000-000000000008',
    jsonb_build_array(
      jsonb_build_object(
        'question_id','66000000-0000-4000-8000-000000000066',
        'answer_status','answered','answer_value',true
      ),
      jsonb_build_object(
        'question_id','65000000-0000-4000-8000-000000000056',
        'answer_status','answered','answer_value','A'
      )
    )
  ) b;

  if v_retry_saved<>2 or v_retry_revision<>2 then
    raise exception 'Idempotent retry changed the original two-answer batch result';
  end if;

  select r.response_id,r.new_revision
    into v_encrypted_response_id,v_encrypted_revision
  from public.research_save_encrypted_response_from_device(
    v_interview_id,2,'82000000-0000-4000-8000-000000000082',
    '60000000-0000-4000-8000-000000000006',
    'QUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFB',
    '2','19000000-0000-4000-8000-000000000001',false,null,null
  ) r;
  if v_encrypted_response_id is null or v_encrypted_revision<>3 then
    raise exception 'Protected encrypted answer did not save at interview revision 3';
  end if;
  select r.response_id,r.new_revision
    into v_encrypted_retry_id,v_encrypted_retry_revision
  from public.research_save_encrypted_response_from_device(
    v_interview_id,2,'82000000-0000-4000-8000-000000000082',
    '60000000-0000-4000-8000-000000000006',
    'QUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFB',
    '2','19000000-0000-4000-8000-000000000001',false,null,null
  ) r;
  if v_encrypted_retry_id is distinct from v_encrypted_response_id
    or v_encrypted_retry_revision<>3 then
    raise exception 'Encrypted response idempotent retry changed its original result';
  end if;

  begin
    perform * from public.research_save_encrypted_response_from_device(
      v_interview_id,3,'83000000-0000-4000-8000-000000000083',
      '60000000-0000-4000-8000-000000000006',
      'QkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJC',
      '2','19000000-0000-4000-8000-000000000001',true,
      'This question is not sensitive','This scope is not applicable'
    );
    raise exception 'Protected question incorrectly accepted sensitive-data consent fields';
  exception when invalid_parameter_value then
    null;
  end;

  begin
    perform * from public.research_save_encrypted_response_from_device(
      v_interview_id,2,'84000000-0000-4000-8000-000000000084',
      '60000000-0000-4000-8000-000000000006',
      'QkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJCQkJC',
      '2','19000000-0000-4000-8000-000000000001',false,null,null
    );
    raise exception 'Encrypted response accepted a stale interview revision';
  exception when serialization_failure then
    null;
  end;

  begin
    perform * from public.research_save_response_batch(
      v_interview_id,1,'90000000-0000-4000-8000-000000000009',
      jsonb_build_array(jsonb_build_object(
        'question_id','66000000-0000-4000-8000-000000000066',
        'answer_status','answered','answer_value',false
      ))
    );
    raise exception 'Stale response revision was not rejected';
  exception when serialization_failure then
    null;
  end;

  v_sensitive_response_id := public.research_save_sensitive_response_from_device(
    v_interview_id,'61000000-0000-4000-8000-000000000016',
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    '2','Synthetic sensitive-data test purpose',
    'Synthetic optional test scope',true,'19000000-0000-4000-8000-000000000001'
  );

  begin
    perform count(*) from public.research_sensitive_responses;
    raise exception 'Enumerator received direct access to sensitive response table';
  exception when insufficient_privilege then
    null;
  end;

  v_status := public.research_submit_interview(v_interview_id,4);
  if v_status<>'submitted' then
    raise exception 'Interview submission did not reach submitted state';
  end if;

  if not exists (
    select 1 from public.research_interviews
    where id=v_interview_id and status='submitted' and revision_number=5
  ) then
    raise exception 'Submitted interview state or revision is incorrect';
  end if;

  perform set_config('request.jwt.claim.sub','11000000-0000-4000-8000-000000000011',true);
  perform set_config('app.test_allowed_permissions','review_research,verify_research',true);
  v_status := public.research_start_review(v_interview_id);
  if v_status<>'under_review' then
    raise exception 'Independent reviewer could not start review';
  end if;

  begin
    perform public.research_verify_interview(v_interview_id);
    raise exception 'A reviewer was allowed to verify their own review';
  exception when insufficient_privilege then
    null;
  end;

  perform set_config('request.jwt.claim.sub','12000000-0000-4000-8000-000000000012',true);
  perform set_config('app.test_allowed_permissions','verify_research',true);
  v_status := public.research_verify_interview(v_interview_id);
  if v_status<>'verified' then
    raise exception 'Independent verifier could not verify the interview';
  end if;

  if not exists (select 1 from public.research_interviews where id=v_interview_id and status='verified') then
    raise exception 'Interview did not reach verified state';
  end if;

  perform set_config('request.jwt.claim.sub','11000000-0000-4000-8000-000000000011',true);
  perform set_config('app.test_allowed_permissions','review_research',true);
  begin
    perform * from public.research_read_sensitive_response_from_device(
      v_sensitive_response_id,'Unauthorised synthetic read attempt','19000000-0000-4000-8000-000000000002'
    );
    raise exception 'Reviewer without restricted-data permission read sensitive response';
  exception when insufficient_privilege then
    null;
  end;

  perform set_config('request.jwt.claim.sub','14000000-0000-4000-8000-000000000014',true);
  perform set_config('app.test_allowed_permissions','view_restricted_research,audit_research_history,view_research',true);
  select r.ciphertext_base64 into v_ciphertext
  from public.research_read_sensitive_response_from_device(
    v_sensitive_response_id,'Approved synthetic security audit','19000000-0000-4000-8000-000000000003'
  ) r;
  if v_ciphertext is distinct from 'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA' then
    raise exception 'Restricted read did not return the original encrypted payload';
  end if;
  if not exists (
    select 1 from public.research_access_events
    where actor_user_id='14000000-0000-4000-8000-000000000014'
      and action='view_sensitive_response'
      and target_record_id=v_sensitive_response_id
      and purpose='Approved synthetic security audit'
  ) then
    raise exception 'Restricted sensitive-response read was not audited';
  end if;
end $interview_workflow$;
reset role;

-- Inspect the ciphertext/plaintext boundary as the database test owner, not as
-- the authenticated enumerator whose direct table access must remain denied.
do $encrypted_storage_assertions$
begin
  if not exists (
    select 1 from public.research_sensitive_responses sr
    join public.research_interviews i on i.id=sr.interview_id and i.vdc_id=sr.vdc_id
    where i.client_submission_id='70000000-0000-4000-8000-000000000007'
      and sr.question_id='60000000-0000-4000-8000-000000000006'
      and sr.key_version='2'
      and sr.consent_confirmed=false and sr.consent_confirmed_at is null
      and sr.consent_purpose is null and sr.consent_scope is null
      and encode(sr.ciphertext,'base64')='QUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFBQUFB'
  ) then
    raise exception 'Protected encrypted answer was not stored as ciphertext without sensitive-data consent fields';
  end if;
  if exists (
    select 1 from public.research_responses r
    join public.research_interviews i on i.id=r.interview_id and i.vdc_id=r.vdc_id
    where i.client_submission_id='70000000-0000-4000-8000-000000000007'
      and r.question_id='60000000-0000-4000-8000-000000000006'
  ) then
    raise exception 'Protected encrypted answer was also written to plaintext response storage';
  end if;
end $encrypted_storage_assertions$;

-- Verify that submission captured exactly one eligible non-sensitive question
-- at the committed revision and did not create an exposure for the sensitive item.
do $eligibility_check$
declare v_count integer;
begin
  select count(*) into v_count
  from public.research_question_exposures e
  join public.research_interviews i on i.id=e.interview_id and i.vdc_id=e.vdc_id
  join public.research_questions q on q.id=e.question_id and q.vdc_id=e.vdc_id
  where i.client_submission_id='70000000-0000-4000-8000-000000000007'
    and i.enumerator_user_id='10000000-0000-4000-8000-000000000001'
    and i.study_id=(select id from public.research_studies where study_code='RUNTIME-TEST')
    and i.status='verified'
    and e.interview_revision_number=i.revision_number
    and e.eligibility_status='eligible'
    and not q.is_sensitive;
  if v_count<>6 then
    raise exception 'Expected six eligible non-sensitive exposures at verified revision, found %',v_count;
  end if;
  if not exists (
    select 1 from public.research_question_exposures e
    join public.research_questions q on q.id=e.question_id and q.vdc_id=e.vdc_id
    join public.research_interviews i on i.id=e.interview_id and i.vdc_id=e.vdc_id
    where i.enumerator_user_id='10000000-0000-4000-8000-000000000001'
      and i.status='verified' and e.interview_revision_number=i.revision_number
      and q.question_code='TEST-HIDDEN' and e.eligibility_status='hidden_by_rule'
  ) then
    raise exception 'Conditional hide rule was not captured in the eligibility ledger';
  end if;
  if exists (
    select 1 from public.research_question_exposures e
    join public.research_questions q on q.id=e.question_id and q.vdc_id=e.vdc_id
    where q.is_sensitive
  ) then
    raise exception 'Sensitive question was captured in the general eligibility ledger';
  end if;

end $eligibility_check$;

-- Exercise consent withdrawal, scheduled retention and irreversible identity anonymisation.
set role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false);
select set_config('app.test_allowed_permissions','collect_research',false);
select set_config('app.test_allowed_vdc','20000000-0000-4000-8000-000000000002',false);
do $$
declare
  v_withdraw_key uuid;
  v_retention_key uuid;
  v_withdraw_interview uuid;
  v_retention_interview uuid;
  v_old_key uuid;
  v_sensitive_withdraw_id uuid;
  v_ciphertext text;
  v_status text;
  v_count integer;
begin
  begin
    perform public.research_create_private_respondent_from_device(
      '20000000-0000-4000-8000-000000000002',
      (select id from public.research_studies where study_code='RUNTIME-TEST'),
      '50000000-0000-4000-8000-000000000005',
      '71000000-0000-4000-8000-000000000071','individual',
      'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
      '2','verbal','synthetic test only','withdrawal test scope',
      'Altered wording must not be accepted','19000000-0000-4000-8000-000000000001'
    );
    raise exception 'Private respondent accepted consent wording different from the published version';
  exception when invalid_parameter_value then
    null;
  end;

  v_withdraw_key := public.research_create_private_respondent_from_device(
    '20000000-0000-4000-8000-000000000002',
    (select id from public.research_studies where study_code='RUNTIME-TEST'),
    '50000000-0000-4000-8000-000000000005',
    '71000000-0000-4000-8000-000000000071','individual',
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    '2','verbal','synthetic test only','withdrawal test scope',
    'Synthetic test consent text','19000000-0000-4000-8000-000000000001'
  );

  v_withdraw_interview := public.research_create_interview(
    '20000000-0000-4000-8000-000000000002',
    (select id from public.research_studies where study_code='RUNTIME-TEST'),
    '50000000-0000-4000-8000-000000000005',
    (select id from public.research_assignments where assigned_to='10000000-0000-4000-8000-000000000001' limit 1),
    'individual',array['test']::text[],
    '72000000-0000-4000-8000-000000000072',true,'verbal',v_withdraw_key
  );

  perform * from public.research_save_response_batch(
    v_withdraw_interview,1,'73000000-0000-4000-8000-000000000073',
    jsonb_build_array(jsonb_build_object(
      'question_id','66000000-0000-4000-8000-000000000066',
      'answer_status','answered','answer_value',true
    ))
  );
  v_sensitive_withdraw_id := public.research_save_sensitive_response_from_device(
    v_withdraw_interview,'61000000-0000-4000-8000-000000000016',
    'AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA',
    '2','synthetic test only','withdrawal test scope',true,'19000000-0000-4000-8000-000000000001'
  );

  v_status := public.research_withdraw_respondent_consent(
    '20000000-0000-4000-8000-000000000002',v_withdraw_key,
    'Synthetic test participant withdrew consent'
  );
  if v_status<>'withdrawn' then raise exception 'Consent withdrawal did not complete'; end if;

  if public.research_withdraw_respondent_consent(
    '20000000-0000-4000-8000-000000000002',v_withdraw_key,
    'Repeated synthetic withdrawal request'
  )<>'already_withdrawn_or_unavailable' then
    raise exception 'Repeated consent withdrawal was not idempotent';
  end if;

  perform set_config('request.jwt.claim.sub','14000000-0000-4000-8000-000000000014',true);
  perform set_config('app.test_allowed_permissions','view_restricted_research,audit_research_history,view_research',true);
  begin
    perform * from public.research_read_private_respondent_from_device(
      '20000000-0000-4000-8000-000000000002',v_withdraw_key,
      'Synthetic post-withdrawal identity access check','19000000-0000-4000-8000-000000000003'
    );
    raise exception 'Withdrawn respondent identity remained readable';
  exception when sqlstate '55000' then
    null;
  end;
  begin
    perform * from public.research_read_sensitive_response_from_device(
      v_sensitive_withdraw_id,'Synthetic post-withdrawal sensitive answer check','19000000-0000-4000-8000-000000000003'
    );
    raise exception 'Withdrawn sensitive answer remained readable';
  exception when no_data_found then
    null;
  end;

  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
  perform set_config('app.test_allowed_permissions','collect_research',true);
  v_retention_key := public.research_create_private_respondent_from_device(
    '20000000-0000-4000-8000-000000000002',
    (select id from public.research_studies where study_code='RUNTIME-TEST'),
    '50000000-0000-4000-8000-000000000005',
    '74000000-0000-4000-8000-000000000074','household',
    'BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB',
    '2','written','synthetic test only','retention test scope',
    'Synthetic test consent text','19000000-0000-4000-8000-000000000001'
  );
  v_old_key := v_retention_key;

  v_retention_interview := public.research_create_interview(
    '20000000-0000-4000-8000-000000000002',
    (select id from public.research_studies where study_code='RUNTIME-TEST'),
    '50000000-0000-4000-8000-000000000005',
    (select id from public.research_assignments where assigned_to='10000000-0000-4000-8000-000000000001' limit 1),
    'household',array['test']::text[],
    '75000000-0000-4000-8000-000000000075',true,'written',v_retention_key
  );

  perform * from public.research_save_response_batch(
    v_retention_interview,1,'76000000-0000-4000-8000-000000000076',
    jsonb_build_array(jsonb_build_object(
      'question_id','66000000-0000-4000-8000-000000000066',
      'answer_status','answered','answer_value',true
    ))
  );

  begin
    perform public.research_schedule_respondent_retention(
      '20000000-0000-4000-8000-000000000002',v_retention_key,current_date
    );
    raise exception 'Enumerator without manage_research scheduled identity retention';
  exception when insufficient_privilege then
    null;
  end;

  perform set_config('request.jwt.claim.sub','13000000-0000-4000-8000-000000000013',true);
  perform set_config('app.test_allowed_permissions','manage_research',true);
  begin
    perform public.research_schedule_respondent_retention(
      '20000000-0000-4000-8000-000000000002',v_retention_key,current_date-1
    );
    raise exception 'Past retention review date was accepted';
  exception when invalid_parameter_value then
    null;
  end;
  perform public.research_schedule_respondent_retention(
    '20000000-0000-4000-8000-000000000002',v_retention_key,current_date+1
  );
  begin
    perform public.research_anonymise_expired_respondent(
      '20000000-0000-4000-8000-000000000002',v_retention_key,
      'Premature synthetic retention attempt'
    );
    raise exception 'Anonymisation was allowed before the scheduled review date';
  exception when sqlstate '55000' then
    null;
  end;
  if public.research_schedule_respondent_retention(
    '20000000-0000-4000-8000-000000000002',v_retention_key,current_date
  )<>current_date then raise exception 'Retention review date was not saved'; end if;

  v_status := public.research_anonymise_expired_respondent(
    '20000000-0000-4000-8000-000000000002',v_retention_key,
    'Synthetic test retention review completed'
  );
  if v_status<>'anonymised' then raise exception 'Due respondent identity was not anonymised'; end if;

  perform set_config('request.jwt.claim.sub','14000000-0000-4000-8000-000000000014',true);
  perform set_config('app.test_allowed_permissions','view_restricted_research,audit_research_history,view_research',true);
  begin
    perform * from public.research_read_private_respondent_from_device(
      '20000000-0000-4000-8000-000000000002',v_old_key,
      'Synthetic post-anonymisation identity access check','19000000-0000-4000-8000-000000000003'
    );
    raise exception 'Anonymised respondent remained identifiable by the old key';
  exception when no_data_found then
    null;
  end;

end $$;
reset role;

-- Owner-level assertions inspect private tables only after the authenticated RPC tests.
do $$
declare
  v_withdraw_respondent_id uuid;
  v_withdraw_interview_id uuid;
  v_anonymised_respondent_id uuid;
  v_anonymised_interview_id uuid;
begin
  select target_record_id into v_withdraw_respondent_id
  from public.research_access_events
  where action='consent_withdrawal'
    and purpose='Synthetic test participant withdrew consent'
  order by created_at desc limit 1;
  select interview_id into v_withdraw_interview_id
  from public.research_review_events
  where event_type='withdrawn' and decision='consent_withdrawn'
    and reason='Synthetic test participant withdrew consent'
  order by created_at desc limit 1;

  if not exists (
    select 1 from public.research_respondents_private
    where id=v_withdraw_respondent_id and consent_recorded=false
      and identity_ciphertext is null and consent_withdrawn_at is not null
      and client_identity_id<>'71000000-0000-4000-8000-000000000071'
  ) then raise exception 'Consent withdrawal did not erase and rotate private identity'; end if;
  if not exists (
    select 1 from public.research_interviews
    where id=v_withdraw_interview_id and status='withdrawn'
      and respondent_private_id is null and respondent_key is null
      and respondent_roles='{}'::text[] and consent_given=false
      and consent_method is null and consent_text_snapshot is null
  ) then raise exception 'Consent withdrawal did not scrub and unlink the interview'; end if;
  if exists (select 1 from public.research_responses where interview_id=v_withdraw_interview_id)
    or exists (select 1 from public.research_sensitive_responses where interview_id=v_withdraw_interview_id)
    or exists (select 1 from public.research_response_batches where interview_id=v_withdraw_interview_id) then
    raise exception 'Consent withdrawal left respondent-linked raw response material'; end if;
  if not exists (
    select 1 from public.research_review_events
    where interview_id=v_withdraw_interview_id and event_type='withdrawn'
      and actor_user_id='10000000-0000-4000-8000-000000000001'
  ) then raise exception 'Consent withdrawal review event is missing'; end if;

  select target_record_id into v_anonymised_respondent_id
  from public.research_access_events
  where action='identity_anonymisation'
    and purpose='Synthetic test retention review completed'
  order by created_at desc limit 1;
  select interview_id into v_anonymised_interview_id
  from public.research_review_events
  where event_type='withdrawn' and decision='retention_anonymisation'
    and reason='Synthetic test retention review completed'
  order by created_at desc limit 1;

  if not exists (
    select 1 from public.research_respondents_private
    where id=v_anonymised_respondent_id and consent_recorded=false
      and identity_ciphertext is null and identity_encryption_algorithm is null
      and identity_key_version is null and anonymised_at is not null
      and client_identity_id<>'74000000-0000-4000-8000-000000000074'
  ) then raise exception 'Retention anonymisation did not erase and rotate private identity'; end if;
  if not exists (
    select 1 from public.research_interviews
    where id=v_anonymised_interview_id and status='withdrawn'
      and respondent_private_id is null and respondent_key is null
      and respondent_roles='{}'::text[] and consent_given=false
      and consent_method is null and consent_text_snapshot is null
  ) then raise exception 'Retention anonymisation did not scrub and unlink the interview'; end if;
  if exists (select 1 from public.research_responses where interview_id=v_anonymised_interview_id)
    or exists (select 1 from public.research_sensitive_responses where interview_id=v_anonymised_interview_id)
    or exists (select 1 from public.research_response_batches where interview_id=v_anonymised_interview_id) then
    raise exception 'Retention anonymisation left respondent-linked raw response material'; end if;
  if not exists (
    select 1 from public.research_access_events
    where action='retention_schedule'
      and actor_user_id='13000000-0000-4000-8000-000000000013'
      and purpose='Retention review scheduled for '||current_date::text
  ) then raise exception 'Retention scheduling audit event is missing'; end if;
end $$;

-- Exercise independent preparation, review, verification, approval, disclosure and publication.
set role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false);
select set_config('app.test_allowed_permissions','manage_research',false);
do $$
declare
  v_finding_id uuid;
  v_status text;
begin
  v_finding_id := public.research_create_finding(
    '20000000-0000-4000-8000-000000000002',
    (select id from public.research_studies where study_code='RUNTIME-TEST'),
    'Synthetic finding','A test-only finding summary','Synthetic method','Synthetic evidence reference'
  );
  v_status := public.research_submit_finding(v_finding_id);
  if v_status<>'submitted' then raise exception 'Finding submission failed'; end if;

  perform set_config('request.jwt.claim.sub','11000000-0000-4000-8000-000000000011',true);
  perform set_config('app.test_allowed_permissions','review_research',true);
  v_status := public.research_start_finding_review(v_finding_id);
  if v_status<>'under_review' then raise exception 'Finding review could not start'; end if;

  perform set_config('request.jwt.claim.sub','12000000-0000-4000-8000-000000000012',true);
  perform set_config('app.test_allowed_permissions','verify_research',true);
  v_status := public.research_verify_finding(v_finding_id);
  if v_status<>'verified' then raise exception 'Independent finding verification failed'; end if;

  perform set_config('request.jwt.claim.sub','13000000-0000-4000-8000-000000000013',true);
  perform set_config('app.test_allowed_permissions','approve_research_findings',true);
  v_status := public.research_approve_finding(v_finding_id);
  if v_status<>'approved' then raise exception 'Independent finding approval failed'; end if;

  perform set_config('request.jwt.claim.sub','14000000-0000-4000-8000-000000000014',true);
  perform set_config('app.test_allowed_permissions','verify_research',true);
  v_status := public.research_review_finding_disclosure(v_finding_id);
  if v_status<>'disclosure_reviewed' then raise exception 'Independent disclosure review failed'; end if;

  perform set_config('request.jwt.claim.sub','15000000-0000-4000-8000-000000000015',true);
  perform set_config('app.test_allowed_permissions','publish_research_statistics',true);
  v_status := public.research_publish_finding(v_finding_id);
  if v_status<>'published' then raise exception 'Independent finding publication failed'; end if;

  if not exists (
    select 1 from public.research_findings
    where id=v_finding_id and status='published'
      and prepared_by='10000000-0000-4000-8000-000000000001'
      and approved_by='13000000-0000-4000-8000-000000000013'
      and disclosure_reviewed_by='14000000-0000-4000-8000-000000000014'
      and published_by='15000000-0000-4000-8000-000000000015'
  ) then
    raise exception 'Finding publication separation-of-duties record is incorrect';
  end if;
end $$;
reset role;

-- Test-harness-only grant: this SQL assertion exercises the internal insert helper
-- under an authenticated claim. Runtime SQL keeps this helper revoked, and the
-- real local Supabase Auth test verifies that clients cannot execute it.
grant execute on function public.research_create_aggregate_snapshot(uuid,uuid,uuid,text,date,date,text,integer,jsonb)
 to authenticated;
-- Exercise aggregate disclosure suppression, independent approval and publication.
set role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false);
select set_config('app.test_allowed_permissions','manage_research',false);
do $$
declare
  v_snapshot_id uuid;
  v_small_snapshot_id uuid;
  v_calculated_snapshot_id uuid;
  v_calculated_data jsonb;
  v_status text;
  v_issue_count integer;
begin
  v_calculated_snapshot_id := public.research_calculate_aggregate_snapshot(
    '20000000-0000-4000-8000-000000000002',
    (select id from public.research_studies where study_code='RUNTIME-TEST'),
    '50000000-0000-4000-8000-000000000005',
    'RUNTIME-CALCULATED',null,null
  );
  select aggregate_data into v_calculated_data
  from public.research_aggregate_snapshots where id=v_calculated_snapshot_id;
  if v_calculated_data->>'source_status'<>'verified_interviews'
    or (v_calculated_data->>'source_interview_count')::integer<>1 then
    raise exception 'Calculator did not restrict its source to the one verified synthetic interview';
  end if;
  if length(coalesce(v_calculated_data->>'source_data_fingerprint',''))<>32 then
    raise exception 'Calculator source fingerprint is missing or malformed';
  end if;
  -- One verified interview is below the mandatory disclosure floor of five.
  -- The trigger must suppress all small counts and numeric summaries before storage.
  if jsonb_array_length(v_calculated_data->'questions')<>3
    or v_calculated_data->'questions'->0->>'question_code'<>'TEST-MULTI'
    or v_calculated_data->'questions'->1->>'question_code'<>'TEST-CHOICE'
    or v_calculated_data->'questions'->2->>'question_code'<>'TEST-BOOL'
    or v_calculated_data->'questions'->0->'counts_suppressed' is distinct from 'true'::jsonb
    or v_calculated_data->'questions'->1->'counts_suppressed' is distinct from 'true'::jsonb
    or v_calculated_data->'questions'->2->'counts_suppressed' is distinct from 'true'::jsonb
    or v_calculated_data->'questions'->0->'eligible_n' is distinct from 'null'::jsonb
    or v_calculated_data->'questions'->1->'valid_n' is distinct from 'null'::jsonb
    or v_calculated_data->'questions'->2->'results'->'yes_count' is distinct from 'null'::jsonb then
    raise exception 'Calculator did not restrict itself to aggregate-safe questions or suppress small cells';
  end if;
  if v_calculated_data::text like '%sensitive%' then
    raise exception 'Calculator output unexpectedly includes sensitive question material';
  end if;
  select count(*) into v_issue_count
  from public.research_validate_aggregate_snapshot(v_calculated_snapshot_id)
  where issue_code='DENOMINATOR_BELOW_MINIMUM';
  if v_issue_count=0 then
    raise exception 'Calculator snapshot below the disclosure minimum was not blocked from review/publication';
  end if;

  v_snapshot_id := public.research_create_aggregate_snapshot(
    '20000000-0000-4000-8000-000000000002',
    (select id from public.research_studies where study_code='RUNTIME-TEST'),
    '50000000-0000-4000-8000-000000000005',
    'RUNTIME-SNAPSHOT',date '2026-01-01',date '2026-12-31',
    'Synthetic test methodology',10,
    jsonb_build_object('cells',jsonb_build_array(jsonb_build_object(
      'label','Synthetic category','count',10,'percentage',100,'suppressed',false
    )))
  );

  v_small_snapshot_id := public.research_create_aggregate_snapshot(
    '20000000-0000-4000-8000-000000000002',
    (select id from public.research_studies where study_code='RUNTIME-TEST'),
    '50000000-0000-4000-8000-000000000005',
    'RUNTIME-SNAPSHOT-SMALL',date '2026-01-01',date '2026-12-31',
    'Synthetic test methodology',10,
    jsonb_build_object('cells',jsonb_build_array(jsonb_build_object(
      'label','Small synthetic category','count',4,'percentage',40,'suppressed',false
    )))
  );

  perform set_config('request.jwt.claim.sub','14000000-0000-4000-8000-000000000014',true);
  perform set_config('app.test_allowed_permissions','verify_research',true);
  select count(*) into v_issue_count
  from public.research_validate_aggregate_snapshot(v_small_snapshot_id)
  where issue_code='SMALL_CELL_OR_INVALID_CELL';
  if v_issue_count=0 then
    raise exception 'Aggregate disclosure validator failed to detect an unsuppressed small cell';
  end if;

  v_status := public.research_review_snapshot_disclosure(v_snapshot_id);
  if v_status<>'disclosure_reviewed' then
    raise exception 'Aggregate disclosure review failed';
  end if;

  perform set_config('request.jwt.claim.sub','13000000-0000-4000-8000-000000000013',true);
  perform set_config('app.test_allowed_permissions','approve_research_findings',true);
  v_status := public.research_approve_aggregate_snapshot(v_snapshot_id);
  if v_status<>'approved' then
    raise exception 'Aggregate snapshot approval failed';
  end if;

  perform set_config('request.jwt.claim.sub','15000000-0000-4000-8000-000000000015',true);
  perform set_config('app.test_allowed_permissions','publish_research_statistics',true);
  begin
    v_status := public.research_publish_aggregate_snapshot(v_snapshot_id);
    raise exception 'Aggregate publication bypassed the unapproved disclosure policy gate';
  exception when sqlstate '55000' then
    if sqlerrm<>'DISCLOSURE_PUBLICATION_POLICY_NOT_APPROVED' then raise; end if;
  end;
  if (select status from public.research_aggregate_snapshots where id=v_snapshot_id)<>'approved' then
    raise exception 'Blocked publication changed the approved snapshot state';
  end if;
end $$;
reset role;
revoke execute on function public.research_create_aggregate_snapshot(uuid,uuid,uuid,text,date,date,text,integer,jsonb)
 from authenticated;

-- Synthetic test-only policy evidence proves the gate opens only when both
-- approval and independent enforcement-review metadata are present.
insert into research_private.disclosure_publication_policies(
 vdc_id,policy_version,approval_reference,approval_document_sha256,
 approved_by,approved_at,enforcement_version,enforcement_review_reference,
 enforcement_verified_by,enforcement_verified_at,publication_enabled
) values (
 '20000000-0000-4000-8000-000000000002','SYNTHETIC-POLICY-1',
 'SYNTHETIC-TEST-RESOLUTION',repeat('a',64),
 '10000000-0000-4000-8000-000000000001',now(),
 'SYNTHETIC-ENFORCEMENT-1','SYNTHETIC-TEST-SECURITY-REVIEW',
 '11000000-0000-4000-8000-000000000011',now(),true
);

set role authenticated;
select set_config('request.jwt.claim.sub','15000000-0000-4000-8000-000000000015',false);
select set_config('app.test_allowed_permissions','publish_research_statistics',false);
do $aggregate_publication_gate_open_test$
declare v_status text; v_snapshot_id uuid;
begin
 select id into v_snapshot_id from public.research_aggregate_snapshots
 where snapshot_code='RUNTIME-SNAPSHOT';
 v_status:=public.research_publish_aggregate_snapshot(v_snapshot_id);
 if v_status<>'published' then raise exception 'Approved synthetic policy did not permit publication'; end if;
 if not exists (
  select 1 from public.research_aggregate_snapshots
  where id=v_snapshot_id and status='published'
   and disclosure_reviewed_by='14000000-0000-4000-8000-000000000014'
   and approved_by='13000000-0000-4000-8000-000000000013'
   and published_by='15000000-0000-4000-8000-000000000015'
 ) then raise exception 'Aggregate publication actor separation is incorrect'; end if;
end $aggregate_publication_gate_open_test$;
reset role;

-- Add five synthetic verified interviews to exercise every supported aggregate type.
-- The first existing verified interview remains the sixth numeric observation.
set role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false);
select set_config('app.test_allowed_permissions','collect_research',false);
select set_config('app.test_allowed_vdc','20000000-0000-4000-8000-000000000002',false);
do $calculator_fixtures$
declare
 v_i integer;
 v_interview_id uuid;
 v_status text;
 v_saved integer;
 v_revision integer;
begin
 for v_i in 1..5 loop
  v_interview_id:=public.research_create_interview(
   '20000000-0000-4000-8000-000000000002',
   (select id from public.research_studies where study_code='RUNTIME-TEST'),
   '50000000-0000-4000-8000-000000000005',
   (select id from public.research_assignments
     where study_id=(select id from public.research_studies where study_code='RUNTIME-TEST')
     limit 1),
   'individual',array['farmer']::text[],
   gen_random_uuid(),true,'verbal'
  );
  select b.saved_count,b.new_revision into v_saved,v_revision
  from public.research_save_response_batch(
   v_interview_id,1,gen_random_uuid(),
   jsonb_build_array(
    jsonb_build_object('question_id','64000000-0000-4000-8000-000000000046','answer_status','answered','answer_value',jsonb_build_array('BOREHOLE','WELL')),
    jsonb_build_object('question_id','65000000-0000-4000-8000-000000000056','answer_status','answered','answer_value','A'),
    jsonb_build_object('question_id','66000000-0000-4000-8000-000000000066','answer_status','answered','answer_value',true)
   )
  ) b;
  if v_saved<>3 or v_revision<>2 then
   raise exception 'Calculator fixture % did not save three aggregate-safe answers',v_i;
  end if;
  -- No sensitive-answer write occurs in these fixtures, so submission uses revision 2.
  v_status:=public.research_submit_interview(v_interview_id,2);
  if v_status<>'submitted' then raise exception 'Calculator fixture % did not submit',v_i; end if;
  perform set_config('request.jwt.claim.sub','11000000-0000-4000-8000-000000000011',true);
  perform set_config('app.test_allowed_permissions','review_research',true);
  v_status:=public.research_start_review(v_interview_id);
  if v_status<>'under_review' then raise exception 'Calculator fixture % review failed',v_i; end if;
  perform set_config('request.jwt.claim.sub','12000000-0000-4000-8000-000000000012',true);
  perform set_config('app.test_allowed_permissions','verify_research',true);
  v_status:=public.research_verify_interview(v_interview_id);
  if v_status<>'verified' then raise exception 'Calculator fixture % verification failed',v_i; end if;
  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
  perform set_config('app.test_allowed_permissions','collect_research',true);
 end loop;
end $calculator_fixtures$;
reset role;


-- Verify full typed statistical calculations using five additional verified interviews.
set role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false);
select set_config('app.test_allowed_permissions','manage_research',false);
do $typed_calculator$
declare
 v_typed_snapshot_id uuid;
 v_typed_data jsonb;
 v_issue_count integer;
begin
 v_typed_snapshot_id:=public.research_calculate_aggregate_snapshot(
  '20000000-0000-4000-8000-000000000002',
  (select id from public.research_studies where study_code='RUNTIME-TEST'),
  '50000000-0000-4000-8000-000000000005',
  'RUNTIME-CALCULATED-TYPED',null,null
 );
 select aggregate_data into v_typed_data
 from public.research_aggregate_snapshots where id=v_typed_snapshot_id;
 if (v_typed_data->>'source_interview_count')::integer<>6
   or jsonb_array_length(v_typed_data->'questions')<>3 then
  raise exception 'Typed calculator did not include all six verified synthetic interviews and only three aggregate-safe questions';
 end if;
  -- Six eligible records meet the disclosure floor. Only reviewed closed-choice
  -- and boolean questions are eligible for the aggregate calculator.
  if (v_typed_data->'questions'->0->>'question_code')<>'TEST-MULTI'
    or (v_typed_data->'questions'->0->>'eligible_n')::integer<>6
    or (v_typed_data->'questions'->0->>'valid_n')::integer<>6
    or (v_typed_data->'questions'->0->'results'->0->>'respondent_count')::integer<>6
    or (v_typed_data->'questions'->0->'results'->0->>'pct_of_valid_respondents')::numeric<>100
    or (v_typed_data->'questions'->0->'results'->1->>'respondent_count')::integer<>6
    or (select sum((item->>'pct_of_valid_respondents')::numeric)
        from jsonb_array_elements(v_typed_data->'questions'->0->'results') item)<>200
    or (v_typed_data->'questions'->1->>'question_code')<>'TEST-CHOICE'
    or (v_typed_data->'questions'->1->'results'->0->>'count')::integer<>6
    or (v_typed_data->'questions'->2->'results'->>'yes_count')::integer<>6
    or (v_typed_data->'questions'->2->'results'->>'no_count')::integer<>0 then
    raise exception 'Calculator aggregate-safe outputs or denominators are incorrect';
  end if;
 select count(*) into v_issue_count
 from public.research_validate_aggregate_snapshot(v_typed_snapshot_id);
 if v_issue_count<>0 then
  raise exception 'Typed calculator snapshot failed disclosure validation';
 end if;
end $typed_calculator$;
reset role;


-- Study-management RPC security and append-only audit assertions.
do $$
declare v_name text; v_oid regprocedure; v_config text[];
begin
 if not (select relrowsecurity from pg_class where oid='public.research_study_events'::regclass) then
  raise exception 'Research study event RLS is not enabled';
 end if;
 if has_table_privilege('authenticated','public.research_studies','INSERT')
  or has_table_privilege('authenticated','public.research_studies','UPDATE')
  or has_table_privilege('authenticated','public.research_study_instruments','INSERT')
  or has_table_privilege('authenticated','public.research_study_instruments','UPDATE') then
  raise exception 'Authenticated users retain direct study configuration write grants';
 end if;
 if not has_table_privilege('authenticated','public.research_studies','SELECT')
  or not has_table_privilege('authenticated','public.research_study_events','SELECT') then
  raise exception 'Expected read grants are missing';
 end if;
 foreach v_name in array array[
  'public.research_list_studies(uuid)',
  'public.research_create_study(uuid,text,text,text,text,date,date)',
  'public.research_update_study(uuid,uuid,text,text,text,date,date)',
  'public.research_attach_study_instrument(uuid,uuid,uuid,boolean)',
  'public.research_transition_study(uuid,uuid,text,text)'
 ] loop
  v_oid:=v_name::regprocedure;
  select p.proconfig into v_config from pg_proc p where p.oid=v_oid;
  if not exists(select 1 from pg_proc p where p.oid=v_oid and p.prosecdef) then
   raise exception 'Study RPC is not SECURITY DEFINER: %',v_name;
  end if;
  if not coalesce(v_config @> array['search_path=""'],false) then
   raise exception 'Study RPC has no empty search_path: % config=%',v_name,v_config;
  end if;
  if not has_function_privilege('authenticated',v_oid,'EXECUTE')
   or has_function_privilege('anon',v_oid,'EXECUTE')
   or exists(
    select 1 from pg_proc fp, lateral aclexplode(coalesce(fp.proacl,acldefault('f',fp.proowner))) acl
    where fp.oid=v_oid and acl.grantee=0 and acl.privilege_type='EXECUTE'
   ) then
   raise exception 'Study RPC execute grants are incorrect: %',v_name;
  end if;
 end loop;
 if not exists(select 1 from pg_trigger where tgrelid='public.research_study_events'::regclass
  and tgname='research_study_events_immutable' and not tgisinternal) then
  raise exception 'Study event immutability trigger is missing';
 end if;
end $$;


-- Aggregate-only readers can see published snapshots but not drafts or review history.
set role authenticated;
select set_config('request.jwt.claim.sub','15000000-0000-4000-8000-000000000015',false);
select set_config('app.test_allowed_permissions','view_research_aggregates',false);
select set_config('app.test_allowed_vdc','20000000-0000-4000-8000-000000000002',false);
do $aggregate_reader$
declare v_count integer; v_status text;
begin
 select count(*),min(status) into v_count,v_status
 from public.research_list_aggregate_snapshots(
  '20000000-0000-4000-8000-000000000002',null,null,50,0
 );
 if v_count<>1 or v_status<>'published' then
  raise exception 'Aggregate-only reader saw drafts or missed published snapshot: count %, status %',v_count,v_status;
 end if;
 begin
  perform * from public.research_list_snapshot_events(
   '20000000-0000-4000-8000-000000000002',
   (select id from public.research_aggregate_snapshots where snapshot_code='RUNTIME-SNAPSHOT')
  );
  raise exception 'Aggregate-only reader accessed internal snapshot review events';
 exception when insufficient_privilege then null;
 end;
end $aggregate_reader$;
reset role;

-- Research managers can see draft history and authorised event history within their VDC.
set role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false);
select set_config('app.test_allowed_permissions','manage_research',false);
select set_config('app.test_allowed_vdc','20000000-0000-4000-8000-000000000002',false);
do $aggregate_manager$
declare v_count integer; v_event_count integer;
begin
 select count(*) into v_count from public.research_list_aggregate_snapshots(
  '20000000-0000-4000-8000-000000000002',null,null,50,0
 );
 if v_count<>4 then raise exception 'Research manager should see published and all draft snapshots, found %',v_count; end if;
 select count(*) into v_event_count from public.research_list_snapshot_events(
  '20000000-0000-4000-8000-000000000002',
  (select id from public.research_aggregate_snapshots where snapshot_code='RUNTIME-SNAPSHOT')
 );
 if v_event_count<3 then raise exception 'Snapshot lifecycle history is incomplete'; end if;
 begin
  perform * from public.research_list_aggregate_snapshots(
   '21000000-0000-4000-8000-000000000021',null,null,50,0
  );
  raise exception 'Research manager accessed another VDC snapshot list';
 exception when insufficient_privilege then null;
 end;
end $aggregate_manager$;
reset role;

-- Tenant-isolation and append-only ACL hardening checks.
do $research_rls_acl$
declare
  v_table text;
  v_role record;
begin
  -- Supabase API roles must never bypass row-level security.
  for v_role in
    select rolname, rolsuper, rolbypassrls
    from pg_roles
    where rolname in ('anon','authenticated')
  loop
    if v_role.rolsuper or v_role.rolbypassrls then
      raise exception 'API role % can bypass RLS',v_role.rolname;
    end if;
  end loop;

  -- Every research table must keep RLS enabled, including later-added tables.
  for v_table in
    select c.relname
    from pg_class c
    join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public' and c.relkind='r'
      and left(c.relname,9)='research_'
  loop
    if not (select c.relrowsecurity from pg_class c
      join pg_namespace n on n.oid=c.relnamespace
      where n.nspname='public' and c.relname=v_table) then
      raise exception 'RLS is disabled on research table %',v_table;
    end if;
    if has_table_privilege('anon',format('public.%I',v_table),'SELECT')
      or has_table_privilege('anon',format('public.%I',v_table),'INSERT')
      or has_table_privilege('anon',format('public.%I',v_table),'UPDATE')
      or has_table_privilege('anon',format('public.%I',v_table),'DELETE') then
      raise exception 'Anonymous direct table privilege found on %',v_table;
    end if;
    if has_table_privilege('authenticated',format('public.%I',v_table),'DELETE') then
      raise exception 'Authenticated direct DELETE privilege found on %',v_table;
    end if;
  end loop;

  -- Identity, encrypted answers and offline batch ledger are RPC-only.
  foreach v_table in array array[
    'research_respondents_private',
    'research_sensitive_responses',
    'research_response_batches'
  ] loop
    if has_table_privilege('authenticated',format('public.%I',v_table),'SELECT')
      or has_table_privilege('authenticated',format('public.%I',v_table),'INSERT')
      or has_table_privilege('authenticated',format('public.%I',v_table),'UPDATE')
      or has_table_privilege('authenticated',format('public.%I',v_table),'DELETE') then
      raise exception 'Authenticated direct access found on protected RPC-only table %',v_table;
    end if;
  end loop;

  -- Lifecycle and access-audit event ledgers cannot be directly appended or rewritten.
  foreach v_table in array array[
    'research_review_events',
    'research_finding_events',
    'research_study_events',
    'research_snapshot_events',
    'research_access_events',
    'research_external_statistics_events'
  ] loop
    if has_table_privilege('authenticated',format('public.%I',v_table),'INSERT')
      or has_table_privilege('authenticated',format('public.%I',v_table),'UPDATE')
      or has_table_privilege('authenticated',format('public.%I',v_table),'DELETE') then
      raise exception 'Authenticated direct mutation privilege found on event ledger %',v_table;
    end if;
  end loop;
end
$research_rls_acl$;


-- Adversarial disclosure regression: a small option cell must trigger
-- complementary suppression across the entire option distribution.
do $complementary_suppression_test$
declare
 v_data jsonb;
 v_question jsonb;
begin
 v_data:=public.research_suppress_calculated_aggregate_data(
  jsonb_build_object('source_status','verified_interviews','questions',jsonb_build_array(
   jsonb_build_object(
    'question_code','TEST-COMPLEMENTARY',
    'response_type','single_choice',
    'eligible_n',10,'valid_n',10,'missing_n',0,
    'not_applicable_n',0,'dont_know_n',0,'prefer_not_to_answer_n',0,
    'multiple_response',false,
    'results',jsonb_build_array(
     jsonb_build_object('option_code','RARE','count',2,'pct_of_valid',20,'pct_of_eligible',20),
     jsonb_build_object('option_code','COMMON','count',8,'pct_of_valid',80,'pct_of_eligible',80)
    )
   )
  )),5::smallint
 );
 v_question:=v_data->'questions'->0;
 if v_question->'counts_suppressed' is distinct from 'false'::jsonb
   or v_question->'results'->0->'suppressed' is distinct from 'true'::jsonb
   or v_question->'results'->1->'suppressed' is distinct from 'true'::jsonb
   or v_question->'results'->0->'count' is distinct from 'null'::jsonb
   or v_question->'results'->1->'count' is distinct from 'null'::jsonb
   or v_question->'results'->0->'pct_of_valid' is distinct from 'null'::jsonb
   or v_question->'results'->1->'pct_of_valid' is distinct from 'null'::jsonb then
  raise exception 'Complementary suppression did not hide the complete option distribution';
 end if;
end $complementary_suppression_test$;


-- Adversarial denominator and typed-summary suppression regression.
do $typed_suppression_matrix_test$
declare
 v_data jsonb;
 v_questions jsonb;
begin
 v_data:=public.research_suppress_calculated_aggregate_data(
  jsonb_build_object('questions',jsonb_build_array(
   jsonb_build_object(
    'question_code','TEST-MISSING-SMALL','response_type','single_choice',
    'eligible_n',10,'valid_n',8,'missing_n',2,'not_applicable_n',0,
    'dont_know_n',0,'prefer_not_to_answer_n',0,
    'results',jsonb_build_array(jsonb_build_object('count',8,'pct_of_valid',100))
   ),
   jsonb_build_object(
    'question_code','TEST-BOOLEAN-SMALL','response_type','boolean',
    'eligible_n',10,'valid_n',10,'missing_n',0,'not_applicable_n',0,
    'dont_know_n',0,'prefer_not_to_answer_n',0,
    'results',jsonb_build_object('yes_count',2,'no_count',8)
   ),
   jsonb_build_object(
    'question_code','TEST-NUMERIC-SMALL','response_type','decimal',
    'eligible_n',10,'valid_n',10,'missing_n',0,'not_applicable_n',0,
    'dont_know_n',0,'prefer_not_to_answer_n',0,
    'results',jsonb_build_object(
     'valid_numeric_n',2,'mean',4.5,'median',4.5,'min',1,'max',8,'q1',2,'q3',7
    )
   ),
   jsonb_build_object(
    'question_code','TEST-DATE-SMALL','response_type','date',
    'eligible_n',10,'valid_n',10,'missing_n',0,'not_applicable_n',0,
    'dont_know_n',0,'prefer_not_to_answer_n',0,
    'results',jsonb_build_object(
     'valid_date_n',2,'date_min','2026-01-01','date_max','2026-01-02'
    )
   )
  )),5::smallint
 );
 v_questions:=v_data->'questions';
 if v_questions->0->'counts_suppressed' is distinct from 'true'::jsonb
   or v_questions->0->'missing_n' is distinct from 'null'::jsonb
   or v_questions->0->'eligible_n' is distinct from 'null'::jsonb
   or v_questions->0->'results'->0->'count' is distinct from 'null'::jsonb
   or v_questions->1->'results'->'suppressed' is distinct from 'true'::jsonb
   or v_questions->1->'results'->'yes_count' is distinct from 'null'::jsonb
   or v_questions->1->'results'->'no_count' is distinct from 'null'::jsonb
   or v_questions->2->'results'->'suppressed' is distinct from 'true'::jsonb
   or v_questions->2->'results'->'mean' is distinct from 'null'::jsonb
   or v_questions->2->'results'->'valid_numeric_n' is distinct from 'null'::jsonb
   or v_questions->3->'results'->'suppressed' is distinct from 'true'::jsonb
   or v_questions->3->'results'->'date_min' is distinct from 'null'::jsonb
   or v_questions->3->'results'->'valid_date_n' is distinct from 'null'::jsonb then
  raise exception 'Small denominator or typed statistic was not fully suppressed';
 end if;
end $typed_suppression_matrix_test$;

-- Adversarial status-denominator matrix: each small status bucket must suppress
-- the full denominator, and a zero-sized bucket must not trigger suppression.
do $status_denominator_matrix_test$
declare
 v_key text;
 v_data jsonb;
 v_question jsonb;
 v_keys text[] := array[
  'not_applicable_n','dont_know_n','prefer_not_to_answer_n'
 ];
begin
 foreach v_key in array v_keys loop
  v_data:=public.research_suppress_calculated_aggregate_data(
   jsonb_build_object('questions',jsonb_build_array(
    jsonb_build_object(
     'question_code','TEST-STATUS-SMALL','response_type','single_choice',
     'eligible_n',10,'valid_n',8,'missing_n',0,
     'not_applicable_n',0,'dont_know_n',0,'prefer_not_to_answer_n',0,
     'results',jsonb_build_array(jsonb_build_object('count',8,'pct_of_valid',100))
    )
   )),5::smallint
  );
  v_data:=jsonb_set(v_data,'{questions,0}',jsonb_set(
   v_data->'questions'->0,array[v_key],'2'::jsonb,true
  ),true);
  v_data:=public.research_suppress_calculated_aggregate_data(v_data,5::smallint);
  v_question:=v_data->'questions'->0;
  if v_question->'counts_suppressed' is distinct from 'true'::jsonb
   or v_question->'eligible_n' is distinct from 'null'::jsonb
   or v_question->'valid_n' is distinct from 'null'::jsonb
   or v_question->'missing_n' is distinct from 'null'::jsonb
   or v_question->'not_applicable_n' is distinct from 'null'::jsonb
   or v_question->'dont_know_n' is distinct from 'null'::jsonb
   or v_question->'prefer_not_to_answer_n' is distinct from 'null'::jsonb
   or v_question->'results'->0->'count' is distinct from 'null'::jsonb then
   raise exception 'Small status denominator % did not suppress all related counts',v_key;
  end if;
 end loop;

 v_data:=public.research_suppress_calculated_aggregate_data(
  jsonb_build_object('questions',jsonb_build_array(
   jsonb_build_object(
    'question_code','TEST-ZERO-STATUS','response_type','single_choice',
    'eligible_n',10,'valid_n',10,'missing_n',0,
    'not_applicable_n',0,'dont_know_n',0,'prefer_not_to_answer_n',0,
    'results',jsonb_build_array(jsonb_build_object('count',10,'pct_of_valid',100))
   )
  )),5::smallint
 );
 v_question:=v_data->'questions'->0;
 if v_question->'counts_suppressed' is distinct from 'false'::jsonb
  or v_question->'eligible_n' is distinct from '10'::jsonb
  or v_question->'valid_n' is distinct from '10'::jsonb
  or v_question->'results'->0->'count' is distinct from '10'::jsonb then
  raise exception 'Zero-sized status buckets incorrectly triggered suppression';
 end if;
end $status_denominator_matrix_test$;

-- Publication-validator adversarial checks: reject unknown fields at both
-- the calculator envelope and individual question levels.
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false);
select set_config('app.test_allowed_permissions','manage_research',false);
select set_config('app.test_allowed_vdc','20000000-0000-4000-8000-000000000002',false);
do $calculator_validator_unknown_fields$
declare
 v_snapshot_id uuid;
 v_original jsonb;
 v_issue_count integer;
begin
 select id,aggregate_data into v_snapshot_id,v_original
 from public.research_aggregate_snapshots
 where vdc_id='20000000-0000-4000-8000-000000000002'
  and snapshot_code='RUNTIME-CALCULATED-TYPED';
 if v_snapshot_id is null then
  raise exception 'Typed calculator fixture snapshot is missing';
 end if;

 update public.research_aggregate_snapshots
 set aggregate_data=v_original || jsonb_build_object('unexpected_private_field','must-not-publish')
 where id=v_snapshot_id;
 select count(*) into v_issue_count
 from public.research_validate_aggregate_snapshot(v_snapshot_id)
 where issue_code='UNSUPPORTED_AGGREGATE_FIELDS';
 if v_issue_count=0 then
  raise exception 'Publication validator accepted an unsupported calculator envelope field';
 end if;

 update public.research_aggregate_snapshots
 set aggregate_data=v_original
 where id=v_snapshot_id;
 update public.research_aggregate_snapshots
 set aggregate_data=jsonb_set(
  v_original,'{questions,0}',
  (v_original->'questions'->0) || jsonb_build_object('unexpected_private_field','must-not-publish'),
  true
 )
 where id=v_snapshot_id;
 select count(*) into v_issue_count
 from public.research_validate_aggregate_snapshot(v_snapshot_id)
 where issue_code='INVALID_QUESTION_AGGREGATE';
 if v_issue_count=0 then
  raise exception 'Publication validator accepted an unsupported question aggregate field';
 end if;

 update public.research_aggregate_snapshots
 set aggregate_data=v_original
 where id=v_snapshot_id;

 -- Option-result objects must not carry arbitrary nested fields.
 update public.research_aggregate_snapshots
 set aggregate_data=jsonb_set(
  v_original,'{questions,0,results,0}',
  (v_original->'questions'->0->'results'->0)
    || jsonb_build_object('private_notes','must-not-publish'),true
 )
 where id=v_snapshot_id;
 select count(*) into v_issue_count
 from public.research_validate_aggregate_snapshot(v_snapshot_id)
 where issue_code='INVALID_RESULT_AGGREGATE';
 if v_issue_count=0 then
  raise exception 'Publication validator accepted an unsupported option-result field';
 end if;

 -- Numeric summary objects must reject unexpected nested fields too.
 update public.research_aggregate_snapshots
 set aggregate_data=jsonb_set(
  v_original,'{questions,2,results}',
  (v_original->'questions'->2->'results')
    || jsonb_build_object('private_notes','must-not-publish'),true
 )
 where id=v_snapshot_id;
 select count(*) into v_issue_count
 from public.research_validate_aggregate_snapshot(v_snapshot_id)
 where issue_code='INVALID_RESULT_AGGREGATE';
 if v_issue_count=0 then
  raise exception 'Publication validator accepted an unsupported typed-result field';
 end if;

 -- A negative option count must not pass publication validation.
 update public.research_aggregate_snapshots
 set aggregate_data=jsonb_set(v_original,'{questions,1,results,0,count}','-1'::jsonb,false)
 where id=v_snapshot_id;
 select count(*) into v_issue_count
 from public.research_validate_aggregate_snapshot(v_snapshot_id)
 where issue_code='OPTION_COUNT_OUT_OF_RANGE';
 if v_issue_count=0 then
  raise exception 'Publication validator accepted a negative option count';
 end if;

 -- Percentages outside the valid range must be rejected.
 update public.research_aggregate_snapshots
 set aggregate_data=jsonb_set(
  jsonb_set(
   jsonb_set(v_original,'{questions,1,valid_n}','5'::jsonb,false),
   '{questions,1,results,0,count}','5'::jsonb,false
  ),
  '{questions,1,results,0,pct_of_valid}','120'::jsonb,false
 )
 where id=v_snapshot_id;
 if (select aggregate_data #>> '{questions,1,results,0,pct_of_valid}'
     from public.research_aggregate_snapshots where id=v_snapshot_id) is distinct from '120' then
  raise exception 'Percentage regression fixture did not modify the intended option result';
 end if;
 -- Capture the complete validator response and exact mutated option state.
 raise notice 'Percentage fixture option: %',
  (select aggregate_data #> '{questions,1,results,0}'
   from public.research_aggregate_snapshots where id=v_snapshot_id);
 raise notice 'Percentage fixture question: %',
  (select jsonb_build_object(
    'question_code',aggregate_data #> '{questions,1,question_code}',
    'response_type',aggregate_data #> '{questions,1,response_type}',
    'counts_suppressed',aggregate_data #> '{questions,1,counts_suppressed}',
    'valid_n',aggregate_data #> '{questions,1,valid_n}')
   from public.research_aggregate_snapshots where id=v_snapshot_id);
 select count(*) into v_issue_count
 from public.research_validate_aggregate_snapshot(v_snapshot_id)
 where issue_code in ('OPTION_PERCENTAGE_INVALID','SUPPRESSED_OPTION_VALUES_NOT_NULL');
 if v_issue_count=0 then
  raise exception 'Percentage validator emitted no range or suppression issue; all validator issues: %',
   (select coalesce(jsonb_agg(jsonb_build_object('code',issue_code,'detail',detail)),'[]'::jsonb)
    from public.research_validate_aggregate_snapshot(v_snapshot_id));
 end if;

 -- Both boolean categories are independently checked, not only yes_count.
 -- Start with valid unsuppressed Boolean counts so the negative no_count is
 -- the only malformed result value under test.
 update public.research_aggregate_snapshots
 set aggregate_data=jsonb_set(
  jsonb_set(
   jsonb_set(v_original,'{questions,2,valid_n}','10'::jsonb,false),
   '{questions,2,results,yes_count}','5'::jsonb,false
  ),
  '{questions,2,results,no_count}','-1'::jsonb,false
 )
 where id=v_snapshot_id;
 if (select aggregate_data #>> '{questions,2,results,no_count}'
     from public.research_aggregate_snapshots where id=v_snapshot_id) is distinct from '-1' then
  raise exception 'Boolean no_count regression fixture did not modify the intended result';
 end if;
 select count(*) into v_issue_count
 from public.research_validate_aggregate_snapshot(v_snapshot_id)
 where issue_code='RESULT_COUNT_OUT_OF_RANGE';
 if v_issue_count=0 then
  raise exception 'Publication validator accepted a negative boolean no_count; question: %, issues: %',
   (select aggregate_data #> '{questions,2}'
    from public.research_aggregate_snapshots where id=v_snapshot_id),
   (select coalesce(jsonb_agg(jsonb_build_object('code',issue_code,'detail',detail)),'[]'::jsonb)
    from public.research_validate_aggregate_snapshot(v_snapshot_id));
 end if;

 update public.research_aggregate_snapshots
 set aggregate_data=v_original
 where id=v_snapshot_id;
end $calculator_validator_unknown_fields$;

-- Exercise the device enrolment, proof-verification service boundary, approval,
-- five-attempt limit and terminal revocation with synthetic identities only.
do $device_trust_tests$
declare
 v_vdc uuid := gen_random_uuid();
 v_owner uuid := gen_random_uuid();
 v_approver uuid := gen_random_uuid();
 v_device uuid;
 v_challenge uuid;
 v_challenge_value text;
 v_expiry timestamptz;
 v_status text;
 v_assurance text;
 v_attempts integer;
 v_result text;
 v_jwk jsonb := jsonb_build_object('kty','EC','crv','P-256','x',repeat('A',43),'y',repeat('B',43));
begin
 insert into auth.users(id) values(v_owner),(v_approver);
 insert into public.vdcs(id) values(v_vdc);
 insert into public.members(id,full_name,status,user_id,vdc_id)
 values(v_owner,'Synthetic device owner','approved',v_owner,v_vdc),
       (v_approver,'Synthetic independent approver','approved',v_approver,v_vdc);
 insert into public.user_accounts(id,member_id,account_status)
 values(v_owner,v_owner,'active'),(v_approver,v_approver,'active');
 perform set_config('request.jwt.claim.sub',v_owner::text,true);
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('app.test_allowed_vdc',v_vdc::text,true);
 perform set_config('app.test_allowed_permissions','collect_research',true);

 select device_registration_id,challenge_id,challenge_value,challenge_expires_at
 into v_device,v_challenge,v_challenge_value,v_expiry
 from public.research_request_device_enrolment(
  v_vdc,'Synthetic test handset','android_native',v_jwk,repeat('a',64),
  v_jwk,repeat('b',64),'android_hardware_backed'
 );
 select assurance_level into v_assurance from public.research_device_registrations where id=v_device;
 if v_assurance<>'unverified' then
  raise exception 'Client-supplied hardware assurance was trusted by the server';
 end if;
 if length(v_challenge_value)<>64 or v_expiry<=now() or v_expiry>now()+interval '6 minutes' then
  raise exception 'Device challenge is malformed or has an invalid expiry';
 end if;
 select status into v_status from public.research_device_registrations where id=v_device;
 if v_status<>'pending_proof' then raise exception 'Device did not remain pending proof'; end if;

 perform set_config('app.test_allowed_permissions','manage_research_devices',true);
 begin
  perform public.research_approve_device_enrolment(v_device,'Synthetic premature approval');
  raise exception 'Device was approved before proof verification';
 exception when sqlstate '55000' then
  if sqlerrm<>'VERIFIED_DEVICE_PROOF_REQUIRED' then raise; end if;
 end;

 begin
  perform public.research_complete_device_proof(v_challenge,v_device);
  raise exception 'Authenticated caller executed service-only proof completion';
 exception when insufficient_privilege then
  if sqlerrm<>'DEVICE_PROOF_VERIFIER_SERVICE_ONLY' then raise; end if;
 end;

 perform set_config('request.jwt.claim.role','service_role',true);
 perform public.research_complete_device_proof(v_challenge,v_device);
 select status into v_status from public.research_device_registrations where id=v_device;
 if v_status<>'pending_approval' then raise exception 'Verified device did not enter pending approval'; end if;

 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('app.test_allowed_permissions','manage_research_devices',true);
 perform set_config('request.jwt.claim.sub',v_approver::text,true);
 update public.user_accounts set account_status='suspended' where id=v_owner;
 begin
  perform public.research_approve_device_enrolment(v_device,'Synthetic inactive-member approval');
  raise exception 'Device was approved after owner membership was suspended';
 exception when insufficient_privilege then
  if sqlerrm<>'DEVICE_OWNER_MEMBERSHIP_NOT_ACTIVE' then raise; end if;
 end;
 update public.user_accounts set account_status='active' where id=v_owner;

 perform set_config('request.jwt.claim.sub',v_owner::text,true);
 begin
  perform public.research_approve_device_enrolment(v_device,'Synthetic self approval');
  raise exception 'Device owner approved their own enrolment';
 exception when insufficient_privilege then
  if sqlerrm<>'SELF_APPROVAL_NOT_ALLOWED' then raise; end if;
 end;

 perform set_config('request.jwt.claim.sub',v_approver::text,true);
 perform public.research_approve_device_enrolment(v_device,'Synthetic independent approval');
 select status into v_status from public.research_device_registrations where id=v_device;
 if v_status<>'active' then raise exception 'Independent approval did not activate device'; end if;
 perform public.research_suspend_device_registration(v_device,'Synthetic security review');
 select status into v_status from public.research_device_registrations where id=v_device;
 if v_status<>'suspended' then raise exception 'Device suspension did not take effect'; end if;
 update public.user_accounts set account_status='suspended' where id=v_owner;
 begin
  perform public.research_reactivate_device_registration(v_device,'Synthetic invalid reactivation');
  raise exception 'Suspended device was reactivated after owner membership suspension';
 exception when insufficient_privilege then
  if sqlerrm<>'DEVICE_OWNER_MEMBERSHIP_NOT_ACTIVE' then raise; end if;
 end;
 update public.user_accounts set account_status='active' where id=v_owner;
 perform public.research_reactivate_device_registration(v_device,'Synthetic membership restored');
 select status into v_status from public.research_device_registrations where id=v_device;
 if v_status<>'active' then raise exception 'Device did not reactivate after membership restoration'; end if;
 perform public.research_revoke_device_registration(v_device,'Synthetic lost-device exercise');
 select status into v_status from public.research_device_registrations where id=v_device;
 if v_status<>'revoked' then raise exception 'Device revocation was not terminal'; end if;

 perform set_config('request.jwt.claim.sub',v_owner::text,true);
 perform set_config('app.test_allowed_permissions','collect_research',true);
 select device_registration_id,challenge_id into v_device,v_challenge
 from public.research_request_device_enrolment(
  v_vdc,'Synthetic retry-limit handset','pwa',v_jwk,repeat('c',64),
  v_jwk,repeat('d',64),'browser_non_hardware'
 );
 perform set_config('request.jwt.claim.role','service_role',true);
 for i in 1..5 loop
  perform public.research_fail_device_proof(v_challenge,v_device);
 end loop;
 select attempt_count,verification_result into v_attempts,v_result
 from public.research_device_enrolment_challenges where id=v_challenge;
 if v_attempts<>5 or v_result<>'invalid' then
  raise exception 'Device challenge did not stop after five invalid proofs';
 end if;
 begin
  perform public.research_fail_device_proof(v_challenge,v_device);
  raise exception 'Consumed device challenge accepted another failure attempt';
 exception when sqlstate '55000' then
  if sqlerrm<>'DEVICE_CHALLENGE_ALREADY_CONSUMED' then raise; end if;
 end;
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('request.jwt.claim.sub',v_approver::text,true);
 perform set_config('app.test_allowed_permissions','manage_research_devices',true);
 perform public.research_revoke_device_registration(v_device,'Synthetic pending-device cancellation');
 select status into v_status from public.research_device_registrations where id=v_device;
 if v_status<>'revoked' then raise exception 'Pending proof device could not be revoked'; end if;
end;
$device_trust_tests$;
