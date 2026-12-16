-- Main NEXUS: trigger-only functions must not be callable as PostgREST RPCs.
-- PostgreSQL checks EXECUTE when CREATE TRIGGER is issued; existing trigger
-- execution does not require application roles to retain EXECUTE on the function.
-- Preserve the explicit service_role grant and postgres ownership.
begin;

revoke all on function public.assign_membership_id() from public, anon, authenticated;
revoke all on function public.check_membership_verification() from public, anon, authenticated;
revoke all on function public.protect_debt_repayment_history() from public, anon, authenticated;
revoke all on function public.protect_financial_ledger_entry() from public, anon, authenticated;
revoke all on function public.protect_financial_transaction() from public, anon, authenticated;
revoke all on function public.protect_membership_id() from public, anon, authenticated;
revoke all on function public.protect_new_payment_request() from public, anon, authenticated;
revoke all on function public.protect_verification_decision() from public, anon, authenticated;
revoke all on function public.validate_financial_debt_repayment() from public, anon, authenticated;
revoke all on function public.validate_payment_request_member() from public, anon, authenticated;
revoke all on function public.validate_vdc_group_member_scope() from public, anon, authenticated;

commit;
