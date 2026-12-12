-- Restrict anonymous access to the public application schema.
-- Public card verification remains available through one explicitly granted,
-- SECURITY DEFINER RPC. All direct anon table/sequence access is removed.
-- Future public-schema tables, sequences and functions created by the migration
-- owners must receive explicit grants instead of inheriting broad anon defaults.

begin;

revoke all privileges on all tables in schema public from anon;
revoke all privileges on all sequences in schema public from anon;
revoke all privileges on all functions in schema public from anon;

-- The membership-card QR verifier is the only intentionally anonymous
-- application RPC. It uses a random UUID token and an empty search_path.
revoke all on function public.verify_vdc_membership_card(text) from public;
grant execute on function public.verify_vdc_membership_card(text)
  to anon, authenticated, service_role;

do $block$
declare
  v_owner name;
begin
  for v_owner in
    select rolname
    from pg_roles
    where rolname in ('postgres','supabase_admin')
  loop
    execute format(
      'alter default privileges for role %I in schema public revoke all on tables from anon',
      v_owner
    );
    execute format(
      'alter default privileges for role %I in schema public revoke all on sequences from anon',
      v_owner
    );
    execute format(
      'alter default privileges for role %I in schema public revoke execute on functions from anon',
      v_owner
    );
  end loop;
end
$block$;

-- PostgreSQL's built-in PUBLIC EXECUTE default is global, not schema-scoped.
-- Revoke it for both roles that create application objects. This deliberately
-- makes future functions private by default across schemas; callers must receive
-- explicit EXECUTE grants. This avoids anon/authenticated inheriting PUBLIC access
-- when supabase_admin creates a function in public. Review platform-managed
-- function dependencies before applying this migration to a hosted project.
alter default privileges for role postgres revoke execute on functions from public;
alter default privileges for role supabase_admin revoke execute on functions from public;

commit;
