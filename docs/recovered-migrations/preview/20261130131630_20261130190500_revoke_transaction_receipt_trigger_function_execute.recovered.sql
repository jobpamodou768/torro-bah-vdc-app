-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130131630
-- Ledger name: 20261130190500_revoke_transaction_receipt_trigger_function_execute
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- Trigger-only SECURITY DEFINER helpers must not be callable through PostgREST RPC.
revoke all on function public.capture_financial_transaction_created_receipt() from public, anon, authenticated;
revoke all on function public.capture_financial_transaction_status_receipt() from public, anon, authenticated;
revoke all on function public.capture_financial_transaction_approval_receipt() from public, anon, authenticated;

