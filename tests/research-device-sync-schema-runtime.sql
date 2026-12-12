-- Schema and privilege acceptance for Research device-sync persistence.
-- Disposable PostgreSQL only. No real respondent data is created.
begin;

do $test$
declare
 v_table text;
 v_tables text[]:=array[
  'research_device_registrations',
  'research_device_events',
  'research_device_enrolment_challenges',
  'research_device_sync_challenges',
  'research_device_sync_batches',
  'research_device_key_versions',
  'research_device_key_rotation_challenges'
 ];
 v_rel oid;
 v_bad integer;
begin
 foreach v_table in array v_tables loop
  select c.oid into v_rel
  from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relname=v_table and c.relkind='r';
  if v_rel is null then
   raise exception 'DEVICE_SYNC_TABLE_MISSING:%',v_table;
  end if;
  if not (select relrowsecurity from pg_class where oid=v_rel) then
   raise exception 'DEVICE_SYNC_RLS_DISABLED:%',v_table;
  end if;
  if has_table_privilege('anon',v_rel,'SELECT')
   or has_table_privilege('anon',v_rel,'INSERT')
   or has_table_privilege('authenticated',v_rel,'INSERT')
   or has_table_privilege('authenticated',v_rel,'UPDATE')
   or has_table_privilege('authenticated',v_rel,'DELETE')
   or has_table_privilege('authenticated',v_rel,'TRUNCATE') then
   raise exception 'DEVICE_SYNC_CLIENT_WRITE_OR_ANON_ACCESS_GRANTED:%',v_table;
  end if;
 end loop;

 if not has_table_privilege('authenticated','public.research_device_registrations','SELECT')
  or not has_table_privilege('authenticated','public.research_device_events','SELECT')
  or not has_table_privilege('authenticated','public.research_device_sync_batches','SELECT') then
  raise exception 'DEVICE_SYNC_REQUIRED_READ_GRANTS_MISSING';
 end if;

 if not has_table_privilege('service_role','public.research_device_registrations','INSERT')
  or not has_table_privilege('service_role','public.research_device_sync_challenges','INSERT')
  or not has_table_privilege('service_role','public.research_device_sync_batches','INSERT') then
  raise exception 'DEVICE_SYNC_GATEWAY_ROLE_GRANTS_MISSING';
 end if;

 -- No private key, shared secret, or raw challenge nonce may be persisted.
 select count(*) into v_bad
 from information_schema.columns
 where table_schema='public'
  and table_name=any(v_tables)
  and column_name ~* '(private_key|secret_key|raw_nonce|private_jwk|plaintext_key)';
 if v_bad<>0 then
  raise exception 'DEVICE_SYNC_PRIVATE_MATERIAL_COLUMN_PRESENT';
 end if;

 if not exists(
  select 1 from pg_trigger t
  join pg_class c on c.oid=t.tgrelid
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relname='research_device_events'
   and t.tgname='research_device_events_immutable' and not t.tgisinternal
 ) or not exists(
  select 1 from pg_trigger t
  join pg_class c on c.oid=t.tgrelid
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relname='research_device_sync_batches'
   and t.tgname='research_device_sync_batches_immutable' and not t.tgisinternal
 ) then
  raise exception 'DEVICE_SYNC_APPEND_ONLY_TRIGGERS_MISSING';
 end if;

 if has_function_privilege('anon','public.research_device_history_immutable()','EXECUTE')
  or has_function_privilege('authenticated','public.research_device_history_immutable()','EXECUTE')
  or exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace,
    lateral aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
    where n.nspname='public' and p.proname='research_device_history_immutable' and a.grantee=0) then
  raise exception 'DEVICE_SYNC_TRIGGER_FUNCTION_EXECUTABLE_BY_CLIENT';
 end if;


 -- Both enrolment entry points are restricted to the trusted service gateway.
 if has_function_privilege('anon','public.research_start_device_enrolment(uuid,uuid,uuid,uuid,uuid,text,text,jsonb,text,jsonb,text,bytea,timestamptz)','EXECUTE')
  or has_function_privilege('authenticated','public.research_start_device_enrolment(uuid,uuid,uuid,uuid,uuid,text,text,jsonb,text,jsonb,text,bytea,timestamptz)','EXECUTE')
  or not has_function_privilege('service_role','public.research_start_device_enrolment(uuid,uuid,uuid,uuid,uuid,text,text,jsonb,text,jsonb,text,bytea,timestamptz)','EXECUTE') then
  raise exception 'DEVICE_SYNC_ENROLMENT_START_RPC_ROLE_BOUNDARY_INVALID';
 end if;
 -- The gateway-only proof completion RPC cannot be called with an ordinary
 -- authenticated token; independent approval is an authenticated permission RPC.
 if has_function_privilege('anon','public.research_complete_device_enrolment_proof(uuid,uuid,bytea,text,text,text)','EXECUTE')
  or has_function_privilege('authenticated','public.research_complete_device_enrolment_proof(uuid,uuid,bytea,text,text,text)','EXECUTE')
  or not has_function_privilege('service_role','public.research_complete_device_enrolment_proof(uuid,uuid,bytea,text,text,text)','EXECUTE') then
  raise exception 'DEVICE_SYNC_PROOF_RPC_ROLE_BOUNDARY_INVALID';
 end if;
 if has_function_privilege('anon','public.research_decide_device_registration(uuid,uuid,text,text)','EXECUTE')
  or not has_function_privilege('authenticated','public.research_decide_device_registration(uuid,uuid,text,text)','EXECUTE') then
  raise exception 'DEVICE_SYNC_DEVICE_APPROVAL_RPC_GRANTS_INVALID';
 end if;
 if not exists(
  select 1 from public.permissions p
  where p.permission_code='manage_research_devices'
 ) then
  raise exception 'DEVICE_SYNC_DEDICATED_DEVICE_MANAGER_PERMISSION_MISSING';
 end if;
 if exists(
  select 1 from public.permissions p
  join public.role_permissions rp on rp.permission_id=p.id
  join public.roles r on r.id=rp.role_id
  where p.permission_code='manage_research_devices'
   and r.role_code='secretary_general'
 ) then
  raise exception 'DEVICE_SYNC_PERMISSION_MUST_NOT_BE_AUTO_GRANTED_TO_SECRETARY_GENERAL';
 end if;

 if exists(
  select 1 from pg_policies
  where schemaname='public'
   and tablename in ('research_device_registrations','research_device_events','research_device_sync_batches')
   and (
    position('manage_research_devices' in coalesce(qual,''))=0
    or position('manage_research_enumerator_assignments' in coalesce(qual,''))>0
   )
 ) or (
  select count(*) from pg_policies
  where schemaname='public'
   and tablename in ('research_device_registrations','research_device_events','research_device_sync_batches')
   and position('manage_research_devices' in coalesce(qual,''))>0
 )<>3 then
  raise exception 'DEVICE_SYNC_READ_POLICIES_NOT_ALIGNED_TO_DEDICATED_PERMISSION';
 end if;
 if exists(
  select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
   and p.proname in ('research_complete_device_enrolment_proof','research_decide_device_registration')
   and not coalesce(p.proconfig,'{}'::text[]) @> array['search_path=""']
 ) then
  raise exception 'DEVICE_SYNC_RPC_SEARCH_PATH_NOT_PINNED';
 end if;


 -- The gateway checks collection permission with the caller's authenticated JWT.
 -- Privileged device RPCs re-check assignment/authorization inside SECURITY DEFINER
 -- database functions; service_role does not need direct permission-helper EXECUTE.
 if has_function_privilege('anon','public.has_vdc_permission(text,uuid)','EXECUTE')
  or not has_function_privilege('authenticated','public.has_vdc_permission(text,uuid)','EXECUTE') then
  raise exception 'DEVICE_SYNC_PERMISSION_HELPER_CLIENT_GRANTS_INVALID';
 end if;

 -- Signed batch RPCs must be callable only by the trusted Edge service role.
 if has_function_privilege('anon',
   'public.research_issue_device_sync_challenge(uuid,uuid,uuid,uuid,integer,uuid,bytea,bytea,timestamptz)','EXECUTE')
  or has_function_privilege('authenticated',
   'public.research_issue_device_sync_challenge(uuid,uuid,uuid,uuid,integer,uuid,bytea,bytea,timestamptz)','EXECUTE')
  or not has_function_privilege('service_role',
   'public.research_issue_device_sync_challenge(uuid,uuid,uuid,uuid,integer,uuid,bytea,bytea,timestamptz)','EXECUTE')
  or has_function_privilege('anon',
   'public.research_accept_device_sync_batch(uuid,uuid,bytea,bytea,jsonb)','EXECUTE')
  or has_function_privilege('authenticated',
   'public.research_accept_device_sync_batch(uuid,uuid,bytea,bytea,jsonb)','EXECUTE')
  or not has_function_privilege('service_role',
   'public.research_accept_device_sync_batch(uuid,uuid,bytea,bytea,jsonb)','EXECUTE') then
  raise exception 'DEVICE_SYNC_ACCEPTANCE_RPC_ROLE_BOUNDARY_INVALID';
 end if;
 if exists(
  select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
   and p.proname in ('research_issue_device_sync_challenge','research_accept_device_sync_batch')
   and (not p.prosecdef or not coalesce(p.proconfig,'{}'::text[]) @> array['search_path=""'])
 ) then
  raise exception 'DEVICE_SYNC_ACCEPTANCE_RPC_SECURITY_DEFINER_OR_SEARCH_PATH_INVALID';
 end if;
 -- Every signed sync challenge must persist a positive, server-bound key version.
 if not exists(
  select 1 from information_schema.columns
  where table_schema='public' and table_name='research_device_sync_challenges'
   and column_name='key_version' and is_nullable='NO'
 ) then
  raise exception 'DEVICE_SYNC_CHALLENGE_KEY_VERSION_COLUMN_MISSING_OR_NULLABLE';
 end if;
 if not exists(
  select 1 from pg_trigger t
  join pg_class c on c.oid=t.tgrelid
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relname='research_device_sync_challenges'
   and t.tgname='research_sync_challenge_key_version_binding'
   and not t.tgisinternal
 ) then
  raise exception 'DEVICE_SYNC_CHALLENGE_KEY_VERSION_TRIGGER_MISSING';
 end if;
 if has_function_privilege('anon','public.research_bind_sync_challenge_key_version()','EXECUTE')
  or has_function_privilege('authenticated','public.research_bind_sync_challenge_key_version()','EXECUTE')
  or exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace,
    lateral aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
    where n.nspname='public' and p.proname='research_bind_sync_challenge_key_version'
     and a.grantee=0) then
  raise exception 'DEVICE_SYNC_KEY_VERSION_TRIGGER_FUNCTION_CLIENT_EXECUTABLE';
 end if;

 -- The version registry is visible only through scoped read policy; clients cannot mutate it.
 if not has_table_privilege('authenticated','public.research_device_key_versions','SELECT')
  or not has_table_privilege('service_role','public.research_device_key_versions','INSERT')
  or not has_table_privilege('service_role','public.research_device_key_rotation_challenges','INSERT')
  or has_table_privilege('authenticated','public.research_device_key_rotation_challenges','SELECT') then
  raise exception 'DEVICE_KEY_VERSION_TABLE_GRANTS_INVALID';
 end if;
 if not exists(select 1 from pg_trigger t join pg_class c on c.oid=t.tgrelid
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relname='research_device_key_versions'
   and t.tgname='research_device_key_version_immutable' and not t.tgisinternal) then
  raise exception 'DEVICE_KEY_VERSION_IMMUTABILITY_TRIGGER_MISSING';
 end if;
 if has_function_privilege('anon','public.research_stage_device_key_rotation(uuid,uuid,integer,jsonb,text,jsonb,text,bytea,timestamptz)','EXECUTE')
  or has_function_privilege('authenticated','public.research_stage_device_key_rotation(uuid,uuid,integer,jsonb,text,jsonb,text,bytea,timestamptz)','EXECUTE')
  or not has_function_privilege('service_role','public.research_stage_device_key_rotation(uuid,uuid,integer,jsonb,text,jsonb,text,bytea,timestamptz)','EXECUTE')
  or has_function_privilege('authenticated','public.research_complete_device_key_rotation_proof(uuid,uuid,bytea,text,text,text)','EXECUTE')
  or not has_function_privilege('service_role','public.research_complete_device_key_rotation_proof(uuid,uuid,bytea,text,text,text)','EXECUTE')
  or has_function_privilege('anon','public.research_decide_device_key_rotation(uuid,uuid,integer,text,text)','EXECUTE')
  or not has_function_privilege('authenticated','public.research_decide_device_key_rotation(uuid,uuid,integer,text,text)','EXECUTE') then
  raise exception 'DEVICE_KEY_ROTATION_RPC_ROLE_BOUNDARY_INVALID';
 end if;
 if not exists(select 1 from information_schema.columns
  where table_schema='public' and table_name='research_device_key_versions'
   and column_name='key_version' and is_nullable='NO')
  or not exists(select 1 from pg_indexes where schemaname='public'
   and indexname='research_device_key_versions_one_active_idx')
  or not exists(select 1 from pg_indexes where schemaname='public'
   and indexname='research_device_key_versions_one_pending_idx') then
  raise exception 'DEVICE_KEY_VERSION_REGISTRY_CONSTRAINTS_MISSING';
 end if;

 -- Challenge rows are deliberately not client-readable; only the trusted
 -- gateway role may issue, inspect or consume them.
 if has_table_privilege('authenticated','public.research_device_enrolment_challenges','SELECT')
  or has_table_privilege('authenticated','public.research_device_sync_challenges','SELECT') then
  raise exception 'DEVICE_SYNC_CHALLENGE_TABLE_EXPOSED_TO_CLIENT';
 end if;

 if exists(
  select 1 from pg_policies
  where schemaname='public'
   and tablename in ('research_device_enrolment_challenges','research_device_sync_challenges')
   and roles && array['anon','authenticated']::name[]
 ) then
  raise exception 'DEVICE_SYNC_CHALLENGE_CLIENT_POLICY_PRESENT';
 end if;
end;
$test$;

rollback;
