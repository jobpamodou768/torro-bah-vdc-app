# Research device-bound sync and study-key lifecycle — security contract

Status: architecture and test contract only. This document is not executable SQL, an approved migration, or permission to enable field collection.

## 1. Why the existing response RPC is not sufficient

The current draft `research_save_encrypted_response` authenticates the Supabase user, checks the interview owner, collection permission, active assignment, questionnaire visibility, consent and revision. It also stores ciphertext and supports an idempotency batch ID.

It does **not** require an active device registration, a device signature, a fresh server nonce, or proof that the submitting device possesses the enrolled signing key. The current P-256 enrolment proof proves possession at enrolment only. It cannot be reused as proof for later response syncs.

The current SQL RPC must therefore remain unavailable to any real fieldwork workflow until device-bound acceptance is added. Do not simply add a client-supplied `device_registration_id` and trust it.

## 2. Required signed-batch protocol

### Client preparation

1. The client constructs the exact encrypted batch before requesting a challenge. The batch contains only ciphertext and required routing/version metadata; respondent plaintext never enters the sync request.
2. The client computes SHA-256 over a deterministic canonical byte representation of the complete batch. Prefer a documented canonical binary/CBOR representation or RFC 8785 JSON Canonicalization Scheme. Do not rely on ordinary `JSON.stringify` across different runtimes.
3. The client asks the authenticated server for a one-time sync challenge, supplying only the batch context and digest.

### Challenge issuance

A trusted server endpoint must authenticate the bearer JWT with Supabase Auth and derive the actor ID from the verified user. A service-only database operation then:

- verifies the device belongs to that actor and VDC and is currently `active`;
- verifies the actor's current collection permission and the active assignment to the study;
- verifies the interview belongs to the actor/assignment and is still editable;
- checks the current interview revision and questionnaire version;
- creates a cryptographically random, single-use nonce with a short expiry (recommended maximum five minutes);
- stores a digest of the nonce rather than exposing it in database logs;
- binds the challenge row to actor, VDC, device registration, study, interview, assignment, questionnaire version, expected revision, client batch ID and payload digest.

The endpoint returns the nonce and challenge ID. A challenge is not a reusable login token and must be scoped to one exact batch.

### Device signature

The device signs a versioned, domain-separated canonical message containing all of:

- protocol name and version;
- server audience / environment identifier;
- VDC ID and authenticated user ID;
- device registration ID and signing-key fingerprint;
- study ID, interview ID and assignment ID;
- questionnaire version ID;
- expected revision and client batch ID;
- SHA-256 payload digest;
- one-time server nonce and challenge ID.

Use ECDSA P-256 with SHA-256. Validate the expected fixed-width 64-byte P1363 signature encoding. Reject malformed, oversized, stale, mismatched or wrong-audience proofs.

### Atomic acceptance

A trusted Edge Function authenticates the caller, loads the challenge and registered public key, verifies the signature, then calls a **service-role-only** acceptance RPC. The service-only RPC must not trust the Edge Function's earlier reads as sufficient. In one database transaction it must:

1. Lock the challenge row and recheck it is unused, unexpired and bound to the exact actor/device/context/digest.
2. Lock the device registration and recheck status is `active`, owner/VDC/key fingerprint still match, and it is not revoked or suspended.
3. Recheck the actor's current VDC collection permission and active study assignment using an actor-aware permission check. The service-role wrapper must not assume `auth.uid()` identifies the user; service-role requests normally do not carry the user's auth context.
4. Lock the interview and recheck owner, assignment, status, questionnaire version and expected revision.
5. Recompute SHA-256 over the exact received canonical batch bytes and compare it with the challenge-bound digest.
6. Consume the challenge and write the ciphertext, idempotency record, revision increment and audit event in the same transaction.
7. Return the prior committed result only for an exact idempotent replay of the same actor, device, challenge, batch ID, digest and revision. A different payload under the same IDs is a hard conflict.

The service-only RPC must have execute revoked from `public`, `anon` and `authenticated`, and granted only to `service_role`. Its actor ID argument is trusted only because the caller is a server-side function that has already validated the JWT; the RPC must still recheck the actor's membership and permission explicitly.

Do not leave a separate authenticated path that can call the old unbound ciphertext-write RPC. Refactor the current write logic into a non-executable internal helper or replace its public execute grants so all accepted ciphertext writes pass the device-bound gate.

## 3. Replay, race and failure requirements

- Challenge nonce must be generated with a cryptographically secure random generator, unique, single-use, short-lived and bound to one payload digest.
- A challenge may be consumed only once. Concurrent requests using the same challenge must result in exactly one commit.
- The transaction must recheck active device and assignment after acquiring locks. Revocation/suspension racing a sync must serialize with acceptance: whichever transaction commits first determines the result.
- Failed signature attempts must be rate-limited and audited without recording nonce values, signatures, ciphertext or plaintext in logs.
- Expired challenge state must persist. Do not update a row and then raise an exception in the same transaction expecting the update to survive; PostgreSQL rolls the update back.
- Use SHA-256 for payload integrity/idempotency fingerprints, not MD5.
- Enforce payload size, batch item count, content type and strict schema limits before expensive processing.
- A network retry may reuse only the same challenge and exact bytes while the challenge remains valid; after expiry request a new challenge and signature.

## 4. Authoritative study-key envelope registry

The client wrapping helper is a cryptographic primitive, not an authorisation service. It accepts recipient public keys supplied by its caller. Server-side policy must determine eligible recipients.

Required server-side records:

- immutable study-key identity: VDC, study, key version, algorithm, creation actor/time and lifecycle status;
- one envelope per recipient device and key version, with recipient device ID, public-key fingerprint, envelope algorithm/version, ephemeral public key, salt, wrapped-key bytes, creator and creation time;
- append-only events for issue, replacement, revocation, retirement and rotation.

Rules:

- Never store plaintext study data keys or device private keys on the server.
- Only an authorised study manager can initiate key creation/distribution under an approved workflow.
- Envelope recipients must be devices whose registrations are active and approved for that same VDC and assigned study.
- Envelope retrieval must authenticate the user and recheck active device status, owner, VDC, assignment, study status and envelope revocation state at retrieval time.
- A client-supplied public key or device ID is never sufficient to obtain an envelope.
- Envelopes and key versions are immutable. Replacements create new records/events; do not overwrite history.
- A newly approved device receives a new envelope only after the authoritative server policy approves it.

## 5. Lost device, revocation and rotation

A VDC-authorised device manager must be able to revoke a lost device promptly. Revocation must block new sync challenges, acceptance and envelope retrieval. A suspension is reversible; revocation is terminal. Re-enrolment after revocation requires a new device registration and fresh key pair.

Revocation cannot erase plaintext or keys copied while the device was offline. The user-facing policy must state this clearly. After loss, the VDC must assess exposure, rotate the affected study key, distribute the new key only to currently approved devices, and re-encrypt retained records where policy and available authorised key copies permit. Old keys/envelopes are retired for future access but retained audit history must remain.

## 6. Recovery is a separate release gate

IndexedDB persistence of non-extractable CryptoKey objects is not backup. Browser storage can be cleared; a device may be lost or reset. Recovery design must be approved before fieldwork and must include:

- high-entropy recovery material or a reviewed threshold-custodian design;
- recovery secrets never stored beside the key material they recover;
- dual-control approval, identity verification and immutable audit history;
- key-version lineage and rotation/re-encryption procedures;
- tested restore after device loss and interrupted recovery;
- clear unrecoverable-data warnings if all authorised copies/recovery material are lost.

Do not silently export non-extractable device private keys to make backup easier. The current browser assurance remains `browser_non_hardware`, not hardware-backed.

## 7. Mandatory synthetic acceptance tests

1. Active, correctly bound device submits a valid signature and exact ciphertext batch: accepted once.
2. Same challenge submitted concurrently twice: exactly one transaction commits.
3. Altered ciphertext, metadata, digest, batch ID, revision, nonce, audience or signature: rejected.
4. Replay after success, expiry, suspension or revocation: rejected.
5. Device revoked between challenge issuance and acceptance: rejected at acceptance.
6. Assignment expires or is revoked between challenge issuance and acceptance: rejected at acceptance.
7. Interview revision changes between challenge and acceptance: conflict; no partial write.
8. Cross-user, cross-device, cross-study and cross-VDC substitutions: rejected without data leakage.
9. Authenticated client directly invokes service-only acceptance or legacy unbound write: denied.
10. Exact idempotent network retry returns the original result without duplicate response or revision increment.
11. Payload digest is recomputed server-side from exact canonical bytes.
12. Challenge expiry and attempt lockout persist despite errors; race tests use independent database sessions.
13. Envelope retrieval by pending, suspended, revoked, wrong-VDC, wrong-owner or unassigned device: denied.
14. New device receives no study key until approval and authorised envelope issue.
15. Revocation prevents subsequent envelope retrieval and sync; test and document that already-copied offline keys cannot be recalled.
16. Recovery drill restores an authorised device and rotates keys without exposing plaintext keys to server storage.

## 8. Implementation order and release boundary

1. Implement challenge issuance and atomic signed-batch acceptance in isolated local Supabase/PostgreSQL.
2. Remove or hard-disable all unbound authenticated ciphertext write paths.
3. Implement the immutable envelope registry and approved-device-only retrieval.
4. Implement revocation propagation, key rotation and recovery with dual control.
5. Add concurrency, replay, tenant-isolation, permission and failure-injection tests.
6. Integrate offline UI only after the backend contract passes.
7. Obtain independent security review and a successful recovery drill before enabling any real field collection.

No production or Preview Supabase migration is authorised by this design. No real respondent data may be collected until the release gates are complete.
