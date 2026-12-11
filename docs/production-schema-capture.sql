-- Torro Bah VDC: production schema inventory capture
-- READ ONLY. Run against the production project only to export catalog definitions.
-- This script does not read application rows, auth credentials, or financial records.
-- Export each result set separately; do not run any DDL from this file.

-- 1. Relation inventory and RLS state
select n.nspname as schema_name, c.relname as object_name, c.relkind,
       c.relrowsecurity as rls_enabled, c.relforcerowsecurity as force_rls
from pg_class c
join pg_namespace n on n.oid = c.relnamespace
where n.nspname = 'public' and c.relkind in ('r','p','v','m','S')
order by c.relkind, c.relname;

-- 2. Table columns, types, nullability, defaults, generated/identity definitions
select c.relname as table_name, a.attnum as ordinal_position, a.attname as column_name,
       format_type(a.atttypid,a.atttypmod) as data_type,
       a.attnotnull as not_null,
       pg_get_expr(ad.adbin,ad.adrelid) as default_expression,
       a.attidentity as identity_kind, a.attgenerated as generated_kind
from pg_class c
join pg_namespace n on n.oid=c.relnamespace
join pg_attribute a on a.attrelid=c.oid and a.attnum>0 and not a.attisdropped
left join pg_attrdef ad on ad.adrelid=c.oid and ad.adnum=a.attnum
where n.nspname='public' and c.relkind in ('r','p')
order by c.relname,a.attnum;

-- 3. Constraints (primary, foreign, unique, check, exclusion)
select conrelid::regclass::text as table_name, conname, contype,
       pg_get_constraintdef(oid,true) as definition, convalidated
from pg_constraint
where connamespace='public'::regnamespace
order by conrelid::regclass::text,conname;

-- 4. Indexes, including partial/expression indexes
select tablename,indexname,indexdef
from pg_indexes where schemaname='public'
order by tablename,indexname;

-- 5. RLS policies
select schemaname,tablename,policyname,permissive,roles,cmd,qual,with_check
from pg_policies where schemaname='public'
order by tablename,policyname;

-- 6. Triggers and their exact definitions
select n.nspname as schema_name,c.relname as table_name,t.tgname as trigger_name,
       pg_get_triggerdef(t.oid,true) as definition,
       p.proname as function_name
from pg_trigger t
join pg_class c on c.oid=t.tgrelid
join pg_namespace n on n.oid=c.relnamespace
join pg_proc p on p.oid=t.tgfoid
where n.nspname='public' and not t.tgisinternal
order by c.relname,t.tgname;

-- 7. Public-schema functions, complete source and security metadata
select p.proname,
       pg_get_function_identity_arguments(p.oid) as identity_arguments,
       pg_get_function_result(p.oid) as result_type,
       l.lanname as language,
       p.prosecdef as security_definer,
       p.provolatile as volatility,
       p.proconfig as function_settings,
       pg_get_functiondef(p.oid) as full_definition
from pg_proc p
join pg_namespace n on n.oid=p.pronamespace
join pg_language l on l.oid=p.prolang
where n.nspname='public'
order by p.proname,identity_arguments;

-- 8. Table/sequence grants (important for API role parity)
select table_schema,table_name,grantee,privilege_type,is_grantable
from information_schema.role_table_grants
where table_schema='public'
order by table_name,grantee,privilege_type;

-- 9. Sequences and ownership
select schemaname,sequencename,sequenceowner,data_type,start_value,min_value,
       max_value,increment_by,cycle
from pg_sequences where schemaname='public'
order by sequencename;

-- 10. Extensions installed in this database
select extname,extversion from pg_extension order by extname;

-- 11. Public enum/domain/composite type inventory
select t.typname,t.typtype,format_type(t.oid,null) as formatted_type
from pg_type t
join pg_namespace n on n.oid=t.typnamespace
where n.nspname='public' and t.typtype in ('e','d','c')
order by t.typname;

-- 12. Views/materialized views (if any)
select schemaname,viewname,definition from pg_views
where schemaname='public' order by viewname;
select schemaname,matviewname,definition from pg_matviews
where schemaname='public' order by matviewname;
