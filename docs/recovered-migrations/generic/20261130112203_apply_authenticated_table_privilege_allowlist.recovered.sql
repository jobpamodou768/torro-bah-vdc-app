-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: generic (epijlomphuouyrucwcqg)
-- Ledger version: 20261130112203
-- Ledger name: apply_authenticated_table_privilege_allowlist
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM authenticated;

DO $grant_policy_allowlist$
DECLARE
  policy_row record;
BEGIN
  FOR policy_row IN
    SELECT schemaname, tablename,
           string_agg(DISTINCT
             CASE cmd
               WHEN 'ALL' THEN 'SELECT, INSERT, UPDATE, DELETE'
               ELSE cmd
             END, ', ' ORDER BY
             CASE cmd
               WHEN 'ALL' THEN 'SELECT, INSERT, UPDATE, DELETE'
               ELSE cmd
             END
           ) AS allowed_privileges
    FROM pg_policies
    WHERE schemaname = 'public'
      AND roles @> ARRAY['authenticated'::name]
    GROUP BY schemaname, tablename
  LOOP
    EXECUTE format(
      'GRANT %s ON TABLE %I.%I TO authenticated',
      policy_row.allowed_privileges,
      policy_row.schemaname,
      policy_row.tablename
    );
  END LOOP;
END
$grant_policy_allowlist$;
