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
  if v_count <> 19 then raise exception 'Expected 19 research tables, found %', v_count; end if;
  select count(*) into v_count from pg_class c join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relkind='r' and c.relname like 'research\_%' escape '\' and c.relrowsecurity;
  if v_count <> 19 then raise exception 'Expected RLS on all 19 research tables, found %', v_count; end if;
  select count(*) into v_count from pg_policies where schemaname='public' and tablename like 'research\_%' escape '\';
  if v_count <> 32 then raise exception 'Expected 32 research policies, found %', v_count; end if;
  select count(*) into v_count from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname like 'research\_%' escape '\';
  if v_count <> 37 then raise exception 'Expected 37 research functions, found %', v_count; end if;
  select count(*) into v_count from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname like 'research\_%' escape '\'
    and coalesce(array_to_string(p.proconfig, ','),'') like '%search_path=""%';
  if v_count <> 37 then raise exception 'Expected empty search_path on all 37 research functions, found %', v_count; end if;

  select count(*) into v_count from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname like 'research\_%' escape '\' and p.prosecdef;
  if v_count <> 35 then raise exception 'Expected 35 SECURITY DEFINER research RPC/helper functions, found %', v_count; end if;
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
  if not exists (select 1 from public.permissions where permission_code='manage_research') then
    raise exception 'Research permission catalogue was not populated';
  end if;
end $$;
select 'research PostgreSQL runtime assertions passed' as result;


-- Exercise permission-denied behaviour under the authenticated role.
insert into auth.users(id) values ('10000000-0000-4000-8000-000000000001') on conflict do nothing;
insert into public.vdcs(id) values ('20000000-0000-4000-8000-000000000002') on conflict do nothing;
insert into public.research_studies(vdc_id,study_code,title,purpose,created_by)
values ('20000000-0000-4000-8000-000000000002','RUNTIME-TEST','Runtime test','Synthetic permission test','10000000-0000-4000-8000-000000000001');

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
