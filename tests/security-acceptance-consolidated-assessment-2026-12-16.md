# Consolidated Security Acceptance Assessment — Batches 1–13

Date: 2026-12-16
Repository: jobpamodou768/torro-bah-vdc-app
PR: #186
Branch: finance/runtime-verification-mainline
Latest security-remediation review: 2026-12-16; PR head before this documentation update: 3ece3930bda2edda64f0e241e7bc924a6e9f3392

## Executive decision

**NOT ACCEPTED FOR PRODUCTION. Keep PR #186 draft and unmerged.**

The finance transaction workflow has strong disposable PostgreSQL runtime evidence, and catalog review shows meaningful VDC-scoped RLS and private Storage configuration. However, key release gates remain open: public QR privacy exposure in Preview, officer-report migration not yet applied to Preview, account/session revocation, hosted Auth/JWT/PostgREST/Storage acceptance, independent review, and disabled leaked-password protection. Research respondent collection/synchronisation/publication is not operationally accepted.

This is a security acceptance assessment, not a claim that every finding is an exploitable vulnerability. Catalog evidence, isolated PostgreSQL tests and hosted authenticated runtime tests are distinguished below.

## Severity-ranked findings

### Critical / High — release blockers

| ID | Finding | Evidence type | Required action |
|---|---|---|---|
| H-01 | Public QR verifier in Preview still exposes member name and membership number to anon/authenticated callers. User-approved response is limited to card serial, VDC name, validity status and issue date. | Live Preview function/grant inspection; Supabase security advisor warning. PR migration and public-QR regression workflow #49756913173 passed, but Preview was not changed. | Apply the already prepared privacy-reducing migration only after explicit authorisation; verify hosted RPC response and UI. Until then, public QR privacy is not accepted. |
| H-02 | Preview still has the original officer-report table-wide UPDATE risk. A remediation migration now exists on the PR branch: six-column author UPDATE grants, protected INSERT/UPDATE/DELETE trigger, workflow-only state changes, and an updated UI editor. | Live Preview policy/grant/trigger inspection confirms the original issue. PR branch disposable PostgreSQL 17 regression #49756905485 passed the structural, mutation, workflow-stub, deletion and UI contract checks. Migration is not applied to Preview; hosted Auth/JWT/PostgREST tests remain open. | Verify full-schema compatibility, independently review the trigger trust boundary and actual RPC/UI paths, then obtain explicit authorisation before Preview deployment and perform hosted role-based tests. |
| H-03 | Hosted Supabase Auth/JWT/PostgREST/RLS/Storage behaviour has not been tested using real authenticated roles and separate VDC identities. | Explicit test gap; disposable PostgreSQL tests are not hosted acceptance. | Complete synthetic hosted acceptance on an authorised no-cost isolated environment, or keep release blocked. Do not use live member/finance/research data. |
| H-04 | Account suspension/deactivation/session revocation lifecycle is incomplete or unproven. Preview exposes status values, but no public suspension/deactivation RPC or user_accounts trigger was found. Existing JWT, refresh token and signed-URL behaviour after revocation is untested. | Live Preview catalog inspection; hosted token tests absent. | Define separate account, membership, role, delegation and device lifecycle transitions; implement auditable authorised operations and test existing sessions, refresh, re-login and signed URLs. |
| H-05 | Leaked-password protection is disabled in Preview. | Current Supabase security advisor finding. | Enable leaked-password protection through the approved Auth configuration workflow and verify it. No setting was changed in this audit. |

### Medium — hardening and acceptance gaps

| ID | Finding | Evidence type | Required action |
|---|---|---|---|
| M-01 | Document object-path category and metadata category are not constrained to match. Storage INSERT authorises using path category; later SELECT authorises using metadata category. | Live Preview Storage policy and table constraint inspection. No exploit tested. | Enforce canonical VDC/category/uploader path and metadata agreement; validate related payment/transaction VDC IDs and actual file bytes. |
| M-02 | Member-photo Storage policies are VDC-scoped but do not themselves bind object paths to a canonical member record. | Live Preview Storage policy inspection. | Enforce canonical VDC/member/object paths and member-to-VDC relationship in a server-side layer; test cross-VDC overwrite and guessed paths. |
| M-03 | Finance creator and receipt actor/recipient RLS branches may preserve personal row visibility after account suspension/deactivation or membership loss. | Live Preview policy-expression inspection; hosted JWT test absent. | Approve explicit personal-history retention policy or require active account/current membership for these branches; test before/after revocation. |
| M-04 | Some research device-owner/delegate and personal application-history branches retain identity-scoped read access without independently checking current account/delegation status. | Live Preview policy-expression inspection. | Define limited historical metadata retention separately from operational device, collection, sync and authority capability; test revocation. |
| M-05 | Account status history and session revocation do not have a demonstrated complete controlled lifecycle path. | Catalog inspection. | Add/verify append-only status transition audit and atomic, concurrency-safe lifecycle workflow. |
| M-06 | Storage MIME allowlists and size limits do not prove actual file content matches the declared type. | Bucket configuration and metadata constraint inspection. | Validate file signatures, safe image decoding, dimensions and content scanning server-side. |

### Research collection and publication — separate release gate

- Current device/key governance tables are not a deployed respondent-response collection and synchronisation system.
- Current sync challenge/batch tables hold challenge/receipt metadata, not respondent answers.
- No current-schema respondent-response persistence or deployed response-sync gateway was identified in the inspected Preview schema.
- No current member has `collect_research` or `manage_research_devices` role assignments.
- Study approval, instrument approval, fieldwork authorisation, enumerator assignment, device approval and participant consent are distinct controls.
- Quality receipts state `not_verified` and `publicationEligible=false`; source evidence review states `reviewed_not_authenticated`, `respondentProvenanceStatus=not_verified` and `publicationEligible=false`.
- A final Chairperson endorsement of an exact immutable publication/report digest has not been demonstrated.

**Decision:** Do not authorise real-data fieldwork, offline respondent collection, response synchronisation or public research publication until the full encrypted data path, consent/withdrawal, replay/idempotency, retention, provenance, disclosure suppression, independent review and Chairperson endorsement are tested.

## Positive evidence

1. Finance lifecycle, separation of duties, Assistant Treasurer fallback, delegation limits, rejection reasons, failure atomicity, immutable ledger, duplicate posting prevention and two-session posting concurrency passed disposable PostgreSQL 17 runtime workflow #49658955432.
2. Finance disposable runtime tests confirmed same-VDC Auditor visibility and cross-VDC read isolation for the tested synthetic schema/workflow.
3. Storage buckets `vdc-documents` and `vdc-member-photos` are private with configured size and MIME allowlists.
4. Document object reads require matching metadata path and VDC folder; metadata path must begin with its VDC UUID.
5. Document and photo policies use VDC-scoped permission helpers; no public bucket policy was found.
6. Account table grants do not permit authenticated direct INSERT/UPDATE/DELETE.
7. The targeted SECURITY DEFINER scan found function-level pinned empty search_path across inspected functions and no grant to PostgreSQL PUBLIC in the earlier scan. The Supabase advisor currently reports one anon-executable SECURITY DEFINER function (the QR verifier) and 74 authenticated-executable SECURITY DEFINER functions. The latter are not automatically vulnerabilities: many are intended RPCs with permission checks. Review individually; do not blanket-revoke EXECUTE or change all to INVOKER.
8. No live account, finance, research, storage object, permission or schema changes were made during this audit.

## Evidence classification

- **Live Preview catalog evidence:** table grants, RLS policy expressions, constraints, triggers, function definitions/privileges, Storage bucket settings and Supabase advisor findings.
- **Disposable PostgreSQL runtime evidence:** finance synthetic lifecycle/posting/concurrency workflow and other isolated synthetic suites described in earlier batch reports.
- **Not yet proven:** actual authenticated hosted PostgREST/JWT/RLS/Storage access, session and refresh-token invalidation, signed-URL revocation, file content validation, QR response after migration in Preview, and officer-report protection on the complete Preview schema after migration.
- **Not performed:** live data mutation, migration application, production deployment, account/role/permission changes, real respondent fieldwork or independent external review.

## Consolidated next actions

1. Obtain explicit authorisation before any Preview security configuration or migration change; prioritise QR privacy remediation and leaked-password protection.
2. Independently review the officer-report migration and then, only after explicit authorisation, apply it to Preview and test the actual Supabase RPC/PostgREST/UI flows.
3. Define central platform authority for account suspension/deactivation, then implement the audited Auth/session lifecycle workflow; the twelve identity-read policies now have a passing disposable regression, but hosted JWT/session behaviour remains untested.
4. Resolve document category/path and member-photo canonical path hardening.
5. Prepare synthetic hosted acceptance covering two VDCs, multiple roles, Storage objects, deactivation and JWT/session behaviour. No paid branch or resource may be created without explicit cost approval.
6. Obtain independent review of migrations, SECURITY DEFINER functions, RLS, Storage and the final hosted acceptance evidence.
7. Update PR description and checks only after each gate has actual evidence.

## PR status at time of this report

PR #186 remains open, draft and unmerged. Latest checked head was f55d05a7d708c8db046f61f88f92175bdc7ca8eb; PR metadata reported `mergeable=true`. The code-bearing commit 5136026847ba95672bb3b82d7b0c56f8139c8671 passed Finance security regression workflow #49756905485, including the officer-report job. Public membership-card privacy regression #49756913173 and migration version guard #49756913263 also passed; other PR checks were still in progress at the last check. Keep it draft and do not merge.


## Batch 14 — account lifecycle identity-read remediation (2026-12-16)

A new PR-branch migration, `20261216130000_require_active_vdc_membership_for_identity_reads.sql`, tightens twelve finance/research identity-based SELECT policies. Creator, actor, recipient, device-owner and delegated-to branches now require the caller's active account and approved membership in the exact VDC through the existing `private.is_approved_vdc_member(vdc_id)` helper. Existing VDC permission branches remain intact.

Disposable PostgreSQL 17 fixture and structural acceptance test were added. GitHub Actions run **#49758074454** passed all six jobs:
- account lifecycle identity-read policy regression;
- officer-report protection;
- finance member identity binding;
- legacy approval separation;
- financial debt write guard;
- Assistant Treasurer posting fallback.

**Evidence boundary:** the new test proves the migration applies and the twelve policy expressions include the active approved VDC membership guard in a synthetic PostgreSQL fixture. It does not test actual hosted JWT/PostgREST behaviour or revoke Supabase Auth sessions. The migration has not been applied to Preview.

The lifecycle contract is recorded in `tests/account-membership-role-session-lifecycle-contract.md`. It separates global account suspension/deactivation from VDC membership, officer role, delegation, device and enumerator assignment revocation. It adopts immediate denial of operational data access after account suspension/deactivation; any future personal archive must be a separate, limited appeal/archive path, not an accidental RLS exception.

**Still unresolved:** who has central authority to suspend/deactivate a platform account across all VDCs. No global account lifecycle RPC was added because VDC-scoped officers must not receive platform-wide authority by assumption. Auth ban/refresh-token handling and signed URL expiry/revocation also remain untested.


## Batch 15 — Auth session revocation and personal-history access (2026-12-16)

Current Supabase Auth documentation confirms that access JWTs are short-lived and refresh tokens maintain sessions; a session is identified by the JWT `session_id` claim. Supabase documents checking the session ID against `auth.sessions` for stronger post-sign-out checks. Admin `updateUserById` supports `ban_duration`; global sign-out revokes refresh-token sessions, but an already-issued JWT cannot ordinarily be cryptographically revoked before expiry. RLS and sensitive RPC account-status checks therefore remain the immediate database-access barrier.

The connected Preview has one active Edge Function, `research-device-enrolment-gateway`, with JWT verification enabled. Its current source demonstrates separate user-scoped and service-role clients and verifies active account, approved VDC membership, assignment, fieldwork authorisation, study and instrument before privileged research operations. It is not an account-administration endpoint and has not been modified.

A broader identity-policy scan found additional own-row SELECT branches:
- `user_accounts`: own account status and status reason;
- `membership_applications`: applicant/submitter access, including contact and residence fields;
- `vdc_officer_position_applications`: applicant access, including motivation, experience, qualifications and reviewer notes;
- `vdc_officer_termination_requests`: requester access to request and decision reasons;
- `vdc_officer_vacancy_notifications`: recipient access to notification title/message.

These are narrower than general VDC access but may continue exposing full personal case information to a suspended/deactivated user whose JWT remains valid. Recommended resolution is to require active account and applicable VDC context for ordinary case SELECT, then provide a separate minimal, audited appeal/status endpoint. Do not remove all transparency without an appeal route; do not leave full-row identity exceptions as an accidental archive.

A detailed design and test matrix is recorded in `tests/security-audit-batch-15-auth-session-revocation-personal-history.md`.

No Auth ban, session revocation, account update, Edge Function deployment or live data change was performed. The platform-level authority model remains a proposal; no account-admin function should be implemented until authority is approved. Hosted JWT/refresh/PostgREST/Storage/signed-URL acceptance remains outstanding.


## Batch 16 — personal VDC history read-policy tightening (2026-12-16)

A PR-branch-only migration `20261216160000_require_active_access_for_personal_vdc_history.sql` tightens four personal-history SELECT policies:
- membership application: applicant's own application requires an active platform account; pending membership applicants are deliberately not required to already have approved membership;
- officer-position application: applicant self-read requires active account and approved membership in the exact VDC;
- officer termination request: requester self-read requires active account and approved membership in the exact VDC;
- vacancy notification: recipient self-read requires active account and approved membership in the exact VDC.

Separate submitters and VDC staff rely on existing VDC permission branches rather than identity-only self access. The change preserves existing VDC manager/approver access paths.

Disposable PostgreSQL 17 fixture, structural assertions and workflow job were added. Workflow #49761919254 passed all seven jobs, including this personal-history access regression.

Limitations: row-level policy changes do not filter columns. The officer-position applicant row still contains `review_notes`; membership and termination records expose decision reasons. A minimal appeal/status endpoint is not yet implemented. The own-row `user_accounts` status view is retained intentionally, but its column exposure should be revisited if sensitive columns are added.

No Preview migration or live account/data change was made. Hosted JWT/PostgREST/Storage acceptance and independent review remain release blockers.


## Batch 17 — officer application reviewer-note isolation (2026-12-16)

The applicant self-read branch on `vdc_officer_position_applications` exposed the full row, including `review_notes`. Since RLS is row-based, this required removing applicant self-read from the base table rather than trying to hide one column with a policy.

PR-branch migration `20261216180000_isolate_officer_application_reviewer_notes.sql`:
- limits base-table SELECT to existing VDC `manage_members` / `approve_members` permission branches;
- adds authenticated-only `get_my_vdc_officer_application_status()`, returning an allowlist of own application ID, vacancy ID, status, submission/review timestamps and position title;
- requires active account and approved membership in the exact VDC;
- grants RPC execute only to authenticated, not PUBLIC/anon.

The Officer Opportunities UI now queries the full application table only for managers/reviewers; ordinary applicants use the limited RPC. Applicant-facing status and duplicate-application detection are retained without retrieving internal reviewer notes.

A disposable PostgreSQL 17 test and workflow job were added to prove base-table denial, limited own-status access, no reviewer_notes in RPC output, and denial after synthetic account suspension. GitHub Actions workflow #49762584864 completed successfully. All eight jobs passed: officer-application-status-privacy, officer-report-protection, assistant-treasurer-posting-fallback, financial-debt-write-guard, personal-vdc-history-access, account-lifecycle-identity-reads, member-identity-binding and legacy-approval-separation.

This endpoint is not a general account-suspension appeal channel: suspended accounts cannot call it. The separate account appeal/status route remains open. No Preview deployment or live account/data change occurred.


## Batch 18 — suspension appeal channel design and personal decision-reason review (2026-12-16)

A design-only contract was added at `docs/account-suspension-appeal-channel-design-contract.md`. It specifies a narrow, separate appeal intake route for suspended/deactivated accounts. Ordinary PostgREST and Storage access remain denied; the appeal route must use proof of account control, one-time challenge, rate limits, replay protection, audit and retention. Its response is allowlisted and cannot expose VDC records, reviewer identities, internal notes or unrelated history. An appeal does not automatically lift a security hold.

No implementation or authority grant was made. The contract explicitly leaves implementation blocked until the platform-wide account authority model is approved. Software ownership does not confer access to VDC-owned data or authority to decide appeals.

The remaining personal-case columns were reviewed against their user-facing purpose:
- Membership applicants retain their own application and the written decision/rejection reason while their platform account is active. This supports the established requirement for a written reason and does not grant third-party submitter access under the Batch 16 policy.
- An officer-termination requester retains their own request and decision reason only while they remain an active approved member of that exact VDC. This supports transparent notice of the decision; VDC-authorised managers/approvers retain their scoped review access.
- Vacancy notifications are recipient-specific and contain the notification title/message; no reviewer-note field was identified.
- Own `user_accounts` status and status reason remain an intentional narrow account-status view. The separate appeal route is still required for users who cannot use ordinary account access.

These are deliberate user-facing decision disclosures, not internal reviewer-note disclosure. No further column-isolation migration was justified by this review. Hosted JWT/PostgREST behaviour remains untested, so the policies are not yet hosted-accepted.

No Preview migration, Auth/session action, permission change, account update, deployment or live record mutation was performed.


## Batch 19 — VDC Storage object-to-record binding (2026-12-16)

Read-only Preview inspection found two path-integrity gaps:
- `vdc_documents` required the object path to start with its VDC ID but did not enforce that the path category and uploader segments match `document_category` and `uploaded_by`.
- Member-photo Storage policies checked VDC permissions and path prefix but did not bind the member UUID segment to a real member in that VDC or restrict reads to the photo currently linked in `members.photo_path`.

The current UI already creates canonical paths for both object types. Aggregate checks found the existing sampled metadata paths aligned with those conventions (one document row and three linked member-photo rows). No object contents were downloaded.

PR-branch migration `20261216190000_bind_storage_objects_to_vdc_records.sql` adds a validated four-segment document path constraint and replaces member-photo Storage policies:
- insert/update/delete require a real member whose ID and VDC match the object path and retain `manage_members`;
- select requires the exact path to be linked from that member's `photo_path`, matching VDC/member identity, and `view_members`.

Disposable PostgreSQL 17 fixture, acceptance test and workflow job were added. Finance security workflow #49763983989 was queued at the last check with nine jobs, including `storage-record-binding`; Batch 19 is **implemented but not yet CI-certified**.

Evidence boundary: this does not prove hosted Supabase Storage/PostgREST behavior, signed-URL expiry, object-byte MIME validation or full production compatibility. No Preview migration, object mutation, permission change or deployment was performed.


## Batch 19 verification update

The first Batch 19 CI attempt exposed a test-fixture privilege omission: the synthetic `authenticated` role lacked `USAGE` on the fixture's `storage` schema. The production migration was not the source of that failure. The fixture was corrected, and workflow #49764518727 passed all nine jobs, including `storage-record-binding`. Batch 19 is CI-certified in the disposable PostgreSQL 17 environment. Hosted Supabase Storage/PostgREST acceptance remains outstanding.

## Batch 20 — Canonical document upload path enforcement (2026-12-16)

Read-only policy review found that the document Storage INSERT policy accepted three or more folder segments, whereas the metadata record path convention is exactly four segments: VDC ID, document category, uploader UUID, filename. The metadata CHECK added in Batch 19 prevented mismatched metadata registration, but a permitted user could still create an unregistered orphan object under a non-canonical path.

PR-branch migration `20261216200000_enforce_canonical_document_storage_upload_paths.sql` now requires:
- exactly three folder segments and one filename;
- a category present in the existing `vdc_documents` category constraint;
- uploader segment equal to `auth.uid()`;
- non-empty/non-dot filename;
- the same VDC-scoped document/finance permission split as the existing policy.

The unregistered-object delete policy is also restricted to canonical paths and the authenticated uploader; it still cannot delete a registered metadata-linked object. The existing document SELECT policy continues to require a matching metadata row, matching VDC folder, and the relevant document/finance/member access condition.

Disposable acceptance tests cover valid canonical uploads, wrong uploader, unknown category and extra path segment. The expanded workflow is pending CI at the time of this update.

No Preview migration or object mutation was performed. Private bucket settings remain unchanged: documents 15 MiB with the configured document MIME allowlist; member photos 5 MiB with JPEG/PNG/WebP. These MIME allowlists and size caps do not prove the bytes of an uploaded file match its claimed MIME type; server-side content inspection remains a separate future control.


## Batch 21 — Signed URL lifetime reduction (2026-12-16)

Current `preview/app-v80.js` inspection found one member-photo view path issuing a signed URL for 3,600 seconds, while other member-photo and document paths used 300–600 seconds. Because a signed URL can remain usable until expiry even after ordinary account access is suspended, the 3,600-second path was reduced to 300 seconds on the PR branch. The Preview script cache version was advanced from `v=132` to `v=133`.

A static regression script `tests/storage-signed-url-ttl-check.sh` was added and included in the Storage security workflow. Current source inspection confirms signed URL TTLs are 300, 600, 600, 300 and 300 seconds; maximum 600 seconds. Workflow #49765223093 is queued at the time of this update and will verify the expanded storage suite and TTL check.

This shortens exposure but does not revoke an already-issued signed URL before its expiry. Hosted expiry/revocation behavior and device/browser cache behavior remain separate acceptance items. No Preview deployment occurred.


### Batch 19 refinement awaiting revalidation

A further role-matrix review found that directly querying `public.members` inside Storage RLS policies could unintentionally make `manage_members` depend on the separate `view_members` SELECT policy. The PR migration now uses a narrow `private.member_photo_object_allowed` SECURITY DEFINER helper with empty `search_path`, explicit authenticated-only EXECUTE, permission checks, exact member/VDC matching and optional current-photo-link matching. It parses path UUID text inside a guarded exception block so malformed legacy object names return false rather than aborting a Storage listing query.

The disposable fixture now simulates a manager with `manage_members` but without `view_members`, and includes a malformed legacy path. The latest expanded workflow #49765897639 is queued; this refinement is not yet CI-certified.


## Final CI verification for Batches 19–21

Finance security regression workflow **#49768406590** completed successfully on commit `e28de8618274aafb1836450a007742f068c0a3e5`:
- **9 of 9 jobs passed.**
- The Storage job passed both VDC object-to-record binding acceptance tests and the short signed-URL lifetime check.
- Personal VDC history, officer application privacy, account lifecycle identity reads, Assistant Treasurer fallback, officer-report protection, legacy approval separation, member identity binding and financial debt write guard all passed.

This passing run includes the corrected disposable fixture and migration helper replacement logic. Batches 19–21 are CI-certified in the isolated regression environment.

Evidence boundary: disposable PostgreSQL tests and static source checks do not prove hosted Supabase Storage/PostgREST behaviour, object-byte MIME validation, hosted signed-URL expiry/revocation, or full production compatibility. No Preview migration, object mutation, permission change or deployment was performed. PR #186 remains unmerged.
