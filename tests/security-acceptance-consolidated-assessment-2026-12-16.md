ew migration, Auth/session action, permission change, account update, deployment or live record mutation was performed.

## Batch 19 — VDC Storage object-to-record binding (2026-12-16)

Read-only Preview inspection found two path-integrity gaps:
- `vdc_documents` required the object path to start with its VDC ID but did not enforce that the path category and uploader segments match `document_category` and `uploaded_by`.
- Member-photo Storage policies checked VDC permissions and path prefix but did not bind the member UUID segment to a real member in that VDC or restrict reads to the photo currently linked in `members.photo_path`.

The current UI already creates canonical paths for both object types. Aggregate checks found the existing sampled metadata paths aligned with those conventions. No object contents were downloaded.

PR-branch migration `20261216190000_bind_storage_objects_to_vdc_records.sql` adds a validated four-segment document path constraint and replaces member-photo Storage policies:
- insert/update/delete require a real member whose ID and VDC match the object path and retain `manage_members`;
- select requires the exact path to be linked from that member's `photo_path`, matching VDC/member identity, and `view_members`.
- A narrow private SECURITY DEFINER helper avoids making `manage_members` depend on `view_members`; it pins an empty search_path, restricts execution to authenticated, and safely rejects malformed UUID path segments.

## Batch 20 — Canonical document upload path enforcement (2026-12-16)

PR-branch migration `20261216200000_enforce_canonical_document_storage_upload_paths.sql` requires exactly three folder segments and one filename, an allowed document category, uploader identity matching `auth.uid()`, and a non-empty/non-dot filename. It preserves the VDC-scoped document/finance permission split. Unregistered-object deletion is restricted to canonical paths owned by the authenticated uploader and cannot delete metadata-linked objects.

## Batch 21 — Signed URL lifetime reduction (2026-12-16)

Reduced the one 3,600-second member-photo signed URL in `preview/app-v80.js` to 300 seconds; other current TTLs are 300–600 seconds. The preview asset cache query was advanced to `v=133`. Added `tests/storage-signed-url-ttl-check.sh` to the Storage workflow. Already-issued signed URLs remain valid until their own expiry.

## Final CI verification for Batches 19–21

Finance security regression workflow **#49768406590** completed successfully on commit `e28de8618274aafb1836450a007742f068c0a3e5`:
- **9 of 9 jobs passed.**
- The Storage job passed both VDC object-to-record binding acceptance tests and the short signed-URL lifetime check.
- Personal VDC history, officer application privacy, account lifecycle identity reads, Assistant Treasurer fallback, officer-report protection, legacy approval separation, member identity binding and financial debt write guard all passed.

This passing run includes the corrected disposable fixture and migration helper replacement logic. The Storage batches are CI-certified in the isolated regression environment.

## Evidence boundary and deployment status

Disposable PostgreSQL tests and static source checks do not prove hosted Supabase Storage/PostgREST behavior, object-byte MIME validation, hosted signed-URL expiry/revocation, or full production compatibility. MIME allowlists and size caps do not establish that uploaded bytes match the declared MIME type; server-side content inspection remains a separate control.

No Preview migration, object mutation, permission change or deployment was performed. No merge was performed. Do not apply migrations or deploy without explicit authorisation.
