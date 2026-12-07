-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130113142
-- Ledger name: preview_explicit_function_execute_allowlist
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- Deny implicit PUBLIC/anon/authenticated execution for all exposed public functions.
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon, authenticated;

-- Allow only the authenticated RPCs/helpers required by existing RLS policies and app workflows.
GRANT EXECUTE ON FUNCTION public.approve_user_account(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_use_financial_delegation(uuid, uuid, uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_use_financial_delegation_for_action(uuid, uuid, uuid, uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_use_financial_transaction_delegation(uuid, uuid, uuid, uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.decide_vdc_group_appointment(uuid, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_active_vdc_role(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_permission(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_vdc_financial_permission(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_vdc_permission(text, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.post_financial_transaction(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_financial_approval(uuid, text, text, text, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_financial_transaction_decision(uuid, text, text, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_financial_transaction_verification(uuid, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.submit_financial_transaction(uuid) TO authenticated;

