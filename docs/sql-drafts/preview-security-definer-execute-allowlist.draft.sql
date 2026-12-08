-- DRAFT ONLY — DO NOT APPLY TO EITHER HOSTED SUPABASE PROJECT.
-- Targeted to the 12 SECURITY DEFINER functions observed in
-- Torro Bah Finance Preview on 2026-12-07.
--
-- Preconditions:
-- 1. Recreate the exact function signatures and attached triggers in an isolated
--    local Supabase environment.
-- 2. Run positive and negative tests as anon, authenticated users from two VDCs,
--    and service_role where applicable.
-- 3. Confirm all RLS policies below still evaluate and all five triggers fire.
-- 4. Obtain independent review before preparing a hosted migration.
--
-- Intent:
-- - Trigger functions are not client RPC endpoints. Keep EXECUTE with owner only.
-- - Two helpers are called by RLS policies and must remain executable by authenticated.
-- - has_vdc_role is an internal helper called by SECURITY DEFINER functions;
--   no direct app call or RLS policy reference was found in this review.
-- - Three officer-report RPCs are called by the active preview client.
-- - Public membership-card verification remains explicitly callable by anon,
--   pending privacy/rate-limit approval.

begin;

-- Trigger-only functions: the trigger mechanism does not require API-role EXECUTE.
revoke all on function public.log_vdc_officer_report_event()
  from public, anon, authenticated, service_role;
revoke all on function public.notify_members_when_officer_vacancy_filled()
  from public, anon, authenticated, service_role;
revoke all on function public.prevent_duplicate_vdc_officer_report()
  from public, anon, authenticated, service_role;
revoke all on function public.record_member_status_history()
  from public, anon, authenticated, service_role;
revoke all on function public.validate_officer_appointment_vacancy_link()
  from public, anon, authenticated, service_role;

-- RLS policy helpers: authenticated must be able to evaluate the policies.
revoke all on function public.can_view_pending_user_account(uuid)
  from public, anon;
grant execute on function public.can_view_pending_user_account(uuid)
  to authenticated;

revoke all on function public.is_approved_vdc_member(uuid)
  from public, anon;
grant execute on function public.is_approved_vdc_member(uuid)
  to authenticated;

-- Internal helper: called from SECURITY DEFINER functions owned by postgres.
-- Keep it out of the API surface unless a separately documented caller requires it.
revoke all on function public.has_vdc_role(text, uuid)
  from public, anon, authenticated, service_role;

-- Internal-only helpers: no direct app RPC call or RLS policy reference was
-- found for these signatures. Their remaining callsites are SECURITY DEFINER
-- functions owned by postgres (or none), so API-role EXECUTE is unnecessary.
revoke all on function public.can_use_financial_delegation(uuid, uuid, uuid, uuid)
  from public, anon, authenticated, service_role;
revoke all on function public.can_use_financial_transaction_delegation(uuid, uuid, uuid, uuid, text)
  from public, anon, authenticated, service_role;
revoke all on function public.has_active_vdc_role(text)
  from public, anon, authenticated, service_role;

-- Authenticated officer-report RPCs used by the active preview client.
revoke all on function public.submit_vdc_officer_report(uuid)
  from public, anon;
grant execute on function public.submit_vdc_officer_report(uuid)
  to authenticated;

revoke all on function public.resubmit_vdc_officer_report(uuid)
  from public, anon;
grant execute on function public.resubmit_vdc_officer_report(uuid)
  to authenticated;

revoke all on function public.review_vdc_officer_report(uuid, text, text)
  from public, anon;
grant execute on function public.review_vdc_officer_report(uuid, text, text)
  to authenticated;

-- Public QR verification: explicit anonymous access is retained intentionally.
-- This function returns member identity and membership details; minimise its
-- returned fields and add/verify abuse controls before production use.
revoke all on function public.verify_vdc_membership_card(text)
  from public, anon, authenticated;
grant execute on function public.verify_vdc_membership_card(text)
  to anon, authenticated;

commit;

-- Post-change catalog checks (run only in the isolated test database):
-- 1. Confirm anon cannot EXECUTE the 11 non-public functions.
-- 2. Confirm authenticated can EXECUTE the two RLS helpers and three report RPCs.
-- 3. Confirm authenticated and anon can EXECUTE only the explicitly public card
--    verification RPC from this reviewed set.
-- 4. Confirm no API role can directly execute the five trigger functions.
-- 5. Confirm all five triggers still fire under their expected INSERT/UPDATE paths.
-- 6. Exercise user_accounts, vdc_documents, vacancy/application RLS policies with
--    same-VDC, cross-VDC, pending, inactive, and anonymous sessions.
-- 7. Re-run advisor and function-ACL catalog checks.
