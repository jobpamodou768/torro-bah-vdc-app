# Research Community Intelligence — Encryption Key Lifecycle and Secure Offline Storage Design

## Status and scope

This document defines the security architecture required before the Research, Statistics & Community Intelligence module may collect real respondent or household data. It is a design gate, not evidence that cryptography, device storage, recovery, or secure deletion has been implemented.

The design applies to private respondent identity, sensitive answers, and any ordinary answer that can identify a person directly or by linkage. It does not authorise collection, change VDC permissions, or approve a retention period. No production keys or real personal data belong in the prototype or CI fixtures.

## Security objectives

1. Plaintext respondent identity and sensitive answers are never stored in Supabase tables, browser localStorage, service-worker caches, application logs, analytics, crash reports, or URLs.
2. Supabase receives only authenticated, integrity-protected ciphertext for protected fields. Database encryption at rest remains an additional layer, not a replacement for client-side encryption.
3. A stolen database, backup, or offline device should not by itself reveal protected respondent content.
4. Key access is scoped to one VDC and one purpose; compromise or offboarding in one VDC must not expose another VDC.
5. Key rotation, device loss, recovery, consent withdrawal, and retention expiry have explicit, testable procedures.
6. The system never claims secure erasure from backups, exports, screenshots, or unmanaged devices unless those copies are separately addressed and verified.

## Data classification and encryption boundary

| Class | Examples | Required handling |
|---|---|---|
| Public configuration | Published questionnaire wording, non-sensitive options | Normal authenticated access; integrity/version checks |
| Operational metadata | Study IDs, assignment IDs, status, timestamps | Minimise; tenant-scoped RLS; avoid respondent-identifying labels |
| Protected response content | Names, contact details, household links, precise location, sensitive answers | Client-side authenticated encryption before persistence or transmission |
| Cryptographic material | Data-encryption keys, recovery material, device wrapping keys | Never persist plaintext in application databases or ordinary browser storage |

Use envelope encryption. Generate cryptographically random 256-bit data-encryption keys (DEKs) for a defined VDC/study key scope. Encrypt protected records with an authenticated-encryption construction such as AES-256-GCM using a fresh, unique 96-bit nonce per encryption under each key. Bind immutable context as authenticated additional data (AAD), including VDC ID, study ID, record ID, field purpose, schema/version, and key version. Reject ciphertext whose AAD context does not match the record being opened.

A key-encryption key (KEK) wraps DEKs. The KEK must be held by a managed key service or a separately reviewed recovery mechanism; it must not be stored beside the ciphertext or embedded in JavaScript, SQL, source control, build artifacts, or environment values exposed to the client. The precise KMS provider and deployment boundary remain undecided and are a release blocker.

Do not invent cryptography or implement custom algorithms. Use vetted platform cryptographic APIs and a reviewed, version-pinned library where required. Never reuse a GCM nonce with the same key. Include algorithm, key version, nonce, ciphertext format version, and AAD schema version in the envelope metadata. Validate lengths and versions before decryption.

## Key hierarchy and ownership

- Each VDC has an independent cryptographic tenant boundary. No shared global DEK across VDCs.
- A VDC key administrator role may request lifecycle operations but cannot read respondent content solely by virtue of administering accounts.
- The application service may request a narrowly scoped unwrap operation only after server-side authentication, active VDC membership, study assignment, purpose checks, and access-event recording.
- Separate key administration from research interviewing, response review, and disclosure approval. No person should silently gain all capabilities through a broad system-admin flag.
- The VDC must formally designate at least two trusted key custodians and approve succession, emergency access, and recovery procedures before live use. The app must not assume that the Secretary, Chairperson, or Treasurer automatically has key-custodian authority.
- A user's role removal, device revocation, or account suspension must immediately block future key unwrap requests. It cannot revoke plaintext or keys already copied to an unmanaged device; offline exposure must be treated as a residual risk.

## Device enrolment and local storage

### Android native application

Prefer a native Android Keystore-backed, non-exportable device wrapping key, hardware-backed when the device supports it. Use it to wrap a short-lived or device-scoped local DEK. Require device authentication for sensitive unlock where supported. Record device enrolment and revocation server-side. Do not assume every Android device has hardware-backed storage.

### PWA / browser fallback

Browser support and security properties vary. Use WebCrypto for cryptographic operations and IndexedDB only for encrypted payloads and wrapped key material. Do not store plaintext keys in localStorage, sessionStorage, Cache Storage, service-worker assets, or source code. A non-extractable CryptoKey may be stored using structured cloning where supported, but browser-profile compromise, device compromise, browser reset, and implementation differences remain relevant risks.

A PWA fallback must not claim the same assurance as Android Keystore. If the browser cannot safely support the selected key-wrapping and recovery design, disable offline access to protected fields on that device rather than silently downgrade to plaintext or a hard-coded key.

### Offline record lifecycle

1. Authenticate online and verify active account, VDC, study assignment, and device status.
2. Obtain only the scoped key material required for the authorised task, through the reviewed unwrap path.
3. Decrypt in memory only when the user opens the assigned form or record.
4. Encrypt each protected field or record before writing it to IndexedDB.
5. Persist ciphertext, nonce, AAD/version metadata, and sync state; never persist plaintext respondent identifiers or sensitive answers.
6. On sync, transmit ciphertext plus integrity/version metadata over TLS. The server rechecks account, VDC, assignment, questionnaire version, and idempotency. Client encryption does not replace server authorisation.
7. After acknowledged sync, delete the local pending copy according to the approved device policy. Treat browser/device storage deletion as best-effort, not guaranteed forensic erasure.
8. On logout, lock the app and clear in-memory plaintext and temporary buffers. Keep only encrypted pending work if the user explicitly chooses a supported offline handoff; otherwise require a safe sync or discard decision. Never silently discard unsynced interviews.

## Recovery, rotation, revocation, and device loss

### Recovery

- Generate recovery material using a cryptographically secure random generator. Never derive the only recovery key from a short PIN or ordinary password.
- Recovery material must be shown once, with clear instructions for offline custody. Do not send it by email, SMS, chat, or store it in the same database as encrypted records.
- Require dual-custodian approval for VDC-level recovery. Evaluate a threshold scheme or managed KMS multi-party approval; do not implement a home-grown split-key scheme.
- Recovery should re-wrap existing DEKs under a new KEK or authorised recovery key without exposing plaintext respondent data to administrators.
- Test recovery from a clean device and a clean browser profile before launch. If recovery material is lost and no approved recovery route exists, state clearly that protected data may be unrecoverable.

### Rotation

- Maintain explicit key states: pending, active, decrypt-only, revoked, destroyed (where destruction is verifiable).
- Rotate the KEK by re-wrapping DEKs where possible; this avoids decrypting and re-encrypting every response.
- Rotate DEKs when compromise is suspected or cryptoperiod policy requires it. Re-encrypt affected records in a controlled background process, verify counts and integrity, then retire the old key only after recovery and backup dependencies are reviewed.
- Store key version on every protected envelope. Never overwrite a key version or silently reinterpret old ciphertext.
- Rotation and revocation events must be append-only audited with actor, approvers, scope, reason, timestamps, affected key versions, and outcome. Do not log key bytes or plaintext.

### Lost or compromised device

1. Revoke the device enrolment and its ability to request unwrap operations.
2. Revoke or suspend the user's session and investigate account compromise.
3. Mark any device-held key as potentially exposed; assess whether the affected DEK/KEK scope requires rotation.
4. Identify encrypted but unsynced records. Recover them only through the approved recovery workflow; do not bypass device protections.
5. Record incident scope, custodians, actions, and unresolved offline exposure.
6. If the device is offline, revocation takes effect when it next connects. The system cannot remotely erase data from a disconnected or unmanaged device; disclose this limitation.

## Sync, integrity, idempotency, and conflict handling

- Use TLS for all network communication.
- Each batch has a random client-generated idempotency ID, a stable interview ID, questionnaire version, monotonic revision, and payload fingerprint over the canonical encrypted envelope.
- Repeated submission with the same idempotency ID and identical fingerprint returns the original result. Same ID with different content is rejected.
- Stale revisions are rejected or sent to a controlled conflict-resolution queue; never overwrite newer answers silently.
- The server verifies tenant, active assignment, instrument version, status transition, and payload shape before accepting ciphertext.
- Bind ciphertext to its intended VDC/study/interview/field via AAD to prevent copy-and-paste substitution across records.
- Do not include protected values in exception messages, telemetry, analytics, request URLs, or CI output.

## Backup, export, deletion, and retention

- Backups containing ciphertext remain sensitive because key compromise can expose them. Restrict access, encrypt backups, define retention, and test restore with key-version compatibility.
- Key backup and data backup must be independently controlled. A database restore without the corresponding authorised key-recovery path must not expose plaintext.
- Consent withdrawal and due retention erasure must invalidate live identity links and remove live raw payloads as already specified. They must also create a tracked downstream-copy task for exports, downloaded reports, device copies, and backups.
- Do not claim that deletion from a live database instantly deletes immutable backups or offline copies. Define backup expiry and cryptographic-erasure policy with the selected KMS and hosting provider, and verify it in restore/expiry tests.
- Aggregates already published are not automatically recalled by respondent withdrawal. Disclosure review must assess whether a published output can still identify a respondent and whether correction, suppression, or withdrawal is necessary.
- Any export containing small cells or respondent-level detail must be separately authorised, watermarked where appropriate, access-logged, time-limited, and excluded by default.

## Audit and monitoring

Record key creation, activation, unwrap requests, denials, recovery, re-wrapping, rotation, revocation, device enrolment/revocation, and key retirement. Each event should include VDC scope, key version, actor, approver(s) where required, device identifier, purpose, result, and correlation ID. Audit records must never contain key material, plaintext, recovery phrases, or raw protected payloads.

Alert on unusual unwrap volume, cross-VDC scope mismatch, repeated failed decryptions, unexpected device changes, and recovery/rotation outside approved windows. Security alerts must avoid exposing respondent content.

## Required implementation and verification gates

| Gate | Acceptance evidence | Status |
|---|---|---|
| KMS/provider selection and threat model | Documented provider, trust boundary, cost, region, availability, key ownership and failure modes | Not started |
| Cryptographic envelope implementation | Reviewed library/API, unique nonce tests, AAD binding tests, tamper and wrong-context rejection | Not started |
| Android device key storage | Keystore integration, non-exportability checks, device-auth policy and supported-device matrix | Not started |
| PWA secure fallback | Browser compatibility tests; no plaintext fallback; unsupported browsers block protected offline mode | Not started |
| IndexedDB protection | Inspection proves only ciphertext and wrapped keys persist; cache/log/localStorage scans are clean | Not started |
| Recovery and succession | Dual-custodian recovery on clean device; lost-recovery and custodian-offboarding scenarios | Not started |
| Rotation and revocation | KEK re-wrap and DEK re-encryption tests; revoked device cannot unwrap; old versions remain controlled | Not started |
| Offline sync resilience | Duplicate, stale revision, interrupted sync, clock skew, and cross-tenant substitution tests | Not started |
| Backup and erasure | Restore/expiry tests prove documented behaviour; no unsupported secure-erasure claim | Not started |
| Independent security review | Threat model, code review, penetration test and release sign-off | Not started |

## Explicit non-goals and current limitations

- This design does not select a KMS provider or approve any cloud spend.
- It does not implement encryption, key generation, recovery, IndexedDB integration, native Android Keystore access, or secure deletion.
- Synthetic CI ciphertext tests do not prove cryptographic correctness or key custody.
- No role receives key-custodian permissions by default.
- No real Torro Bah respondent, household, health, religion, ethnicity, disability, or income data may be entered into the prototype.
- No SQL is to be applied to either existing Supabase project as part of this design stage.

## Decisions required before implementation

1. Select a KMS / key custody provider after comparing a no-cost development route with production availability, region, pricing, and export/recovery constraints.
2. Approve the VDC's key-custodian appointment and dual-control succession policy through the proper VDC governance process.
3. Decide whether protected offline collection is permitted on PWA-only devices or limited to the Android native app until equivalent assurance is demonstrated.
4. Approve device lock, local pending-data expiry, and lost-device incident procedures.
5. Define backup retention and downstream export handling alongside the VDC-approved respondent retention policy.
