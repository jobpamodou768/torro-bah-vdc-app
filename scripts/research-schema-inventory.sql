-- Read-only Research schema inventory for baseline reconciliation.
-- This script reads PostgreSQL catalog metadata only. It does not read application rows,
-- Auth user records, secrets, Storage object contents, or Vault values. It is a Research-scope
-- inventory aid, not a complete database schema-only export or a migration-ledger repair tool.
-- Run in the target Supabase SQL editor/connector with catalog visibility.

select jsonb_build_object(
  'captured_at', transaction_timestamp(),
  'relations', coalesce((
    select jsonb_agg(jsonb_build_object(
      'schema', n.nspname,
      'name', c.relname,
      'row_security_enabled', c.relrowsecurity,
      'force_row_security', c.relforcerowsecurity,
      'columns', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'ordinal', a.attnum,
          'name', a.attname,
          'type', format_type(a.atttypid, a.atttypmod),
          'not_null', a.attnotnull,
          'default', pg_get_expr(d.adbin, d.adrelid),
          'identity', a.attidentity,
          'generated', a.attgenerated
        ) order by a.attnum), '[]'::jsonb)
        from pg_attribute a
        left join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
        where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
      ),
      'constraints', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'name', con.conname,
          'type', con.contype,
          'definition', pg_get_constraintdef(con.oid, true),
          'deferrable', con.condeferrable,
          'initially_deferred', con.condeferred,
          'validated', con.convalidated
        ) order by con.conname), '[]'::jsonb)
        from pg_constraint con where con.conrelid = c.oid
      ),
      'indexes', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'name', ic.relname,
          'definition', pg_get_indexdef(ix.indexrelid)
        ) order by ic.relname), '[]'::jsonb)
        from pg_index ix join pg_class ic on ic.oid = ix.indexrelid
        where ix.indrelid = c.oid
      ),
      'triggers', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'name', t.tgname,
          'definition', pg_get_triggerdef(t.oid, true)
        ) order by t.tgname), '[]'::jsonb)
        from pg_trigger t where t.tgrelid = c.oid and not t.tgisinternal
      )
    ) order by n.nspname, c.relname)
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public'
      and c.relkind in ('r','p','v','m')
      and c.relname like 'research_%'
  ), '[]'::jsonb),
  'policies', coalesce((
    select jsonb_agg(jsonb_build_object(
      'schema', schemaname,
      'table', tablename,
      'name', policyname,
      'permissive', permissive,
      'roles', roles,
      'command', cmd,
      'using', qual,
      'with_check', with_check
    ) order by schemaname, tablename, policyname)
    from pg_policies
    where schemaname = 'public' and tablename like 'research_%'
  ), '[]'::jsonb),
  'table_grants', coalesce((
    select jsonb_agg(jsonb_build_object(
      'schema', table_schema,
      'table', table_name,
      'grantee', grantee,
      'privilege', privilege_type,
      'grantable', is_grantable
    ) order by table_schema, table_name, grantee, privilege_type)
    from information_schema.role_table_grants
    where table_schema = 'public' and table_name like 'research_%'
  ), '[]'::jsonb),
  'functions', coalesce((
    select jsonb_agg(jsonb_build_object(
      'schema', ns.nspname,
      'name', p.proname,
      'identity_arguments', pg_get_function_identity_arguments(p.oid),
      'result_type', pg_get_function_result(p.oid),
      'security_definer', p.prosecdef,
      'volatility', p.provolatile,
      'configuration', p.proconfig,
      'acl', p.proacl,
      'definition', pg_get_functiondef(p.oid)
    ) order by ns.nspname, p.proname, pg_get_function_identity_arguments(p.oid))
    from pg_proc p
    join pg_namespace ns on ns.oid = p.pronamespace
    where ns.nspname in ('public','private')
      and p.prokind in ('f','p')
      and (p.proname like 'research_%'
        or p.proname in ('has_permission','has_active_vdc_role','has_vdc_financial_permission','is_approved_vdc_member'))
  ), '[]'::jsonb)
) as research_schema_inventory;
