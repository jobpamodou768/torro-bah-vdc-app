\\set ON_ERROR_STOP on

do $roles$
begin
  if not exists(select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
  if not exists(select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
  if not exists(select 1 from pg_roles where rolname='service_role') then create role service_role nologin; end if;
  if not exists(select 1 from pg_roles where rolname='supabase_admin') then create role supabase_admin nologin; end if;
end
$roles$;

grant usage on schema public to anon, authenticated, service_role;
create table public.vdc_anon_acl_probe(id bigint primary key);
create sequence public.vdc_anon_acl_probe_seq;
create function public.verify_vdc_membership_card(card_token text)
returns text language sql stable security definer set search_path=''
as $fn$ select 'VALID'::text $fn$;

grant all privileges on table public.vdc_anon_acl_probe to anon;
grant all privileges on sequence public.vdc_anon_acl_probe_seq to anon;
grant execute on all functions in schema public to anon;

alter default privileges for role postgres in schema public grant all on tables to anon;
alter default privileges for role postgres in schema public grant all on sequences to anon;
alter default privileges for role postgres in schema public grant execute on functions to anon;
alter default privileges for role supabase_admin in schema public grant all on tables to anon;
alter default privileges for role supabase_admin in schema public grant all on sequences to anon;
alter default privileges for role supabase_admin in schema public grant execute on functions to anon;

\\ir ../supabase/migrations/20261214070000_revoke_anon_public_schema_grants.sql

do $assert$
declare
  v_count integer;
begin
  if has_table_privilege('anon','public.vdc_anon_acl_probe','SELECT')
    or has_table_privilege('anon','public.vdc_anon_acl_probe','INSERT')
    or has_table_privilege('anon','public.vdc_anon_acl_probe','UPDATE')
    or has_table_privilege('anon','public.vdc_anon_acl_probe','DELETE') then
    raise exception 'Anonymous table privileges remain';
  end if;
  if has_sequence_privilege('anon','public.vdc_anon_acl_probe_seq','USAGE')
    or has_sequence_privilege('anon','public.vdc_anon_acl_probe_seq','SELECT')
    or has_sequence_privilege('anon','public.vdc_anon_acl_probe_seq','UPDATE') then
    raise exception 'Anonymous sequence privileges remain';
  end if;
  if not has_function_privilege('anon','public.verify_vdc_membership_card(text)','EXECUTE') then
    raise exception 'Intended public QR verifier was not preserved';
  end if;

  select count(*) into v_count
  from pg_default_acl d
  cross join lateral aclexplode(d.defaclacl) a
  where d.defaclnamespace='public'::regnamespace
    and d.defaclrole in ('postgres'::regrole,'supabase_admin'::regrole)
    and a.grantee='anon'::regrole;
  if v_count<>0 then
    raise exception 'Anonymous public-schema default privileges remain: %',v_count;
  end if;

  -- Confirm the migration did not globally revoke PUBLIC function execution.
  if not exists (
    select 1 from pg_default_acl d
    cross join lateral aclexplode(d.defaclacl) a
    where d.defaclrole='postgres'::regrole and d.defaclobjtype='f'
      and d.defaclnamespace=0 and a.grantee=0 and a.privilege_type='EXECUTE'
  ) then
    raise exception 'Unexpected change to global PUBLIC function defaults';
  end if;
end
$assert$;

create table public.vdc_anon_acl_future_probe(id bigint);
create sequence public.vdc_anon_acl_future_seq;
create function public.vdc_anon_acl_future_fn()
returns integer language sql as $fn$ select 1 $fn$;

do $future$
begin
  if has_table_privilege('anon','public.vdc_anon_acl_future_probe','SELECT')
    or has_sequence_privilege('anon','public.vdc_anon_acl_future_seq','USAGE')
    or has_function_privilege('anon','public.vdc_anon_acl_future_fn()','EXECUTE') then
    raise exception 'A future public object inherited anonymous access';
  end if;
end
$future$;

rollback;
