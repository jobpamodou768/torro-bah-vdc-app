-- Least-privilege Data API grants derived from the explicit RLS policy commands.
-- Run after table creation, RLS enablement, and policy creation.
REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM anon;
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
