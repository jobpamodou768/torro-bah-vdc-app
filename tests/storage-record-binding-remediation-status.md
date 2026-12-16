# VDC Storage Record-Binding Remediation — Batch 19

Date: 2026-12-16
PR: #186
Branch: finance/runtime-verification-mainline

## Finding
Live Preview catalog inspection found that the private Storage buckets were VDC-scoped, but member-photo policies did not bind the second object-path segment to a real member in that VDC. Document metadata checked the VDC prefix but did not require path category/uploader segments to match the metadata row.

The current UI generates canonical paths:
- Documents: `<vdc_id>/<document_category>/<authenticated_user_id>/<unique_filename>`
- Member photos: `<vdc_id>/<member_id>/<unique_filename>`

Read-only Preview aggregate checks found all existing paths in the sampled records followed those formats (one document and three linked member-photo records). No object content was downloaded.

## PR-branch remediation
Migration `20261216190000_bind_storage_objects_to_vdc_records.sql`:
- Adds and validates a document metadata CHECK requiring four path segments and matching VDC, category and uploader identity.
- Replaces member-photo INSERT/UPDATE/DELETE policies to require a real member whose ID and VDC match the object path.
- Replaces member-photo SELECT to require the exact `members.photo_path` link, matching member/VDC, and `view_members`.
- Preserves VDC-scoped `manage_members` writes and `view_members` reads.

The UI upload sequence remains compatible: upload to the member-specific path, update that member's `photo_path`, then remove the previous photo. The new object becomes readable once linked; the old object remains deletable by an authorised manager after the link changes.

## Evidence boundary
A disposable PostgreSQL 17 fixture and workflow job are added. The test must pass before this batch is CI-certified. It does not prove hosted Supabase Storage/PostgREST behaviour, actual object-byte MIME validation, signed-URL expiry or full production compatibility.

No Preview migration, object mutation, permission change or deployment was performed. Do not apply this migration to Preview without explicit authorisation.


## CI verification update

The initial test failure was caused by the disposable fixture missing `USAGE` on schema `storage`. The fixture was corrected without weakening the production policies. Workflow #49764518727 passed all nine jobs, including the Batch 19 storage binding suite.

## Batch 20 — document object upload path

A further review found that the existing document upload policy allowed three-or-more folder segments. Added migration `20261216200000_enforce_canonical_document_storage_upload_paths.sql` to enforce exactly three folder segments plus a filename, an allowed document category, and uploader identity matching `auth.uid()`. It preserves existing VDC document/finance permission logic and restricts orphan-object deletion to canonical paths owned by the authenticated uploader. The expanded Storage workflow now also tests malformed paths. Batch 20 awaits CI.


## Batch 21 — Signed URL lifetime

Reduced the one 3,600-second member-photo signed URL in `preview/app-v80.js` to 300 seconds and bumped the preview asset cache query to `v=133`. All current signed URL TTLs are 300–600 seconds. Added `tests/storage-signed-url-ttl-check.sh` to the Storage workflow. CI is pending. Existing issued signed URLs still remain valid until their own expiry; no Preview deployment was performed.


### Batch 19 policy-helper refinement

The member-photo Storage policies now call a narrowly scoped private SECURITY DEFINER helper. It checks the caller's exact VDC permission, confirms member/VDC identity independently of the member table's SELECT RLS policy, and safely rejects malformed UUID path segments. Tests now cover a manager who has `manage_members` but not `view_members`, plus malformed legacy object paths. Latest workflow #49765897639 is queued; revalidation is pending.
