-- Real local Supabase catalog assertions after all Research SQL drafts are loaded.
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


