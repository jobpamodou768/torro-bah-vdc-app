#!/usr/bin/env bash
set -euo pipefail
handler="supabase/functions/_shared/vdc-file-ingestion-handler.ts"
migration="supabase/migrations/20261216210000_route_vdc_file_writes_through_ingestion.sql"
owner_migration="supabase/migrations/20261216220000_allow_trusted_ingestion_document_registration.sql"
ui="preview/app-v80.js"

grep -Fq 'userClient.rpc("has_vdc_permission"' "$handler"
grep -Fq 'userClient.rpc("has_vdc_financial_permission"' "$handler"
grep -Fq 'serviceClient.storage.from("vdc-member-photos").upload' "$handler"
grep -Fq 'serviceClient.storage.from("vdc-documents").upload' "$handler"
grep -Fq 'serviceClient.from("vdc_documents").insert' "$handler"
grep -Fq 'drop policy if exists vdc_member_photos_upload' "$migration"
grep -Fq 'drop policy if exists vdc_documents_storage_insert' "$migration"
grep -Fq 'revoke insert on table public.vdc_documents from public, anon, authenticated' "$migration"
grep -Fq "o.owner_id is null and auth.role() = 'service_role'" "$owner_migration"
grep -Fq 'functions.invoke("vdc-file-ingestion"' "$ui"
if grep -Fq 'storage.from("vdc-member-photos").upload' "$ui"; then echo "direct member photo upload remains in UI"; exit 1; fi
if grep -Fq 'storage.from("vdc-documents").upload' "$ui"; then echo "direct document upload remains in UI"; exit 1; fi
if grep -Fq 'from("vdc_documents").insert' "$ui"; then echo "direct document metadata insert remains in UI"; exit 1; fi
echo "VDC file-ingestion routing and direct-write lockdown static checks passed."
