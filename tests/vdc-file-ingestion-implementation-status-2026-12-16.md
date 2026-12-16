# VDC file ingestion — implementation boundary and acceptance status

Date: 2026-12-16

## Implemented on the PR branch

### Content preflight
- supabase/functions/_shared/vdc-file-validation.ts
- Enforces 5 MiB member-photo and 15 MiB document limits after a streaming request-body limit.
- Detects file content from bytes; browser MIME declarations are not trusted.
- Checks filename extension and upload purpose against detected content.
- Performs bounded PNG chunk/CRC/dimension checks and rejects animation.
- Performs JPEG segment/dimension checks and strips selected APP1/APP13/comment metadata.
- Performs WebP container/dimension checks and rejects animation; strips EXIF/XMP/ICC chunks.
- Applies a conservative PDF signature/EOF and active-token screen.
- Requires valid UTF-8 for TXT.
- Fails closed for Office/ZIP formats until a maintained parser and decompression-bomb controls are selected.
- Returns SHA-256 and explicit preflight-only validation labels.

### Authenticated ingestion
- supabase/functions/vdc-file-ingestion/index.ts and shared handler supabase/functions/_shared/vdc-file-ingestion-handler.ts.
- Requires a valid signed-in user token and calls the existing VDC permission RPCs before reading file bytes into the validator.
- Member-photo uploads require manage_members and a real member row matching both member ID and VDC ID.
- Document uploads require manage_documents; finance categories also accept the existing finance permission branches.
- Generates canonical paths server-side; callers cannot choose storage paths.
- Uses the service key only inside the Edge Function for object writes, metadata registration and cleanup. It is never sent to the browser.
- Member photo path follows the existing member-bound Storage contract: vdc-id/member-id/filename.
- Document path follows the existing VDC/category/uploader contract: vdc-id/category/uploader-id/filename.
- The caller's user-scoped client performs the member photo-path update so existing manage_members RLS remains in force.
- Document metadata records the authenticated user's ID as uploaded_by.

### Storage and metadata write lockdown
- supabase/migrations/20261216210000_route_vdc_file_writes_through_ingestion.sql removes direct authenticated Storage INSERT/UPDATE/DELETE policies for the two private buckets and revokes direct document-metadata INSERT from browser roles.
- supabase/migrations/20261216220000_allow_trusted_ingestion_document_registration.sql accounts for a Supabase Storage behaviour: service-key-created objects have no owner_id. The document-link trigger accepts a null owner only when the request role is service_role; VDC, category, uploader path and explicit uploaded_by must still match.
- supabase/migrations/20261216230000_add_vdc_file_cleanup_queue.sql creates a private, service-role-only queue for objects that could not be removed after a failed link/metadata operation. The durable receipt is implemented; an automatic retry/drain worker is not yet implemented.
- preview/app-v80.js now routes both member-photo and document forms through the ingestion function. Word and Excel uploads are temporarily disabled in the UI.

### Tests and acceptance artefacts
- tests/vdc-file-validation.test.ts covers file structure, mismatches, oversized/chunked requests, PDF screening, text encoding and animated WebP rejection.
- tests/vdc-file-ingestion-handler.test.ts contains eight handler tests covering permission checks, canonical paths, VDC/member binding, metadata failure and cleanup-queue recording.
- The two Deno test files currently contain 22 test cases in total; the final branch-head CI run is still pending.
- tests/vdc-file-ingestion-lockdown-static.sh checks that the UI no longer uses direct Storage upload or metadata insertion.
- tests/vdc-file-ingestion-lockdown-acceptance.sql is intended to run after the migrations on a disposable or explicitly authorised database.

## Important limits

This is a content preflight, not a full malware scanner or complete image/document decoder.

- PNG checks do not decompress IDAT data.
- JPEG and WebP checks do not fully decode image pixels.
- Selected image metadata is removed; this is not a complete re-encode.
- PDF token screening is not a standards-compliant parser and cannot guarantee that obfuscated active content is absent.
- No antivirus scan is performed.
- Word and Excel formats are deliberately rejected until a maintained parser and archive-bomb controls are approved.
- The Edge Function has not been load-tested against the hosted CPU/memory limits. The actual file sizes and worst-case processing time still require hosted acceptance.

## Verification status

An intermediate CI run, #49774423983, found two Deno TypeScript ArrayBufferLike typing errors in multipart request reconstruction and test-file creation. Both were corrected in subsequent branch commits. A fresh CI result for the corrected full endpoint, UI integration and migrations is still pending; do not treat the intermediate failure as a passing test.

The SQL acceptance file has not been run against Preview or another hosted database. No hosted object upload, account creation, permission change, migration or Edge Function deployment has been performed.

## Remaining release gates

1. Obtain a passing CI run for the final branch head, including Deno tests, static lockdown checks and browser JavaScript syntax.
2. Run the SQL acceptance checks in a disposable PostgreSQL/Supabase environment after applying the three new migrations.
3. Verify service-key object ownership behaviour and document registration trigger on the actual Supabase Storage version.
4. Test Edge Function JWT verification, active-account permission checks, exact member/VDC binding, finance category permission separation, private reads, cleanup queue and concurrency.
5. Add request idempotency and safe retry handling so a client retry cannot create duplicate document records or competing photo replacements.
6. Implement a controlled cleanup-queue worker with retry limits, backoff and audit receipts; the queue currently records work but does not drain itself.
7. Measure CPU/memory for maximum-size PNG, JPEG, WebP, PDF and TXT files.
8. Decide whether a maintained image decoder/re-encoder, PDF/Office parser or separately reviewed malware scanning service is required.

## Release state

- The endpoint and UI integration are present on the PR branch only.
- The three migrations are not applied to Preview.
- The Edge Function is not deployed.
- Preview and production data, Storage objects, permissions and deployments remain unchanged.
- PR #186 must remain draft and unmerged until CI, disposable-database acceptance, hosted acceptance and independent review pass.
