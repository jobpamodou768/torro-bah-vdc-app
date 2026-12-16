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

APP_UPDATE="$(awk '/const update=\\{/ { capture=1 } capture { print } capture && /\\};/ { exit }' preview/app-v80.js)"
grep -Fq 'period_end:payload.period_end,report_data:payload.report_data};' <<<"$APP_UPDATE" || {
  echo "FAIL: preview report update does not match the six-column content-only contract" >&2
  exit 1
}
if grep -Eq 'confidentiality:|updated_at:' <<<"$APP_UPDATE"; then
  echo "FAIL: preview report update still writes protected fields" >&2
  exit 1
fi
grep -Fq '$("#reportConfidentiality").disabled=true;' preview/app-v80.js || {
  echo "FAIL: report confidentiality is not locked while editing" >&2
  exit 1
}
grep -Fq '$("#reportConfidentiality").disabled=false;' preview/app-v80.js || {
  echo "FAIL: report confidentiality is not re-enabled for a new draft" >&2
  exit 1
}

echo "Officer-report protection disposable PostgreSQL and UI contract regression: PASS"
echo "Scope: minimal synthetic fixture, ACL/trigger behaviour and stub workflow RPCs; not hosted Auth/JWT/PostgREST acceptance."
