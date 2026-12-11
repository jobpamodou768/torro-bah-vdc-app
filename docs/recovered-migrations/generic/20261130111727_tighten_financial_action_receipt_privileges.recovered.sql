-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: generic (epijlomphuouyrucwcqg)
-- Ledger version: 20261130111727
-- Ledger name: tighten_financial_action_receipt_privileges
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
REVOKE ALL PRIVILEGES ON TABLE public.financial_action_receipts FROM anon, authenticated;
GRANT SELECT ON TABLE public.financial_action_receipts TO authenticated;
