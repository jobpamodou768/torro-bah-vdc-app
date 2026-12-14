-- Close the remaining postgres-owned default privilege gap in Preview.
-- The existing public QR verifier's explicit EXECUTE grant is unchanged.
-- Supabase-managed supabase_admin defaults are outside this project's role authority.
begin;
alter default privileges for role postgres in schema public revoke all on tables from anon;
alter default privileges for role postgres in schema public revoke all on sequences from anon;
alter default privileges for role postgres in schema public revoke execute on functions from anon;
commit;
