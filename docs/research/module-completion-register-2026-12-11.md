# Research & Statistics module completion register

**Snapshot date:** 2026-12-12  
**Branch:** `main` (current mainline evidence through PR #124)  
**Release status:** In development. Not approved for live respondent-data collection or deployment.

This register distinguishes implemented security foundations from features that are still incomplete. “CI-tested” means synthetic data in disposable test environments; it does not mean deployed or accepted against the hosted VDC application.

## Implemented and covered by automated tests

- [x] Study proposal, submission, independent approval/rejection and audit history.
- [x] Research governance decision register and Chairperson endorsement/rejection workflow.
- [x] Delegated administrative authority with VDC scope, dates, separation of duties, revocation and immutable audit history.
- [x] Questionnaire/instrument registry with versioning, independent approval and immutable approved content.
- [x] Stable question and option identifiers and server-side schema/answer validation primitives.
- [x] Question privacy classification and explicit offline-upload deadline safeguards.
- [x] Exact relational instrument binding in the development migrations: fieldwork authorization and consent records reference the approved instrument version and digest.
- [x] Fieldwork authorization gate and Chairperson revocation workflow.
- [x] Enumerator assignment, eligibility and date-window controls.
- [x] Consent capture, participant withdrawal, append-only consent history and manager withdrawal after fieldwork closes.
- [x] Assignment/authorization lock ordering and current-assignment checks for consent and withdrawal.
- [x] Consent register privacy: enumerators see only their own consent records under a current assignment and authorized fieldwork; cross-enumerator and cross-VDC access is denied.
- [x] RPC and trigger-function EXECUTE privilege regression checks.
- [x] Playwright regression coverage for consent UI scoping, fail-closed behavior and auditor read-only access.
- [x] Metadata-only Research Quality & Readiness dashboard for study completeness, questionnaire structure/independent approval, fieldwork consent-protocol/date checks and assignment evidence/authorization alignment. It is VDC- and permission-scoped and does not read respondent answers.
- [x] Isolated local Supabase Auth/JWT/PostgREST test harness using synthetic users and the VDC permission-engine function implementation, including actual consent capture with approved instrument digest binding, denied capture under expired fieldwork and consent withdrawal.

## Partially implemented — integration and acceptance still required

- [ ] Complete role-by-role browser acceptance for all Research pages and remaining read-only combinations. Secretary General, Chairperson, Auditor, Enumerator, reports-only, device-management-only, assignment-only and Research Coordinator browser coverage is CI-tested. No dedicated Research Manager role or approved permission bundle currently exists; do not invent one or mark it accepted. If the VDC wants that position, its governing authority must approve the exact least-privilege permission bundle before adding browser and backend tests. See research-role-permission-acceptance-matrix-2026-12-12.md.
- [ ] End-to-end integration of study, instrument, governance, fieldwork and consent screens against the reconciled hosted schema.
- [ ] Offline collection interface, encrypted local queue, retry handling, conflict resolution, signed synchronization and receipts. Signed-sync acceptance and respondent-response persistence remain separate, blocked work; no offline answer collection is enabled.
- [ ] Complete device enrolment operations, device-bound key lifecycle, revocation interface and two-person recovery workflow. The database foundation, P-256 proof gateway and local Auth/PostgREST integration are CI-tested, but the Edge Function is not deployed, no officer role has been granted device-management permission, and real-device enrolment/revocation/recovery drills remain incomplete.
- [x] Local AI Research Planning prompt builder for proposals, questionnaire outlines, consent protocols, sampling/methodology, fieldwork planning, data management and budgets. Inputs remain in the page; nothing is sent to an AI service or saved automatically. Copying is user-initiated and requires a privacy confirmation. This is a planning aid, not an AI service integration or approval workflow.
- [ ] Secure, permission-scoped AI service integration, including provider/data-processing review, retention controls and VDC authorization before any live AI-assisted processing.
- [ ] Privacy notice and participant-facing explanation workflow.
- [ ] Retention schedule, deletion workflow, anonymisation/pseudonymisation review and documented ethical-review process.
- [x] Metadata-only Research Quality & Readiness dashboard (implemented in PR #124; metadata-scoped and does not read respondent answers). Validation/reconciliation workflow beyond the dashboard remains outstanding.

## Not yet complete

- [ ] Secure, permission-scoped AI service integration for any live AI-assisted processing, analysis or reporting. The local prompt-building workspace is now implemented, but it does not call an AI API or process respondent data.
- [ ] Statistics and reporting engine with small-group suppression and disclosure controls.
- [ ] Chairperson final publication endorsement, public release workflow and publication history.
- [ ] Approved Research outputs integrated into the VDC Master Development Record.
- [ ] Full actual-hosted-schema Auth/JWT/PostgREST acceptance across all Research tables and roles.
- [ ] Canonical schema-only baseline reconciliation for the hosted preview project.

## Explicitly disabled release features

- [ ] Respondent-answer storage and capture endpoints.
- [ ] Live questionnaire interviewing and fieldwork activation.
- [ ] Offline response queue and synchronization activation.
- [ ] Public statistics/report publication.

These remain disabled until the schema baseline is reconciled, security and privacy controls are accepted, ethical and governance requirements are documented, and a separate release decision is approved.

## Remaining release gates

1. Recover and reconcile the canonical schema-only baseline. Do not replay the incomplete repository migration set or reset the hosted preview.
2. Rebuild a reproducible disposable database from that baseline and apply the migration chain in order.
3. Extend real Supabase Auth/JWT/PostgREST tests to every Research table, RPC and role. Consent lifecycle and device enrolment now have local integration harnesses; full role/table coverage remains outstanding.
4. Complete end-to-end UI and integration acceptance across all relevant roles.
5. Complete privacy, retention, deletion, anonymisation, ethical-review and publication governance requirements.
6. Complete signed offline synchronization and real-device enrolment, revocation and recovery drills; approve the exact device-manager role mapping before assigning that permission.
7. Conduct final security review and record evidence for each acceptance criterion.
8. Obtain explicit approval before enabling respondent-response capture, activating fieldwork or deploying changes to a hosted environment.

## Current branch and hosted environment boundary

- PR #104 remains draft and unmerged.
- All recent automated tests use synthetic data in disposable CI databases or a disposable local Supabase stack.
- No hosted database migrations have been applied during this work.
- The hosted preview's migration history and schema still differ from the repository; the differences are recorded in `schema-baseline-reconciliation-2026-12-11.md`.
- No respondent-response tables or answer-capture RPCs have been created. A device-enrolment-only Edge Function is present in the repository but has not been deployed; it has no respondent-answer or sync routes.


## 2026-12-12 grouped validation update

- [x] Corrected the PostgreSQL-client setup in the three Research CI workflows so an unrelated Microsoft APT repository failure does not block test-environment preparation.
- [x] Re-ran the combined relational instrument and consent safeguards workflow successfully. GitHub Actions run: [48915779737](https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/48915779737).
- [x] Successful PostgreSQL runtime job applied the migration sequence and passed the integrated regression covering exact instrument binding, VDC isolation, withdrawal, re-consent, upload deadlines, privacy classification, stable option identifiers and server-side answer-validation primitives.
- [ ] This is synthetic disposable-environment CI evidence only. It does not constitute hosted-schema acceptance, production deployment approval, ethical approval or authorization for real fieldwork.
- [ ] PR #105's separate respondent-response schema work remains draft and blocked from merge/deployment until the consent-governance chain is integrated and the combined acceptance suite is rerun. Do not enable respondent capture or fieldwork.


## 2026-12-12 least-privilege browser acceptance update

- [x] Added browser regression coverage proving a reports-only role cannot access study, governance, fieldwork, offline, device-management or privacy pages and cannot access study-creation or fieldwork-authorization forms.
- [x] Added browser regression coverage proving a device-management-only role cannot access study, governance, fieldwork, offline, reports or privacy pages and cannot access study-creation or fieldwork-authorization forms.
- [x] Both jobs passed on commit `40fbcfbaa1f2b58b36d914fd8af89c8e4fd98c26`: PostgreSQL runtime (including integrated consent/instrument safeguards) and static/browser acceptance. GitHub Actions run: [48916027579](https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/48916027579).
- [ ] Evidence is limited to synthetic users and disposable CI infrastructure. Remaining Research Manager/read-only combinations, hosted schema acceptance and all release gates remain outstanding; no deployment or live fieldwork is authorized.


## 2026-12-12 coordinator and unprivileged-access acceptance

- [x] Browser regression confirms the Research Coordinator role is limited to its permitted device workspace and cannot access project, governance, fieldwork, offline, reports or privacy pages, nor study creation or fieldwork authorization forms.
- [x] Browser regression confirms an unprivileged read-only account with no Research permission does not receive Research navigation.
- [x] PostgreSQL runtime and static/browser jobs both passed on commit `83043e4e6be0fa88149802f490adc91411aff37c`. GitHub Actions run: [48916187673](https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/48916187673).
- [ ] These results use synthetic identities and disposable CI infrastructure only. Hosted-schema acceptance, remaining role combinations, release review and operational sign-off remain outstanding. No hosted deployment or live fieldwork is authorized.

## 2026-12-12 enumerator assignment acceptance — unresolved

- [x] PostgreSQL runtime checks passed on commit `39855aed4d78ded9da1bd20ef63d1756e1ce9862`; the relational instrument/consent safeguards and governance administrative authority workflows also passed their respective CI jobs.
- [ ] The assignment-only browser acceptance is not yet passing: the Research Fieldwork page is visible to the synthetic permission, but the enumerator assignment form remains hidden. The browser failure is being treated as an unresolved permission/UI integration defect, not waived or marked complete.
- [ ] The browser test must demonstrate that a user with only `manage_research_enumerator_assignments` can see and use only the assignment workspace, while remaining unable to access fieldwork authorization, studies, governance, offline, device, report and privacy management.
- [ ] No hosted deployment, respondent-response capture or live fieldwork is authorized.

- [x] Diagnosed the browser timeout: the test asserted that a control inside the Fieldwork panel was visible without first opening that panel. The application correctly kept the inactive panel hidden; this was a test-navigation omission, not evidence that the permission check failed.
- [x] Corrected the browser test to open the Fieldwork page before checking the assignment form. Removed an unnecessary client-side global permission exposure; the assignment extension continues to rely on its own backend permission RPC.
- [ ] The corrected browser test and the latest grouped database/governance checks are awaiting CI results. Assignment-only acceptance remains unconfirmed until those runs pass.


## 2026-12-12 grouped validation completion — PR #104 head 3f1e46b

- [x] Assignment-only Research permission browser acceptance passed: user with only `manage_research_enumerator_assignments` can reach the Fieldwork assignment workspace; inactive-panel visibility is handled correctly by opening the panel before checking its form. Workflow run: [48916959844](https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/48916959844).
- [x] Project-creation PostgreSQL runtime and static/browser regression jobs passed on commit `3f1e46ba4c82aa4e0a17b6639633e9d5d0643f44`, workflow run [48916959844](https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/48916959844).
- [x] Governance administrative-authority PostgreSQL runtime checks passed on the same commit, workflow run [48916959843](https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/48916959843).
- [x] Isolated local Supabase Auth/JWT/PostgREST integration passed: exact consent RLS migration applied; synthetic Auth sign-in, JWT identity and PostgREST RLS tests passed. Workflow run [48916959842](https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/48916959842).
- [x] The earlier relational consent/instrument safeguards, governance and browser acceptance results remain green; the assignment-only visibility test failure is resolved by correcting the test navigation, without exposing a client-side global permission helper.
- [ ] This validation remains limited to synthetic users and disposable CI databases/stacks. It is not a full hosted-schema clone or hosted-schema acceptance. Remaining role combinations, end-to-end hosted integration, canonical schema baseline reconciliation, privacy/retention/ethics, offline/device operational drills and final release review remain outstanding.
- [ ] PR #104 remains open, draft and unmerged. No hosted migration, respondent-response capture, live interviewing, fieldwork activation or deployment is authorized. PR #105 remains blocked behind the consent-governance dependency and release gates.


## 2026-12-12 hosted schema drift re-verification — read-only

- [x] Rechecked the active Torro Bah Finance Preview catalog without modifying the database or reading application rows, Auth user records, secrets, Storage objects or Vault values.
- [x] Confirmed 96 migration-ledger entries; latest recorded migration remains `20261209173116` (`research_delegate_authority_read_scope`).
- [x] Confirmed 14/14 Research tables have RLS enabled; none has FORCE ROW LEVEL SECURITY. Catalog shows 14 Research policies, 7 distinct Research trigger names and 30 Research-related functions under the query filter.
- [x] Reconfirmed that hosted instrument content digest and relational instrument binding fields are missing, and the old full participant-reference unique constraint remains. The tested withdrawal/re-consent partial unique index is not present.
- [x] Added the findings and limitations to `schema-baseline-reconciliation-2026-12-11.md` in commit `0f8d41624a24a19ec535ac68b5648c2f20fc343c`.
- [ ] Canonical baseline remains incomplete: targeted catalog queries are not a complete schema-only export. The manual-only protected-connection workflow is still gated on explicit owner approval and confirmation that the repository may hold the protected `SUPABASE_DB_URL` secret.
- [ ] No hosted schema changes, migration replay, respondent-response capture, fieldwork activation or deployment. PR #104 remains draft; PR #105 remains blocked by its consent-governance dependency and release gates.



## 2026-12-12 role-scope clarification

- [x] Reviewed the current Research UI permission gates and browser acceptance scenarios after the schema re-verification.
- [x] Confirmed that the current application code defines explicit Research permission codes and role contexts for Secretary General, Chairperson, Research Coordinator, Research Enumerator and Auditor, alongside permission-scoped read-only/device/assignment cases.
- [x] No dedicated `research_manager` role or approved Research Manager permission bundle is currently defined in the inspected application code. The earlier “Research Manager” acceptance item must therefore not be satisfied by inventing a broad role or silently granting permissions.
- [ ] Close this role-acceptance item through a documented, VDC-approved permission matrix: identify the intended Research Manager position (if the VDC wants one), approve its exact least-privilege permission bundle, then add browser and backend tests for that bundle. Until then, continue validating existing permission-scoped roles individually.
- [ ] Canonical hosted schema recovery remains separately blocked on explicit approval for the manual-only read-only connection method; the current preview's critical schema drift is confirmed and unchanged.



- [x] Added `docs/research/research-role-permission-acceptance-matrix-2026-12-12.md` to document existing permission-scoped browser scenarios and the unresolved Research Manager role-definition gate. Commit: `353208e80c669b88c6980c539fb881da03cf77a5`. This is documentation only; it does not assign permissions or change application access.



## 2026-12-12 mainline security batch — merged

The following mainline-based changes have been merged and passed their stated disposable PostgreSQL/browser checks:

- [x] Trigger-only Research function EXECUTE restrictions and regression coverage (PR #107).
- [x] Explicit rejection of NULL governance-authority decisions (PR #108).
- [x] Stable questionnaire option identifiers and server-side answer-validation primitives, including required/type validation (PR #109).
- [x] Explicit rejection of NULL consent decisions/methods and withdrawal scope/channel (PR #110).
- [x] Enumerator assignment eligibility, consent/withdrawal row locking and consistent assignment-before-authorization lock ordering (PR #111).
- [x] Fieldwork revocation, cross-VDC consent denial and continued governance-manager withdrawal rights after fieldwork closure (PR #112).
- [x] Instrument approval separation, written rejection reasons, NULL-decision rejection and immutable rejection history tests (PR #113).
- [x] Enumerator consent-read privacy: own records only under current assignment/authorization; VDC manager and Auditor scopes preserved (PR #114).

These are repository/mainline and disposable-CI results. They have **not** been deployed to the hosted preview. The hosted preview remains schema-drifted and must not be treated as release-ready.

## 2026-12-12 membership approval trigger verification

- [x] Read-only hosted catalog inspection confirmed that `public.membership_applications` has an enabled `applications_register_approved_member` AFTER UPDATE OF `application_status` trigger bound to `public.register_approved_applicant()`.
- [x] The hosted function is SECURITY DEFINER with an empty search_path.
- [x] The migration in PR #10 replaces the function used by this already-existing hosted trigger; it does not create a new trigger. The earlier concern that the trigger might be absent from the hosted project is resolved by the catalog evidence.
- [x] The disposable CI fixture explicitly models that pre-existing trigger and its runtime test verifies approval creates the linked member and pending account, repeated approval is idempotent, and an unlinked applicant receives no login account.
- [ ] The repository's checked-in migrations do not reconstruct the original core `membership_applications` table/trigger baseline. This remains part of the wider canonical schema-baseline recovery, not a reason to add a duplicate trigger to the current hosted project.
- [ ] No hosted writes or schema changes were made during verification.

## 2026-12-12 release boundary reaffirmed

- PR #104 remains an older stacked draft; it is not a current mainline release candidate.
- PR #105 remains a draft on a long dependency chain. Its respondent-response schema and signed offline-sync work are not merged or deployed.
- Hosted preview migration history remains at 96 entries, latest `20261209173116`; repository now contains 42 SQL migration files. Counts and filename comparisons are inventory indicators only, not schema equivalence.
- Canonical schema-only export/reconciliation, full hosted Auth/JWT/PostgREST acceptance, complete role acceptance, privacy/retention/ethics governance, offline/device operational drills and explicit release approval remain outstanding.
- No respondent-answer capture, real fieldwork, offline synchronization activation or hosted deployment is authorized.


## 2026-12-12 device enrolment and Auth integration batch — merged

- [x] PR #116 merged the device registry, enrolment challenges, device events, sync receipt metadata, gateway-only enrolment RPCs, independent device approval/revocation and staged device key-version lifecycle.
- [x] The device foundation uses a dedicated `manage_research_devices` permission and VDC-scoped RLS. The migration does not assign that permission to Secretary General or any other officer automatically. The disposable tests grant it only to a synthetic role.
- [x] PR #117 merged a separate Edge Function with only `/enrolment/start` and `/enrolment/verify` routes. It checks authenticated identity, current collection permission, exact assignment, authorized fieldwork, approved study/instrument, active membership and P-256 proof.
- [x] PR #118 merged a real local Supabase GoTrue/Auth + PostgREST integration test for enrolment proof, self-approval denial, independent approval and reasoned revocation.
- [x] PR #119 merged a real local Supabase Auth/JWT/PostgREST consent acceptance harness applying migrations 202612100016–202612100019. It verifies enumerator-only register visibility, cross-enumerator/VDC isolation, expired/revoked fieldwork denial, manager withdrawal after closure and Auditor access.
- [ ] All these are repository and disposable-local test results only. The device Edge Function is not deployed, the hosted preview has not been migrated, and no real device has been enrolled.
- [ ] No device-management permission is assigned to a real officer role until the VDC approves the exact permission mapping.
- [ ] PR #104 has been closed as superseded after all its unique preview, Auth/RLS, ACL and schema-inventory work was ported to mainline. PR #105 remains draft and blocked for respondent-response persistence and signed offline synchronization.


## 2026-12-12 Research preview, RPC ACL and inventory safeguards — merged

- [x] PR #121 aligned the Research preview with assignment-management permissions, fail-closed consent/authorization/register loading, enumerator-own-record display and current assignment/authorization checks. Chromium tests cover Auditor read-only, reports-only, device-only, coordinator, unprivileged and assignment-only access, plus simulated consent-register failure.
- [x] PR #121 also repaired the older project-creation PostgreSQL workflow so its expanded consent runtime suite applies the current migration sequence (202612100011, 014 and 016–019) before testing.
- [x] PR #122 added a runtime EXECUTE ACL matrix for Research public RPCs, internal trigger/helper functions and service-role-only device enrolment/key activation RPCs.
- [x] PR #122 added governance administrative RPC/trigger ACL regression coverage and the read-only Research catalog inventory script.
- [x] PR #122 CI verified the inventory script against disposable PostgreSQL. A separate read-only run against the hosted preview captured 14 Research relations, 14 policies, 210 table-grant entries and 35 Research/helper functions.
- [ ] This inventory is not a full database schema-only export. The hosted preview still has 96 migration-ledger entries ending at `20261209173116`; the repository has 42 SQL migration files on main. The 2026-12-12 Research/device migrations remain unapplied to hosted preview.
- [ ] PR #104 is closed as superseded. PR #105 remains a draft for respondent-response persistence and signed offline synchronization, blocked by the full governance, schema-baseline and release gates.
- [ ] No hosted migration, Edge Function deployment, respondent-answer capture, offline synchronization activation or real fieldwork has occurred.


## 2026-12-12 Research quality dashboard — merged

- [x] PR #124 added the metadata-only Quality & Readiness page to Preview.
- [x] The dashboard checks study metadata completeness, questionnaire structure and independent approval, authorized fieldwork dates/consent-protocol reference, and assignment evidence/date alignment.
- [x] Browser tests verify report/audit access, role restrictions, visible warning counts and fail-closed behavior when metadata queries fail.
- [ ] The dashboard is not a privacy certification, ethics approval, disclosure-risk assessment or fieldwork authorization. It deliberately does not assess question-level privacy classification until the hosted schema baseline is reconciled.
- [ ] Dashboard counts are limited to records visible under the current user's RLS permissions. A zero count is not proof that no VDC records exist.
- [ ] PR #124 is Preview-only. No hosted schema change, respondent capture, offline sync, deployment or fieldwork activation occurred.
 
## 2026-12-12 local AI planning workspace and privacy guard

- [x] The Research UI includes a permission-gated AI Research Planning Workspace that creates structured prompts locally for proposals, questionnaires, consent protocols, sampling/methodology, fieldwork planning, data management and budgets.
- [x] The workspace does not call an AI API, require an API key, automatically transmit inputs or save prompts to the database. The user chooses whether to copy the generated prompt to an external AI service.
- [x] A privacy confirmation is required before generating or copying. Editing any planning input clears the generated prompt and resets the confirmation; browser acceptance tests cover the fail-closed behavior.
- [x] Browser acceptance and JavaScript syntax checks passed on PR #133 head 9a71fbbd400fd0d6b7a2cc4e0b0d781cc236ab7a (GitHub Actions run https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/48980910763).
- [ ] The confirmation is a user reminder, not an automated personal-data detector. Users must still inspect content before copying it externally.
- [ ] Any live AI API integration, external provider review, data-processing terms, retention controls and VDC authorization remain separate future work.
- [ ] This change is UI and synthetic-test only. No hosted database, respondent data, fieldwork, publication or deployment was enabled.
 
## 2026-12-12 Research role-definition clarification

- [x] Reviewed the current Research UI permission gates and browser acceptance scenarios against the role/permission matrix.
- [x] Confirmed that the application tests explicit VDC-scoped permission contexts for Secretary General, Chairperson, Research Coordinator, Research Enumerator and Auditor, plus reports-only, device-only, assignment-only and unprivileged read-only cases.
- [x] Confirmed that no dedicated research_manager role or approved Research Manager permission bundle is defined. This is a governance decision, not a missing test that should be solved by inventing a broad role.
- [ ] If the VDC wants a Research Manager position, obtain formal approval for its purpose, accountable officer, exact permission codes, prohibited combinations, VDC scope, delegation, expiry and revocation before implementing and testing the bundle.
- [ ] Remaining read-only permission combinations and canonical hosted-schema acceptance remain outstanding. Browser coverage is synthetic UI evidence only; backend RLS/Auth/JWT/PostgREST acceptance is still required.


## 2026-12-12 grouped indicator, disclosure and reproducible-calculation foundations — in review

- [x] PR #137 added a pure aggregate-only count disclosure guard with minimum cell size 5 and total suppression when any category is hidden. Synthetic CI passed (run 48985078604).
- [x] PR #138 added complementary suppression for a single two-way row/column table and withholds affected margins and grand total. Synthetic CI passed (run 48985250087).
- [x] PR #139 added deterministic count/ratio calculation receipts bound to approved immutable indicator definitions, exact questionnaire source bindings and integer rounding. Synthetic CI passed (run 48985725148).
- [x] PR #140 added aggregate-only data-quality assessment against approved immutable quality-policy thresholds, exact instrument/question lineage and count reconciliation. CI passed after correcting one expected-flags assertion (run 48986140398).
- [x] PR #141 now groups the calculation, quality, orchestration and history work: quality must pass before calculation; every indicator source binding must match the quality-assessed instrument/question; history links the calculation receipt and SHA-256 digest of the complete quality assessment; sequential entries are hash-linked and tampering/reordering is detectable. Browser, synthetic integration and syntax workflow passed (run 48986587055).
- [ ] PRs #137–#141 remain open draft pull requests with no independent reviews recorded. They are not merged or deployed.
- [ ] The disclosure helpers protect small cells and direct subtraction within one two-way table only. They do not constitute general protection against arbitrary linear combinations, overlapping/repeated releases or high-dimensional differencing; a broader disclosure review is still required before real publication.
- [ ] Calculation history is tamper-evident, not tamper-proof. Trusted backend persistence, append-only enforcement, protected chain head, authenticated actor and trusted server timestamp are still required.
- [ ] These modules accept aggregate counts only and are not connected to respondent-level records, hosted Supabase, exports or publication. No real-data fieldwork, offline response collection or public release is authorized.
- [ ] The broader release gates remain: independent review/merge, migration and schema-baseline reconciliation, actual-hosted Auth/JWT/PostgREST acceptance, formal governance/consent approvals, and Chairperson endorsement of the exact final report version and disclosure-review receipt.


## 2026-12-12 Research calculation draft backend connection — in review

- [x] PR #142 adds VDC-scoped research_calculation_drafts and protected RPCs to save, list and verify calculation-draft history.
- [x] The database recomputes count/ratio results from the approved immutable indicator formula; it verifies the indicator definition digest, active indicator family and every exact approved instrument/question source binding. Indicator and family rows are share-locked to prevent concurrent retirement during a save.
- [x] Draft history is append-only, uses a per-VDC locked sequence/hash-chain head, server timestamps and SHA-256 payload integrity. Database constraints bind payload identity, VDC, indicator/version, sequence, previous hash, canonical payload and entry hash to their stored columns.
- [x] Persisted entries are constrained to status=draft_unverified, qualityStatus=not_verified and publicationEligible=false; source origin is manual_aggregate_entry. The UI labels this clearly and allows authorised users to verify chain integrity without implying that manually supplied counts are true.
- [x] Creation uses the existing manage_research_indicators permission. Read/verification uses existing manager, independent-reviewer or Auditor permission checks. No officer-role permission grants or new publication permissions are assigned.
- [x] Disposable PostgreSQL runtime workflow passed, including migration application, real VDC permission-engine semantics, exact source binding, formula calculation, Auditor read-only, cross-VDC denial, append-only and hash-chain checks (run 48988090815).
- [x] Research browser and JavaScript syntax workflow passed all 44 tests (run 48988090813). The separate Research trigger-function privilege guard passed (run 48988090832); migration version guard passed (run 48988090829).
- [ ] PR #142 remains open, draft and unmerged; no independent review is recorded. It is stacked on PR #141 and is not deployed to the hosted Preview.
- [ ] These are manually entered aggregate drafts, not respondent-derived or independently quality-verified results. The client-side data-quality assessment is not yet backed by a trusted server-side aggregate-source pipeline or persisted as an approved quality receipt.
- [ ] The Statistics & Reports page remains locked/explanatory. Technical report review, disclosure review across multiple releases, Chairperson endorsement of the exact report version, controlled release and publication history are not enabled. No draft from this register is eligible for reports, export, Master Development Record integration or publication.
- [ ] No respondent-answer storage, real fieldwork, offline response collection, hosted Supabase schema change, Edge Function deployment or publication activation occurred. Hosted schema-baseline reconciliation and explicit release authorization remain prerequisites.


## 2026-12-12 immutable Research quality-policy enforcement — in review

- [x] PR #143 adds a database trigger that rejects submission of an indicator unless its quality_rules object is the complete supported research-quality-v1 policy.
- [x] The policy is pinned by the existing immutable indicator-version definition digest; it is not stored as a separate mutable policy catalogue.
- [x] Required policy fields: minimum_valid_denominator (whole number >=5), maximum_missing_rate (0..1), maximum_invalid_rate (0..1), and minimum_valid_count (whole number >=5), plus exact policy_version.
- [x] The Research indicator UI now checks the exact policy shape and ranges before starting metadata validation or submission; invalid policy blocks submission locally, while the database trigger remains authoritative.
- [x] PWA cache refreshed to v129 and Research script asset to v18 so the new guard is not hidden by stale mobile cache.
- [x] Unknown/missing keys, unsupported versions, non-integer minimum counts and out-of-range thresholds are rejected at the database boundary.
- [x] Disposable PostgreSQL runtime workflow passed both indicator schema/source-binding and authoring/review/submission/revision tests with invalid policy cases (run 48989537720); push runtime passed (run 48989533950); migration version guard passed (run 48989537716); trigger-function privilege test code passed (run 48989537735, runtime step still being checked at last update).
- [ ] PR #143 remains open and draft, stacked on PR #142, unmerged and not deployed; no independent review is recorded.
- [ ] This enforces policy metadata only. It does not yet assess respondent-derived quality because no respondent-response store or approved real-data collection pipeline is active. Manual aggregate drafts remain unverified and ineligible for publication.


## 2026-12-12 independent calculation quality-assessment receipts — in review

- [x] PR #144 adds a VDC-scoped, append-only quality receipt for each manually entered calculation draft; one receipt per draft.
- [x] Assessment requires the existing independent Research reviewer permission and rejects self-review by the original calculation author.
- [x] The reviewer must supply a reconciled aggregate classification for every exact approved source question. The database checks all associated source-binding IDs and persists their exact instrument/version/digest/question/role lineage.
- [x] The database recalculates missing and invalid rates to four decimals, applies the immutable research-quality-v1 thresholds, and stores both pass and fail assessments.
- [x] Receipts bind the indicator definition/policy digest, original calculation draft hash and sequence, reviewer identity, server timestamp, full policy rules, source lineage and SHA-256 receipt hash.
- [x] Receipt table has RLS enabled, no direct API-role table grants, immutable update/delete trigger, and a protected read RPC for manager/reviewer/Auditor permissions.
- [x] Every receipt is explicitly verificationStatus=not_verified, sourceOrigin=manual_aggregate_entry and publicationEligible=false. Passing policy checks do not prove respondent provenance.
- [x] Disposable PostgreSQL workflow passed calculation-quality receipt tests and the complete Research indicator lifecycle suites (run 48990712950); migration version guard passed (run 48990742595); trigger-function privilege and runtime guard passed (run 48990742657).
- [ ] PR #144 remains open, draft and unmerged; no independent review is recorded and no hosted Preview schema change occurred.
- [ ] The new receipt RPC is not yet connected to the Calculation Drafts screen. The next UI integration step must keep manual aggregate input clearly labelled and must not enable export or publication.


## 2026-12-12 Calculation Drafts quality receipt UI connection — in review

- [x] PR #145 connects the independent quality assessment receipt RPCs to the Calculation Drafts workspace.
- [x] Manager/reviewer/Auditor users can see an existing receipt and its pass/fail status, receipt hash and explicit not-verified/publication-disabled state.
- [x] Only accounts with review_research_indicators receive the assessment form; the original calculation author is not offered self-review.
- [x] The UI loads the exact VDC-scoped source question/binding groups, requires counts for every source question, checks whole-number inputs and exact count reconciliation, then submits to the protected assessment RPC.
- [x] Browser test covers manager/reviewer separation, source-binding payload, passing receipt display, history verification and VDC/session clearing.
- [x] Research browser/syntax workflow passed all 44 tests (run 48991112091).
- [ ] PR #145 remains open, draft and unmerged; no independent review recorded. It is stacked on PR #144 and not live in hosted Preview.
- [ ] Quality receipts still assess manually supplied aggregate counts. They do not prove respondent provenance or enable fieldwork, offline collection, export or publication.


## 2026-12-12 source-evidence review receipt foundation — PR #146

- [x] Adds a VDC-scoped immutable review receipt tied to the exact calculation draft hash and preceding quality receipt hash.
- [x] Requires independent Research reviewer permission and rejects self-review by the calculation author.
- [x] Requires evidence metadata for every exact approved source binding: reference, SHA-256 digest, locator, extraction method, custodian and period.
- [x] Persists approved instrument/version/digest/question/source-role lineage and a canonical SHA-256 receipt.
- [x] Exposes protected receipt reading for authorised manager, reviewer and Auditor roles; direct table access is revoked.
- [x] Explicitly labels the review as reviewed_not_authenticated, respondent provenance not_verified and publicationEligible=false.
- [ ] PR #146 is open, draft and unmerged. PostgreSQL runtime and trigger-privilege checks are running; migration-version guard has passed.
- [ ] This is evidence metadata review only. The application does not fetch or authenticate the referenced files or verify their hashes against file bytes. It does not establish respondent-level provenance or prove manually supplied counts.
- [ ] Next step: connect the evidence review to the Calculation Drafts UI with clear limitations, then separately design a trusted source ingestion path that can be tested without enabling real fieldwork.


## 2026-12-12 Calculation Drafts source-evidence UI connection — PR #146

- [x] Calculation Drafts now retrieves the protected source-evidence review receipt after an independent quality receipt exists.
- [x] For a different user with the existing independent Research reviewer permission, the UI collects evidence reference, 64-character SHA-256 value, locator, extraction method, source custodian and source period for every approved source binding.
- [x] UI calls the protected VDC-scoped review RPC and reloads the register to display the immutable review receipt and its hash.
- [x] Original calculation authors are not offered the evidence-review action. Unavailable binding or receipt reads fail closed.
- [x] UI states that this records declared evidence metadata only; it does not fetch/authenticate files, establish respondent provenance or prove aggregate truth. Respondent provenance remains not verified and publication remains disabled.
- [x] Browser acceptance test extended with synthetic evidence metadata, RPC payload assertions and review receipt display. PWA static cache refreshed to v131 and Research module script to v20.
- [ ] Latest CI at commit 3a966b7b0519dd8e01b186d256dac2db3fa02b4b: migration-version guard and trigger-function privilege guard passed; PostgreSQL runtime and Research browser acceptance were running at the time of this register update.
- [ ] PR #146 remains draft and unmerged, with no independent review. No hosted Supabase schema changes or deployment.
