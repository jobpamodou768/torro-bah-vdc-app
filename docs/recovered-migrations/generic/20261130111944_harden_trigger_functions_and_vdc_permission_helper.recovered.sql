-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: generic (epijlomphuouyrucwcqg)
-- Ledger version: 20261130111944
-- Ledger name: harden_trigger_functions_and_vdc_permission_helper
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- Pin search_path for membership trigger functions.
ALTER FUNCTION public.assign_membership_id() SET search_path = '';
ALTER FUNCTION public.protect_membership_id() SET search_path = '';
ALTER FUNCTION public.check_membership_verification() SET search_path = '';
ALTER FUNCTION public.protect_verification_decision() SET search_path = '';

-- Trigger functions are not RPC endpoints; trigger execution does not require
-- callers to hold EXECUTE on the trigger function.
REVOKE ALL PRIVILEGES ON FUNCTION public.check_delegation_issuer() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.protect_financial_approval_limits() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.protect_vdc_document() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_delegation_authority() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_financial_approval() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_financial_delegation() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_vdc_document_links() FROM PUBLIC, anon, authenticated;

-- This helper is used by authenticated VDC authorization checks, not anonymous RPCs.
REVOKE EXECUTE ON FUNCTION public.has_vdc_permission(text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_vdc_permission(text, uuid) TO authenticated;
