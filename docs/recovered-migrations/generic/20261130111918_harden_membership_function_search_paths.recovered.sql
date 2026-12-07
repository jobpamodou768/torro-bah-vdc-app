-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: generic (epijlomphuouyrucwcqg)
-- Ledger version: 20261130111918
-- Ledger name: harden_membership_function_search_paths
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
ALTER FUNCTION public.approve_user_account(uuid) SET search_path = '';
ALTER FUNCTION public.has_permission(text) SET search_path = '';
ALTER FUNCTION public.register_approved_applicant() SET search_path = '';

REVOKE EXECUTE ON FUNCTION public.has_permission(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_permission(text) TO authenticated;

REVOKE ALL PRIVILEGES ON FUNCTION public.register_approved_applicant() FROM PUBLIC, anon, authenticated;
