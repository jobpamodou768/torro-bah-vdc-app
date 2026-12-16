#!/usr/bin/env bash
set -euo pipefail
PGPASSWORD="${PGPASSWORD:-postgres}" psql -h "${PGHOST:-postgres}" -U "${PGUSER:-postgres}" -d "${PGDATABASE:-officer_application_status_test}" -v ON_ERROR_STOP=1 -f tests/officer-application-status-fixture.sql
PGPASSWORD="${PGPASSWORD:-postgres}" psql -h "${PGHOST:-postgres}" -U "${PGUSER:-postgres}" -d "${PGDATABASE:-officer_application_status_test}" -v ON_ERROR_STOP=1 -f supabase/migrations/20261216180000_isolate_officer_application_reviewer_notes.sql
PGPASSWORD="${PGPASSWORD:-postgres}" psql -h "${PGHOST:-postgres}" -U "${PGUSER:-postgres}" -d "${PGDATABASE:-officer_application_status_test}" -v ON_ERROR_STOP=1 -f tests/officer-application-status-acceptance.sql
echo "Officer application status privacy regression: PASS"
