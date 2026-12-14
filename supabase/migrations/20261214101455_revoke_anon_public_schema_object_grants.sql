-- Remove existing anonymous privileges from VDC public-schema objects.
-- Keep the membership QR verifier as the sole anonymous RPC exception.
-- Default privileges are handled separately because hosted deployment
-- credentials may not own Supabase-managed roles such as supabase_admin.
begin;
revoke all privileges on all tables in schema public from anon;
revoke all privileges on all sequences in schema public from anon;
revoke all privileges on all functions in schema public from anon;
grant execute on function public.verify_vdc_membership_card(text) to anon;
commit;
