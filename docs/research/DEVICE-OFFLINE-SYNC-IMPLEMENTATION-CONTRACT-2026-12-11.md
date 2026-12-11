# Research device security and offline synchronisation contract

**Status:** engineering contract; not an implementation or release approval  
**Date:** 2026-12-11  
**Scope:** synthetic development only. No respondent-response data is authorised by this document.

## Release boundary

The Research preview currently does not contain an accepted deployed device enrolment service, signed sync gateway, respondent-data capture workflow, or end-to-end device sync workflow. A local encrypted IndexedDB queue library and device proof primitives have synthetic automated tests, including headless Chromium persistence/reload and account-isolation checks; they are not yet connected to authorised respondent collection or a sync endpoint. Physical Android-device testing and live-like Edge HTTP integration remain outstanding. A service-worker cache is only an application-asset cache; it is not an encrypted data queue. Do not describe offline collection or sync as implemented until every gate below passes.

No migration in this workstream may be applied to the hosted Supabase project without explicit owner approval. No real-data fieldwork, response capture, AI processing, or statistical publication is enabled by this contract.

## Security principals and scope

Every device registration is bound to all of:
- one authenticated Supabase user;
- one VDC;
- one approved study;
- one active enumerator assignment and fieldwork authorisation;
- one unique device identifier and key version.

A device is not a substitute for user authentication or fieldwork authorisation. Collection requires the explicit `collect_research` capability granted to the `research_enumerator` role, plus an active assignment for the exact study and fieldwork authorisation. The role grant alone never authorises collection. The Edge enrolment gateway and interview create/submit RPCs recheck the current collection permission; the planned sync transaction must also recheck it at batch acceptance. Revocation or permission removal takes effect on the next server request.

A device must never gain access to a different VDC, study, assignment, respondent, or instrument by changing client-supplied identifiers.

## Cryptographic profile

1. Use Web Crypto ECDSA P-256 with SHA-256 for device proof signatures. The signing private key is generated in the browser as non-extractable. Only its public JWK and a server-computed SHA-256 fingerprint are registered. The browser profile is labelled `browser_non_hardware`; do not claim hardware-backed storage unless a platform attestation mechanism independently proves it.
2. Use a separate ECDH P-256 key pair for key agreement. Do not reuse the signing key for ECDH. Public keys are validated for curve, coordinate encoding, algorithm, use and fingerprint; private keys are never uploaded.
3. A cryptographic enrolment challenge is unpredictable, short-lived, one-use and bound to the authenticated user, VDC, proposed device, both public-key fingerprints, key version and enrolment purpose. The Edge Function verifies the signature before a device can be marked proof-verified. Administrative approval is a separate step and is not implied by proof of possession.
4. Derive a separate non-extractable AES-256-GCM queue key from the device's non-extractable ECDH P-256 private key and its public key using HKDF-SHA-256. Bind HKDF info to user, VDC, study, assignment, device and key version; store a random 32-byte KDF salt with the local device record. The resulting AES key is distinct from the ECDH and signing keys. Encrypt queued records with AES-GCM using a fresh 96-bit nonce for every encryption. Authenticated additional data binds ciphertext to user, VDC, study, assignment, device, queue item, schema version and key version. Never reuse a nonce with the same AES-GCM key.
5. Keep the queue encryption key cryptographically separate from signing and ECDH keys. Persist only non-extractable CryptoKey objects, public JWKs, KDF salt and encrypted queue data in IndexedDB. Do not persist plaintext queue keys in local storage, logs, URLs, analytics or crash reports. Capability failure must disable offline capture rather than silently downgrade.
6. Browser storage is not hardware secure. The UI must disclose that device compromise, browser-profile loss, malware, or physical access may expose locally unlocked records. Clear decrypted memory and local session material on sign-out, account switch, device revocation and explicit lock. Do not promise reliable secure deletion from flash storage.

## Signed sync protocol

1. The client serialises the batch with a deterministic canonical JSON algorithm and computes SHA-256 over the exact UTF-8 bytes. The signed envelope includes protocol version, device ID, key version, VDC ID, study ID, assignment ID, interview ID, expected revision, batch UUID, payload digest, challenge ID, nonce and issue/expiry timestamps.
2. The server authenticates the Supabase JWT, checks all current permissions and assignment constraints, issues a cryptographically random 32-byte challenge, stores only its SHA-256 digest and the payload digest, and returns the raw nonce once. Challenges expire quickly (target five minutes) and are single-use.
3. The Edge Function verifies the ECDSA signature against the currently approved, non-revoked device public key, validates canonical envelope fields and payload digest, then invokes a narrowly scoped database transaction. A caller must not be able to invoke a service-role-only SQL function directly.
4. The database transaction rechecks all authorisation and binding constraints, validates every response field against the exact approved instrument/question schema, checks consent and interview revision, prevents undeclared fields and cross-tenant references, writes all accepted records atomically, consumes the challenge and appends immutable audit events.
5. A repeated batch UUID with the same payload digest returns the original receipt without writing or incrementing a revision. Reuse of a batch UUID with a different digest is rejected. A consumed challenge cannot be replayed. Stale revisions return a conflict requiring explicit review; never silently overwrite or last-write-wins.
6. Failed validation does not partially write response rows or consume a challenge. Invalid signatures, malformed payloads, expired challenges, revoked devices and removed permissions are rejected. Rate limits and payload-size limits apply at the gateway.

## Local queue and conflict behaviour

- Queue entries are encrypted before persistence. Store only ciphertext, nonce, authenticated context, protocol metadata and opaque IDs.
- Show queued, sending, accepted, retryable failure and conflict states separately. A successful local save is not a server receipt.
- Retry the exact same immutable batch ID and bytes after network failure. A changed payload requires a new batch ID and a new challenge.
- A server receipt includes batch ID, payload digest, accepted count, new revision, server timestamp and audit reference. Verify receipt-to-batch binding before deleting the local ciphertext.
- Conflicts are presented for authorised human resolution; no automatic merge of conflicting respondent answers.
- Device revocation blocks further sync and requires a controlled, audited local data disposition. Lost-key recovery must not bypass consent or authorisation. There is no plaintext server-side key escrow.

## Required database objects and RPC boundary

The migration sequence must add, with tenant-scoped foreign keys and RLS:
- device registrations (user/VDC, label/platform, ECDH public JWK/fingerprint, ECDSA public JWK/fingerprint, key version, assurance level, status, proof verification and independent approval/revocation metadata);
- append-only device events;
- one-use sync challenges (nonce digest, payload digest, actor/device/VDC/study/assignment/interview/batch/revision bindings, expiry and consumption timestamps);
- idempotent sync batch receipts (unique device + batch ID, payload digest and result metadata).

Direct client INSERT/UPDATE/DELETE on these tables is denied. Authenticated users receive only narrowly scoped reads. Mutations occur through audited SECURITY DEFINER RPCs or the Edge gateway, with pinned empty search_path, explicit role grants, explicit tenant and actor checks, and no PUBLIC/anon execution. Trigger functions are not callable as RPCs. Database functions accept verified gateway identity only through a protected boundary; a client-set JWT claim or arbitrary parameter must never be treated as proof of a cryptographic signature.

The existing aspirational SQL test `tests/research-device-sync-runtime.sql` specifies expected replay, expiry, idempotency, payload-shape, permission-revocation, device-revocation and audit behaviours. It currently does not prove ECDSA verification and must not be considered passing until its complete prerequisite migrations and an actual Edge HTTP test are present.

## Mandatory test matrix

### PostgreSQL transaction tests
- exact VDC/study/assignment/instrument binding; cross-VDC and cross-study attempts;
- missing, inactive, expired or revoked assignment/fieldwork authorisation;
- user membership/permission removal between challenge and acceptance;
- device approval missing, device revoked, wrong key version;
- malformed public JWK, fingerprint mismatch, invalid signature and wrong algorithm;
- nonce digest, payload digest, expiry, one-use and replay checks;
- duplicate batch with same digest returns same receipt; same batch ID with changed digest is rejected;
- malformed JSON, extra keys, wrong question, wrong answer type, sensitive-field classification and payload-size boundaries;
- stale interview revision and conflicting batch;
- atomic rollback on every failed validation;
- immutable append-only device/audit history and RLS tenant isolation.

### Edge Function HTTP tests
- valid JWT + valid device signature succeeds only for the bound active assignment;
- invalid signature, altered envelope, altered body, expired challenge, replay, revoked device and permission removal fail;
- JWT subject cannot be spoofed by body fields;
- CORS, content type, request size, rate limiting and error redaction;
- no secret/private key in response, logs or database;
- gateway cannot be bypassed by direct authenticated/anon RPC invocation.

### Browser/Playwright tests
- signing and ECDH keys are non-extractable; unsupported Web Crypto/IndexedDB disables offline mode;
- AES-GCM nonce uniqueness and AAD binding; ciphertext-at-rest assertions;
- offline queue survives reload but is unreadable without unlocked key;
- sign-out/account switch clears unlocked state; device revoke stops sync;
- retry preserves exact batch bytes and batch ID; server receipt is verified before queue deletion;
- conflict is visible and requires explicit human resolution;
- accessibility, mobile layout, offline/online transitions and user-facing disclosure.

### Release acceptance
All tests above must be wired into required CI workflows and pass on a clean disposable PostgreSQL database and browser environment. Add independent code review of cryptographic protocol, threat model and data-protection controls. Conduct restore/lost-device drills and review participant consent, retention, deletion, ethics and incident response. Only then may the VDC separately approve a limited, supervised pilot. Production deployment and real respondent collection require explicit owner approval and the applicable governance approvals.

## Explicit non-goals

This contract does not yet implement accepted production device registration, response capture, signed batch upload, server-side sync acceptance, reporting, AI processing or production deployment. The current development branch contains initial database registration/challenge tables and RPCs, an Edge enrolment proof gateway, P-256/HKDF/AES-GCM primitives, and an IndexedDB queue library. Synthetic database and mocked-handler HTTP tests pass, including valid and altered P-256 proofs; Playwright/Chromium persistence tests also pass. These components have not passed live Supabase HTTP integration, physical-device/browser-profile testing, cryptographic threat-model review or operational recovery acceptance. The contract defines the acceptance boundary so partial work cannot be mistaken for a secure completed system.


## Implementation status addendum — 2026-12-11

This addendum supersedes earlier statements in this contract that the signed sync endpoint, server acceptance transaction and queue/receipt client do not yet exist. It does not waive any release gate.

### Present in the unmerged development branch

- Device registration persistence, gateway-only enrolment challenge/proof RPCs, independent device approval/revocation, and a P-256 proof-verifying Edge gateway are implemented.
- Signed sync challenge issuance and batch acceptance are implemented in the Edge gateway and service-role-only database transaction. The transaction binds the active device, user, VDC, study, assignment, fieldwork authorization, approved instrument, active consent, interview revision and response schema.
- The client encrypts queued data in IndexedDB, signs a server-bound envelope, verifies the complete receipt binding and deletes ciphertext only after decrypting the original payload and recomputing its digest. Lost HTTP receipts are recovered from the durable server batch receipt rather than resending the batch.
- Disposable CI run `48790442910` passed the PostgreSQL migration/security chain, gateway type-check, mocked-handler HTTP/P-256 signature tests, synthetic device lifecycle test, crypto parity, encrypted IndexedDB queue, signed sync/lost-receipt recovery, P-256 proof verification, SDK pin and syntax checks.
- Synthetic database lifecycle tests explicitly reject batch acceptance after assignment revocation, one-way consent withdrawal or device revocation between challenge issuance and acceptance. Rejections leave the interview revision unchanged and the challenge unconsumed.
- CodeQL run `48789807002` passed on gateway application code commit `bdcfe88e6e652174f1142defab2f76a02adb2b0e`; Chromium/Playwright run `48789367992` passed on commit `71fc79891464a05d7955dac55d492de5b24b741e`.

### Remaining implementation and acceptance gates

- **Key rotation is not implemented.** The current queue-key derivation binds the key version, but there is no accepted end-to-end key rotation/re-encryption workflow. The design, state machine, rollback rules, staged re-encryption protocol, IndexedDB versioned-key model and acceptance tests are documented in [DEVICE-KEY-ROTATION-AND-LOSS-RECOVERY-DESIGN-2026-12-11.md](./DEVICE-KEY-ROTATION-AND-LOSS-RECOVERY-DESIGN-2026-12-11.md). Never discard the old key or ciphertext until all required batches are accepted and the new key has been independently verified.
- **Lost-device/key recovery is not implemented.** No plaintext key escrow or automatic recovery bypass is permitted. The VDC-approved incident, revocation, replacement-device and unsynced-data disposition procedure is specified in [DEVICE-KEY-ROTATION-AND-LOSS-RECOVERY-DESIGN-2026-12-11.md](./DEVICE-KEY-ROTATION-AND-LOSS-RECOVERY-DESIGN-2026-12-11.md).
- **Permission removal between challenge issuance and acceptance is tested at the database level.** The synthetic runtime test removes `collect_research` after challenge issuance and verifies the acceptance transaction rejects without consuming the challenge or advancing the interview revision.
- **Client-side permission-revocation handling is tested.** When the server rejects acceptance with `ACTIVE_RESEARCH_COLLECTION_PERMISSION_REQUIRED` after challenge issuance, the encrypted queue item remains present and is moved to `conflict` for human review; no ciphertext deletion occurs. Research database security workflow `48791733411` and CodeQL workflow `48791733465` passed on implementation commit `55e442784b7f81cbc68578cc5232e4fa7f8e81ee`.
- **Per-item concurrent sync exclusion is implemented and tested in the unmerged branch.** IndexedDB schema version 2 adds a dedicated `sync_leases` store. An atomic read-write transaction grants one owner token per queue item with a five-minute expiry; a competing tab/connection receives `QUEUE_ITEM_SYNC_IN_PROGRESS`. Release is bound to the owner token, and an abandoned lease expires to permit recovery. The regression test holds the first sync at challenge issuance while a second sync attempts the same item, then verifies only one challenge and one acceptance request occur. A second test proves an active lease blocks another owner, an expired lease can be reclaimed, and the stale owner cannot release the successor's lease. Research database security workflows `48792892232` (commit `1cd46c5a559c6a2448817d981a0cf426efc0a5ba`) and `48793112693` (commit `54f0cdd8d7eb4f2341e1db38eb7612abd586dc0f`) passed. A separate migration regression test creates a v1 database with a synthetic queued ciphertext row, upgrades through the production opener, and confirms the row is retained while the v2 lease store is added; the full Research database security workflow `48793476984` passed on commit `88e03963faf1b56cd75b1060343bbc466482b284`. This does not replace server-side batch idempotency; suspended-tab and crash/restart recovery remain part of broader operational acceptance.
- **Stale-tab database upgrade handling is implemented and tested.** A current connection closes itself on `versionchange`; an upgrade blocked by a legacy tab fails promptly with `INDEXEDDB_UPGRADE_BLOCKED_RELOAD_OLDER_TABS`, and any late success after that failure is immediately closed. A synthetic `fake-indexeddb` regression test proves the blocked-upgrade error, successful retry after the legacy connection closes, and automatic closure of a current connection during a later version change. This covers schema-upgrade coordination only; it does not prove Android process suspension, browser crashes or storage eviction recovery.\n- **Storage-loss/eviction acceptance remains outstanding.** A client fail-closed guard now refuses to mint replacement keys when queue ciphertext remains but the corresponding local key record is missing; a synthetic regression test preserves that ciphertext. This cannot detect total browser-database/profile eviction, where both key and queue disappear. Automated tests still do not replace a complete physical Android/browser-profile storage eviction, backup/restore or lost-profile drill.
- Live Supabase Auth/HTTP integration, physical Android acceptance, revocation during real network interruptions, broader concurrency and failure recovery, independent cryptographic/threat-model review, data-protection/ethics review and formal governance approvals remain outstanding.
- The feature branch remains draft and unmerged. No hosted migrations or Edge Function deployment have occurred. No respondent capture UI, real fieldwork, AI processing or publication is authorised.

**Release decision remains unchanged:** this is a tested development foundation, not approval for production deployment or real respondent data collection.

## Server-selected key-version binding (2026-12-11)

- Added migration `202612110007_research_sync_challenge_key_version.sql`.
- Existing challenge rows are backfilled from their bound device registration; the new key-version field is then required and positive.
- A database trigger selects the active device registration's key version when a sync challenge is inserted and makes that challenge's version immutable. A client-supplied mismatch is rejected.
- The gateway includes the persisted version in both the challenge envelope and the acceptance-time signature verification envelope, and checks that the currently registered device key version matches the challenge.
- The offline client rejects a challenge whose key version differs from its locally enrolled identity.
- This is a binding safeguard, not key rotation: registrations still have one active key pair and version 1 remains the only supported key lifecycle. Versioned key slots, staged key proof/approval, old-version overlap, queue migration and retirement remain outstanding.
- The migration is committed to the feature branch only. It has not been applied to hosted Supabase.


## Staged device key rotation API (2026-12-11)

- `POST /research-device-gateway/key-rotation/start` stages a server-allocated successor version and returns a signed five-minute P-256 proof challenge. The caller must own the active device and supply fresh P-256 public keys.
- `POST /research-device-gateway/key-rotation/verify` validates the exact stored challenge, active-version pointer, key fingerprints, nonce and ECDSA signature before calling the service-role proof-completion RPC.
- The staged version progresses to `pending_approval`; the independent device manager then uses `research_decide_device_key_rotation` to approve or reject.
- Approval does not change the active registration key version. Existing v1 offline data remains protected until local versioned key slots and crash-safe queue migration are implemented.
- Device revocation retires the active version and aborts pending or approved successors. Sync challenge issuance requires the active registration pointer to match an active row in the server key-version registry.


## Local rotation candidate preparation (2026-12-11)

- `createResearchOfflineKeyRotationCandidate` generates fresh non-extractable signing/agreement keys and a fresh KDF salt in a local transition candidate without replacing the active key.
- `bindResearchOfflineKeyRotationCandidate` binds that candidate to the server-allocated key version and challenge, atomically moving key material into the versioned key store and writing a non-secret transition journal record.
- `readResearchOfflineKeyTransition` returns only non-secret journal metadata. Explicit transition-state updates enforce the permitted local lifecycle.
- Automated tests verify successor proof signing, public-key verification, preservation/decryption of v1 queued ciphertext, and rejection of invalid state transitions.
- Queue re-encryption, crash-safe per-item migration, server activation, overlap/draining and retirement remain outstanding. No key is activated by these local helpers.


## Versioned queue storage (IndexedDB v4)

- Added `queue_item_versions` with compound key `[queue_item_id,key_version]` and indexes by device, status and version.
- Existing `queue_items` rows are copied transactionally into the versioned store during upgrade; the original store is retained and is not rewritten or deleted.
- Queue enqueue/read/list/status/receipt verification/deletion now operate on the exact device key version.
- This permits old and successor ciphertext for the same batch ID to coexist during a future migration. The actual decrypt/re-encrypt/verify/journal workflow and server activation are still pending.


## Latest implementation status — coordinated key rotation and retirement (2026-12-11)

This addendum supersedes earlier statements in this document that staged key rotation, queue re-encryption, server activation and old-key retirement are still outstanding.

- The feature branch now implements versioned local key slots and queue ciphertext records, local successor candidate creation/binding, per-item crash-safe queue migration, server proof verification and independent successor approval.
- The activation route verifies a canonical migration manifest signed by the successor signing key and calls a service-role-only atomic database RPC. The RPC requires an active old version, an independently approved/proof-verified successor, exact device scope and no outstanding unconsumed/unexpired old-version sync challenges. Exact retry is idempotent only when activation evidence matches.
- Migrated successor ciphertext is retained until sync acceptance is durably reconciled. The retry/recovery path restores missing local acceptance receipts from verified server receipts after interrupted client persistence.
- Retirement verifies complete migration-journal coverage, target ciphertext digests, signed server receipts, successor-key decryption and payload digest binding. It removes old source rows, temporary successor copies and the old local key only after server-confirmed retirement; audit journal metadata remains.
- Automated negative tests prove that missing approval, bad signature, incomplete retirement and lost local receipt persistence do not cause unsafe promotion or deletion. Latest Chromium run 48832522734 and CodeQL run 48832522882 passed on head 6af35bb9cd60487d730251a5a04702587a90c24a. The database security run 48832278349 passed on implementation commit 4e7bb8a8dde1f6bc7107736695cbe490452def7e.
- A draft operational procedure is available at `DEVICE-INCIDENT-LOSS-AND-RECOVERY-PROCEDURE-DRAFT-v0.1.md`. It is a draft for VDC review, not an approved policy.

These results do not establish live Supabase Auth/HTTP integration, physical Android/browser-profile acceptance, storage-eviction/restore drills, independent cryptographic review, privacy/ethics approval or production readiness. No hosted migration or Edge deployment has occurred. No real respondent data or fieldwork is authorised.


## Local Auth/PostgREST gateway integration evidence (2026-12-11)
The isolated local Supabase harness now exercises these production gateway routes against local GoTrue Auth and PostgREST, with synthetic fixture rows only:
- Device enrolment start and proof verification: public P-256 JWK registration, signed challenge, malformed proof rejection, successful proof completion, persisted `pending_approval` state and safe proof retry.
- Independent device-manager decision: self-approval rejection, separate manager approval with approver identity/time, meaningful-reason requirement for revocation, and persisted revocation actor/time/reason.
- Offline sync: signed challenge issuance, signed acceptance, persisted server receipt, exact idempotent retry, receipt verification, and altered-payload rejection.
- Denial cases include withdrawn consent, revoked device, stale interview revision, invalid bearer token, anonymous permission RPC execution and VDC/role permission failures.
- Research database security posture workflow `48847561901` passed on commit `039c07b6f8bd4ee6abc730c565544c9a2e32585c`; CodeQL workflow `48847555538` passed on test commit `2b7ba509844773b28353c4e3f8eed08e8f55c868`.

**Scope boundary:** local HTTP fixture tables/RPCs are deliberately minimal and synthetic. They exercise real local Auth, gateway code, cryptographic verification, PostgREST reads/writes and RPC wiring; they do not replace disposable PostgreSQL tests of the complete production schema/transaction semantics, hosted Supabase configuration, physical Android testing or independent security/privacy review. No hosted migration, Edge deployment, or respondent fieldwork is authorised.
