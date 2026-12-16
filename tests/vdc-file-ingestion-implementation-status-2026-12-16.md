# VDC file ingestion — implementation boundary and acceptance status

Date: 2026-12-16

## Work completed in this branch

A dependency-free TypeScript content-preflight module has been added at:

- `supabase/functions/_shared/vdc-file-validation.ts`

It:
- applies the existing 5 MiB member-photo and 15 MiB document limits to already-bounded byte arrays;
- provides `readBoundedRequestBody`, which enforces declared and actual streaming body limits before buffering, including chunked requests;
- detects content from bytes rather than trusting browser MIME declarations;
- requires the original filename extension and upload purpose to match the detected content;
- checks PNG chunk boundaries, ordering, CRC values, dimensions and animation chunks;
- checks JPEG segment boundaries, dimensions, required scan marker and terminal EOI, and strips APP1/APP13/comment metadata segments;
- checks WebP RIFF/chunk boundaries, dimensions and terminal container length, and strips EXIF/XMP/ICC metadata chunks;
- applies a conservative PDF header/EOF and active-token screen;
- requires valid UTF-8 for TXT and rejects NUL/control bytes;
- rejects Office/ZIP-based files until a maintained ZIP/OOXML parser and decompression-bomb controls are selected;
- returns a SHA-256 digest and an explicit validation-level label.

Adversarial tests were added at `tests/vdc-file-validation.test.ts`, with a dedicated GitHub Actions workflow at `.github/workflows/vdc-file-validation.yml`. Workflow #49772512215 passed after correcting a Deno WebCrypto type mismatch; the final test run type-checked and passed the streaming size-limit, MIME/extension mismatch, PNG CRC, JPEG segment, PDF active-token, text encoding and Office fail-closed cases.

## Critical limits — do not overstate these checks

This is a **content preflight**, not a full malware scanner or full document/image decoder.

- PNG CRC and container checks do not decompress IDAT data.
- JPEG marker/segment checks do not fully decode entropy-coded image data.
- WebP chunk checks do not fully decode image pixels.
- PDF token screening is not a standards-compliant PDF parser and cannot guarantee that obfuscated active content is absent.
- No antivirus scan is performed.
- The helper must only be called after the HTTP handler has enforced a streaming byte limit. A caller must not use `request.arrayBuffer()` or `request.formData()` before applying a bounded stream reader.
- The helper is not yet wired to the UI, Supabase Auth, Storage or metadata writes.

The explicit labels in the returned object are intentionally named *preflight* and *screen-only* to prevent a false clean-file claim.

## Supabase Edge Function feasibility finding

The current hosted Edge Function limits are 256 MiB memory, 2 seconds CPU, 150 seconds maximum wall-clock on Free, and 5 MiB server-side bundle size for Management API/Dashboard deployment. Supabase's official image-manipulation guide uses ImageMagick WASM but warns that complex image processing or images larger than 5 MiB may exceed runtime resources. The package itself is a substantial WASM dependency. This makes it unsafe to assume that a full image re-encoder plus 15 MiB document processing will fit the current hosted Edge Function environment.

No paid service, external scanner, or new hosted resource has been selected or created.

## Remaining implementation gates

1. Add a streaming HTTP handler with strict body-size enforcement before buffering.
2. Authenticate the caller and re-check active account, VDC membership, target member and role permissions server-side.
3. Use the existing `vdc_documents` and `members` permission model without exposing a service-role key to the browser.
4. Add retry-safe object/metadata registration and a durable cleanup/reconciliation receipt; Storage and Postgres writes are not one transaction.
5. Remove authenticated direct INSERT/UPDATE/DELETE paths to final buckets only in the same release that the new ingestion endpoint is fully integrated and tested.
6. Update the UI to call the endpoint and show success only after both object and metadata/member-link operations are confirmed.
7. Add hosted acceptance for forged MIME, extension mismatch, truncated/corrupt files, dimension limits, oversized/chunked bodies, unauthorized target members, cross-VDC attempts, cleanup failures, retries and concurrency.
8. Decide how to handle Office formats and whether a separately reviewed scanning/sanitisation service is required. Do not claim malware scanning unless it is actually configured and tested.

## Release state

- This branch contains only the validation preflight core and tests so far.
- No upload endpoint has been deployed.
- Existing direct upload code remains in the preview app and must not be considered protected by this preflight module.
- No Preview migration, Storage object mutation, hosted account creation, permission change or deployment has been performed.
- PR #186 must remain draft and unmerged until integration and all acceptance gates pass.