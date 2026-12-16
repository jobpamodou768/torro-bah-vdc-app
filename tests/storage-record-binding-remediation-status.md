# VDC Storage Record-Binding Remediation — Batches 19–21

Date: 2026-12-16
PR: #186
Branch: finance/runtime-verification-mainline

## Finding

Live Preview catalog inspection found that the private Storage buckets were VDC-scoped, but member-photo policies did not bind the second object-path segment to a real member in that VDC. Document metadata checked the VDC prefix but did not require path category/uploader segments to match the metadata row.

The current UI generates canonical paths:
- Documents: `<vdc_id>/<document_category>/<authenticated_user_id>/<unique_filename>`
- Member photos: `<vdc_id>/<member_id>/<unique_filename>`

Read-only Preview aggregate checks found sampled existing paths followed those formats. No object content was downloaded.

## Batch 19 — member-photo and document metadata binding

Migration `20261216190000_bind_storage_objects_to_vdc_records.sql`:
- Adds and validates a document metadata CHECK requiring four path segments and matching VDC, category and uploader identity.
- Replaces member-photo INSERT/UPDATE/DELETE policies to require a real member whose ID and VDC match the object path.
- Replaces member-photo SELECT to require the exact `members.photo_path` link, matching member/VDC, and `view_members`.
- Preserves VDC-scoped `manage_members` writes and `view_members` reads.
- Uses a narrowly scoped private SECURITY DEFINER helper to avoid unintentionally requiring `view_members` just to manage a photo; helper uses an empty pinned search_path and safely rejects malformed UUID path segments.

## Batch 20 — canonical document object upload paths

Migration `20261216200000_enforce_canonical_document_storage_upload_paths.sql`:
- Requires exactly three folder segments plus a filename.
- Requires an allowed document category and uploader identity matching `auth.uid()`.
- Preserves VDC-scoped document/finance permission logic.
- Restricts orphan-object deletion to canonical paths owned by the authenticated uploader and prevents deletion of metadata-linked objects.

## Batch 21 — signed URL lifetime

- Reduced the one 3,600-second member-photo signed URL in `preview/app-v80.js` to 300 seconds.
- Bumped the preview asset cache query to `v=133`.
- Added `tests/storage-signed-url-ttl-check.sh`; all current numeric signed URL TTLs are 300–600 seconds.
- Previously issued signed URLs remain valid until their own expiry; reducing future TTLs does not revoke them immediately.

## CI verification — passed

Workflow run **#49768406590**, on commit `e28de8618274aafb1836450a007742f068c0a3e5`, completed successfully:
- All 9 of 9 finance/security regression jobs passed.
- `storage-record-binding` passed both the VDC Storage record-binding regression and short signed-URL lifetime test.
- Personal VDC history, officer application privacy, account lifecycle identity reads, Assistant Treasurer fallback, officer-report protection, legacy approval separation, member identity binding and financial debt write guard also passed.

The earlier fixture syntax issue and migration helper-signature replacement issue were corrected on the PR branch. This run certifies the current tested branch state for these isolated regression suites.

## Evidence boundary and deployment status

These are disposable PostgreSQL regression fixtures and static source checks. They do not prove hosted Supabase Storage/PostgREST behaviour, actual object-byte MIME validation, hosted signed-URL expiry/revocation, or full production compatibility.

No Preview migration, object mutation, permission change or deployment was performed. Do not apply these migrations to Preview without explicit authorisation.
