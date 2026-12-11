-- Research database security posture checks. Synthetic disposable CI database only.
-- Fail closed if a research table is missing RLS, grants direct access to anon,
-- grants direct writes to authenticated, or a research SECURITY DEFINER function
-- lacks a pinned empty search_path / is executable by anon or PUBLIC.

do $security_posture$
declare
  v_bad text;
  v_count integer;
begin
  select string_agg(format('%I', c.relname), ', ' order by c.relname)
    into v_bad
  from pg_class c
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public'
    and c.relkind in ('r','p')
    and c.relname like 'research\_%' escape '\'
    and not c.relrowsecurity;

  if v_bad is not null then
    raise exception 'Research tables without RLS: %', v_bad;
  end if;

  select string_agg(format('%I', c.relname), ', ' order by c.relname)
    into v_bad
  from pg_class c
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public'
    and c.relkind in ('r','p')
    and c.relname like 'research\_%' escape '\'
    and (
      has_table_privilege('anon',c.oid,'SELECT')
      or has_table_privilege('anon',c.oid,'INSERT')
      or has_table_privilege('anon',c.oid,'UPDATE')
      or has_table_privilege('anon',c.oid,'DELETE')
    );

  if v_bad is not null then
    raise exception 'Anonymous role has direct table privileges on research tables: %', v_bad;
  end if;

  select string_agg(format('%I', c.relname), ', ' order by c.relname)
    into v_bad
  from pg_class c
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public'
    and c.relkind in ('r','p')
    and c.relname like 'research\_%' escape '\'
    and (
      has_table_privilege('authenticated',c.oid,'INSERT')
      or has_table_privilege('authenticated',c.oid,'UPDATE')
      or has_table_privilege('authenticated',c.oid,'DELETE')
    );

  if v_bad is not null then
    raise exception 'Authenticated role has direct write privileges on research tables: %', v_bad;
  end if;

  select string_agg(format('%I', c.relname), ', ' order by c.relname)
    into v_bad
  from pg_class c
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public'
    and c.relkind in ('r','p')
    and c.relname like 'research\_%' escape '\'
    and has_table_privilege('authenticated',c.oid,'SELECT')
    and not exists (
      select 1 from pg_policies p
      where p.schemaname='public' and p.tablename=c.relname
        and p.cmd in ('SELECT','ALL')
    );

  if v_bad is not null then
    raise exception 'Research tables without an explicit SELECT policy: %', v_bad;
  end if;

  select string_agg(format('%I.%I',p.tablename,p.policyname), ', ' order by p.tablename,p.policyname)
    into v_bad
  from pg_policies p
  where p.schemaname='public'
    and p.tablename like ('research' || chr(92) || '_%') escape chr(92)
    and p.cmd in ('SELECT','ALL')
    and coalesce(p.qual,'') not ilike '%vdc_id%'
    and coalesce(p.qual,'') not ilike '%auth.uid%';

  if v_bad is not null then
    raise exception 'Research SELECT policies lack an explicit VDC/user scope predicate: %', v_bad;
  end if;

  if has_table_privilege('authenticated','public.research_indicator_metadata_rule_sets','SELECT') then
    raise exception 'Authenticated users must not directly read the private metadata rule-set catalogue';
  end if;

  select string_agg(p.oid::regprocedure::text, ', ' order by p.oid::regprocedure::text)
    into v_bad
  from pg_proc p
  join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
    and p.proname like 'research\_%' escape '\'
    and p.prosecdef
    and not coalesce(p.proconfig, array[]::text[]) @> array['search_path=""']::text[];

  if v_bad is not null then
    raise exception 'Research SECURITY DEFINER functions without pinned empty search_path: %', v_bad;
  end if;

  select string_agg(p.oid::regprocedure::text, ', ' order by p.oid::regprocedure::text)
    into v_bad
  from pg_proc p
  join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
    and p.proname like 'research\_%' escape '\'
    and (
      has_function_privilege('anon',p.oid,'EXECUTE')
      or exists (
        select 1
        from aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
        where a.grantee=0 and a.privilege_type='EXECUTE'
      )
    );

  if v_bad is not null then
    raise exception 'Research functions executable by anon or PUBLIC: %', v_bad;
  end if;

  -- Each approved RPC name must resolve to exactly one authenticated SECURITY DEFINER
  -- overload. A second overload with the same approved name must not inherit approval
  -- merely because the allowlist is name-based.
  select string_agg(format('%I (%s overloads)',overloads.proname,overloads.overload_count), ', ' order by overloads.proname)
    into v_bad
  from (
    select p.proname,count(*) as overload_count
    from pg_proc p
    join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public'
      and p.proname like 'research\_%' escape '\'
      and p.prosecdef
      and has_function_privilege('authenticated',p.oid,'EXECUTE')
    group by p.proname
    having count(*)>1
  ) overloads;

  if v_bad is not null then
    raise exception 'Approved Research RPC names must not have extra authenticated SECURITY DEFINER overloads: %',v_bad;
  end if;

  -- Authenticated execution is restricted to the explicit Research RPC allowlist.
  -- New SECURITY DEFINER functions must be reviewed and added deliberately.
  with approved_rpc(proname) as (
    values
      ('research_approve_study'),
      ('research_create_instrument'),
      ('research_create_study'),
      ('research_create_interview'),
      ('research_submit_interview'),
      ('research_decide_device_registration'),
      ('research_decide_device_key_rotation'),
      ('research_decide_fieldwork'),
      ('research_decide_instrument'),
      ('research_governance_authority_decide'),
      ('research_governance_authority_propose'),
      ('research_governance_authority_revoke'),
      ('research_governance_create'),
      ('research_governance_endorse'),
      ('research_governance_record_admin_decision'),
      ('research_governance_record_admin_decision_v2'),
      ('research_governance_reject'),
      ('research_governance_submit'),
      ('research_list_studies'),
      ('research_manage_enumerator_assignment'),
      ('research_record_participant_consent'),
      ('research_reject_study'),
      ('research_request_fieldwork'),
      ('research_revoke_fieldwork'),
      ('research_submit_instrument'),
      ('research_withdraw_participant_consent'),
      ('research_indicator_create_draft'),
      ('research_indicator_update_draft'),
      ('research_indicator_bind_source'),
      ('research_indicator_unbind_source'),
      ('research_indicator_submit'),
      ('research_indicator_decide'),
      ('research_indicator_create_revision'),
      ('research_indicator_retire'),
      ('research_indicator_validate_draft')
  )
  select string_agg(p.oid::regprocedure::text, ', ' order by p.oid::regprocedure::text)
    into v_bad
  from pg_proc p
  join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
    and p.proname like 'research\_%' escape '\'
    and p.prosecdef
    and has_function_privilege('authenticated',p.oid,'EXECUTE')
    and not exists (select 1 from approved_rpc a where a.proname=p.proname);

  if v_bad is not null then
    raise exception 'Unapproved Research SECURITY DEFINER functions are executable by authenticated: %',v_bad;
  end if;

  with approved_rpc(proname) as (
    values
      ('research_approve_study'),('research_create_instrument'),('research_create_study'),
      ('research_create_interview'),('research_submit_interview'),('research_decide_device_registration'),('research_decide_device_key_rotation'),('research_decide_fieldwork'),('research_decide_instrument'),
      ('research_governance_authority_decide'),('research_governance_authority_propose'),
      ('research_governance_authority_revoke'),('research_governance_create'),
      ('research_governance_endorse'),('research_governance_record_admin_decision'),
      ('research_governance_record_admin_decision_v2'),('research_governance_reject'),
      ('research_governance_submit'),('research_list_studies'),
      ('research_manage_enumerator_assignment'),('research_record_participant_consent'),
      ('research_reject_study'),('research_request_fieldwork'),('research_revoke_fieldwork'),
      ('research_submit_instrument'),('research_withdraw_participant_consent'),
      ('research_indicator_create_draft'),('research_indicator_update_draft'),
      ('research_indicator_bind_source'),('research_indicator_unbind_source'),
      ('research_indicator_submit'),('research_indicator_decide'),
      ('research_indicator_create_revision'),('research_indicator_retire'),
      ('research_indicator_validate_draft')
  )
  select string_agg(a.proname, ', ' order by a.proname)
    into v_bad
  from approved_rpc a
  where not exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public' and p.proname=a.proname and p.prosecdef
      and has_function_privilege('authenticated',p.oid,'EXECUTE')
  );

  if v_bad is not null then
    raise exception 'Approved Research RPCs are missing or not executable by authenticated: %',v_bad;
  end if;

  -- Trigger entry points are invoked by PostgreSQL, not by API roles.
  -- Keep the append-only governance trigger inaccessible to authenticated callers.
  if has_function_privilege(
    'authenticated',
    'public.research_governance_authority_event_immutable()',
    'EXECUTE'
  ) then
    raise exception 'Research governance trigger function must not be executable by authenticated';
  end if;

  select count(*) into v_count
  from pg_class c
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relkind in ('r','p')
    and c.relname like 'research\_%' escape '\'
    and c.relrowsecurity;

  if v_count < 10 then
    raise exception 'Unexpectedly few RLS-protected research tables found: %', v_count;
  end if;

  raise notice 'Research security posture passed: % RLS-protected tables checked.',v_count;
end
$security_posture$;

select 'research database security posture checks passed' as result;
