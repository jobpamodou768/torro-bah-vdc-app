#!/usr/bin/env bash
set -euo pipefail

PGHOST="${PGHOST:-postgres}"
PGPORT="${PGPORT:-5432}"
PGUSER="${PGUSER:-postgres}"
PGDATABASE="${PGDATABASE:-officer_report_security_test}"
export PGPASSWORD="${PGPASSWORD:-postgres}"

psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE" -v ON_ERROR_STOP=1 -f tests/officer-report-protection-fixture.sql
psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE" -v ON_ERROR_STOP=1 -f supabase/migrations/20261216100000_protect_vdc_officer_report_workflow_fields.sql
psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE" -v ON_ERROR_STOP=1 -f tests/officer-report-protection-structural-acceptance.sql
psql -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE" -v ON_ERROR_STOP=1 -f tests/officer-report-protection-runtime.sql

echo "Officer-report protection disposable PostgreSQL regression: PASS"
echo "Scope: minimal synthetic fixture, ACL/trigger behaviour and stub workflow RPCs; not hosted Auth/JWT/PostgREST acceptance."
