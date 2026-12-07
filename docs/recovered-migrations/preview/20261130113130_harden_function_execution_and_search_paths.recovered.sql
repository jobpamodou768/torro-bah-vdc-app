-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130113130
-- Ledger name: harden_function_execution_and_search_paths
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- Harden membership functions and remove mutable search_path settings.
ALTER FUNCTION public.approve_user_account(uuid) SET search_path = '';
ALTER FUNCTION public.has_permission(text) SET search_path = '';
ALTER FUNCTION public.register_approved_applicant() SET search_path = '';

REVOKE EXECUTE ON FUNCTION public.has_permission(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_permission(text) TO authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.register_approved_applicant() FROM PUBLIC, anon, authenticated;

-- Pin search_path on membership trigger functions.
ALTER FUNCTION public.assign_membership_id() SET search_path = '';
ALTER FUNCTION public.protect_membership_id() SET search_path = '';
ALTER FUNCTION public.check_membership_verification() SET search_path = '';
ALTER FUNCTION public.protect_verification_decision() SET search_path = '';

-- Trigger functions are invoked by table triggers, not by direct RPC calls.
REVOKE ALL PRIVILEGES ON FUNCTION public.check_delegation_issuer() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.protect_financial_approval_limits() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.protect_vdc_document() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_delegation_authority() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_financial_approval() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_financial_delegation() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_vdc_document_links() FROM PUBLIC, anon, authenticated;

REVOKE EXECUTE ON FUNCTION public.has_vdc_permission(text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_vdc_permission(text, uuid) TO authenticated;

-- The membership-number trigger needs USAGE only for authenticated inserts.
REVOKE ALL PRIVILEGES ON SEQUENCE public.membership_number_seq FROM PUBLIC, anon;
GRANT USAGE ON SEQUENCE public.membership_number_seq TO authenticated;

