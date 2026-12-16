# Hosted Storage Acceptance and Content-Validation Gap — 2026-12-16

Repository: jobpamodou768/torro-bah-vdc-app
PR: #186
Branch: finance/runtime-verification-mainline
Scope: read-only Preview inspection and PR-branch design assessment

## Executive result

The PR branch has passing isolated regression evidence for Storage batches 19–21, but the connected Supabase Preview has **not** received those migrations. Hosted Storage acceptance therefore remains open. No migration, object upload/download/delete, permission change or deployment was performed during this review.

## Read-only Preview evidence

Project: Torro Bah Finance Preview (`vnzqwjzqbijilppzanod`), PostgreSQL 17.12, ACTIVE_HEALTHY.

The two relevant buckets remain private:
- `vdc-documents`: 15 MiB maximum; configured PDF, JPEG, PNG, Word, Excel and plain-text MIME allowlist.
- `vdc-member-photos`: 5 MiB maximum; configured JPEG, PNG and WebP MIME allowlist.

The current Preview `storage.objects` policies still show the pre-remediation rules:
- Document INSERT accepts three or more folder segments rather than exactly three, and relies on the third folder segment matching `auth.uid()`.
- Member-photo INSERT accepts two or more folder segments and checks only the VDC-level `manage_members` permission.
- Member-photo SELECT checks VDC-level `view_members`; it does not bind the object to the current `members.photo_path`.
- Member-photo UPDATE/DELETE check VDC-level `manage_members`, without proving the path's member UUID belongs to that VDC.
- Document SELECT checks matching metadata path and VDC folder but does not by itself prove the canonical category/uploader path contract.

The Preview migration history query returned no rows for versions `20261216190000` (Batch 19) and `20261216200000` (Batch 20). This agrees with the live policy definitions. Batch 21 is a frontend source change and has not been deployed to Preview.

## PR-branch evidence

Finance security regression workflow #49768406590 passed all 9 jobs on code commit `e28de8618274aafb1836450a007742f068c0a3e5`. Its Storage job passed:
- Batch 19 object-to-record binding fixture and acceptance tests;
- Batch 20 canonical document upload-path tests;
- Batch 21 static signed-URL TTL check (all current numeric TTLs <=600 seconds).

Additional workflows on that code commit also completed successfully:
- CodeQL security analysis;
- Research project creation release checks (PostgreSQL runtime and static/browser);
- Approved-member account provisioning regression.

These are isolated CI and static checks, not hosted authenticated Storage acceptance.

## Upload content-validation review

The PR-branch UI currently checks:
- Member-photo browser MIME `file.type` is JPEG/PNG/WebP and file size <=5 MiB.
- Document browser MIME `file.type` is in the configured document allowlist and file size <=15 MiB.
- The same browser-supplied MIME is sent as Storage `contentType`.

Storage bucket MIME allowlists and object metadata validate the declared type, not the actual bytes. A client can supply misleading MIME metadata. No server-side file-signature/content validation or safe image re-encoding pipeline was identified in the inspected upload paths.

The only active Preview Edge Function is `research-device-enrolment-gateway`; it handles research device enrolment proof and is not a document/photo ingestion service. It must not be repurposed or changed for this unrelated upload path without a separate design and review.

## Required hosted acceptance before release

Use synthetic test users and two synthetic VDCs only. The test must run through real authenticated Supabase clients/PostgREST/Storage, not service-role-only SQL. Do not use real member photos, identity documents, financial records or respondent data.

Required cases:
1. VDC-A manager with `manage_members` but without `view_members` can upload a photo for a real VDC-A synthetic member; cannot upload for a nonexistent member or VDC-B member.
2. Member-photo reads require the exact current `photo_path`; after relinking, the old object is no longer readable and can only be removed through the intended manager flow.
3. VDC-B users cannot list, read, overwrite or delete VDC-A photos, including guessed object paths and malformed legacy paths.
4. Document uploads reject extra path segments, unknown categories, wrong uploader UUID, empty/dot filenames and wrong VDC; finance-only evidence permissions cannot upload ordinary documents.
5. Registered document objects cannot be removed through the orphan-object cleanup policy; metadata and object lifecycle stays consistent.
6. Signed URL TTLs observed from the deployed UI are <=600 seconds; test actual expiry and behaviour after role/account revocation. Do not infer revocation from a shortened TTL.
7. Oversize and declared MIME mismatch cases are rejected by the server-side validation layer once implemented.
8. Confirm failures do not leave orphan objects or metadata rows; confirm retry/idempotency and concurrent replacement behaviour.

## Recommended content-validation architecture

Do not trust browser `file.type`, filename extension or Storage `contentType` as proof of file format.

Before permitting a file to become a registered VDC record:
- Authenticate the caller and re-check active account, approved membership, exact VDC and required permission server-side.
- Enforce strict request/body and decoded-file size limits before buffering large content.
- Validate file signatures (magic bytes) against an explicit allowlist; reject polyglots, truncated or malformed files where practical.
- For images, decode with a maintained image library, enforce dimensions/pixel limits, strip metadata where appropriate, and re-encode to a known-safe format.
- For PDF/Office documents, use a maintained parser/scanner or a vetted external scanning service; do not claim antivirus scanning unless it is actually configured and tested.
- Store quarantined uploads privately and do not expose signed URLs until validation passes.
- Register metadata only after validation; bind the object to the exact VDC/category/uploader/member record; record validation outcome, detected format, digest and validator version.
- Make validation failure cleanup atomic/retry-safe and preserve an audit receipt without exposing file contents.
- Add tests for spoofed MIME, extension mismatch, corrupt files, oversized images, decompression bombs, malicious/polyglot samples and cross-VDC attempts.

A no-cost safe baseline can use a small authenticated Edge Function with bounded streaming and a maintained parser/re-encoder, if the runtime and dependency licences/performance are suitable. A separate scanning service may incur cost and requires explicit approval. Do not implement or deploy either without a reviewed design and explicit deployment authorisation.

## Release decision

**Hosted Storage acceptance is not complete. Production remains NOT ACCEPTED.**

Next technical work can prepare a synthetic hosted test harness and a separately reviewed file-validation design. Applying migrations, deploying frontend changes/functions, creating hosted test users, or mutating Preview data requires explicit authorisation. No live or Preview changes were made in this review.
