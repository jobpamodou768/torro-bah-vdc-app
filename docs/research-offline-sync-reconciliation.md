# Research Offline Sync — Reconciliation and Security Design

Status: design/reconciliation only. No respondent-data schema, device key, Edge Function, fieldwork activation, or production data path is created by this document.

## 1. Why the existing sync test cannot be treated as an implementation contract

The repository contains `tests/research-device-sync-runtime.sql`, but the connected preview database and the current migration chain do not contain its expected interview/response/device-sync schema. The test is therefore not executable against the current Research schema.

The test also assumes a legacy questionnaire model:
- `research_questionnaires`
- `research_questionnaire_versions`
- `research_questions`
- `research_study_instruments`

The current deployed migration chain instead has a versioned `research_instruments` registry. It stores `study_id`, `instrument_code`, `instrument_version`, `question_schema`, `status`, creator and independent approval fields. Migration 009 requires each question to include a stable question id, human-readable label, supported response type and required flag. There is no deployed `research_questionnaire_versions` table.

The old runtime test must not be used as the source of truth for a new schema. It must be replaced or explicitly migrated to the current model before it is wired into CI.

## 2. Current deployed records that the sync design must respect

The connected preview database currently contains the following relevant structures:

- `research_studies`: VDC-scoped study registry; study lifecycle and creator.
- `research_instruments`: VDC- and study-scoped instrument version, JSON question schema, draft/submitted/approved/rejected/retired status, independent approver.
- `research_fieldwork_authorizations`: distinct fieldwork request/decision/revocation gate, date range and safeguards evidence.
- `research_enumerator_assignments`: named enumerator, fieldwork authorization, training and safeguarding evidence, date range and status.
- `research_participant_consents`: pseudonymous participant reference, consent protocol/version/decision/method, withdrawal state.
- Append-only event tables for studies, instruments, fieldwork, enumerator assignments and consent.
- VDC permissions and RLS policies are already used by these features.

Important distinctions:
- Study approval does not authorise fieldwork.
- Instrument approval does not authorise fieldwork.
- Fieldwork authorisation does not itself assign an enumerator.
- Consent is recorded separately and may be withdrawn.
- Device registration must not grant fieldwork permission.
- A sync batch must re-check all relevant conditions at acceptance time, not rely only on a check performed when a device or challenge was issued.

## 3. Proposed data relationship (not yet a migration)

A future response/interview model must reference the current deployed identifiers, not recreate parallel questionnaire tables:

1. A response session belongs to exactly one `vdc_id`, `study_id`, approved `research_instruments.id`, and current fieldwork authorization.
2. The assigned enumerator and their active assignment are checked against the same VDC, study and authorization.
3. The consent reference is checked against the same VDC/study/authorization and must be agreed, not withdrawn, and compatible with the approved consent protocol/version.
4. Each answer references a question id present in that exact instrument's immutable approved `question_schema`.
5. Store an instrument content digest with the session so a changed or retired instrument cannot silently reinterpret an offline response.
6. Participant references remain pseudonymous. Do not introduce respondent names, contact details, addresses, raw identifiers, or plain hashes of identifying values into sync payloads or audit logs.
7. Every parent/child relationship uses composite VDC foreign keys and all read/write paths enforce the existing VDC permission engine and RLS boundary.

The exact interview and answer table shape must be derived from the approved question schema contract and the existing consent semantics. It must not copy the old test's legacy columns without review.

## 4. Device identity and cryptographic protocol requirements

A future implementation should use a device-held asymmetric signing key, with the private key never uploaded or stored by the server. A candidate is WebCrypto ECDSA P-256 with SHA-256, subject to browser compatibility and independent security review.

Required protocol properties:

- Device enrollment is authenticated and bound to one user and one VDC; approval/revocation is explicit and audited.
- Registration proves possession of the private key through a fresh, short-lived, single-use server challenge.
- The server stores only the public key, its validated fingerprint, key version, status and lifecycle metadata.
- Each sync challenge is random, expires quickly, is bound to the device, VDC, response session, expected revision, batch id and exact payload digest, and is consumed atomically once.
- The client signs a rigorously specified canonical byte representation binding the challenge nonce and all batch metadata/digest. Canonicalisation must be shared and tested across browser and server runtimes.
- Server-side verification occurs in a trusted Edge Function (or equivalent trusted server), never in client JavaScript and never by trusting a client-supplied `signature_valid=true` flag.
- The trusted server verifies the key is active and approved, the authenticated user/device binding, challenge expiry/consumption, payload digest, signature, and current fieldwork/assignment/consent/instrument gates before calling a narrowly scoped database transaction.
- The database transaction validates each answer against the exact approved instrument schema, applies the batch atomically, increments a revision, consumes the challenge and appends an audit event.
- Exact retries of a previously accepted batch return the original receipt without duplicating answers or incrementing revisions. Reuse of a batch id with different content is rejected.
- Device revocation, assignment suspension/revocation, fieldwork revocation, consent withdrawal, or permission removal blocks any later acceptance.
- Public/anonymous clients cannot invoke privileged sync RPCs. Service-role credentials never appear in the browser bundle.

The offline browser key-storage and local-data protection model is a separate acceptance gate. A non-extractable WebCrypto key is not, by itself, proof of hardware-backed storage, resistance to device compromise, or safe persistence across browser data loss. The product must clearly handle unsupported browsers, lost devices, key rotation and recovery without silently falling back to weaker authentication.

## 5. Required CI coverage before deployment

The obsolete runtime test must be replaced with tests that apply the current migration chain in a disposable PostgreSQL fixture and exercise:

- cross-VDC session, device, instrument, assignment, consent and response isolation;
- anonymous/unauthenticated denial and exact permission checks;
- approved instrument/version/digest binding and strict answer field/type validation;
- consent agreed/declined/withdrawn handling and protocol/version compatibility;
- current fieldwork dates/status and assignment dates/status at sync acceptance;
- device enrollment proof, approval, revocation and key-version lifecycle;
- valid signature, invalid signature, altered payload, altered metadata and canonicalisation edge cases;
- expired, unknown, consumed and replayed challenges;
- batch idempotency, changed-payload retry rejection and concurrent revision conflicts;
- atomic rollback on any invalid answer;
- append-only device and sync audit events without respondent-identifying content;
- no response write path reachable by a browser client that bypasses trusted signature verification.

A separate Edge Function test suite must exercise actual WebCrypto signature verification. SQL-only tests cannot prove cryptographic verification.

## 6. Deployment boundary

This document changes no database objects or live records. No migration is to be applied to the connected preview project until the reconciled schema, database tests, browser/Edge cryptographic tests, RLS/permission tests and independent security review are complete.

Research fieldwork, respondent collection, device sync and publication remain disabled pending their separate governance and technical authorisations.
