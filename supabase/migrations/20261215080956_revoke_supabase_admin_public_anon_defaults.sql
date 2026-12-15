-- Prevent future public-schema objects created by supabase_admin from
-- inheriting anonymous API privileges. Existing object privileges are unchanged.
begin;

alter default privileges for role supabase_admin in schema public
  revoke all on tables from anon;
alter default privileges for role supabase_admin in schema public
  revoke all on sequences from anon;
alter default privileges for role supabase_admin in schema public
  revoke all on functions from anon;

do $verify$
declare
  v_anon_oid oid := 'anon'::regrole;
  v_owner_oid oid := 'supabase_admin'::regrole;
  v_schema_oid oid := 'public'::regnamespace;
begin
  if exists (
    select 1
    from pg_default_acl d
    cross join lateral aclexplode(d.defaclacl) a
    where d.defaclrole = v_owner_oid
      and d.defaclnamespace = v_schema_oid
      and d.defaclobjtype in ('r','S','f')
      and a.grantee = v_anon_oid
  ) then
    raise exception 'Security check failed: anon remains in supabase_admin public default privileges';
  end if;
end;
$verify$;

commit;