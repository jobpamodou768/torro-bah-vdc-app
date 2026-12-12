\set ON_ERROR_STOP on

-- Disposable test roles and VDC-shaped tables.
do $$
begin
  if not exists (select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
  if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
  if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role nologin; end if;
  if not exists (select 1 from pg_roles where rolname='supabase_admin') then create role supabase_admin nologin superuser; end if;
end
$$;

grant usage on schema public to anon,authenticated,service_role,supabase_admin;

-- Model the explicit Supabase-managed schema defaults that must survive a
-- global PUBLIC EXECUTE revocation. These are distinct, schema-scoped grants.
create schema graphql;
create schema graphql_public;
grant usage,create on schema graphql,graphql_public to supabase_admin;
alter default privileges for role supabase_admin in schema graphql
  grant execute on functions to anon,authenticated,service_role;
alter default privileges for role supabase_admin in schema graphql_public
  grant execute on functions to anon,authenticated,service_role;

create table public.vdc_custom_positions(id uuid primary key default gen_random_uuid());
create table public.vdc_officer_appointments(id uuid primary key default gen_random_uuid());
create table public.vdc_officer_report_events(id uuid primary key default gen_random_uuid());
create table public.vdc_officer_reports(id uuid primary key default gen_random_uuid());
create sequence public.vdc_anon_test_seq;

alter table public.vdc_custom_positions enable row level security;
alter table public.vdc_officer_appointments enable row level security;
alter table public.vdc_officer_report_events enable row level security;
alter table public.vdc_officer_reports enable row level security;

create policy vdc_custom_positions_authenticated_only on public.vdc_custom_positions
  for all to authenticated using (true) with check (true);
create policy vdc_officer_appointments_authenticated_only on public.vdc_officer_appointments
  for all to authenticated using (true) with check (true);
create policy vdc_officer_report_events_authenticated_only on public.vdc_officer_report_events
  for all to authenticated using (true) with check (true);
create policy vdc_officer_reports_authenticated_only on public.vdc_officer_reports
  for all to authenticated using (true) with check (true);

create function public.research_governance_authority_event_immutable()
returns trigger language plpgsql as $$ begin return new; end $$;
create function public.validate_member_role_assignment()
returns trigger language plpgsql as $$ begin return new; end $$;
create function public.verify_vdc_membership_card(card_token text)
returns text language sql stable security definer set search_path=''
as $ select 'VALID'::text $;

-- Legacy Research admin-decision RPC: retained only as a disabled compatibility
-- stub. It must not be directly callable by any API role.
create function public.research_governance_record_admin_decision(
  uuid,text,text,text,text,text,text,jsonb,date,date
) returns uuid
language plpgsql security definer set search_path=''
as $ begin
  raise exception using errcode='42501',
    message='RESEARCH_ADMIN_RECORD_REQUIRES_VERIFIED_AUTHORITY_ID';
end $;

grant all privileges on all tables in schema public to anon,authenticated,service_role;
grant all privileges on all sequences in schema public to anon,authenticated,service_role;
grant execute on all functions in schema public to anon,authenticated,service_role;

-- Recreate the hosted default-privilege problem for both migration owners.
alter default privileges for role postgres in schema public grant all on tables to anon;
alter default privileges for role postgres in schema public grant all on sequences to anon;
alter default privileges for role postgres in schema public grant execute on functions to anon;
alter default privileges for role postgres in schema public grant execute on functions to authenticated,service_role;
alter default privileges for role supabase_admin in schema public grant all on tables to anon;
alter default privileges for role supabase_admin in schema public grant all on sequences to anon;
alter default privileges for role supabase_admin in schema public grant execute on functions to anon;
alter default privileges for role supabase_admin in schema public grant execute on functions to authenticated,service_role;

-- Model the already-existing Supabase GraphQL entry point. Its explicit
-- PUBLIC grant must remain intact: the migration changes future defaults,
-- not the ACL of this existing platform-managed function.
set role supabase_admin;
create function graphql_public.graphql(
  "operationName" text, query text, variables jsonb, extensions jsonb
) returns jsonb language sql as $fn$ select '{}'::jsonb $fn$;
reset role;
grant execute on function graphql_public.graphql(text,text,jsonb,jsonb) to public;

-- Apply the existing trigger-only ACL fixes and the new anonymous default-grant hardening.
\ir ../supabase/migrations/202612100012_revoke_research_authority_trigger_execute.sql
\ir ../supabase/migrations/202612100013_revoke_member_role_trigger_execute.sql
\ir ../supabase/migrations/202612120001_revoke_anon_public_schema_default_privileges.sql
\ir ../supabase/migrations/202612120005_revoke_obsolete_research_admin_decision_rpc.sql

begin;

do $$
declare
  v_table text;
  v_function_acl aclitem[];
  v_count integer;
begin
  foreach v_table in array array[
    'vdc_custom_positions','vdc_officer_appointments',
    'vdc_officer_report_events','vdc_officer_reports'
  ] loop
    if has_table_privilege('anon','public.'||v_table,'SELECT')
      or has_table_privilege('anon','public.'||v_table,'INSERT')
      or has_table_privilege('anon','public.'||v_table,'UPDATE')
      or has_table_privilege('anon','public.'||v_table,'DELETE')
      or has_table_privilege('anon','public.'||v_table,'TRUNCATE') then
      raise exception 'Anonymous role retains direct table privileges on %',v_table;
    end if;
    if not has_table_privilege('authenticated','public.'||v_table,'SELECT') then
      raise exception 'Authenticated role lost expected table access on %',v_table;
    end if;
    if not has_table_privilege('service_role','public.'||v_table,'SELECT') then
      raise exception 'Service role lost expected table access on %',v_table;
    end if;
  end loop;

  if has_sequence_privilege('anon','public.vdc_anon_test_seq','USAGE')
    or has_sequence_privilege('anon','public.vdc_anon_test_seq','UPDATE')
    or has_sequence_privilege('anon','public.vdc_anon_test_seq','SELECT') then
    raise exception 'Anonymous role retains sequence privileges';
  end if;
  if not has_sequence_privilege('authenticated','public.vdc_anon_test_seq','USAGE') then
    raise exception 'Authenticated role lost expected sequence access';
  end if;

  if has_function_privilege('anon','public.research_governance_authority_event_immutable()','EXECUTE')
    or has_function_privilege('authenticated','public.research_governance_authority_event_immutable()','EXECUTE')
    or has_function_privilege('anon','public.validate_member_role_assignment()','EXECUTE')
    or has_function_privilege('authenticated','public.validate_member_role_assignment()','EXECUTE') then
    raise exception 'Trigger-only functions remain executable by API roles';
  end if;

  if not has_function_privilege('anon','public.verify_vdc_membership_card(text)','EXECUTE')
    or not has_function_privilege('authenticated','public.verify_vdc_membership_card(text)','EXECUTE')
    or not has_function_privilege('service_role','public.verify_vdc_membership_card(text)','EXECUTE') then
    raise exception 'Explicit public membership-card verification grants were not preserved';
  end if;

  if has_function_privilege('anon',
       'public.research_governance_record_admin_decision(uuid,text,text,text,text,text,text,jsonb,date,date)','EXECUTE')
    or has_function_privilege('authenticated',
       'public.research_governance_record_admin_decision(uuid,text,text,text,text,text,text,jsonb,date,date)','EXECUTE')
    or has_function_privilege('service_role',
       'public.research_governance_record_admin_decision(uuid,text,text,text,text,text,text,jsonb,date,date)','EXECUTE') then
    raise exception 'Obsolete Research admin-decision stub remains executable by an API role';
  end if;

  select p.proacl into v_function_acl
  from pg_proc p
  where p.oid='public.verify_vdc_membership_card(text)'::regprocedure;
  if exists(select 1 from aclexplode(v_function_acl) a where a.grantee=0 and a.privilege_type='EXECUTE') then
    raise exception 'Membership-card verifier still has a broad PUBLIC EXECUTE grant';
  end if;

  -- No anonymous default grants remain for either migration owner.
  select count(*) into v_count
  from pg_default_acl d
  cross join lateral aclexplode(d.defaclacl) a
  where d.defaclnamespace='public'::regnamespace
    and d.defaclrole in ('postgres'::regrole,'supabase_admin'::regrole)
    and a.grantee='anon'::regrole;
  if v_count<>0 then raise exception 'Anonymous default privileges remain: %',v_count; end if;

  -- Global PUBLIC EXECUTE defaults are removed for both application object owners.
  select count(*) into v_count
  from pg_default_acl d
  cross join lateral aclexplode(d.defaclacl) a
  where d.defaclnamespace=0
    and d.defaclrole in ('postgres'::regrole,'supabase_admin'::regrole)
    and d.defaclobjtype='f' and a.grantee=0 and a.privilege_type='EXECUTE';
  if v_count<>0 then raise exception 'Global PUBLIC default EXECUTE remains for an application object owner'; end if;
end
$$;

-- Existing Supabase GraphQL endpoint ACLs must not be changed by a
-- default-privilege migration. This intentionally retains its explicit PUBLIC
-- grant as well as the schema-specific named API-role grants.
do $check$
declare
  v_acl aclitem[];
begin
  if not has_function_privilege('anon','graphql_public.graphql(text,text,jsonb,jsonb)','EXECUTE')
    or not has_function_privilege('authenticated','graphql_public.graphql(text,text,jsonb,jsonb)','EXECUTE')
    or not has_function_privilege('service_role','graphql_public.graphql(text,text,jsonb,jsonb)','EXECUTE') then
    raise exception 'Existing Supabase GraphQL entry point lost its API-role EXECUTE access';
  end if;
  select proacl into v_acl from pg_proc
  where oid='graphql_public.graphql(text,text,jsonb,jsonb)'::regprocedure;
  if not exists(select 1 from aclexplode(v_acl) a
    where a.grantee=0 and a.privilege_type='EXECUTE') then
    raise exception 'Existing Supabase GraphQL PUBLIC EXECUTE grant was unexpectedly removed';
  end if;
end
$check$;

-- New objects created by postgres must not inherit anon or PUBLIC access.
create table public.vdc_future_postgres_table(id uuid);
create sequence public.vdc_future_postgres_sequence;
create function public.vdc_future_postgres_function()
returns integer language sql as $$ select 1 $$;

do $check$
begin
  if has_table_privilege('anon','public.vdc_future_postgres_table','SELECT') then
    raise exception 'Post-migration postgres table inherited anonymous SELECT';
  end if;
  if has_sequence_privilege('anon','public.vdc_future_postgres_sequence','USAGE') then
    raise exception 'Post-migration postgres sequence inherited anonymous USAGE';
  end if;
  if has_function_privilege('anon','public.vdc_future_postgres_function()','EXECUTE') then
    raise exception 'Post-migration postgres function inherited anonymous EXECUTE';
  end if;
  if not has_function_privilege('authenticated','public.vdc_future_postgres_function()','EXECUTE')
    or not has_function_privilege('service_role','public.vdc_future_postgres_function()','EXECUTE') then
    raise exception 'Post-migration postgres function lost expected schema-specific API-role EXECUTE';
  end if;
end
$check$;

-- PostgreSQL global default ACLs are not schema-scoped. Prove that the
-- postgres change also affects a function created outside public.
create schema vdc_postgres_default_privilege_probe;
grant usage,create on schema vdc_postgres_default_privilege_probe to postgres;
create function vdc_postgres_default_privilege_probe.future_postgres_function()
returns integer language sql as $pg$ select 1 $pg$;

do $check$
begin
  if has_function_privilege('anon','vdc_postgres_default_privilege_probe.future_postgres_function()','EXECUTE')
    or has_function_privilege('authenticated','vdc_postgres_default_privilege_probe.future_postgres_function()','EXECUTE')
    or has_function_privilege('service_role','vdc_postgres_default_privilege_probe.future_postgres_function()','EXECUTE') then
    raise exception 'Global postgres default EXECUTE remains inherited outside public';
  end if;
end
$check$;

-- PostgreSQL global default ACLs are not schema-scoped. Prove that the
-- supabase_admin change also affects a function created outside public.
create schema vdc_default_privilege_probe;
grant usage,create on schema vdc_default_privilege_probe to supabase_admin;
set role supabase_admin;
create function vdc_default_privilege_probe.future_admin_function()
returns integer language sql as $fn$ select 1 $fn$;
reset role;

do $check$
begin
  if has_function_privilege('anon','vdc_default_privilege_probe.future_admin_function()','EXECUTE')
    or has_function_privilege('authenticated','vdc_default_privilege_probe.future_admin_function()','EXECUTE')
    or has_function_privilege('service_role','vdc_default_privilege_probe.future_admin_function()','EXECUTE') then
    raise exception 'Global supabase_admin default EXECUTE remains inherited outside public';
  end if;
end
$check$;

-- Global PUBLIC EXECUTE revocation must not erase explicit schema-scoped
-- API-role grants used by Supabase-managed GraphQL schemas.
set role supabase_admin;
create function graphql.future_graphql_function()
returns integer language sql as $fn$ select 1 $fn$;
create function graphql_public.future_graphql_public_function()
returns integer language sql as $fn$ select 1 $fn$;
reset role;

do $check$
declare
  v_acl aclitem[];
  v_signature text;
begin
  foreach v_signature in array array[
    'graphql.future_graphql_function()',
    'graphql_public.future_graphql_public_function()'
  ] loop
    if not has_function_privilege('anon',v_signature,'EXECUTE')
      or not has_function_privilege('authenticated',v_signature,'EXECUTE')
      or not has_function_privilege('service_role',v_signature,'EXECUTE') then
      raise exception 'Explicit GraphQL schema-specific API grants were lost for %',v_signature;
    end if;
    execute format('select proacl from pg_proc where oid=%L::regprocedure',v_signature)
      into v_acl;
    if exists(select 1 from aclexplode(v_acl) a
      where a.grantee=0 and a.privilege_type='EXECUTE') then
      raise exception 'Broad PUBLIC EXECUTE remains on %',v_signature;
    end if;
  end loop;
end
$check$;

-- The supabase_admin owner must also inherit the hardened defaults.
set role supabase_admin;
create table public.vdc_future_admin_table(id uuid);
create sequence public.vdc_future_admin_sequence;
create function public.vdc_future_admin_function()
returns integer language sql as $fn$ select 1 $fn$;
reset role;

do $check$
declare
  v_acl aclitem[];
begin
  if has_table_privilege('anon','public.vdc_future_admin_table','SELECT')
    or has_sequence_privilege('anon','public.vdc_future_admin_sequence','USAGE') then
    raise exception 'Post-migration supabase_admin table/sequence inherited anonymous access';
  end if;
  select proacl into v_acl from pg_proc
  where oid='public.vdc_future_admin_function()'::regprocedure;
  if has_function_privilege('anon','public.vdc_future_admin_function()','EXECUTE') then
    raise exception 'Supabase-admin future function inherited anonymous EXECUTE';
  end if;
  if not has_function_privilege('authenticated','public.vdc_future_admin_function()','EXECUTE')
    or not has_function_privilege('service_role','public.vdc_future_admin_function()','EXECUTE') then
    raise exception 'Supabase-admin future function lost expected schema-specific API-role EXECUTE';
  end if;
  if exists(select 1 from aclexplode(v_acl) a
    where a.grantee='anon'::regrole and a.privilege_type='EXECUTE') then
    raise exception 'Supabase-admin future function inherited a direct anonymous grant';
  end if;
end
$check$;

rollback;
