# Research & Statistics — Preview acceptance status (15 December 2026)

**Scope:** supported in-progress Torro Bah VDC Management System, Preview/security work only. This status does not cover the separate interim Torro Bah Records App.

**Status:** foundations substantially implemented; module is not release-complete. Real fieldwork, respondent-response capture, offline sync acceptance and publication remain disabled.

## 1. Implemented foundations

- VDC-scoped Research study registry and approval workflow.
- Versioned questionnaire/instrument builder with independent approval.
- Stable question IDs and stable option IDs.
- Ordered branching rules tied to earlier single-choice questions.
- Question-level privacy classification: protected/encrypted by default; sensitive questions must be optional, declinable and justified; aggregate-only is restricted to low-risk closed-choice questions with written justification.
- Exact instrument ID, version and content-digest binding to fieldwork authorizations and participant consent.
- Separate fieldwork authorization/revocation, enumerator assignment/suspension/revocation, participant consent and consent withdrawal.
- Device enrolment gateway, proof verification, independent device approval/revocation and key-version rotation backend foundations. The gateway now rejects browser origins unless they exactly match `RESEARCH_DEVICE_ENROLMENT_ALLOWED_ORIGIN`; unit and local Auth/PostgREST integration tests pass. The function has not been deployed, and the Devices & recovery UI remains a locked placeholder.
- Indicator definitions, metadata rule sets, validation and calculation-draft foundations.
- Metadata quality checks and governance/audit event foundations.

These are implemented foundations, not proof that the complete end-to-end collection and publication workflows are operational.

## 2. Current Preview record counts

| Area | Current records |
|---|---:|
| Approved Research studies | 1 |
| Research instruments | 0 |
| Fieldwork authorizations | 0 |
| Enumerator assignments | 0 |
| Participant consents | 0 |
| Registered devices | 0 |
| Device sync receipts/batches | 0 |
| Indicator definitions | 0 |
| Indicator versions | 0 |
| Indicator validation runs | 0 |
| Indicator metadata rule sets | 2 |
| Calculation drafts | 0 |

No respondent answers or real fieldwork records exist in this Preview state.

## 3. Research database security audit

Read-only catalog checks on the connected Preview confirmed:

- 31/31 `public.research_*` tables have RLS enabled.
- 23 Research SELECT policies exist; all 23 use the VDC permission engine, with 7 also applying parent-record scope checks.
- No Research table has direct INSERT, UPDATE or DELETE table privileges for `anon` or `authenticated`.
- Research tables without a SELECT policy have no direct authenticated table or column privileges.
- 76 Research-related functions were inventoried; 49 are SECURITY DEFINER.
- All 49 SECURITY DEFINER functions have an empty pinned `search_path`.
- No Research-related function is executable by `anon`; 39 are executable by `authenticated` for their defined workflows.

These are database-catalog checks. They do not replace full role-by-role hosted Auth/JWT/PostgREST acceptance testing.

## 4. Response capture and offline sync — not implemented

The current schema intentionally has no respondent-response or interview tables, no respondent submission RPC and no deployed sync Edge gateway.

`research_device_sync_batches` stores batch metadata, payload digest, saved count, revision and receipt data; it does not store respondent answers. Device registration and key rotation are not themselves a response-ingestion path. The `manage_research_devices` permission exists but has no role assignment. The `collect_research` permission catalogue entry was added to Preview by migration `20261215200339_research_device_enrolment_collect_permission`; it also has no role assignment. The gateway checks this permission, so collection remains fail-closed and no role can currently collect research. Do not add role mappings by assumption; the VDC must approve the collection permission and the officers authorised to approve/revoke devices first.

The old offline-sync prototype in draft PR #36 uses legacy questionnaire and assignment tables that do not match the current `research_instruments`, `research_fieldwork_authorizations`, `research_enumerator_assignments` and `research_participant_consents` model. **Do not merge that prototype wholesale or treat its isolated tests as current-schema acceptance.**

Before any response schema or sync gateway is enabled, the implementation must:
1. Bind each response to the exact VDC, approved study, immutable instrument version/digest, active assignment, current fieldwork authorization, consent record and approved device.
2. Validate each answer against the approved question schema and stable option identifiers.
3. Encrypt protected/sensitive response data; keep respondent references pseudonymous and out of audit logs.
4. Re-check consent, fieldwork, assignment, instrument, device and permissions at acceptance time, with revocation/withdrawal races serialized.
5. Provide atomic batch acceptance, idempotent retries, replay protection, immutable receipts and safe correction/withdrawal handling.
6. Prove cryptographic verification in a trusted Edge gateway; never trust a browser-supplied signature-valid flag.
7. Resolve the untrusted browser/PWA clock problem. A client timestamp or browser signature alone does not prove when an offline response was collected. Until a trusted collection-time mechanism is independently validated, post-expiry offline acceptance must remain disabled.
8. Complete Android device assurance, recovery, key rotation, retention and independent privacy/security testing.

No respondent-response storage, collection endpoint or live fieldwork is authorized by this status record.

## 5. Statistics, reporting and publication — not release-complete

The indicator and calculation foundations exist, but there are currently no indicator definitions, versions, validation runs or calculation drafts in Preview.

The publication design is documented, but the following report-specific capabilities are not implemented:
- reproducible respondent-data statistics engine;
- complete data-quality and transformation provenance for results;
- small-cell and complementary disclosure suppression across exports and releases;
- independent technical/disclosure report review;
- Chairperson endorsement of the exact immutable report version and digest;
- controlled audience release, correction, withdrawal and publication history; and
- integration of only released, endorsed aggregate outputs into the VDC development record.

The Statistics & Reports area must remain a locked explanatory view until these controls are implemented and accepted. It must not display invented figures or imply that an empty dataset means zero community activity.

## 6. Shared security correction completed on Preview/security branch

A direct membership-status update path was found that could let a single member manager bypass the separate Secretary General and Chairperson membership-application verification workflow.

The Preview/security branch now contains migration `20261215092236_revoke_direct_member_status_writes.sql`. It was applied to the Preview database and verified:
- authenticated direct updates to member status, decision-reason fields and `updated_at` are denied;
- profile and photograph editing privileges remain available;
- trusted database-owned membership provisioning remains enabled;
- 8 member records, 5 user accounts, 3 account-history records and 4 membership-verification records remain intact.

The migration filename was reconciled to the exact Preview version `20261215092236`. A further reconciliation matched all 14 Preview migrations dated 2026-12-15 to unique repository filename versions; the 12 mismatched filenames were corrected without changing SQL contents. PostgreSQL 17 regression, migration-version guard and Research trigger-function privilege workflows passed. PRs #182, #183 and #184 were merged into `security/lock-member-role-assignment-writes` only. No `main` or production changes were made.

## 7. Storage and file integrity checks

- `vdc-documents` and `vdc-member-photos` are private buckets.
- The one registered document has a matching VDC/category/uploader path and storage owner; no unregistered document object was found.
- All 3 linked member photographs match their member/VDC path and storage objects; no unlinked photo object was found.
- Five of the eight member records do not yet have a photograph; this remains a member-record completeness task, not a storage-path integrity failure.

## 8. Schema export limitation

Schema-export workflow run #12 completed successfully after the Preview security migrations. Its application-schema artifact contains 79 tables, 100 policies and 162 functions with ACLs; the full schema-only artifact contains 120 tables, 107 policies and 211 functions. Compared with run #11, the application-schema diff shows the new officer-termination request table and RPCs, the appointment-to-role-assignment link, removal of direct role-assignment INSERT/UPDATE policies, updated membership/finance/document/report security definitions, and default-privilege changes. The run #12 artifact is the current Preview baseline; subsequent changes to the security branch were filename/documentation-only and did not change the database.

## 9. Release gates still open

1. Complete current-schema response capture and trusted sync architecture, with disposable PostgreSQL and real Edge cryptographic tests.
2. Complete hosted role-by-role Auth/JWT/PostgREST tests across the Research permission matrix.
3. Complete Android device/key assurance and recovery drills.
4. Complete retention, consent withdrawal, correction and privacy/ethical review.
5. Complete statistical calculation, disclosure review and report-specific Chairperson endorsement/release.
6. Complete fresh Preview schema export/reconciliation and final acceptance testing.
7. Obtain the required formal VDC approvals and a separate release decision before any live fieldwork or publication.

**No real-data fieldwork, respondent collection, public release or publication is enabled.**

## 10. Local gateway and offline-cryptography regression — 15 December 2026

GitHub Actions workflow run #27 (49636269664) completed successfully on commit 2603b4007a11bb10682aec3b6892d9b0662a5e74. The isolated local Supabase Auth/PostgREST environment started, installed the synthetic enrolment schema, ran the tests and shut down successfully.

- 7 gateway/cryptography unit tests passed.
- 1 local Auth/PostgREST integration test passed.
- Total: 8 passed, 0 failed.
- Added offline queue checks cover AES-256-GCM round-trip, context substitution rejection, ciphertext tampering rejection, and matching non-extractable keys derived by two devices using P-256 ECDH/HKDF.

This verifies the tested cryptographic helper behaviours in the local test runtime only. It does not validate durable browser key storage, hardware-backed Android assurance, a production response schema, signed batch acceptance, trusted offline collection time, hosted role behaviour, or full sync conflict/replay semantics. Those remain release gates.

Run #28 (49636662861), commit 3d21f2007f798339563cc29d637b8e3715856a48, also completed successfully. It ran 8 gateway/cryptography unit tests and 1 local Auth/PostgREST integration test: 9 passed, 0 failed. The additional test verifies that independently derived queue keys work for the matching VDC/key version but fail closed for a different VDC or key version. The local Supabase stack started, installed the synthetic schema, exercised tests and shut down successfully.


## 11. Preview device/sync persistence privilege verification — 15 December 2026

Read-only catalog verification against the Preview project confirmed RLS is enabled on all five device/sync persistence tables. `authenticated` has SELECT only on device registrations, device events and accepted batch receipts; it has no INSERT, UPDATE or DELETE on any of the five tables. The two challenge tables expose no direct authenticated table privileges. `anon` has no SELECT privilege on any of the five tables. The sync batch table contains metadata, a payload digest, saved count, revision and receipt JSON; it is not a respondent-answer store.

This confirms the current direct-table privilege boundary, not the complete RLS behaviour under every hosted user JWT. Role-by-role hosted tests and trusted gateway-mediated writes remain open. No Preview data was changed during these checks.


## 12. Authenticated-role device registry RLS runtime tests — 15 December 2026

GitHub Actions workflow run #49637928045 completed successfully on commit `609173492006e9034b8ec30dc367493e7ce1b095` (job `postgres-runtime`; 53 steps completed, no failed steps). The disposable PostgreSQL workflow exercised the actual `authenticated` database role and passed the device registry RLS, grants and least-privilege role-assignment test, in addition to the existing Research relational safeguards and device gateway checks.

The synthetic role matrix deliberately separates:
- device owner: sees their own device registration, device events and accepted sync receipt;
- Secretary General: retains enumerator-assignment authority but cannot approve device registration or key rotation and cannot view another user's device/receipt solely by virtue of that office;
- dedicated device manager: receives device-management authority and can access the VDC-scoped device records/events/receipt;
- Auditor: receives VDC-scoped audit visibility; and
- a user belonging to another VDC: cannot see the first VDC's device history or receipt.

The dedicated device-manager identity is a test fixture, not a production role grant. The test does not assign `manage_research_devices` or `collect_research` to any real Preview role and does not approve devices or collect respondent data. The test receipt contains metadata only, not respondent answers.

The same run also passed 8 gateway/cryptography unit tests (8 passed, 0 failed), including signature verification, tamper rejection, permission re-checks, exact-origin CORS, queue encryption context binding and VDC/key-version key isolation. Gateway type-check, Research RPC EXECUTE-grant checks and both schema inventory checks also completed successfully.

This is automated disposable-database evidence for the tested role and policy paths; it is not a substitute for hosted Preview Auth/JWT/PostgREST acceptance, Android device assurance, a production response-ingestion path, or independent privacy/security review. No Preview or production deployment occurred. No real-data fieldwork, respondent collection or publication is enabled.

## 13. Platform-wide VDC governance principle — confirmed 15 December 2026

NEXUS is to be developed as a multi-VDC platform, not a Torro Bah-only system. Platform development, synthetic-data testing, security testing, documentation and workflow implementation may continue without waiting for an individual VDC's governance approval. Activation and use of controlled capabilities remain separately gated for each VDC.

Each VDC must independently record and verify its authorised governance decisions for research-device management, study/fieldwork authorisation and respondent collection. Approval by one VDC does not grant authority over another VDC, and platform ownership or system-administrator status does not substitute for VDC approval. The application must enforce the recorded VDC-specific scope, authorised officers, approval evidence, effective dates and audit history. Until the relevant approvals and technical release gates are satisfied, live device activation and respondent collection remain fail-closed.


## 14. Identity, membership and governance permission review — 15 December 2026

Read-only inspection of the connected Preview confirmed RLS is enabled on the membership, member-role-assignment, membership-verification, membership-audit, officer-appointment and VDC-group-membership tables reviewed.

Verified controls in the inspected database definitions:
- `member_role_assignments` exposes authenticated SELECT only, scoped by `view_members`; no authenticated direct INSERT, UPDATE or DELETE grant was found.
- `record_membership_verification` is a SECURITY DEFINER function with an empty pinned `search_path`. It requires the actor to hold the Secretary General or Chairperson VDC role and `approve_members`, rejects self-verification, requires a written rejection reason, prevents one account holding both verification roles for the same decision, and only finalises an approval after separate Secretary General and Chairperson approvals from different user accounts.
- `approve_user_account` is a SECURITY DEFINER function with an empty pinned `search_path`; it rejects self-approval and requires an active approved member with `approve_accounts` in the same VDC as the pending applicant.
- Officer appointment decisions are routed through a SECURITY DEFINER function with an empty pinned `search_path`; it checks the VDC `approve_members` permission, rejects approval by the proposer or appointed candidate, requires a written rejection reason, validates the candidate and role/position, and creates a linked role assignment only after approval.
- Officer appointment termination is handled through separate request and decision functions; the decision function requires a different actor from the requester and prevents the appointed officer deciding their own termination.
- The inspected role catalogue assigns `approve_members` and `approve_accounts` to Secretary General and Chairperson; `manage_members` and `manage_groups` are assigned to Secretary General. Member visibility is separately assigned to the roles shown in the permission catalogue.

Two items remain for follow-up rather than being changed by assumption:
1. Authenticated has table-level INSERT on `membership_verifications` and UPDATE on `membership_applications`, but the inspected RLS policy list contains no corresponding INSERT/UPDATE policies. RLS therefore blocks those direct paths in the current policy set; the grants are redundant and should be considered for removal as defence-in-depth after checking application call paths and regression coverage.
2. The officer-appointment decision function permits an authorised `approve_members` officer to decide an appointment in one decision, whereas membership approval explicitly requires separate Secretary General and Chairperson approvals. Whether officer appointments require the same two-officer separation is a VDC governance rule that must be confirmed before changing the workflow.

This was a read-only Preview review. No data, grants, policies or functions were changed. Full hosted role-by-role execution tests remain necessary; function-definition and catalog review alone do not prove all runtime paths.


## 15. Finance & accountability security review — 15 December 2026

Read-only review of the connected Preview schema, RLS policies, role-permission catalogue and critical workflow function definitions completed. All reviewed finance tables have RLS enabled. Authenticated direct table grants are limited to the intended workflow surfaces: payment-request and draft transaction creation/update, finance configuration/account maintenance for authorised finance managers, approval-limit/delegation recording, and SELECT-only access to approvals, postings, ledger entries and receipts. No authenticated direct INSERT/UPDATE/DELETE grants were found on financial ledger entries, transaction approvals, transaction postings or transaction action receipts. `anon` has no grants on the reviewed finance tables.

The current role catalogue matches the intended separation:
- Treasurer: `manage_finances` and `create_payment_requests`.
- Secretary General: `verify_payments`.
- Chairperson: `approve_payments` and `reject_payments`.
- Assistant Treasurer: `post_financial_transactions` and `view_finances`, not `manage_finances`.
- Auditor: `audit_records` and `view_finances`.

Verified workflow safeguards in the inspected function definitions:
- Financial submission is limited to the transaction creator, draft status and an authorised finance manager; required amount/date/description, enabled currency and same-VDC active source/destination accounts are checked.
- Verification requires `verify_payments`, rejects the transaction creator and prevents a second verification decision.
- Approval/rejection is a separate decision path with the relevant approval/rejection permission and separation checks; decisions are recorded in approval history and status transitions are controlled through SECURITY DEFINER workflow functions.
- Posting is a separate SECURITY DEFINER workflow. It requires approved status, an existing verification and approval by recorded officers, disqualifies the creator/verifier/approver, checks active same-VDC accounts and enabled currency, creates immutable ledger entries and a posting record, and marks the transaction posted. Duplicate posting is rejected.
- The Assistant Treasurer posting exception is restricted: it applies only when the caller has the active Assistant Treasurer role and posting permission, and no eligible active Treasurer remains who is distinct from the transaction creator, verifier and approver. If an eligible Treasurer exists, the Assistant Treasurer cannot post. Other posters require `manage_finances`.
- `has_vdc_financial_permission` is SECURITY DEFINER with an empty pinned `search_path`, and checks the authenticated active account, approved member, active VDC role assignment, active role and permission mapping.
- Financial transaction records cannot be deleted; non-draft transactions cannot be edited except for controlled status/update fields. Ledger entries are protected against modification/deletion. Approval-limit records are immutable and require an authorised Chairperson, positive amount, enabled currency and formal resolution details.
- Critical financial workflow functions are executable by `authenticated`, not `anon` or `PUBLIC`; the reviewed SECURITY DEFINER functions pin an empty `search_path`.

Preview currently contains 1 financial transaction, 1 payment request, 2 transaction approval records, 4 transaction action receipts, 1 approval-limit record, and no transaction posting or ledger-entry records. The existing synthetic transaction has not been posted; no test posting or real financial mutation was performed during this review.

### Finance follow-up items
1. The financial permission helper treats a NULL role-assignment `start_date` as currently effective, whereas the general VDC permission helper requires `start_date <= current_date`. Current Preview role assignments have no NULL start dates, so no present assignment was found to exploit this difference. Confirm the intended NULL-date policy and, if NULL is not a valid effective date, align the helper and add regression tests before changing it.
2. Complete hosted Auth/JWT/PostgREST positive and negative tests for Treasurer, Secretary General, Chairperson, Assistant Treasurer, Auditor and cross-VDC users. Function-definition and catalog review is not a substitute for runtime testing.
3. Exercise the Assistant Treasurer fallback using disposable synthetic identities and transactions, proving both allowed (no eligible Treasurer) and denied (eligible Treasurer exists) cases, plus creator/verifier/approver self-post denial. Do not use the existing Preview transaction for this.
4. Verify delegation expiry, revocation, amount/currency caps and actor separation under runtime tests; no active financial delegation records exist in Preview.
5. Confirm the application UI does not expose draft editing, finance administration, approval, verification or posting controls to roles that lack the corresponding permission.

This was a read-only Preview review. No Preview data, grants, policies or functions were changed. No financial transaction was posted.


## 16. Finance regression workflow preparation — 15 December 2026

A dedicated GitHub Actions workflow, `.github/workflows/finance-security-regression.yml`, has been added on the active security branch (commit `0e8cbf8684c4705e47b35a75ca275ee1d7236977`). It provisions a fresh PostgreSQL 17 service independently for each existing SQL regression test and runs:
- `tests/finance-member-identity-binding-runtime.sql`;
- `tests/legacy-financial-approval-separation-runtime.sql`; and
- `tests/financial-debt-write-guard-runtime.sql`.

Each test gets its own disposable database service so cluster-global roles created by one fixture cannot collide with another. The workflow has a manual `workflow_dispatch` trigger and push path filters for the tests and migrations. The workflow file has been committed, but no run result is available yet; these tests must not be described as passed until GitHub Actions reports a completed successful run.

### Scope limitation — current transaction workflow still needs a dedicated harness

The three existing regression tests cover:
- authenticated account/member identity matching for the financial permission helper;
- the legacy payment-request verification/final-approval separation, approval limits, rejection reasons and RPC-only client insert boundary; and
- draft-only authenticated creation and protection against direct update/delete of financial debt records.

They do **not** exercise the current financial transaction lifecycle end-to-end. In particular, the new workflow does not yet prove the five-role runtime matrix, VDC-isolated transaction visibility, submission/verification/approval/posting separation, immutable ledger posting, Assistant Treasurer fallback, or delegation expiry/revocation/currency/amount limits. The existing full transaction functions and schema are present in the connected Preview database, but their complete source migrations and a matching disposable fixture are not currently wired into this test workflow. The next test expansion must use an independently reconstructed, reviewed synthetic fixture based on the inspected Preview definitions, or restore the exact source migrations into version control before claiming end-to-end coverage.

No Preview or production data, grants, policies or functions were changed for this workflow preparation. No transaction was posted.


### Results — isolated finance regression run #49641337417

GitHub Actions completed all three isolated PostgreSQL 17 jobs successfully:
- `member-identity-binding`: success;
- `legacy-approval-separation`: success;
- `financial-debt-write-guard`: success.

Run URL: https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/49641337417

The tests exercise their actual migration definitions against disposable fixture tables. The legacy approval test verifies separate verification and final approval, request-state sequencing, valid approval limit use, rejection/write-boundary controls; the identity test verifies the account/member identity match and helper execution grants; the debt test verifies authenticated draft-only creation and direct update/delete denial while preserving trusted backend writes.

**Important scope limitation:** these fixtures are focused regression harnesses, not a complete hosted Supabase role/RLS/PostgREST simulation and not an end-to-end test of the newer `financial_transactions` lifecycle. They do not prove all five role behaviours, VDC-scoped read isolation, submission/verification/approval/posting sequence, duplicate posting rejection, ledger immutability, Assistant Treasurer fallback, or transaction-delegation amount/currency/expiry/revocation controls.

### Finance schema clarification

The current Preview schema declares `member_role_assignments.start_date` as NOT NULL. Therefore, the previously noted possibility of a NULL start date is not present in the current schema; the NULL branch in `has_vdc_financial_permission` is redundant under this schema, but it does not create a current NULL-date bypass. No change is warranted solely on that earlier concern.

### Next finance test gate

Before expanding the end-to-end transaction harness, capture the exact current definitions and dependencies for `record_financial_transaction_verification`, `record_financial_transaction_decision`, `post_financial_transaction`, `can_post_financial_transaction`, and `can_use_financial_transaction_delegation`. Build the fixture only from those reviewed definitions and the exact current table constraints/triggers, in disposable PostgreSQL. Keep hosted Preview runtime acceptance separate and read-only until a specifically authorised synthetic test tenant is available.

No Preview or production writes were performed for the regression run or schema clarification. No transaction was posted.


### Assistant Treasurer posting fallback test added — 15 December 2026

Added `tests/assistant-treasurer-posting-fallback-runtime.sql` and included it as a fourth isolated job in `.github/workflows/finance-security-regression.yml`.

The new synthetic fixture uses the current reviewed `can_post_financial_transaction(uuid)` logic and checks:
- Assistant Treasurer with posting permission can qualify only when no other eligible Treasurer exists;
- fallback is denied when a distinct eligible Treasurer exists;
- creator, verifier and approver cannot post the same transaction;
- only approved, not-yet-posted transactions qualify.

Workflow run #49641855902 was created for the expanded four-job matrix and was still running when this record was updated. Its Assistant Treasurer job has not yet reported a result; do not count the new test as passed until the run completes. This test isolates the posting-eligibility helper; it does not call the posting RPC or create ledger entries, and it is not a full authenticated PostgREST/RLS test.

No Preview or production data was modified.


### Finance workflow runner correction — 15 December 2026

Expanded run #49641855902 completed with three existing tests passing and the Assistant Treasurer job failing before SQL execution. Inspection of its job log identified an environment/setup failure only: `apt-get update` was blocked by a Microsoft package repository HTTP 403, so PostgreSQL client installation never completed. This was not a failed SQL assertion and the Assistant Treasurer SQL test did not run.

Corrected `.github/workflows/finance-security-regression.yml` to use a PostgreSQL 17 job container (which already includes `psql`) and removed the unnecessary package installation step. The corrected four-job workflow is run #49642122066. Its final results are pending; do not count any of its jobs as passed until completion.

The Assistant Treasurer test is a synthetic eligibility-helper regression. It reproduces the currently inspected helper logic and uses a stubbed permission helper for the permission signal. It is not proof of the production function's full permission helper, a complete authenticated-role RLS test, or the transaction-posting RPC/ledger lifecycle. This distinction is retained explicitly to avoid overstating test coverage.


### Corrected four-job finance regression result — 15 December 2026

Corrected workflow run #49642122066 completed successfully. All four isolated PostgreSQL 17 jobs passed:
- `member-identity-binding`;
- `legacy-approval-separation`;
- `financial-debt-write-guard`;
- `assistant-treasurer-posting-fallback`.

Run: https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/49642122066

The Assistant Treasurer synthetic test passed its specified cases: fallback allowed when no distinct eligible Treasurer exists; fallback denied when an eligible Treasurer exists; creator/verifier/approver separation enforced; unapproved and already-posted transaction eligibility denied. The earlier run's setup failure was resolved by using the PostgreSQL job container, and the corrected run executed the SQL test successfully.

**Acceptance boundary:** this completes the four available isolated regression tests only. It does not complete the overall Finance & Accountability security acceptance. Outstanding tests remain for the real transaction verification/decision/posting RPC lifecycle, actual ledger creation and immutability, authenticated PostgREST/JWT/RLS five-role matrix, cross-VDC finance isolation, and delegation amount/currency/expiry/revocation. The Assistant Treasurer test uses a stubbed permission helper and does not replace tests of the production helper/RPC under authenticated roles.

No Preview or production financial data was modified. No real or Preview transaction was posted.


### Transaction lifecycle RPC review and acceptance plan — 15 December 2026

Read-only inspection completed for the current Preview definitions of `submit_financial_transaction`, `record_financial_transaction_verification`, `record_financial_transaction_decision`, `post_financial_transaction`, `can_post_financial_transaction`, and `can_use_financial_transaction_delegation`.

Observed code-level controls include creator-only draft submission; permission and state checks; required rejection comments; creator/verifier/approver separation; one-time decision stages; delegation validation; revalidation of VDC-enabled currencies and active same-VDC accounts; posting row lock; duplicate-posting guard; ledger entry creation; posting record creation; and final status transition. These are definition-level observations, not runtime acceptance evidence.

Added `tests/finance-transaction-lifecycle-acceptance-plan.md` (commit `e01851142c6dc07759e02a8123f600e27738b7b0`) specifying the isolated positive/negative workflow matrix, role separation, VDC isolation, ledger atomicity/immutability, delegation constraints and concurrency tests.

Next implementation work is to build the disposable PostgreSQL lifecycle harness from the current production function definitions and minimal faithful schema fixtures, then run it in CI. The harness must distinguish exact production function bodies from stubbed permission/identity helpers. Hosted PostgREST/JWT acceptance remains a separate gate requiring an explicitly authorised isolated synthetic Preview tenant.

No Preview or production writes, RPC invocations, transaction postings, or ledger mutations were performed during this review.


### Migration-source reconciliation finding

The active branch's `supabase/migrations` directory listing contains no migration filename for the current core transaction lifecycle RPCs or their transaction/posting/ledger schema (the finance-related filenames present cover Secretary General read-only visibility and the three recent finance hardening migrations). The current function definitions are present in Preview, but a corresponding authoritative migration source was not located in the branch migration directory during this pass.

This is a reproducibility and release-integrity gap. Do not create a test harness by copying live function definitions into a new migration or silently treating Preview as the source of truth. Next, reconcile the repository's full schema/migration history against the Preview schema export and identify the authoritative source/commit for these functions and tables. Only then should the lifecycle fixture be built from version-controlled definitions. No schema changes were made.


### Finance migration-source recovery and fresh Preview schema baseline — 15 December 2026

A fresh read-only Preview migration-ledger query now reports 158 entries, from `20261130112921` through `20261215200339`. The current active branch contains 90 SQL migration files. The previous 11-Dec inventory's 96-entry count was stale; it must not be used as the current Preview ledger count.

The current Preview ledger confirms that the original VDC/finance schema was initially created through bulk baseline entries including `preview_create_public_base_tables`, `preview_create_public_functions_batch_1`–`batch_4`, `preview_create_public_functions_split_1`–`split_4`, `preview_create_public_rls_policies`, and `preview_create_public_triggers`. Those original bulk migration SQL bodies were not found in the active branch or in the recovered finance feature branch. Therefore, the original creation source for `financial_transactions`, its lifecycle RPCs, and associated policies/triggers remains unrecovered as a discrete migration source.

A separate historical branch, `feature/finance-review-receipts` at commit `6abc38397b1ebaa517ddd4a41cfbb257e20bcc5a`, contains 19 supporting SQL migration files. All 19 were copied verbatim into `docs/research/recovered-sources/finance-review-receipts-branch-migrations-2026-12-15.md` (archive commit `8d043ad654043407cd7ebcf5518f1c2effbb0c42`). This is a Markdown source archive outside `supabase/migrations`, explicitly marked NOT executable. It preserves finance receipt, multi-currency, delegation/approval currency, transaction submission/posting, account visibility, currency precision and related privilege-hardening source. The branch source is historical evidence only; version/name differences against the hosted ledger still require object-by-object reconciliation. No recovered file was added to the active migration directory or replayed.

The schema export workflow was corrected to use a PostgreSQL 17 job container (no apt package installation) and successfully ran as #49643028929 on commit `bc3bc3cfe0fc3be6c9f65213acf0cd9f2ba24d03`. It produced two schema-only artifacts:
- Full Preview schema: artifact `16926879219`; SHA-256 of uncompressed SQL: `e6371606325fc7dd7f2ddd88176953518dbc7131b1c670121427c3f432e312cd`.
- Application schemas with ACLs: artifact `16928782105`; SHA-256 of uncompressed SQL: `c0064209e6f6f1ff2f8fab8b5aaa14dfc4f677b6f8f70ace51d8997b2e9631a2`.

The full schema export contains 78 public tables, 152 public functions, 107 public policies and 86 public triggers. It includes the exact current definitions of `submit_financial_transaction`, `record_financial_transaction_verification`, `record_financial_transaction_decision`, `post_financial_transaction`, `can_post_financial_transaction`, and `can_use_financial_transaction_delegation`, along with the associated current tables, constraints, indexes and triggers. This is the effective Preview schema at export time, not the original historical migration source and not a data backup.

The schema export workflow's artifact retention was subsequently increased from 7 to 90 days in commit `262ef8d2d6f6efe667f4438ea2669a60668547bc`; the 90-day retention setting applies to future runs and should be verified on the next artifact.

**Reconciliation conclusion:** the earlier statement that no finance source existed in the active branch is refined. Nineteen supporting historical finance/security migrations have now been recovered from the old feature branch. The original base schema and first-generation finance lifecycle function/policy/trigger definitions remain absent as individual migration files. The fresh Preview schema dump is now the exact effective-schema reference for building isolated tests, but it does not authorize migration replay or hosted changes.

No Preview or production DDL/DML was performed. The schema exports were read-only. No financial transaction was created, approved or posted.


### Correction: recovered ledger SQL archive located — 15 December 2026

A further branch-history inspection located the existing archival recovery branch `automation/migration-source-recovery` at commit `074dc0ee819a3c67bf79ee2589f03304c631a168`. This materially refines the preceding source-recovery finding: the initial Preview base-table, function-batch/split, RLS-policy and trigger SQL statements are not absent from all repository history. They were recovered directly from the original Preview migration-ledger statement payloads and preserved on that branch under `docs/recovered-migrations/preview/`. The recovery register reports 79 Preview ledger entries (78 with SQL payloads, one missing) plus 13 Generic entries (all with SQL payloads), for 91 archived SQL snapshots, four with deliberate redactions.

The recovery branch README and `docs/VDC-NEXUS-MIGRATION-RECOVERY-REGISTER.md` explicitly classify these files as archival evidence, not a canonical or replayable migration chain. Thirteen initial schema-capture files normalize identically to corresponding ledger statements; the two constraint entries are not exact matches to the combined draft. The recovered base-table and function batch/split files therefore provide much stronger provenance for the initial schema than the current schema dump alone.

**The one confirmed missing original Preview SQL payload is `20261130123000 multi_currency_foundation`.** A same-version/name historical candidate exists on `feature/finance-review-receipts`, but the ledger row has `statements = NULL`; the candidate is not proven identical and must remain labelled unverified. Four recovered snapshots contain redactions and must not be treated as runnable SQL.

The historical recovery register also documents the 19-file `feature/finance-review-receipts` source branch and compares those candidates with the ledger. Its comparison classifications and follow-up review must be consulted before using any historical feature-branch file. The 19-file Markdown archive added to the active branch is a convenient secondary copy, not a replacement for the ledger-recovered archive or its provenance register.

**Corrected conclusion:** original base-table/function/policy/trigger SQL is recoverable from the archival recovery branch for the original 78 SQL-bearing Preview ledger entries, subject to the stated redactions and source-comparison notes. The current Preview schema export supplies the latest effective state after subsequent changes. The original currency-foundation statement remains the one known missing Preview payload; the other later entries added since the recovery branch snapshot still need their own current-history reconciliation. No recovered SQL has been replayed or moved into the active migration directory.


### Finance Preview schema-contract CI gate — 15 December 2026

Added `tests/finance-preview-schema-contract.sh` and wired it into `.github/workflows/preview-schema-dump.yml`. The check inspects the exact current read-only Preview schema exports and asserts:
- all six transaction lifecycle/eligibility functions exist, are SECURITY DEFINER and pin an empty search_path;
- required creator/verifier/approver separation, transaction-state, delegation scope/currency/date/amount, Assistant Treasurer fallback, posting row lock and duplicate-post guards are present;
- finance transaction, approvals, postings, ledger, delegation and approval-limit tables have RLS enabled;
- posting uniqueness, ledger-leg uniqueness and transaction/ledger immutability triggers exist;
- authenticated has read-only direct access to ledger/posting tables, and PUBLIC execution is revoked for the six workflow functions with no anon execute grant.

The script passed locally against the downloaded 15-Dec Preview exports and passed again in GitHub Actions workflow run #49644344528:
https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/49644344528

The workflow now retains future schema-only artifacts for 90 days. Verified artifacts from this successful run:
- full schema artifact `16927584514`, expires 15 March 2027;
- application schema + ACL artifact `16927519624`, expires 15 March 2027.

This is a static schema-contract gate only. It does not execute the transaction RPCs, create ledger rows, simulate authenticated PostgREST/JWT roles, or prove live workflow behavior. The isolated runtime lifecycle harness remains the next finance acceptance task.


### Finance transaction lifecycle runtime suite — first full local pass — 15 December 2026

Added `tests/finance-runtime-bootstrap.sql`, `tests/finance-preview-schema-restore-smoke.sh`, and `tests/finance-transaction-lifecycle-runtime.sql`. The Preview application-schema export is restored into a disposable PostgreSQL 17 service. Only minimal local `auth.uid()`, `auth.jwt()`, `auth.role()` and `auth.users` stubs are supplied; all six finance lifecycle/eligibility function definitions, table structures, RLS policies, triggers and grants are taken from the current Preview application-schema export. The fixture uses synthetic identities, two synthetic VDCs, a synthetic cashbook, one synthetic approval limit and one synthetic transaction. The entire fixture runs inside a transaction and is rolled back.

Workflow run #49646309036 passed:
https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/49646309036

Verified in this run:
- full current application schema restored successfully into PostgreSQL 17;
- synthetic Treasurer submission succeeds;
- creator self-verification is rejected;
- Secretary General verification succeeds;
- verifier attempting final approval is rejected;
- posting before approval is rejected;
- separate Chairperson approval succeeds under a valid synthetic approval limit;
- creator and approver are ineligible to post;
- Assistant Treasurer fallback is eligible when no distinct eligible Treasurer remains;
- Assistant Treasurer posting succeeds and produces exactly one posting row, one ledger row and the expected lifecycle receipts;
- duplicate posting attempt is rejected by the status-first guard after the transaction is posted;
- authenticated direct ledger insert/update/delete and direct posting insert are denied;
- same-VDC Auditor can read the transaction while another VDC's Auditor cannot;
- owner-level ledger update/delete are rejected by the immutable-ledger trigger.

The first runtime attempt failed only because the test expected the duplicate-posting-record message, while the production RPC correctly checks the transaction status first and returns `Only approved transactions can be posted.` The assertion was corrected to match the observed production control; the next run passed. No production function was changed to satisfy the test.

**Scope boundary:** this is an actual-function local PostgreSQL runtime test with minimal Auth stubs. It is not a hosted Supabase Auth/JWT/PostgREST test and does not prove hosted token validation, gateway behavior or production network access. Remaining finance runtime coverage includes explicit Assistant Treasurer denial when another eligible Treasurer exists, delegation positive/negative expiry/revocation/currency/amount cases, rejection flows, transaction concurrency/atomicity and hosted five-role JWT/RLS acceptance.

Artifacts from the passing run, retained 90 days until 15 March 2027:
- full schema: `16929566936`;
- application schema + ACLs: `16931105607`.

No Preview or production transaction was created or changed. All runtime transaction records existed only in the disposable local test database and were rolled back.


### Finance transaction lifecycle runtime execution — 15 December 2026

The exact Preview application schema has now been restored into disposable PostgreSQL 17 and the existing comprehensive `tests/finance-transaction-lifecycle-runtime.sql` is being executed in CI. It covers the actual current RPC definitions, synthetic authenticated identities, submit → verify → approve → post, separation of duties, ledger/posting immutability, duplicate posting, cross-VDC Auditor visibility, written rejection reasons, and delegation validity/expiry/revocation/currency/amount controls. The entire synthetic fixture is enclosed in a transaction and rolled back; it does not write to Preview.

The first integrated run reached the delegated-approval test and rejected the positive delegation assertion. Subsequent inspection of the exact Preview function and fixture found that the test referenced delegation UUIDs without inserting corresponding `financial_delegations` rows. The Vice Chairperson does not require direct approval/rejection permission grants; the validator instead checks the delegating Chairperson's permission and the delegated officer's active Vice Chairperson assignment. Five synthetic delegation records have now been added for positive, expired, revoked, wrong-currency and over-limit cases. The corrected fixture is committed but awaits a fresh workflow execution.

An additional isolated Assistant Treasurer posting test was added to verify the fallback is denied when a distinct eligible Treasurer exists, allowed when no eligible Treasurer exists, and that creator/verifier/approver remain disqualified. It asserts exactly one ledger entry, one posting row and one posting receipt, and rejects a second post. This is synthetic local PostgreSQL-only evidence; hosted Auth/JWT/PostgREST/RLS acceptance remains separate and outstanding.


### Delegation fixture correction — 15 December 2026

The first execution of the full lifecycle harness failed at the positive delegation assertion. Reinspection of the exact Preview `can_use_financial_transaction_delegation` definition and the fixture showed the primary missing setup: the test referenced five delegation UUIDs but had not inserted any matching rows into `financial_delegations`. The earlier explanation that the Vice Chairperson needed direct `approve_payments`/`reject_payments` role grants was inaccurate. The actual validator requires the delegating Chairperson to hold the relevant permission, and validates the delegated officer's active approved membership/account and active `vice_chairperson` role assignment; it does not require those permission grants directly on the Vice Chairperson role.

The harness now seeds five explicit synthetic delegation rows for positive approval, expired delegation, revocation, wrong currency, and amount-over-limit cases, with matching authority references and synthetic approval-limit records. Unnecessary direct permissions on the Vice Chairperson fixture were removed so the test matches the actual Preview authorization model. The fixture remains transaction-scoped and rolled back.

The corrected test file is committed on the security branch. A fresh workflow run has not yet been triggered by the repository write integration; the workflow is configured for manual dispatch and filtered branch pushes. Therefore the new fixture has not yet been executed and no runtime pass is claimed. The previous failed run remains a valid record of the earlier fixture failure.


### Data protection audit — documents, member records and object storage (read-only Preview review)

Read-only inspection of current Preview schema/policies found:

- Both `vdc-documents` and `vdc-member-photos` Storage buckets are private.
- Storage access is RLS-controlled for authenticated users. Member-photo upload/update/delete requires VDC-scoped `manage_members`; viewing requires VDC-scoped `view_members`.
- Document object upload is tied to the authenticated uploader's path segment and VDC/category path. A registered document row must point to an existing Storage object owned by the uploader; linked payment requests and financial transactions are checked for same-VDC ownership.
- Document object reads require a registered `vdc_documents` row and the same VDC path. Financial evidence is restricted by finance permissions and request/uploader context. Governance documents (constitution, code of conduct, governance policy, resolutions and disciplinary procedure) are readable by approved VDC members, matching the approved member-read-only policy.
- Current role catalogue assigns broad `view_documents` only to Chairperson and `manage_documents` to Secretary General. General members do not have either broad permission; their access is limited to the explicitly allowed governance categories. This is coarse category-based confidentiality rather than a per-document classification model; finer confidential-document classes would need a separate policy/schema decision before expanding document roles.
- Authenticated users have SELECT/INSERT on `vdc_documents`, with RLS; no direct authenticated UPDATE/DELETE grant was found. A SECURITY DEFINER trigger blocks document UPDATE/DELETE, and a second SECURITY DEFINER trigger validates VDC/category/uploader storage path, object ownership and same-VDC financial links. Both pin an empty search path.
- Membership table policies scope reads to VDC permissions or the account holder's own active member record. Membership applications are scoped to applicant/submitting user or VDC member-management/approval permissions. Membership verification records are limited to VDC membership approvers.
- Reviewed `members`, membership, document and officer-report tables have RLS enabled. RLS is not FORCE-enabled; this is not by itself a finding, but hosted role tests must exercise authenticated roles rather than relying on owner-level SQL access.

This is schema/policy/function review only. No files were uploaded/downloaded, no records were changed, and no two-user Storage or authenticated PostgREST tests have yet been run. Next data-protection tests should cover cross-VDC member-photo/document access, unauthorized path guessing, unregistered-object reads, cross-VDC linked-record rejection, governance-document member read-only access, financial-evidence role matrix, and confidential officer-report visibility. The finance runtime harness remains pending its corrected manual workflow dispatch.
