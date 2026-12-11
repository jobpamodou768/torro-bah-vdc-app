-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130113135
-- Ledger name: tighten_financial_action_receipt_privileges
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- Restrict client privileges on immutable financial action receipts.
-- RLS remains the row-level control; table grants now expose read-only access.
REVOKE ALL PRIVILEGES ON TABLE public.financial_action_receipts FROM anon, authenticated;
GRANT SELECT ON TABLE public.financial_action_receipts TO authenticated;

