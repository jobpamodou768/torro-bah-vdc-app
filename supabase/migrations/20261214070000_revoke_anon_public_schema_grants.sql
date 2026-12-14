-- Remove unnecessary anonymous access from the VDC public API schema.
-- Preserve the intentionally public QR-card verifier. No authenticated grants,
-- global PUBLIC defaults, Supabase-managed schemas, or live data are modified.

begin;

revoke all privileges on all tables in schema public from anon;
revoke all privileges on all sequences in schema public from anon;
revoke all privileges on all functions in schema public from anon;

grant execute on function public.verify_vdc_membership_card(text) to anon;

do $migration$
declare
  v_owner name;
begin
  for v_owner in
    select rolname from pg_roles
    where rolname in ('postgres', 'supabase_admin')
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
$migration$;

commit;
