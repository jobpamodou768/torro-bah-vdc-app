-- Explicit EXECUTE allowlist for public SECURITY DEFINER/RLS helper functions.
-- All public functions are private by default; only these authenticated workflows/helpers
-- are exposed through the Data API. Trigger functions remain non-callable directly.
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon, authenticated;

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
