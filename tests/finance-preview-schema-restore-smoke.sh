#!/usr/bin/env bash
set -euo pipefail
APP_SCHEMA="${1:?Usage: finance-preview-schema-restore-smoke.sh APPLICATION_SCHEMA.sql}"
PGHOST="${PGHOST:-postgres}"
PGPORT="${PGPORT:-5432}"
PGUSER="${PGUSER:-postgres}"
PGDATABASE="${PGDATABASE:-finance_schema_smoke}"
export PGPASSWORD="${PGPASSWORD:-postgres}"

psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE" -v ON_ERROR_STOP=1 -f tests/finance-runtime-bootstrap.sql
RESTORE_SCHEMA="${APP_SCHEMA%.sql}.restore.sql"
sed '/^CREATE SCHEMA extensions;$/d' "$APP_SCHEMA" > "$RESTORE_SCHEMA"
psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE" -v ON_ERROR_STOP=1 -f "$RESTORE_SCHEMA"

psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE" -v ON_ERROR_STOP=1 <<'SQL'
DO $$
DECLARE
  required_functions text[] := ARRAY[
    'submit_financial_transaction(uuid)',
    'record_financial_transaction_verification(uuid,text,text)',
    'record_financial_transaction_decision(uuid,text,text,uuid)',
    'post_financial_transaction(uuid)',
    'can_post_financial_transaction(uuid)',
    'can_use_financial_transaction_delegation(uuid,uuid,uuid,uuid,text)'
  ];
  signature text;
BEGIN
  FOREACH signature IN ARRAY required_functions LOOP
    IF to_regprocedure('public.' || signature) IS NULL THEN
      RAISE EXCEPTION 'Required finance function missing after schema restore: %', signature;
    END IF;
  END LOOP;
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid='public.financial_transactions'::regclass) THEN
    RAISE EXCEPTION 'financial_transactions RLS is not enabled after restore';
  END IF;
  IF NOT (SELECT relrowsecurity FROM pg_class WHERE oid='public.financial_ledger_entries'::regclass) THEN
    RAISE EXCEPTION 'financial_ledger_entries RLS is not enabled after restore';
  END IF;
  IF to_regprocedure('extensions.digest(bytea,text)') IS NULL THEN
    RAISE EXCEPTION 'pgcrypto digest function was not installed in extensions schema';
  END IF;
END
$$;
SQL

psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE" -v ON_ERROR_STOP=1 -f tests/finance-transaction-lifecycle-runtime.sql

psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE" -v ON_ERROR_STOP=1 -f tests/finance-posting-lifecycle.integration.sql

bash tests/finance-posting-concurrency-runtime.sh

echo "Finance Preview schema restore smoke test: PASS"
echo "Finance synthetic posting lifecycle integration: PASS"
echo "Scope: current application schema restored into disposable PostgreSQL 17 with minimal local Auth stubs; no Preview writes."
