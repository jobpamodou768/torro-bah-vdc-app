-- Read-only structural inventory for a Supabase project.
-- Run in the SQL editor with a role allowed to inspect catalog metadata.
-- Does not select application rows, Auth users, secrets, Vault values, or Storage objects.
-- Every statement is SELECT-only.

-- 1. Public schema object counts and RLS coverage.
select
  (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace
   where n.nspname='public' and c.relkind in ('r','p')) as public_tables,
  (select count(*) from information_schema.columns where table_schema='public') as public_columns,
  (select count(*) from pg_constraint c join pg_namespace n on n.oid=c.connamespace
   where n.nspname='public') as public_constraints,
  (select count(*) from pg_indexes where schemaname='public') as public_indexes,
  (select count(*) from information_schema.triggers where trigger_schema='public') as public_triggers,
  (select count(*) from pg_policies where schemaname='public') as public_policies,
  (select count(*) from pg_proc p join pg_namespace n on n.oid=p.pronamespace
   where n.nspname='public') as public_functions,
  (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace
   where n.nspname='public' and c.relkind in ('r','p') and c.relrowsecurity) as rls_enabled_tables,
  (select count(*) from pg_class c join pg_namespace n on n.oid=c.relnamespace
   where n.nspname='public' and c.relkind in ('r','p') and c.relforcerowsecurity) as force_rls_tables;

-- 2. Table-level structural manifest (names and column counts only).
select c.relname as table_name, count(a.attnum) as column_count,
       c.relrowsecurity as rls_enabled, c.relforcerowsecurity as force_rls
from pg_class c
join pg_namespace n on n.oid=c.relnamespace
left join pg_attribute a on a.attrelid=c.oid and a.attnum>0 and not a.attisdropped
where n.nspname='public' and c.relkind in ('r','p')
group by c.relname, c.relrowsecurity, c.relforcerowsecurity
order by c.relname;

-- 3. Constraint coverage and validation status.
select c.contype as constraint_type, count(*) as constraint_count,
       count(*) filter (where not c.convalidated) as not_validated_count
from pg_constraint c
join pg_namespace n on n.oid=c.connamespace
where n.nspname='public'
group by c.contype
order by c.contype;

-- 4. Index coverage.
select count(*) as index_count,
       count(*) filter (where indexdef ilike '%UNIQUE%') as unique_index_count
from pg_indexes where schemaname='public';

-- 5. Public trigger coverage by table.
select event_object_table as table_name,
       count(distinct trigger_name) as trigger_count
from information_schema.triggers
where trigger_schema='public'
group by event_object_table
order by event_object_table;

-- 6. Private-schema function metadata (definitions are intentionally not selected).
select n.nspname as schema_name, p.proname as function_name,
       pg_get_function_identity_arguments(p.oid) as arguments,
       pg_get_function_result(p.oid) as result_type,
       p.prosecdef as security_definer,
       coalesce(array_to_string(p.proconfig, ','), '') as function_config,
       has_function_privilege('anon', p.oid, 'EXECUTE') as anon_execute,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') as authenticated_execute
from pg_proc p
join pg_namespace n on n.oid=p.pronamespace
where n.nspname='private'
order by p.proname, arguments;

-- 7. Custom Storage object policy inventory (expressions are policy metadata).
select schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
from pg_policies
where schemaname='storage'
order by tablename, policyname;

-- 8. Public policy coverage by table (do not infer correctness from counts).
select tablename, count(*) as policy_count,
       array_agg(distinct cmd order by cmd) as policy_commands
from pg_policies
where schemaname='public'
group by tablename
order by tablename;
