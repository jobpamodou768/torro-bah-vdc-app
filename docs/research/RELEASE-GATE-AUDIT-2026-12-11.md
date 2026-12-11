# Latest verification addendum — 2026-12-11

The following evidence supersedes older run IDs and stale pending-status notes below for the corresponding checks:

- Commit `05587e3bd43f12abdfe9d96e4fc3fd945cbbb638`: PostgreSQL/device security workflow `48785536963` passed; CodeQL workflow `48785537041` passed.
- Commit `71fc79891464a05d7955dac55d492de5b24b741e`: Playwright/Chromium workflow `48789367992` passed, including the new regression test proving that a tampered receipt digest cannot authorise deletion of an encrypted offline queue item; restoring the correct receipt allows deletion after payload decryption and digest verification.
- CodeQL for `71fc79891464a05d7955dac55d492de5b24b741e` passed (workflow run `48789367838`).
- These results do not establish live Supabase HTTP integration, physical Android acceptance, independent cryptographic review, ethics approval, or permission to collect real respondent data.

---

# Research & Statistics release-gate audit — 2026-12-11

> Updated after the device enrolment and offline queue workspace implementation. Current automated evidence: PostgreSQL/security and gateway suite run 48765958682 passed; Chromium queue/receipt and device approval suite run 48766648047 passed. CodeQL on the latest UI test commit was still running at the time of this update.

## Purpose

Record what is actually present in the current feature branch and prevent preview wording or isolated database tests from being mistaken for production-ready Research functionality. This is an engineering acceptance record, not approval to collect real respondent data.

## Verified present

- VDC-scoped Research project creation and approval controls.
- Governance decision register with separate proposal and Chairperson endorsement actions.
- Fieldwork request/authorization and revocation RPCs, enumerator assignment controls, consent recording and withdrawal safeguards.
- Relational instrument/version/content-digest binding for consent and fieldwork authorization.
- Versioned statistical indicator catalogue, exact approved-question binding, metadata validation history and retirement safeguards.
- Research database security posture tests and explicit authenticated RPC allowlist checks.
- Initial device persistence schema: device registrations, enrolment challenges, sync challenges, batch receipts and append-only device events, all with RLS and no direct client writes.
- Gateway-only enrolment-start and proof-completion RPCs; independent authenticated device approval/rejection/revocation RPC guarded by a dedicated `manage_research_devices` permission, seeded separately from enumerator-assignment management.
- Edge Function enrolment gateway with JWT authentication, current assignment and VDC membership checks, exact approved-study/instrument binding, short-lived one-use challenges, P-256 ECDSA proof verification and independent officer approval.
- Deno handler tests with a mocked Supabase boundary verify successful P-256 challenge/proof completion, altered-signature rejection, revoked-assignment denial, unauthenticated-request denial, missing collection permission and permission removal between enrolment steps.
- Shared P-256/WebCrypto, HKDF-SHA-256 and AES-256-GCM primitives; non-extractable device private keys and identity-bound queue key derivation.
- An IndexedDB encrypted queue library that stores ciphertext and non-extractable CryptoKey objects, with identity-bound HKDF key derivation and controlled retry/conflict states.
- Playwright/Chromium tests now confirm CryptoKey non-extractability, ciphertext-only persistence, successful decryption after page reload and rejection after account switching (run 48738874892). Node tests also cover cryptographic and synthetic IndexedDB behaviours.
- The explicit `collect_research` capability is seeded for the `research_enumerator` role; interview creation/submission and the enrolment gateway recheck current collection permission as well as assignment and fieldwork constraints.
- Capture-schema validation explicitly rejects missing/null storage-classification and direct-identifier flags; regression tests cover SQL NULL fail-open cases.
- CI passes for the device schema/RPC lifecycle, Edge Function type checking and signed-enrolment handler tests, privacy-schema validation, cryptographic tests, preview/Edge helper parity and synthetic IndexedDB queue tests (database/security run 48742890855; Chromium run 48738874892). Gateway HTTP tests use a mocked Supabase boundary; they are not live Supabase HTTP integration, production deployment or physical Android-device acceptance.
- Research UI shell and browser tests; Chromium now exercises enumerator device registration, independent device approval, active-device queue loading, empty queue/receipt states, and account-switch clearing. The offline workspace displays encrypted queue metadata only, offers retry/receipt recovery for eligible batches, pauses conflicts for authorised review, and displays immutable server receipts without exposing response contents (UI run 48766648047 passed).
- The dedicated device manager capability is consistently used by the database policy, Research navigation and device oversight screen; enumerator assignment-management permission is not substituted for device approval authority.
- The offline queue/receipt workspace is now connected to the signed sync client. The user-facing queue is not merely a placeholder, but it does not create or display respondent answers and does not authorise fieldwork.

## Not accepted / implementation gaps

### Offline collection and device security

- Initial device registration and cryptographic proof-verification code now exists in the development branch. It has synthetic database and mocked-handler HTTP tests, but the Edge Function has not been deployed or exercised against a live Supabase Auth/HTTP environment.
- The offline queue library uses IndexedDB, non-extractable CryptoKey objects, ECDH-derived HKDF queue keys and AES-256-GCM ciphertext. Synthetic Playwright/Chromium tests pass, but physical Android-device/browser-profile testing, browser compromise assessment, full key lifecycle, device recovery and restore drills remain unaccepted.
- The Research Offline page now has a queue and receipt workspace: it shows queue counts/status, supports exact retry and lost-receipt recovery, pauses conflict items without rewriting them, and reads server receipt records through the user's RLS scope. It deliberately does not include respondent-answer entry, consent capture or conflict adjudication. The UI and receipt workflow have synthetic Chromium coverage; they have not been tested on a physical Android device or against live Supabase.
- A signed sync challenge/acceptance endpoint and service-role-only atomic database transaction have now been implemented in the development branch. The current PostgreSQL runtime suite covers atomic acceptance, exact retry, changed-payload rejection, permission removal and device revocation.
- A browser sync-client module now decrypts a queue item only in memory, requests a fresh challenge, signs the server-bound envelope with the device key, verifies the complete server receipt against batch/device/interview/revision/digest, and deletes ciphertext only after receipt verification. If the HTTP receipt is lost after server acceptance, it recovers the durable receipt from the user's RLS-scoped batch record rather than resending the batch. Node tests exercise valid signature delivery, receipt verification, lost-receipt recovery and no duplicate resend. The Edge gateway verifies the device P-256 signature, nonce and canonical payload digest; the transaction rechecks device, assignment, fieldwork, approved instrument, consent and interview revision, then writes responses, advances the revision, consumes the challenge and creates immutable receipts/events. Disposable CI run 48749831004 passed the full PostgreSQL migration/security chain, Edge type-check, signed P-256 gateway tests, payload-tamper and permission-revocation tests, synthetic atomic response persistence, and exact idempotent retry. The database transaction itself now rechecks the actor's live collect_research permission, so revocation after challenge issuance is rejected before any response write. CodeQL run 48749007880 also passed. These are isolated tests, not live Supabase HTTP integration or a production security review.
- A synthetic-only interview/response schema now exists with no direct client writes. The response-sync endpoint exists only in the unmerged development branch and has not been deployed or exercised against live Supabase Auth/HTTP. No real respondent data or fieldwork is authorised by this workstream. Static asset caching is not offline respondent-data collection.
- Therefore signed batch acceptance and the user-facing queue/receipt workflow have isolated automated acceptance coverage, but end-to-end respondent collection, physical Android/browser-profile behaviour, device-key recovery and restore, conflict resolution under real concurrency, and live Supabase HTTP integration remain unaccepted.
### AI Research Workspace

- No AI Research Workspace UI, backend route/RPC, provider integration, permission boundary, prompt/data minimisation layer, cost control or AI audit log is present in the current Research module.
- AI assistance must not receive identifiable respondent data by default. Before implementation, define approved use cases, permitted data classes, redaction/minimisation, VDC-specific access, provider retention/training terms, user confirmation, cost limits, audit history and a non-AI fallback.
- AI-generated text or analysis must remain a draft and must never approve studies, instruments, fieldwork, consent or publication.

### Statistics, reporting and publication

- The current Statistics & Reports page is a placeholder. No accepted respondent-response aggregation, disclosure-control pipeline, report generation or export workflow is present.
- Indicator metadata approval is not statistical calculation or publication approval.
- A future publication workflow must require independent review and the Chairperson's final endorsement, retain an immutable decision trail, apply small-cell suppression and protect cross-VDC isolation.
- No public release or Master Development Record integration is enabled.

### Privacy and ethics

- Privacy notice, retention/deletion schedule, anonymisation workflow, participant access/withdrawal handling across stored responses, independent ethical review and real-world operational procedures remain release gates.
- The consent withdrawal record's caller-supplied channel is a reported request channel, not independently verified identity evidence.

## Required acceptance sequence

1. Add live Supabase-like HTTP integration for the Edge gateway using valid/invalid JWTs, real Auth, signatures, nonce replay, expiry, assignment revocation and rate limits. Do not deploy until explicit release approval.
2. Complete physical Android and browser-profile acceptance: offline/online transitions, IndexedDB persistence, storage eviction, sign-out/account switching, revoked-device behaviour, key rotation, recovery and restore drills.
3. Implement participant-facing fieldwork, consent/withdrawal and adaptive interview screens behind the existing fieldwork authorization gate. Keep real respondent collection disabled until ethical and governance approvals are complete.
4. Complete conflict review/resolution under concurrent revisions and test the full interview lifecycle against the signed sync transaction.
5. Implement response validation, data-quality checks, privacy-safe aggregation, suppression and report export.
6. Implement independent report review and Chairperson final publication endorsement, with cross-VDC isolation tests.
7. Design and implement the AI Research Workspace only after data classification, provider privacy, retention, cost, permission and audit controls are approved.
8. Complete end-to-end acceptance and a documented operational/ethical review before authorising real-data fieldwork.

## Release decision

**Not ready for real respondent data, fieldwork, AI processing of research data, statistical publication or production deployment.**

The current work is a protected development foundation. CI passes for specific database and browser suites do not waive the unimplemented release gates above.


## Verification addendum — offline sync revocation coverage

Latest verified commit: `7e9404c7e6b28df440d809e5c12b7dba1b5670aa`.

- Research database security workflow `48790442910`: **passed**.
- The run applied the complete disposable PostgreSQL migration/security chain, type-checked the Edge gateway, ran gateway HTTP/P-256 signature tests, and ran the synthetic device lifecycle test.
- The lifecycle test now verifies that database acceptance refuses a batch when the enumerator assignment is revoked after challenge issuance, when participant consent is withdrawn after challenge issuance, and when the device is revoked after challenge issuance. Each rejection must leave the interview revision unchanged and the corresponding challenge unconsumed.
- Consent withdrawal remains one-way and immutable in the synthetic test; the fixture supplies the required withdrawal scope and channel and does not attempt to restore consent.
- The same run passed cryptographic helper parity, encrypted IndexedDB queue tests, signed sync-client/lost-receipt recovery tests, P-256 proof verification, SDK pin checks and preview syntax checks.
- Earlier related evidence remains: CodeQL run `48789807002` passed on commit `bdcfe88e6e652174f1142defab2f76a02adb2b0e`; Chromium run `48789367992` passed on `71fc79891464a05d7955dac55d492de5b24b741e`.

These are synthetic disposable-database, mocked-handler and browser automation checks. They do not constitute live Supabase Auth/HTTP integration, physical Android acceptance, independent cryptographic review, ethics approval or production release approval. PR #105 remains draft and unmerged; no hosted migrations or Edge deployment have occurred, and real respondent collection remains disabled.


## Latest device key lifecycle and operational readiness addendum — 2026-12-11

This addendum supersedes earlier statements above that key rotation, queue re-encryption, activation and retirement remain unimplemented.

- Coordinated client/server key rotation is now implemented in the feature branch: server-allocated successor version, proof of possession, independent approval, versioned local key slots, crash-safe per-item ciphertext migration, signed canonical activation manifest, server-side atomic activation, and safe idempotent activation retry.
- Activation is blocked while old-version sync challenges remain unconsumed/unexpired. Activation does not itself delete old queue data or local key material.
- Retirement now requires complete journal/target reconciliation, accepted server receipts, ciphertext digest checks, successor-key decryption, payload/receipt binding and canonical payload digest verification. Only after the server confirms retirement does the client atomically remove old source ciphertext, temporary successor copies and the old local key. The transition journal remains for audit.
- Negative tests cover missing independent approval, invalid successor signature, incomplete/blocked retirement, interrupted local receipt persistence and retry after a lost activation response. Successful retirement tests assert old key and both legacy/temporary queue copies are removed only after verified confirmation.
- Latest Playwright/Chromium run 48832522734 and CodeQL run 48832522882 passed on head 6af35bb9cd60487d730251a5a04702587a90c24a. Research database security posture run 48832278349 passed on implementation commit 4e7bb8a8dde1f6bc7107736695cbe490452def7e; the later head commit changes only the browser regression test.
- Added draft operational procedure `DEVICE-INCIDENT-LOSS-AND-RECOVERY-PROCEDURE-DRAFT-v0.1.md` for lost/stolen/compromised devices, revocation, evidence minimisation, unsynchronised-data limits and replacement enrolment. It is not an approved VDC policy.

**Still not accepted:** live Supabase Auth/HTTP integration, physical Android/browser-profile loss and restore drills, independent cryptographic threat-model review, privacy/ethics review, formal governance approvals and production acceptance. Automated tests are synthetic/disposable and do not replace these gates. PR #105 remains draft/unmerged; no hosted migrations or Edge Function deployment have occurred. Real respondent data and fieldwork remain disabled.

## Local Supabase Auth and HTTP integration evidence (2026-12-11)
- Added an isolated local Supabase CLI project under `tests/supabase-http-integration/`; it starts local Postgres, GoTrue Auth, Kong and PostgREST only, with migrations and seed loading disabled. It does not link to or contact a hosted Supabase project.
- Added `tests/research-device-gateway-supabase-http.integration.ts`: it creates a synthetic Auth user through the local Auth admin HTTP API, signs in through the password-token endpoint, calls the real gateway handler with an invalid bearer token (401 expected), and calls it with the valid local access token. The gateway then calls the local PostgREST `has_vdc_permission` RPC; the fixture returns false and the gateway must deny collection with the expected 403.
- Research database security posture workflow `48835681424` passed on commit `808715d6d97eda93a49736eb58bbb3f7c9b45714`. Both the disposable PostgreSQL security/migration job and the new local Supabase Auth/PostgREST HTTP integration job passed. The integration job created and authenticated a synthetic user and verified the gateway's real HTTP client path.
- The same run exposed a duplicated trailing SQL fragment in migration `202612110009_research_device_key_rotation_activation.sql`; it was removed in commit `808715d`, after which the complete database migration/security suite passed.
- Scope limitation: this is genuine local Auth/PostgREST HTTP integration, but the permission function in this narrow harness is a deliberate deny-only fixture. It proves JWT validation and the networked RPC denial path; it does not yet prove the complete live VDC permission engine through GoTrue/PostgREST, all service-role table reads/RPC writes, the deployed Supabase Edge Runtime, hosted project configuration, or physical Android behavior. The full permission-engine semantics remain covered separately by disposable PostgreSQL tests. Hosted migrations/deployments and respondent collection remain disabled.

## Extended local gateway service-role HTTP coverage (2026-12-11)
- Extended the isolated local Supabase fixture with RLS-enabled device/key registry tables granted only to `service_role` for the test path.
- The integration test now seeds synthetic device/key rows through the real PostgREST HTTP API using the local service-role credential, then calls the real gateway retirement-verification route with the synthetic user's valid Auth JWT. The gateway reads the device and key-version records through its service-role Supabase client and returns a verified retirement receipt.
- The test then mutates the old key back to `active` through the service-role REST endpoint and confirms the gateway rejects the inconsistent retirement state with HTTP 409.
- Full Research database security posture workflow `48836219927` passed on commit `fa2c74a0a4a618209ffaecd70c5a086d839f1049`; both PostgreSQL migration/security and local Auth/PostgREST integration jobs passed. The integration step covers Auth user creation/sign-in, invalid-token rejection, authenticated permission-RPC denial, service-role REST writes, gateway service-role reads and fail-closed retirement-state verification.
- The test fixtures are synthetic and isolated. This still does not run the complete production migration set inside local Supabase, execute the full VDC permission engine over Auth/PostgREST, exercise every service-role RPC, or validate hosted Edge Runtime and Android behavior.

## Full VDC permission-engine HTTP integration (2026-12-11)
- Replaced the deny-only permission RPC fixture with the same relational VDC role/permission predicate used by `tests/research-postgres-real-permission-engine.sql`: active user account, approved VDC membership, active and date-valid role assignment, active role, and permission-code match, scoped to the requested VDC. The function remains SECURITY DEFINER with an empty search_path and execution revoked from PUBLIC/anon; only authenticated may execute it.
- The local Auth/PostgREST integration now seeds synthetic VDC, membership, role, assignment and permission rows through the local service-role REST API, then calls `has_vdc_permission` through PostgREST using the actual GoTrue-issued user JWT. It verifies allow in the assigned VDC, deny in another VDC, and deny immediately after the assignment is revoked through REST.
- Full Research database security posture workflow `48838775300` passed on commit `abbec5083ba609e1f54d84c0aea4d2289063b5b2`: disposable PostgreSQL migrations/security and local Supabase Auth/PostgREST integration both passed. An earlier test attempt exposed a TypeScript declaration-order issue; it was corrected before this passing run.
- Scope: the HTTP harness exercises the real permission predicate and gateway Auth/PostgREST clients with synthetic data. It is not a full production schema bootstrapped inside local Supabase and does not prove every Research RPC, hosted Edge Runtime configuration, live VDC records or Android acceptance. No hosted migration/deployment or respondent fieldwork is enabled.

## Permission denial edge cases over local Auth/PostgREST (2026-12-11)
- Extended the successful HTTP integration coverage to verify anonymous execution of `has_vdc_permission` is rejected; inactive roles, pending membership and revoked role assignments each return no permission; and an active approved assignment remains limited to its own VDC.
- Full Research database security posture workflow `48839055221` passed on commit `88ce1e880a5d65a4f670052246c52b771a5d6aa4`, including the disposable PostgreSQL migration/security job and local Supabase Auth/PostgREST integration job. The integration step passed all Auth, gateway, permission allow/deny, service-role REST and key-retirement state checks.
- CodeQL for the preceding implementation commit `abbec5083ba609e1f54d84c0aea4d2289063b5b2` also passed (workflow `48838775306`). CodeQL for this latest test-only extension is still running at the time of this audit update.


## Research sync-challenge gateway HTTP contract coverage (2026-12-11)
- Extended the isolated local Supabase HTTP fixture with a narrowly scoped, synthetic sync-challenge contract: active device registration, assignment/interview eligibility, fieldwork authorization state, consent state, challenge persistence and key-version binding.
- Exercised the actual gateway `/sync/challenge` route using a real GoTrue-issued user JWT and its real Supabase JS Auth/PostgREST clients. The integration verified challenge issuance and returned signed-envelope key version, then verified fail-closed rejection for withdrawn consent, revoked device registration and stale interview revision.
- Research database security posture workflow `48844524165` passed on commit `7586ac9022318c24c8d6facc185d2d26ef3bcd5b`: both disposable PostgreSQL migration/security checks and the local Supabase Auth/PostgREST gateway integration passed. The HTTP integration test reported 1 passed, 0 failed.
- Important boundary: the local sync eligibility tables/RPC are a minimal HTTP contract fixture, not the production Research schema or a substitute for the disposable PostgreSQL migration/runtime tests. The fixture verifies gateway wiring, authentication, service-role RPC invocation, response mapping and fail-closed cases; production SQL approval/consent/assignment semantics remain separately verified in the disposable PostgreSQL suite.
- No hosted project was linked, no hosted migrations or Edge Function deployment occurred, and no real respondent data or fieldwork was enabled. Physical Android acceptance, full local production-schema integration, independent cryptographic/privacy review and formal release approvals remain outstanding.


## Signed sync acceptance and receipt HTTP integration (2026-12-11)
- Expanded the isolated local Supabase HTTP harness through the actual `/sync/accept` and `/sync/receipt/verify` gateway routes.
- The Deno integration test generates a fresh non-extractable P-256 signing key pair, stores only the public JWK and its computed SHA-256 fingerprint in the local synthetic device registration, and signs the gateway-issued canonical envelope.
- The real gateway verifies the P-256 proof, nonce digest and canonical payload digest before calling the service-role PostgREST RPC. The local-only acceptance fixture then persists a synthetic receipt and consumes the challenge.
- Verified rejection of malformed signature material, successful batch acceptance and receipt persistence, exact idempotent retry after consumption, receipt verification through the gateway, and rejection of altered response content.
- Research database security posture workflow `48846505261` passed on commit `2236d6009a673a11a52bd8acb4f97b9626929daa`: disposable PostgreSQL migration/security checks and local Supabase Auth/PostgREST gateway integration both passed; the HTTP integration reported 1 passed, 0 failed.
- The local acceptance RPC/table are a deliberately minimal HTTP contract fixture. They validate authentication, gateway cryptographic verification, RPC wiring, idempotent receipt mapping and persistence. They do not replace the separate disposable PostgreSQL tests of the full production response/consent/assignment schema and transaction semantics.
- No hosted project was linked, no hosted migration or Edge Function deployment occurred, and no real respondent data or fieldwork was enabled. Physical Android acceptance, full production-schema HTTP integration, independent cryptographic/privacy review and formal release approvals remain outstanding.


## Device enrolment proof HTTP integration (2026-12-11)
- Extended the isolated local Supabase Auth/PostgREST harness through the actual `/enrolment/start` and `/enrolment/verify` gateway routes.
- Synthetic assignment, study, authorization, approved instrument, active account and approved membership rows are seeded through service-role PostgREST. The gateway then performs its normal authenticated permission RPC and scoped service-role reads before calling the local gateway-only enrolment RPC.
- The test generates fresh non-extractable P-256 signing/agreement keys, submits only public JWKs, receives the server challenge, signs the canonical enrolment envelope, and verifies the gateway's proof validation and service-role completion RPC.
- Verified malformed proof rejection, successful proof completion, durable `pending_approval` state with verification timestamp/reference, and safe exact proof retry without advancing approval state.
- Research database security posture workflow `48847190434` passed on implementation/test commit `4b91829ddbb2f0168fb90e7e14a57b56b6a7f471`: both disposable PostgreSQL migration/security checks and local Supabase Auth/PostgREST gateway integration passed; HTTP integration reported 1 passed, 0 failed.
- This is a minimal synthetic HTTP contract fixture, not a production-schema substitute. Independent device-manager approval/rejection/revocation still has its own database security tests; the local HTTP fixture currently stops at `pending_approval`. No hosted deployment, live migration, or real-data fieldwork is authorised.


## Independent device-manager approval and revocation HTTP integration (2026-12-11)
- Extended the isolated local Supabase harness to exercise the authenticated `research_decide_device_registration` RPC over PostgREST with separate GoTrue users.
- The enrollee's own synthetic account is given the device-management capability only in this fixture to prove self-approval is rejected. A separate synthetic VDC manager then independently approves the proof-verified device; the test confirms the server records the distinct approver identity and approval timestamp.
- The same independent manager is required to provide a meaningful revocation reason; missing/short reason is rejected, and a valid reason revokes the device with actor, timestamp and reason persisted.
- Research database security posture workflow `48847561901` passed on commit `039c07b6f8bd4ee6abc730c565544c9a2e32585c`: disposable PostgreSQL migration/security checks and local Auth/PostgREST HTTP integration both passed; HTTP integration reported 1 passed, 0 failed.
- This synthetic manager fixture tests the real permission predicate and self-approval boundary but does not change production role assignments or authority. The fixture is not a complete production-schema substitute. No hosted deployment, live migration, or real-data fieldwork is authorised.


## CodeQL confirmation for enrolment and device-manager HTTP tests (2026-12-11)
- CodeQL security analysis workflow `48847555538` passed on test implementation commit `2b7ba509844773b28353c4e3f8eed08e8f55c868`.
- The companion Research database security posture workflow `48847561901` passed on the subsequent fixture commit `039c07b6f8bd4ee6abc730c565544c9a2e32585c`; both PostgreSQL and local Auth/PostgREST jobs passed.
