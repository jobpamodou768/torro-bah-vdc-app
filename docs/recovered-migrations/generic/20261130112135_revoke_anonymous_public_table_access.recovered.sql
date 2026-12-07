-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: generic (epijlomphuouyrucwcqg)
-- Ledger version: 20261130112135
-- Ledger name: revoke_anonymous_public_table_access
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM anon;
