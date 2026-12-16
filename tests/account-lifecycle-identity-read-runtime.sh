#!/usr/bin/env bash
set -euo pipefail
export PGPASSWORD="${PGPASSWORD:-postgres}"
PGHOST="${PGHOST:-postgres}"
PGUSER="${PGUSER:-postgres}"
PGDATABASE="${PGDATABASE:-account_lifecycle_policy_test}"

psql -h "$PGHOST" -U "$PGUSER" -d "$PGDATABASE" -v ON_ERROR_STOP=1 -f tests/account-lifecycle-identity-read-fixture.sql
psql -h "$PGHOST" -U "$PGUSER" -d "$PGDATABASE" -v ON_ERROR_STOP=1 -f supabase/migrations/20261216130000_require_active_vdc_membership_for_identity_reads.sql
psql -h "$PGHOST" -U "$PGUSER" -d "$PGDATABASE" -v ON_ERROR_STOP=1 -f tests/account-lifecycle-identity-read-policy-acceptance.sql
echo "Account lifecycle identity-read policy disposable PostgreSQL regression: PASS"
echo "Scope: synthetic RLS policy structure only; no Auth/JWT/PostgREST session acceptance."
