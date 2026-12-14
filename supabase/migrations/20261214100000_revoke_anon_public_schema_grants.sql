-- Remove unnecessary anonymous access from the VDC public API schema.
-- Preserve the intentionally public QR-card verifier. Supabase-managed schemas,
-- authenticated grants, and Supabase-managed owner defaults are not modified.
begin;
revoke all privileges on all tables in schema public from anon;
revoke all privileges on all sequences in schema public from anon;
revoke all privileges on all functions in schema public from anon;
grant execute on function public.verify_vdc_membership_card(text) to anon;

-- The project migration owner is postgres. The connected Supabase database role
-- cannot alter defaults owned by supabase_admin, so do not attempt that operation.
alter default privileges for role postgres in schema public revoke all on tables from anon;
alter default privileges for role postgres in schema public revoke all on sequences from anon;
alter default privileges for role postgres in schema public revoke execute on functions from anon;
commit;
