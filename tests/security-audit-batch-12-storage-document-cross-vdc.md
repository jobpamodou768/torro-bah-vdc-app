# Security Audit Batch 12 — Storage, Document Metadata and Cross-VDC Isolation

Date: 2026-12-16
Repository: jobpamodou768/torro-bah-vdc-app
Branch: finance/runtime-verification-mainline
Scope: read-only inspection of connected Torro Bah Finance Preview catalog, RLS policies, grants, bucket configuration and document constraints.

## Safety and evidence limits

- Catalog and metadata inspection only. No object contents, member photos, financial evidence files, respondent data or private records were downloaded or queried.
- No authenticated user JWT/PostgREST object request was executed. No cross-VDC exploit was demonstrated.
- No Storage bucket, object, metadata row, policy, grant, trigger, function, migration, permission or live record was changed.
- Findings below distinguish observed policy design from runtime behaviour that still needs hosted acceptance testing.

## Confirmed Storage configuration

- `vdc-documents` is private; maximum 15 MiB; configured MIME allowlist: PDF, JPEG, PNG, Word, Excel and plain text.
- `vdc-member-photos` is private; maximum 5 MiB; configured MIME allowlist: JPEG, PNG and WebP.
- Storage object RLS is enabled and policies target authenticated users.

## Document object access

The document SELECT policy requires:
1. The object is in `vdc-documents`.
2. A `vdc_documents` metadata row has exactly the same `storage_path`.
3. The metadata VDC ID matches the first object-path folder.
4. The actor passes the category-based permission test for that metadata row.

The category-based rules observed:
- Constitution, code of conduct, governance policy, resolution and disciplinary procedure: approved members of the same VDC.
- General document viewing/management: VDC-scoped `view_documents` or `manage_documents`.
- Financial evidence: finance management, approval/rejection, audit, constrained verification, or uploader's payment-request permission as expressed in the policy.

Document object INSERT requires the private document bucket, at least three path segments, the authenticated user's ID in segment three, and VDC-scoped document-management permission or the listed financial-evidence permission.
Unregistered-object DELETE is limited to the uploader path and a VDC document manager, and refuses deletion when a metadata row already registers the path. No general document-object UPDATE policy was found.

The `vdc_documents` table has authenticated INSERT and SELECT grants only. Its RLS INSERT policy binds `uploaded_by` to `auth.uid()` and requires document-management permission or, for financial categories, finance-management/payment-request permission. The table has a unique storage path, positive and capped file size, MIME allowlist, and a constraint that the path begins with the metadata VDC UUID.

## Document metadata/path consistency — follow-up hardening

The current metadata constraint verifies the VDC folder prefix, and Storage SELECT verifies that same VDC prefix against metadata. This is a meaningful cross-VDC boundary.

However, the inspected metadata constraint does not require the second object-path folder to equal `document_category`. Storage INSERT authorises the path using its second folder, while later object SELECT authorises using the metadata row's `document_category`. This is a category/path consistency gap. A user who legitimately has more than one relevant permission could potentially upload an object under a path category that differs from the category recorded in metadata. Whether this yields unintended disclosure depends on the actor's combined permissions and subsequent metadata write; it was not runtime-tested.

Required remediation contract:
- Enforce canonical object path structure server-side and require exact VDC, category and uploader/path agreement with metadata.
- Validate the associated payment-request/financial-transaction VDC matches the document VDC whenever those optional foreign keys are populated.
- Ensure metadata category, MIME type and size are derived/validated against the uploaded object, not trusted solely from client fields.
- Validate actual file content/signature and image decoding; bucket MIME allowlists alone do not prove the bytes match the declared type.
- Keep paths immutable after registration, or provide a controlled move workflow that updates object and metadata atomically.
- Test category/path mismatch, forged VDC prefix, forged uploader segment, wrong payment/transaction VDC, orphaned objects, duplicate paths, MIME spoofing, oversized files and registered-object deletion denial.

Severity: Medium pending runtime proof; raise to High if an authenticated path/category mismatch can expose confidential or financial evidence.

## Member-photo object access

- Photo SELECT requires VDC-scoped `view_members`.
- Photo INSERT/UPDATE/DELETE require VDC-scoped `manage_members`.
- Upload requires at least two path segments and the first segment is interpreted as the VDC UUID.
- The photo policy does not itself bind the object path to a particular member ID or member-photo metadata row. This is not by itself a cross-VDC bypass because the VDC permission helper is applied to the path's VDC, but it leaves canonical member ownership/path validation to the application or another server-side layer.

Required acceptance:
- Require a canonical VDC/member/object path and verify the member belongs to that VDC.
- Test that an authorised member manager cannot associate a photo with a member in another VDC, overwrite another VDC's photo, or use arbitrary nested paths to bypass application-level ownership.
- Validate actual image bytes, dimensions and safe decoding; MIME allowlisting alone is insufficient.

Severity: Medium hardening/acceptance gap; no exploit demonstrated.

## Cross-VDC consistency assessment

The inspected document object read path explicitly binds metadata VDC to the first path segment and then evaluates permissions using that metadata VDC. Document metadata itself requires the path to start with its VDC UUID. Member-photo policies derive the VDC from the path and call the VDC-scoped permission helper.

The broader identity-exception inventory (Batch 11) remains relevant: finance transaction creator reads and actor/recipient receipt reads are identity-based branches that do not independently require active account/current VDC membership. These are lifecycle/revocation concerns, not evidence of cross-VDC row leakage; creator/recipient identity still selects only rows associated with that identity, but current access after suspension/deactivation is unresolved.

Finance disposable PostgreSQL runtime verification previously passed same-VDC Auditor visibility and cross-VDC read isolation. That test is not a substitute for hosted Supabase Auth/JWT/PostgREST/Storage acceptance.

## Required consolidated hosted acceptance matrix

Use two or more disposable VDCs and dedicated synthetic accounts with distinct roles. Do not use real member, finance, research or document records.

1. VDC A user cannot list, download, overwrite, delete or infer VDC B documents/photos by guessed UUID, object path, signed URL or metadata ID.
2. VDC A uploader cannot create metadata whose VDC differs from the object path or whose path uploader segment differs from authenticated identity.
3. Document category and path category must match; financial evidence remains inaccessible to ordinary approved members even if an object is placed in a governance folder.
4. Governance-category documents are readable only by approved members of the same VDC; confidential/other categories remain permission-gated.
5. Finance evidence access is checked independently for Treasurer, Assistant Treasurer, Secretary General, Chairperson and Auditor, including payment-request linkage and uploader rules.
6. Registered document objects cannot be deleted through the orphan-cleanup policy.
7. Member-photo read/write/delete is tested across VDCs and against mismatched member/VDC IDs.
8. Suspended/deactivated account, revoked membership, expired role and revoked delegation each lose the operational access intended by the lifecycle policy; personal-history exceptions are separately tested.
9. Signed URLs and previously issued URLs are tested after role/account revocation, including expiry and object replacement/deletion.
10. Actual file bytes are tested against MIME/type, size, image decoding and malware/content scanning controls.

## Release assessment

Storage is private and the inspected policies show meaningful VDC-scoped object access. This is positive catalog evidence, not a completed security acceptance result. The metadata/category/path consistency gap, member-photo canonical ownership validation, and lack of authenticated cross-VDC Storage/PostgREST tests remain open.

Do not mark storage/document security accepted, enable broad real-data use, or merge PR #186 on the basis of catalog inspection alone. Continue with read-only review and controlled synthetic hosted tests only when an appropriately isolated no-cost test path is available and authorised.
