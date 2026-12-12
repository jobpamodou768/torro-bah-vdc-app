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

-- Supabase-managed schema-scoped API grants must survive global PUBLIC revocation.
create schema graphql;
create schema graphql_public;
create schema storage;
grant usage,create on schema graphql,graphql_public to supabase_admin;
grant usage,create on schema storage to postgres;
alter default privileges for role supabase_admin in schema graphql
  grant execute on functions to anon,authenticated,service_role;
alter default privileges for role supabase_admin in schema graphql_public
  grant execute on functions to anon,authenticated,service_role;

-- Supabase Storage uses its own schema-scoped defaults under postgres.
-- These explicit API-role grants must survive the global PUBLIC default change.
alter default privileges for role postgres in schema storage
  grant execute on functions to anon,authenticated,service_role;

-- Model an existing GraphQL endpoint with an explicit PUBLIC grant before migration.
set role supabase_admin;
create function graphql_public.graphql(
  "operationName" text, query text, variables jsonb, extensions jsonb
) returns jsonb language sql as $fn$ select '{}'::jsonb $fn$;
reset role;
grant execute on function graphql_public.graphql(text,text,jsonb,jsonb) to public;

create table public.vdc_custom_positions(id uuid primary key default gen_random_uuid());
create table public.vdc_officer_appointments(
  id uuid primary key default gen_random_uuid(),
  status text not null default 'pending'
);
create table public.vdc_officer_report_events(
  id uuid primary key default gen_random_uuid(),
  report_id uuid,
  event_type text not null
);
create table public.vdc_officer_reports(
  id uuid primary key default gen_random_uuid(),
  status text not null default 'draft'
);
create sequence public.vdc_anon_test_seq;
create sequence public.membership_card_issues_card_sequence_seq;
grant all on sequence public.membership_card_issues_card_sequence_seq to anon;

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

-- Attach the trigger-only routines so the runtime test can prove their
-- trigger execution survives direct EXECUTE revocation.
create table public.research_governance_authority_events(id uuid primary key default gen_random_uuid());
create table public.member_role_assignments(id uuid primary key default gen_random_uuid());
create trigger research_governance_authority_event_immutable
before insert on public.research_governance_authority_events
for each row execute function public.research_governance_authority_event_immutable();
create trigger validate_member_role_assignment
before insert on public.member_role_assignments
for each row execute function public.validate_member_role_assignment();
grant insert on public.research_governance_authority_events,public.member_role_assignments to authenticated;
create function public.verify_vdc_membership_card(card_token text)
returns text language sql stable security definer set search_path=''
as $fn$ select 'VALID'::text $fn$;

-- Legacy Research admin-decision RPC: retained only as a disabled compatibility
-- stub. It must not be directly callable by any API role.
create function public.research_governance_record_admin_decision(
  uuid,text,text,text,text,text,text,jsonb,date,date
) returns uuid
language plpgsql security definer set search_path=''
as $fn$ begin
  raise exception using errcode='42501',
    message='RESEARCH_ADMIN_RECORD_REQUIRES_VERIFIED_AUTHORITY_ID';
end $fn$;

-- Model the protected officer RPC/trigger paths that must survive direct table
-- privilege reduction. The owner is postgres and the functions pin search_path.
create function public.test_record_officer_appointment_decision(p_id uuid)
returns void language plpgsql security definer set search_path=''
as $fn$
begin
  update public.vdc_officer_appointments set status='approved' where id=p_id;
end
$fn$;
create function public.test_submit_vdc_officer_report(p_id uuid)
returns void language plpgsql security definer set search_path=''
as $fn$
begin
  update public.vdc_officer_reports set status='submitted' where id=p_id;
end
$fn$;
create function public.test_log_vdc_officer_report_event()
returns trigger language plpgsql security definer set search_path=''
as $fn$
begin
  insert into public.vdc_officer_report_events(report_id,event_type)
  values(new.id,case when tg_op='INSERT' then 'draft_created' else 'status_updated' end);
  return new;
end
$fn$;
create trigger test_log_officer_report_event
after insert or update on public.vdc_officer_reports
for each row execute function public.test_log_vdc_officer_report_event();

revoke all on function public.test_record_officer_appointment_decision(uuid) from public;
revoke all on function public.test_submit_vdc_officer_report(uuid) from public;
revoke all on function public.test_log_vdc_officer_report_event() from public;
grant execute on function public.test_record_officer_appointment_decision(uuid) to authenticated;
grant execute on function public.test_submit_vdc_officer_report(uuid) to authenticated;

grant all privileges on all tables in schema public to anon,authenticated,service_role;
grant all privileges on all sequences in schema public to anon,authenticated,service_role;
grant execute on all functions in schema public to anon,authenticated,service_role;
revoke all on function public.test_log_vdc_officer_report_event() from anon,authenticated,service_role;

-- Recreate the hosted default-privilege problem for both migration owners.
alter default privileges for role postgres in schema public grant all on tables to anon;
alter default privileges for role postgres in schema public grant all on sequences to anon;
alter default privileges for role postgres in schema public grant execute on functions to anon;
alter default privileges for role supabase_admin in schema public grant all on tables to anon;
alter default privileges for role supabase_admin in schema public grant all on sequences to anon;
alter default privileges for role supabase_admin in schema public grant execute on functions to anon;
alter default privileges for role postgres in schema public grant execute on functions to authenticated,service_role;
alter default privileges for role supabase_admin in schema public grant execute on functions to authenticated,service_role;

-- Apply the existing trigger-only ACL fixes and the new anonymous default-grant hardening.
\ir ../supabase/migrations/202612100012_revoke_research_authority_trigger_execute.sql
\ir ../supabase/migrations/202612100013_revoke_member_role_trigger_execute.sql
\ir ../supabase/migrations/202612120001_revoke_anon_public_schema_default_privileges.sql
\ir ../supabase/migrations/202612120002_restrict_vdc_officer_authenticated_table_privileges.sql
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
      or has_table_privilege('anon','public.'||v_table,'TRUNCATE')
      or has_table_privilege('anon','public.'||v_table,'TRIGGER')
      or has_table_privilege('anon','public.'||v_table,'REFERENCES')
      or has_table_privilege('anon','public.'||v_table,'MAINTAIN') then
      raise exception 'Anonymous role retains direct table privileges on %',v_table;
    end if;
    if not has_table_privilege('service_role','public.'||v_table,'SELECT')
      or not has_table_privilege('service_role','public.'||v_table,'INSERT')
      or not has_table_privilege('service_role','public.'||v_table,'UPDATE')
      or not has_table_privilege('service_role','public.'||v_table,'DELETE')
      or not has_table_privilege('service_role','public.'||v_table,'TRUNCATE')
      or not has_table_privilege('service_role','public.'||v_table,'TRIGGER')
      or not has_table_privilege('service_role','public.'||v_table,'REFERENCES')
      or not has_table_privilege('service_role','public.'||v_table,'MAINTAIN') then
      raise exception 'Service role lost an existing table privilege on %',v_table;
    end if;
  end loop;

  if not has_function_privilege('authenticated','public.test_record_officer_appointment_decision(uuid)','EXECUTE')
    or has_function_privilege('anon','public.test_record_officer_appointment_decision(uuid)','EXECUTE')
    or not has_function_privilege('authenticated','public.test_submit_vdc_officer_report(uuid)','EXECUTE')
    or has_function_privilege('anon','public.test_submit_vdc_officer_report(uuid)','EXECUTE')
    or has_function_privilege('authenticated','public.test_log_vdc_officer_report_event()','EXECUTE')
    or has_function_privilege('anon','public.test_log_vdc_officer_report_event()','EXECUTE') then
    raise exception 'Protected officer RPC/trigger function grants do not match the intended workflow';
  end if;

  -- Authenticated grants must match each table's supported direct workflow.
  if not has_table_privilege('authenticated','public.vdc_custom_positions','SELECT')
    or not has_table_privilege('authenticated','public.vdc_custom_positions','INSERT')
    or has_table_privilege('authenticated','public.vdc_custom_positions','UPDATE')
    or has_table_privilege('authenticated','public.vdc_custom_positions','DELETE')
    or has_table_privilege('authenticated','public.vdc_custom_positions','TRUNCATE')
    or has_table_privilege('authenticated','public.vdc_custom_positions','TRIGGER')
    or has_table_privilege('authenticated','public.vdc_custom_positions','REFERENCES')
    or has_table_privilege('authenticated','public.vdc_custom_positions','MAINTAIN') then
    raise exception 'Authenticated custom-position ACL mismatch: select=%, insert=%, update=%, delete=%, truncate=%, trigger=%, references=%, maintain=%', has_table_privilege('authenticated','public.vdc_custom_positions','SELECT'), has_table_privilege('authenticated','public.vdc_custom_positions','INSERT'), has_table_privilege('authenticated','public.vdc_custom_positions','UPDATE'), has_table_privilege('authenticated','public.vdc_custom_positions','DELETE'), has_table_privilege('authenticated','public.vdc_custom_positions','TRUNCATE'), has_table_privilege('authenticated','public.vdc_custom_positions','TRIGGER'), has_table_privilege('authenticated','public.vdc_custom_positions','REFERENCES'), has_table_privilege('authenticated','public.vdc_custom_positions','MAINTAIN');
  end if;

  if not has_table_privilege('authenticated','public.vdc_officer_appointments','SELECT')
    or not has_table_privilege('authenticated','public.vdc_officer_appointments','INSERT')
    or has_table_privilege('authenticated','public.vdc_officer_appointments','UPDATE')
    or has_table_privilege('authenticated','public.vdc_officer_appointments','DELETE')
    or has_table_privilege('authenticated','public.vdc_officer_appointments','TRUNCATE')
    or has_table_privilege('authenticated','public.vdc_officer_appointments','TRIGGER')
    or has_table_privilege('authenticated','public.vdc_officer_appointments','REFERENCES')
    or has_table_privilege('authenticated','public.vdc_officer_appointments','MAINTAIN') then
    raise exception 'Authenticated appointment privileges do not match SELECT/INSERT';
  end if;

  if not has_table_privilege('authenticated','public.vdc_officer_reports','SELECT')
    or not has_table_privilege('authenticated','public.vdc_officer_reports','INSERT')
    or not has_table_privilege('authenticated','public.vdc_officer_reports','UPDATE')
    or has_table_privilege('authenticated','public.vdc_officer_reports','DELETE')
    or has_table_privilege('authenticated','public.vdc_officer_reports','TRUNCATE')
    or has_table_privilege('authenticated','public.vdc_officer_reports','TRIGGER')
    or has_table_privilege('authenticated','public.vdc_officer_reports','REFERENCES')
    or has_table_privilege('authenticated','public.vdc_officer_reports','MAINTAIN') then
    raise exception 'Authenticated report privileges do not match SELECT/INSERT/UPDATE';
  end if;

  if not has_table_privilege('authenticated','public.vdc_officer_report_events','SELECT')
    or has_table_privilege('authenticated','public.vdc_officer_report_events','INSERT')
    or has_table_privilege('authenticated','public.vdc_officer_report_events','UPDATE')
    or has_table_privilege('authenticated','public.vdc_officer_report_events','DELETE')
    or has_table_privilege('authenticated','public.vdc_officer_report_events','TRUNCATE')
    or has_table_privilege('authenticated','public.vdc_officer_report_events','TRIGGER')
    or has_table_privilege('authenticated','public.vdc_officer_report_events','REFERENCES')
    or has_table_privilege('authenticated','public.vdc_officer_report_events','MAINTAIN') then
    raise exception 'Authenticated report-event privileges do not match SELECT only';
  end if;

  if has_sequence_privilege('anon','public.vdc_anon_test_seq','USAGE')
    or has_sequence_privilege('anon','public.vdc_anon_test_seq','UPDATE')
    or has_sequence_privilege('anon','public.vdc_anon_test_seq','SELECT') then
    raise exception 'Anonymous role retains sequence privileges';
  end if;
  if has_sequence_privilege('anon','public.membership_card_issues_card_sequence_seq','USAGE')
    or has_sequence_privilege('anon','public.membership_card_issues_card_sequence_seq','UPDATE')
    or has_sequence_privilege('anon','public.membership_card_issues_card_sequence_seq','SELECT') then
    raise exception 'Anonymous role retains membership-card sequence privileges';
  end if;
  if not has_sequence_privilege('authenticated','public.vdc_anon_test_seq','USAGE') then
    raise exception 'Authenticated role lost expected sequence access';
  end if;

  if has_function_privilege('anon','public.research_governance_authority_event_immutable()','EXECUTE')
    or has_function_privilege('authenticated','public.research_governance_authority_event_immutable()','EXECUTE')
    or has_function_privilege('service_role','public.research_governance_authority_event_immutable()','EXECUTE')
    or has_function_privilege('anon','public.validate_member_role_assignment()','EXECUTE')
    or has_function_privilege('authenticated','public.validate_member_role_assignment()','EXECUTE')
    or has_function_privilege('service_role','public.validate_member_role_assignment()','EXECUTE') then
    raise exception 'Trigger-only functions remain executable by API roles';
  end if;
  if not exists(select 1 from pg_trigger
    where tgfoid='public.research_governance_authority_event_immutable()'::regprocedure
      and not tgisinternal)
    or not exists(select 1 from pg_trigger
    where tgfoid='public.validate_member_role_assignment()'::regprocedure
      and not tgisinternal) then
    raise exception 'Trigger-only routines lost their attached database triggers';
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

  -- Existing Supabase GraphQL endpoint ACLs must remain unchanged.
  if not has_function_privilege('anon','graphql_public.graphql(text,text,jsonb,jsonb)','EXECUTE')
    or not has_function_privilege('authenticated','graphql_public.graphql(text,text,jsonb,jsonb)','EXECUTE')
    or not has_function_privilege('service_role','graphql_public.graphql(text,text,jsonb,jsonb)','EXECUTE') then
    raise exception 'Existing GraphQL endpoint lost API-role EXECUTE access';
  end if;
  select p.proacl into v_function_acl from pg_proc p
  where p.oid='graphql_public.graphql(text,text,jsonb,jsonb)'::regprocedure;
  if not exists(select 1 from aclexplode(v_function_acl) a
    where a.grantee=0 and a.privilege_type='EXECUTE') then
    raise exception 'Existing GraphQL endpoint PUBLIC EXECUTE grant was unexpectedly removed';
  end if;
end
$$;

-- Exercise the existing workflow pattern after authenticated direct UPDATE and
-- event INSERT have been revoked: the authorised SECURITY DEFINER RPCs and
-- trigger must still perform their protected writes.
set local role authenticated;
insert into public.research_governance_authority_events default values;
insert into public.member_role_assignments default values;
do $workflow$
declare
  v_appointment uuid;
  v_report uuid;
  v_status text;
  v_event_count integer;
begin
  insert into public.vdc_officer_appointments default values returning id into v_appointment;
  perform public.test_record_officer_appointment_decision(v_appointment);
  select status into v_status from public.vdc_officer_appointments where id=v_appointment;
  if v_status<>'approved' then raise exception 'Protected appointment decision RPC failed after direct UPDATE revocation'; end if;

  insert into public.vdc_officer_reports default values returning id into v_report;
  perform public.test_submit_vdc_officer_report(v_report);
  select status into v_status from public.vdc_officer_reports where id=v_report;
  if v_status<>'submitted' then raise exception 'Protected report submission RPC failed after direct UPDATE revocation'; end if;

  select count(*) into v_event_count from public.vdc_officer_report_events where report_id=v_report;
  if v_event_count<2 then raise exception 'SECURITY DEFINER report trigger failed to append events after direct INSERT revocation'; end if;
end
$workflow$;
reset role;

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
    raise exception 'Post-migration postgres function lost expected API-role EXECUTE';
  end if;
end
$check$;

-- Global defaults are not schema-scoped: test a future postgres function elsewhere.
create schema vdc_postgres_default_privilege_probe;
grant usage,create on schema vdc_postgres_default_privilege_probe to postgres;
create function vdc_postgres_default_privilege_probe.future_postgres_function()
returns integer language sql as $fn$ select 1 $fn$;

do $check$
begin
  if has_function_privilege('anon','vdc_postgres_default_privilege_probe.future_postgres_function()','EXECUTE')
    or has_function_privilege('authenticated','vdc_postgres_default_privilege_probe.future_postgres_function()','EXECUTE')
    or has_function_privilege('service_role','vdc_postgres_default_privilege_probe.future_postgres_function()','EXECUTE') then
    raise exception 'Global postgres default EXECUTE remains inherited outside public';
  end if;
end
$check$;

-- Global defaults are not schema-scoped: test a future supabase_admin function elsewhere.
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

-- Global PUBLIC EXECUTE revocation must preserve explicit GraphQL schema grants.
set role supabase_admin;
create function graphql.future_graphql_function()
returns integer language sql as $fn$ select 1 $fn$;
create function graphql_public.future_graphql_public_function()
returns integer language sql as $fn$ select 1 $fn$;
reset role;

do $check$
declare
  v_signature text;
begin
  foreach v_signature in array array[
    'graphql.future_graphql_function()',
    'graphql_public.future_graphql_public_function()'
  ] loop
    if not has_function_privilege('anon',v_signature,'EXECUTE')
      or not has_function_privilege('authenticated',v_signature,'EXECUTE')
      or not has_function_privilege('service_role',v_signature,'EXECUTE') then
      raise exception 'Explicit GraphQL schema API grants were lost for %',v_signature;
    end if;
  end loop;
end
$check$;

-- Supabase Storage's explicit schema-scoped API grants must remain
-- effective after the global PUBLIC EXECUTE default is revoked.
create function storage.future_storage_function()
returns integer language sql as $fn$ select 1 $fn$;

do $check$
begin
  if not has_function_privilege('anon','storage.future_storage_function()','EXECUTE')
    or not has_function_privilege('authenticated','storage.future_storage_function()','EXECUTE')
    or not has_function_privilege('service_role','storage.future_storage_function()','EXECUTE') then
    raise exception 'Supabase Storage schema-scoped API EXECUTE defaults were lost';
  end if;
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
    raise exception 'Supabase-admin future function lost expected API-role EXECUTE';
  end if;
  if exists(select 1 from aclexplode(v_acl) a
    where a.grantee='anon'::regrole and a.privilege_type='EXECUTE') then
    raise exception 'Supabase-admin future function inherited a direct anonymous grant';
  end if;
end
$check$;

rollback;
