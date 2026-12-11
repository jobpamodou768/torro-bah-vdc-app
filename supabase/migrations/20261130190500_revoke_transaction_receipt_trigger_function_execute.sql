-- Trigger-only SECURITY DEFINER helpers must not be callable through PostgREST RPC.
revoke all on function public.capture_financial_transaction_created_receipt() from public, anon, authenticated;
revoke all on function public.capture_financial_transaction_status_receipt() from public, anon, authenticated;
revoke all on function public.capture_financial_transaction_approval_receipt() from public, anon, authenticated;
