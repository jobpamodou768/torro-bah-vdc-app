-- Read-only catalog inventory for the VDC application.
-- This query inspects PostgreSQL metadata only. It does not read application rows,
-- Auth users, secrets, Storage object contents, Vault values or migration-ledger rows.
-- It is a comprehensive catalog inventory aid, not a pg_dump --schema-only export.

WITH user_schemas AS (
  SELECT oid, nspname, nspowner, nspacl
  FROM pg_namespace
  WHERE nspname NOT LIKE 'pg_%'
    AND nspname <> 'information_schema'
),
user_relations AS (
  SELECT c.oid, n.nspname, c.relname, c.relkind, c.relowner,
         c.relrowsecurity, c.relforcerowsecurity
  FROM pg_class c
  JOIN user_schemas n ON n.oid = c.relnamespace
  WHERE c.relkind IN ('r','p','v','m','f')
),
user_functions AS (
  SELECT p.oid, n.nspname, p.proname, p.prokind, p.proowner,
         p.prosecdef, p.provolatile, p.proisstrict, p.proleakproof,
         p.proparallel, p.proconfig, p.proacl
  FROM pg_proc p
  JOIN user_schemas n ON n.oid = p.pronamespace
  WHERE n.nspname IN ('public','private')
    AND p.prokind IN ('f','p')
)
SELECT jsonb_build_object(
  'captured_at', transaction_timestamp(),
  'scope', 'PostgreSQL catalog metadata only; not a complete schema-only export',
  'schemas', (
    SELECT coalesce(jsonb_agg(jsonb_build_object(
      'name', nspname,
      'owner', pg_get_userbyid(nspowner),
      'acl', nspacl
    ) ORDER BY nspname), '[]'::jsonb)
    FROM user_schemas
  ),
  'extensions', (
    SELECT coalesce(jsonb_agg(jsonb_build_object(
      'name', e.extname,
      'version', e.extversion,
      'schema', n.nspname
    ) ORDER BY e.extname), '[]'::jsonb)
    FROM pg_extension e
    JOIN pg_namespace n ON n.oid = e.extnamespace
  ),
  'relations', (
    SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', r.nspname,
      'name', r.relname,
      'kind', CASE r.relkind
        WHEN 'r' THEN 'table'
        WHEN 'p' THEN 'partitioned_table'
        WHEN 'v' THEN 'view'
        WHEN 'm' THEN 'materialized_view'
        WHEN 'f' THEN 'foreign_table'
        ELSE r.relkind::text
      END,
      'owner', pg_get_userbyid(r.relowner),
      'rls_enabled', r.relrowsecurity,
      'force_rls', r.relforcerowsecurity,
      'columns', (
        SELECT coalesce(jsonb_agg(jsonb_build_object(
          'name', a.attname,
          'position', a.attnum,
          'type', format_type(a.atttypid,a.atttypmod),
          'not_null', a.attnotnull,
          'default', pg_get_expr(d.adbin,d.adrelid),
          'identity', a.attidentity,
          'generated', a.attgenerated
        ) ORDER BY a.attnum), '[]'::jsonb)
        FROM pg_attribute a
        LEFT JOIN pg_attrdef d ON d.adrelid=a.attrelid AND d.adnum=a.attnum
        WHERE a.attrelid=r.oid AND a.attnum>0 AND NOT a.attisdropped
      ),
      'constraints', (
        SELECT coalesce(jsonb_agg(jsonb_build_object(
          'name', con.conname,
          'type', con.contype,
          'definition', pg_get_constraintdef(con.oid,true),
          'validated', con.convalidated,
          'deferrable', con.condeferrable,
          'initially_deferred', con.condeferred
        ) ORDER BY con.conname), '[]'::jsonb)
        FROM pg_constraint con WHERE con.conrelid=r.oid
      ),
      'indexes', (
        SELECT coalesce(jsonb_agg(jsonb_build_object(
          'name', ci.relname,
          'definition', pg_get_indexdef(i.indexrelid),
          'unique', i.indisunique,
          'primary', i.indisprimary,
          'valid', i.indisvalid
        ) ORDER BY ci.relname), '[]'::jsonb)
        FROM pg_index i
        JOIN pg_class ci ON ci.oid=i.indexrelid
        WHERE i.indrelid=r.oid
      ),
      'triggers', (
        SELECT coalesce(jsonb_agg(jsonb_build_object(
          'name', t.tgname,
          'enabled', t.tgenabled,
          'definition', pg_get_triggerdef(t.oid,true)
        ) ORDER BY t.tgname), '[]'::jsonb)
        FROM pg_trigger t
        WHERE t.tgrelid=r.oid AND NOT t.tgisinternal
      ),
      'view_definition', CASE WHEN r.relkind IN ('v','m') THEN pg_get_viewdef(r.oid,true) ELSE NULL END
    ) ORDER BY r.nspname,r.relname), '[]'::jsonb)
    FROM user_relations r
  ),
  'sequences', (
    SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname,
      'name', c.relname,
      'owner', pg_get_userbyid(c.relowner),
      'acl', c.relacl
    ) ORDER BY n.nspname,c.relname), '[]'::jsonb)
    FROM pg_class c
    JOIN user_schemas n ON n.oid=c.relnamespace
    WHERE c.relkind='S'
  ),
  'policies', (
    SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', schemaname,
      'table', tablename,
      'name', policyname,
      'permissive', permissive,
      'roles', roles,
      'command', cmd,
      'using', qual,
      'check', with_check
    ) ORDER BY schemaname,tablename,policyname), '[]'::jsonb)
    FROM pg_policies
    WHERE schemaname NOT LIKE 'pg_%'
      AND schemaname <> 'information_schema'
  ),
  'default_privileges', (
    SELECT coalesce(jsonb_agg(jsonb_build_object(
      'owner', pg_get_userbyid(d.defaclrole),
      'schema', n.nspname,
      'object_type', d.defaclobjtype,
      'grantee', CASE WHEN a.grantee=0 THEN 'PUBLIC' ELSE a.grantee::regrole::text END,
      'privilege', a.privilege_type,
      'grantable', a.is_grantable
    ) ORDER BY pg_get_userbyid(d.defaclrole),n.nspname,d.defaclobjtype,a.grantee,a.privilege_type), '[]'::jsonb)
    FROM pg_default_acl d
    LEFT JOIN pg_namespace n ON n.oid=d.defaclnamespace
    CROSS JOIN LATERAL aclexplode(d.defaclacl) a
    WHERE d.defaclnamespace=0 OR n.nspname NOT LIKE 'pg_%'
  ),
  'table_grants', (
    SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', table_schema,
      'table', table_name,
      'grantee', grantee,
      'privilege', privilege_type,
      'grantable', is_grantable
    ) ORDER BY table_schema,table_name,grantee,privilege_type), '[]'::jsonb)
    FROM information_schema.role_table_grants
    WHERE table_schema NOT LIKE 'pg_%'
      AND table_schema <> 'information_schema'
  ),
  'functions', (
    SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', nspname,
      'name', proname,
      'kind', prokind,
      'identity_arguments', pg_get_function_identity_arguments(oid),
      'result', pg_get_function_result(oid),
      'owner', pg_get_userbyid(proowner),
      'security_definer', prosecdef,
      'volatility', provolatile,
      'strict', proisstrict,
      'leakproof', proleakproof,
      'parallel', proparallel,
      'configuration', proconfig,
      'acl', proacl,
      'definition', CASE WHEN prosecdef THEN pg_get_functiondef(oid) ELSE NULL END
    ) ORDER BY nspname,proname,pg_get_function_identity_arguments(oid)), '[]'::jsonb)
    FROM user_functions
  ),
  'types', (
    SELECT coalesce(jsonb_agg(jsonb_build_object(
      'schema', n.nspname,
      'name', t.typname,
      'kind', t.typtype,
      'category', t.typcategory,
      'base_type', CASE WHEN t.typbasetype<>0 THEN format_type(t.typbasetype,t.typtypmod) ELSE NULL END,
      'enum_labels', (
        SELECT coalesce(jsonb_agg(e.enumlabel ORDER BY e.enumsortorder), '[]'::jsonb)
        FROM pg_enum e WHERE e.enumtypid=t.oid
      )
    ) ORDER BY n.nspname,t.typname), '[]'::jsonb)
    FROM pg_type t
    JOIN user_schemas n ON n.oid=t.typnamespace
    WHERE t.typtype IN ('d','e','c','r') AND t.typelem=0
  ),
  'storage_policies', (
    SELECT coalesce(jsonb_agg(jsonb_build_object(
      'table', tablename,
      'name', policyname,
      'permissive', permissive,
      'roles', roles,
      'command', cmd,
      'using', qual,
      'check', with_check
    ) ORDER BY tablename,policyname), '[]'::jsonb)
    FROM pg_policies WHERE schemaname='storage'
  ),
  'auth_triggers', (
    SELECT coalesce(jsonb_agg(jsonb_build_object(
      'table', c.relname,
      'name', t.tgname,
      'enabled', t.tgenabled,
      'definition', pg_get_triggerdef(t.oid,true)
    ) ORDER BY c.relname,t.tgname), '[]'::jsonb)
    FROM pg_trigger t
    JOIN pg_class c ON c.oid=t.tgrelid
    JOIN pg_namespace n ON n.oid=c.relnamespace
    WHERE n.nspname='auth' AND NOT t.tgisinternal
  ),
  'security_summary', jsonb_build_object(
    'public_tables_without_rls', (
      SELECT coalesce(jsonb_agg(nspname||'.'||relname ORDER BY nspname,relname), '[]'::jsonb)
      FROM user_relations WHERE nspname='public' AND relkind IN ('r','p') AND NOT relrowsecurity
    ),
    'public_tables_without_force_rls', (
      SELECT coalesce(jsonb_agg(nspname||'.'||relname ORDER BY nspname,relname), '[]'::jsonb)
      FROM user_relations WHERE nspname='public' AND relkind IN ('r','p') AND relrowsecurity AND NOT relforcerowsecurity
    ),
    'security_definer_without_search_path', (
      SELECT coalesce(jsonb_agg(nspname||'.'||proname||'('||pg_get_function_identity_arguments(oid)||')' ORDER BY nspname,proname), '[]'::jsonb)
      FROM user_functions
      WHERE prosecdef AND (
        proconfig IS NULL OR NOT EXISTS (
          SELECT 1 FROM unnest(proconfig) cfg WHERE cfg LIKE 'search_path=%'
        )
      )
    ),
    'security_definer_with_search_path', (
      SELECT coalesce(jsonb_agg(jsonb_build_object(
        'function',nspname||'.'||proname||'('||pg_get_function_identity_arguments(oid)||')',
        'configuration',proconfig
      ) ORDER BY nspname,proname), '[]'::jsonb)
      FROM user_functions
      WHERE prosecdef AND EXISTS (
        SELECT 1 FROM unnest(proconfig) cfg WHERE cfg LIKE 'search_path=%'
      )
    ),
    'anon_execute_functions', (
      SELECT coalesce(jsonb_agg(nspname||'.'||proname||'('||pg_get_function_identity_arguments(oid)||')' ORDER BY nspname,proname), '[]'::jsonb)
      FROM user_functions p
      WHERE EXISTS (SELECT 1 FROM pg_roles r WHERE r.rolname='anon' AND has_function_privilege(r.oid,p.oid,'EXECUTE'))
    ),
    'anon_table_grants', (
      SELECT coalesce(jsonb_agg(table_schema||'.'||table_name||':'||privilege_type ORDER BY table_schema,table_name,privilege_type), '[]'::jsonb)
      FROM information_schema.role_table_grants
      WHERE grantee='anon' AND table_schema NOT LIKE 'pg_%' AND table_schema<>'information_schema'
    ),
    'anon_default_privileges', (
      SELECT coalesce(jsonb_agg(jsonb_build_object(
        'owner',pg_get_userbyid(d.defaclrole),
        'schema',CASE WHEN d.defaclnamespace=0 THEN '* GLOBAL *' ELSE n.nspname END,
        'object_type',d.defaclobjtype,
        'privilege',a.privilege_type
      ) ORDER BY pg_get_userbyid(d.defaclrole),d.defaclnamespace,d.defaclobjtype,a.privilege_type), '[]'::jsonb)
      FROM pg_default_acl d
      LEFT JOIN pg_namespace n ON n.oid=d.defaclnamespace
      CROSS JOIN LATERAL aclexplode(d.defaclacl) a
      WHERE a.grantee=(SELECT oid FROM pg_roles WHERE rolname='anon')
        AND (d.defaclnamespace=0 OR (n.nspname NOT LIKE 'pg_%' AND n.nspname<>'information_schema'))
    )
  )
) AS vdc_schema_inventory;
