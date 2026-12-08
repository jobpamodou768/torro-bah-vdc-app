-- Post-patch assertions. Run only after the baseline Research schema/RPC
-- tests have passed and research-device-bound-sync-draft.sql is applied.
-- This file verifies privilege/catalog state; it does not submit respondent data.

do $device_sync_postpatch$
declare
  v_count integer;
  v_function regprocedure;
  v_table text;
  v_privilege text;
begin
  if not exists (
    select 1 from pg_class c
    join pg_namespace n on n.oid=c.relnamespace
    where n.nspname='public'
      and c.relname='research_device_sync_challenges'
      and c.relkind='r' and c.relrowsecurity
  ) then
    raise exception 'Private device sync challenge ledger is missing or RLS is disabled';
  end if;

  if has_table_privilege('anon','public.research_device_sync_challenges','SELECT')
     or has_table_privilege('anon','public.research_device_sync_challenges','INSERT')
     or has_table_privilege('authenticated','public.research_device_sync_challenges','SELECT')
     or has_table_privilege('authenticated','public.research_device_sync_challenges','INSERT') then
    raise exception 'Client roles have direct access to the private device sync challenge ledger';
  end if;

  foreach v_table in array array[
    'public.research_interviews',
    'public.research_responses',
    'public.research_sensitive_responses',
    'public.research_response_batches',
    'public.research_device_sync_challenges'
  ] loop
    foreach v_privilege in array array['INSERT','UPDATE','DELETE','TRUNCATE'] loop
      if has_table_privilege('anon',v_table,v_privilege)
         or has_table_privilege('authenticated',v_table,v_privilege) then
        raise exception 'Client direct-write privilege % remains on %',v_privilege,v_table;
      end if;
    end loop;
  end loop;

  foreach v_function in array array[
    'public.research_sync_actor_is_authorised(uuid,uuid)'::regprocedure,
    'public.research_issue_device_sync_challenge(uuid,uuid,uuid,uuid,integer,uuid,bytea)'::regprocedure,
    'public.research_accept_device_sync_batch(uuid,uuid,bytea,bytea)'::regprocedure,
    'public.research_record_device_sync_failure(uuid,uuid,text)'::regprocedure
  ] loop
    if has_function_privilege('anon',v_function,'EXECUTE')
       or has_function_privilege('authenticated',v_function,'EXECUTE') then
      raise exception 'Client role can execute service-only device sync function %',v_function;
    end if;
  end loop;

  if not has_function_privilege('service_role',
      'public.research_issue_device_sync_challenge(uuid,uuid,uuid,uuid,integer,uuid,bytea)','EXECUTE')
     or not has_function_privilege('service_role',
      'public.research_accept_device_sync_batch(uuid,uuid,bytea,bytea)','EXECUTE')
     or has_function_privilege('authenticated',
      'public.research_record_device_sync_failure(uuid,uuid,text)','EXECUTE')
     or has_function_privilege('anon',
      'public.research_record_device_sync_failure(uuid,uuid,text)','EXECUTE') then
    raise exception 'Service role is missing required device sync RPC execution grants';
  end if;

  if not has_table_privilege('service_role','public.research_device_registrations','SELECT') then
    raise exception 'Trusted service role cannot read approved public device key material';
  end if;

  if not has_function_privilege('service_role',
      'public.research_record_device_sync_failure(uuid,uuid,text)','EXECUTE') then
    raise exception 'Service role is missing sync failure audit RPC execution';
  end if;

  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='research_device_sync_challenges'
      and column_name='failed_attempt_count' and data_type='integer'
  ) then
    raise exception 'Sync challenge failed-attempt counter is missing';
  end if;

  if not has_table_privilege('service_role','public.research_device_sync_challenges','SELECT')
     or not has_table_privilege('service_role','public.research_device_sync_challenges','INSERT')
     or not has_table_privilege('service_role','public.research_device_sync_challenges','UPDATE') then
    raise exception 'Service role is missing private challenge-ledger privileges';
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid='public.research_device_events'::regclass
      and conname='research_device_events_event_type_check'
      and pg_get_constraintdef(oid) like '%sync_batch_accepted%'
  ) then
    raise exception 'Device sync audit event types are missing from the append-only ledger';
  end if;

  if not exists (
    select 1 from information_schema.columns
    where table_schema='public' and table_name='research_response_batches'
      and column_name='payload_sha256' and data_type='bytea'
  ) then
    raise exception 'Response batch ledger is missing the raw SHA-256 digest';
  end if;
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.research_response_batches'::regclass
      and conname='research_response_batches_payload_fingerprint_check'
      and pg_get_constraintdef(oid) like '%length(payload_fingerprint) = 32%'
  ) then
    raise exception 'Historical 32-character response batch fingerprint compatibility constraint is missing';
  end if;
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.research_response_batches'::regclass
      and conname='research_response_batches_device_registration_fk'
  ) then
    raise exception 'Response batch is not bound to a registered device and VDC';
  end if;

  select count(*) into v_count
  from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
    and p.proname in (
      'research_sync_actor_is_authorised',
      'research_issue_device_sync_challenge',
      'research_accept_device_sync_batch'
      ,'research_record_device_sync_failure'
    )
    and exists (
      select 1 from unnest(coalesce(p.proconfig,array[]::text[])) cfg
      where cfg in ('search_path=','search_path=""')
    );
  if v_count<>4 then
    raise exception 'Expected empty search_path on all 4 device sync functions, found %',v_count;
  end if;
end;
$device_sync_postpatch$;
