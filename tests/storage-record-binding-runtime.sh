#!/usr/bin/env bash
set -euo pipefail
DB="${PGDATABASE:-storage_record_binding_test}"
HOST="${PGHOST:-postgres}"
USER="${PGUSER:-postgres}"
PASS="${PGPASSWORD:-postgres}"
PGPASSWORD="$PASS" psql -h "$HOST" -U "$USER" -d "$DB" -v ON_ERROR_STOP=1 -f tests/storage-record-binding-fixture.sql
PGPASSWORD="$PASS" psql -h "$HOST" -U "$USER" -d "$DB" -v ON_ERROR_STOP=1 -f supabase/migrations/20261216190000_bind_storage_objects_to_vdc_records.sql
PGPASSWORD="$PASS" psql -h "$HOST" -U "$USER" -d "$DB" -v ON_ERROR_STOP=1 -f tests/storage-record-binding-acceptance.sql
PGPASSWORD="$PASS" psql -h "$HOST" -U "$USER" -d "$DB" -v ON_ERROR_STOP=1 -f supabase/migrations/20261216200000_enforce_canonical_document_storage_upload_paths.sql
PGPASSWORD="$PASS" psql -h "$HOST" -U "$USER" -d "$DB" -v ON_ERROR_STOP=1 -f tests/document-storage-path-acceptance.sql
echo "VDC storage record binding regression: PASS"
