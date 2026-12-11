-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: generic (epijlomphuouyrucwcqg)
-- Ledger version: 20261130112042
-- Ledger name: restrict_membership_sequence_access
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
REVOKE ALL PRIVILEGES ON SEQUENCE public.membership_number_seq FROM PUBLIC, anon;
GRANT USAGE ON SEQUENCE public.membership_number_seq TO authenticated;
