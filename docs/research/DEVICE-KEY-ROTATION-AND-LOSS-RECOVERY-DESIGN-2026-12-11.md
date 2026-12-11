# Research offline device key lifecycle: rotation and loss recovery

**Status:** design contract for review and implementation planning; not a deployment or fieldwork approval  
**Date:** 2026-12-11  
**Branch:** `feature/research-device-offline-sync-2026-12-11`  
**Scope:** synthetic development only. No respondent data collection is authorised.

## 1. Current-state finding

The current client stores one device-key record per server device ID in IndexedDB. That record contains non-extractable ECDSA and ECDH private `CryptoKey` objects, public JWKs, a KDF salt and a single `key_version`. Queue encryption derives an AES-256-GCM key from the ECDH private key, public key, salt and identity/key-version context. The queue item AAD also binds the key version.

This is useful key-version separation, but it is **not key rotation**: there is no second key slot, no server-side staged key transition, no dual-version queue reader, no re-encryption journal and no safe retirement procedure. The current design also has no mechanism to recover a non-extractable private key after browser-profile loss.

### Additional implementation audit (2026-12-11)

A source-level audit of the current migration, enrolment RPC and Edge gateway found three concrete blockers that must be addressed before any rotation code is activated:

- **Server registration is single-version in practice.** `research_device_registrations` stores one agreement key, one signing key and one `key_version` on the device row. The enrolment RPC creates version 1 directly; it does not stage a successor version or retain multiple approved public-key versions.
- **The sync challenge protocol does not explicitly bind a key version.** The gateway fetches the current signing public key from the device row after challenge issuance, while the signed envelope omits `key_version` and the challenge record does not persist it. Rotation therefore needs a server-selected, immutable key-version binding at challenge issuance and acceptance—not a client-supplied version.
- **Local queue key derivation is version-bound, but local storage is not versioned.** The current IndexedDB device store is keyed only by `device_id`; initialization expects one key record. A safe dual-version period requires a backward-compatible migration to versioned key slots and a transition journal before any queue item is re-encrypted.

These findings mean a client-only rotation patch would be unsafe. The implementation must be delivered as one coordinated, additive change across database schema/RPCs, Edge gateway challenge and signature verification, local key slots, crash-safe queue migration, retirement, and synthetic acceptance tests. Keep the current version-1 path intact until the complete successor path passes. Do not change the hosted Supabase project during this work.


Do not implement rotation by overwriting the existing device record or simply incrementing `key_version`. That would make old queued ciphertext undecryptable.

## 2. Security invariants

1. Never export, upload, log, escrow or persist plaintext private-key material or plaintext AES queue keys.
2. Never reuse an AES-GCM nonce with the same key.
3. Every key and queue record remains bound to the authenticated user, VDC, study, assignment, device and key version.
4. The server, not the client, decides which key version is active for new sync challenges.
5. Old key material remains available locally while any retained queue item still depends on it, and is retired only after independently verified migration and disposition gates pass.
6. A failed, interrupted or rolled-back rotation must leave at least one verified decryptable copy of every not-yet-accepted queue item. Never delete the source record before the replacement is durably committed and verified.
7. Rotation does not restore revoked permissions, consent, assignment or fieldwork authorisation. Every sync still rechecks current server-side authorisation.
8. Lost-device recovery never transfers the old device identity or access rights to a replacement device.
9. If the browser profile and its non-extractable keys are irretrievably lost, unsynced ciphertext is treated as unrecoverable. Do not imply that server administrators can decrypt it.
10. Accepted server records and unaccepted local queue records have separate retention/disposition decisions. A new device must not silently inherit local unsynced records.

## 3. Rotation triggers and authorisation

Rotation may be proposed when:
- a scheduled cryptoperiod or supported browser/runtime policy requires it;
- a key-version or cryptographic algorithm upgrade is approved;
- a suspected key compromise requires a new key pair;
- a device is being re-keyed after a security incident while its existing profile remains accessible.

Rotation is not a substitute for device revocation. On suspected compromise, revoke the old device/key on the server immediately, stop further sync, preserve available evidence and use the incident/loss procedure. A revoked device must not continue using an overlap window.

A normal planned rotation requires an authenticated user, current collection permission, active assignment/fieldwork authorisation, and an independently approved device-key transition. The approval actor must be separate from the device user in accordance with the existing device-approval separation rule. No self-approval.

## 4. Proposed rotation state machine

Use explicit server and local states; do not infer state from a numeric key version alone.

| State | Meaning | Permitted action |
|---|---|---|
| active(v) | Version v is the only server-active signing/agreement key | Normal authorised sync |
| staged(v+1) | New public keys are registered and proof-verified but not yet active | Test possession; no queue retirement |
| overlap(v,v+1) | Server has approved v+1 for new challenges while v remains valid only for explicitly permitted in-flight/legacy batches | Migrate local queued items; sync only under server-selected version |
| draining(v) | No new work may be encrypted under v; remaining v queue items are enumerated | Finish migration or explicitly disposition each item |
| retired(v) | Server rejects v; local v private keys may be deleted only after all local dependencies are cleared | Audit/read-only history |
| aborted | Transition stopped; active version remains or returns to a safe state only if no v+1 acceptance occurred | Resume or initiate a new transition after audit |

A compromised/revoked key does not enter a permissive overlap state. It is revoked immediately. If its queued items cannot be decrypted safely, those items remain quarantined for documented disposition.

## 5. Planned rotation protocol

### Phase A — Prepare and prove

1. Read current server registration and local device state; require exact identity match and active status.
2. Allocate the next monotonic key version from the server. The client must not choose an arbitrary version or roll back a version.
3. Generate a fresh non-extractable ECDSA P-256 signing key pair and a separate non-extractable ECDH P-256 agreement key pair. Generate a fresh random 32-byte KDF salt.
4. Submit only public JWKs and fingerprints through an authenticated, rate-limited rotation challenge. Bind the challenge to actor, VDC, study, assignment, device, old version, new version, both new fingerprints, purpose and expiry.
5. Prove possession of the new signing private key over the canonical challenge. Server validates the proof and independently approves the transition.
6. Persist the new non-extractable CryptoKeys in a distinct local version slot. Verify the public-key fingerprints and perform a local encrypt/decrypt self-test with a fresh nonce before marking the slot ready.
7. The server atomically changes the active version to v+1 and records the approver, reason, timestamps, old/new fingerprints and audit event. The old version may remain accepted only for a narrowly defined, bounded overlap and only if it was not compromised.

### Phase B — Re-encrypt local queue

1. Freeze queue mutation for the device during each item migration; normal sync may continue only if the server state and implementation explicitly support it.
2. Enumerate every queued, retryable, sending, accepted-pending-deletion and conflict item by its recorded key version. Do not silently skip unknown versions.
3. For each not-yet-accepted item: decrypt using the exact old identity/version context; validate payload schema and immutable batch identity; encrypt the same plaintext bytes under the new version-derived AES key with a fresh random nonce and new AAD.
4. Write the replacement ciphertext as a staged record with a migration ID, old/new versions, source ciphertext hash, replacement ciphertext hash and state. Do not overwrite or delete the source yet.
5. Read the staged record back, decrypt it using the new key and compare the exact plaintext bytes and payload digest with the source. Any mismatch aborts that item and preserves the source.
6. Atomically mark the new record verified and the old record superseded. Keep the old ciphertext and old key until the complete migration ledger is reconciled.
7. Preserve the original batch ID, payload digest, interview ID and expected revision. Re-encryption must not mutate the submitted research payload or create a new logical response batch.
8. Conflict items remain conflicts and require authorised human review; rotation must not resolve or merge them.
9. If the device crashes or storage quota is reached, resume from the durable migration journal. On restart, reconcile source and target hashes before continuing. Never guess which copy is authoritative.

### Phase C — Drain and retire

1. Verify every retained local item is either: (a) migrated and independently decryptable under v+1; (b) accepted with a server receipt whose batch, device, digest, interview and revision bindings are verified; or (c) explicitly dispositioned through an authorised, audited process.
2. Confirm the server has no outstanding valid v challenges or in-flight batches requiring v. Expire/revoke old challenges and record the result.
3. Server marks v retired and rejects new challenge issuance or acceptance under v.
4. Only after local and server reconciliation succeeds may the client delete superseded v ciphertext and then the v private CryptoKeys. Record the completion audit event without storing key material.
5. If any check fails, remain in draining state and retain old material. No automatic forced retirement.

## 6. Rollback rules

- Before the server activates v+1, aborting the staged transition leaves v active; remove only the unused staged key after an audit record and a verified no-dependency check.
- After v+1 activation, do not silently roll the server back to v. If v+1 is defective, stage v+2 and migrate forward.
- A rollback of a local item migration restores the original source as authoritative only after its ciphertext hash and decryption are verified. Keep any target copy quarantined until reconciled.
- If old key compromise is suspected, do not restore or re-enable it for convenience. Preserve evidence, revoke it, and disposition undecryptable local queue items under the incident procedure.
- A partially migrated queue is a supported recoverable state, not a reason to delete either copy.

## 7. IndexedDB data model changes required before implementation

The current single device record keyed only by `device_id` cannot safely represent concurrent old/new key versions. A future schema migration should introduce explicit versioned key slots, for example a compound key `[device_id, key_version]`, and a device-level transition record. Queue records already include `key_version`; migration metadata should be added without storing plaintext.

Required local records:
- versioned key slot: identity binding, key version, non-extractable CryptoKeys, public JWKs/fingerprints, KDF salt, lifecycle state and timestamps;
- rotation journal: transition ID, old/new versions, server transition ID, state, actor/approval references and non-secret audit metadata;
- per-item migration journal: queue ID, source/target versions, source/target ciphertext hashes, state and timestamps.

The database upgrade must be additive and transactional. Existing v1 key and queue records must remain readable after upgrade. A failed upgrade must not delete or rewrite v1 data. The code must reject ambiguous duplicate slots and unknown key versions closed-by-default.

## 8. Lost-device, lost-profile and recovery procedure

### Report and contain

1. A user or authorised officer reports loss, theft, suspected compromise or browser-profile deletion.
2. An authorised administrator records the incident and revokes the device registration server-side. Revoke its key versions and outstanding challenges; require current authentication and permissions for every later action.
3. Preserve available audit evidence and accepted server receipts. Do not claim the server can recover local unsynced plaintext.
4. Determine whether the browser profile is still accessible. If accessible and compromise is not suspected, follow the approved sync/export/disposition process before retiring it. If compromise is suspected, do not reconnect it for convenience.

### New device

1. Enrol a replacement as a completely new device identity with fresh key pairs, fresh salt, fresh proof challenge and independent approval.
2. The replacement receives no old private keys, old device identity, old offline queue or implied assignment authority.
3. Reassign the enumerator and re-authorise fieldwork as required. Recheck consent and current instrument/authorisation on the server.
4. Accepted server records remain available under existing server permissions and retention policy. Unsynced ciphertext from a destroyed/lost profile is unrecoverable unless a separately reviewed, encrypted backup design is later approved.
5. If the old profile is recovered, keep it quarantined until the incident owner decides whether evidence preservation, controlled sync, or secure disposition is appropriate. Do not automatically merge its queue into the replacement device.

### Data disposition

For each known unsynced batch, record one outcome: accepted with verified receipt; retained in quarantined original profile; recoverable from an explicitly approved encrypted backup; or unrecoverable due to loss of required key material. An unrecoverable item must be documented as a data-loss incident, not recreated from memory or silently marked accepted. Follow the VDC-approved retention, participant notification, ethics and incident-reporting rules.

## 9. Mandatory automated acceptance tests before any rotation release

- New key version is server-allocated and strictly monotonic; client-supplied rollback or skipped version is rejected.
- Wrong user/VDC/study/assignment/device, wrong old version, duplicate transition, expired/replayed challenge, wrong fingerprint and invalid signature are rejected.
- Device user cannot approve their own key transition.
- Server rejects old-version challenges after retirement and rejects all versions after device revocation.
- New keys are non-extractable, distinct from old keys and use a fresh KDF salt.
- Existing v1 records survive IndexedDB schema upgrade and remain decryptable.
- Migration preserves exact plaintext bytes, logical batch ID, digest, interview ID and expected revision.
- Fresh AES-GCM nonce is used for each new ciphertext; AAD binds the new key version.
- Tampered source/target hash, ciphertext, AAD, journal or key-version binding aborts migration without deleting the source.
- Crash injection at every migration write boundary resumes safely with at least one verified copy.
- Quota exhaustion, transaction abort, browser restart and concurrent tab attempts do not lose the only decryptable copy.
- Conflict and accepted-pending-deletion states are handled explicitly.
- Old key retirement is blocked while any queue item, challenge or batch still depends on it.
- Device revocation during rotation stops all further transitions and sync.
- Lost profile creates a new device identity and cannot decrypt or claim access to the old queue.
- No plaintext keys, plaintext response data, tokens or sensitive payloads appear in logs, audit events or error messages.

## 10. Required operational drills and release gates

- Synthetic Playwright tests for rotation, partial migration, crash/restart, storage quota failure, two-tab contention, account switch and lost-profile simulation.
- Physical Android tests for browser storage persistence, profile deletion/eviction, device loss and replacement enrolment.
- Live Supabase Auth/HTTP integration against a disposable environment, not the production VDC project.
- Independent cryptographic and application-security review of the protocol and implementation.
- Privacy, retention, consent, ethics and incident-response review.
- Documented VDC authority for rotation approval, device revocation, unsynced-data disposition and incident reporting.
- Explicit owner approval before any hosted migration or Edge Function deployment.

Until these gates are satisfied, key rotation and recovery remain **not implemented**, and this design must not be interpreted as permission for respondent capture, real fieldwork, AI processing or publication.


## 11. Server-side staged rotation work (2026-12-11)

The feature branch now contains a first, non-activating server tranche:

- `research_device_key_versions` stores immutable public-key material and fingerprints by monotonically allocated device key version. Existing active registrations are backfilled as version 1.
- `research_device_key_rotation_challenges` stores short-lived, single-use proof challenges bound to the current active version and the staged successor.
- Gateway-only RPCs stage a successor and complete its proof after the Edge gateway verifies possession. A separate authenticated RPC allows an independently authorised device manager to approve or reject the staged key; self-approval is denied.
- Audit events record staging, proof verification and approval/rejection. Client roles cannot write key material or challenge rows.
- Approval deliberately does not activate the successor or change the registration's active `key_version`. The current browser implementation has one local key slot and has no safe queue re-encryption journal yet. Keeping version 1 active avoids locking existing encrypted queue items.
- The migration and synthetic database tests are branch-only and must pass disposable CI before further integration.

This is not a complete rotation feature. Edge HTTP routes `/key-rotation/start` and `/key-rotation/verify` now stage a successor and verify its P-256 proof; automated gateway tests cover successful proof and active-version drift rejection. Activation, overlap/draining, local versioned key slots, queue re-encryption, old-key retirement, Android crash drills and lost-device recovery remain outstanding. Do not deploy the migration or enable fieldwork.


### Gateway integration added

The Edge gateway now exposes two authenticated POST routes:

- `/key-rotation/start`: verifies that the caller owns the active device, validates fresh P-256 public keys, asks the server to allocate the next version, and returns a five-minute signed challenge bound to both old and successor versions.
- `/key-rotation/verify`: reloads the server-held challenge, staged public key and active registration; rejects version drift; verifies the P-256 signature; then calls the gateway-only proof-completion RPC. A repeated valid proof returns the existing state without changing approval.

Synthetic gateway tests exercise successful staging/proof and active-version drift. The database runtime test exercises wrong-proof non-consumption, valid proof, self-approval rejection, independent approval, non-activation, and revocation cleanup.


### Local candidate and transition journal

The browser now has a local preparation path that complements the server staging API:

- It creates a fresh non-extractable ECDSA signing key and ECDH agreement key in a local candidate record, while retaining the currently active key slot.
- After the server allocates a successor version and returns its challenge identity, the candidate's key material is moved atomically into the versioned key store and the transition journal records the server version/challenge binding.
- The journal exposes only non-secret metadata; private CryptoKeys and KDF salt are not returned to UI callers. An aborted unbound candidate has its private key references and salt cleared from the journal.
- Explicit local transition states prevent skipping directly to approval, migration, activation or retirement.
- Synthetic tests verify the successor key can sign a proof envelope, the proof verifies against its public key, the v1 queue remains decryptable, and invalid local state transitions are rejected.

This is a client-side preparation primitive only. The application does not yet orchestrate the full server approval-to-queue-migration-to-activation workflow.


### Versioned encrypted queue records

IndexedDB schema v4 adds `queue_item_versions`, keyed by `[queue_item_id,key_version]`. Existing encrypted queue records are copied into it in the same version-change transaction; the legacy `queue_items` source is retained unchanged. New enqueue, read, status, receipt verification and deletion operations use the compound key. This allows a future re-encrypted successor record to coexist with its original ciphertext while a transition is pending. The current application still does not perform queue re-encryption or activate a successor.

## 11. Implementation status re-audit — after client hardening

The earlier source-level findings above describe the starting point before the current branch's staged rotation work. The following implementation now exists in the feature branch:

- The IndexedDB device-key store uses a compound device/version key, allowing a successor key slot to coexist with version 1.
- The client can create a fresh non-extractable successor key pair, bind it to a server-allocated version and challenge, and create a proof envelope.
- The client migration journal stores source/target ciphertext digests and a plaintext digest; each staged target is decrypted and verified before the journal is accepted.
- Migration is resumable from durable staged targets. The source ciphertext and old key remain available; local migration does not delete them.
- Queue mutation is frozen while a transition is active, and migration waits for active old-version sync leases to expire.
- Public transition read/update functions now redact private CryptoKey objects and KDF salt from their return values. Regression tests cover the redaction and reject unsupported local activation state changes.
- A new synthetic regression scenario simulates interruption after one queue item is staged, resumes migration, verifies both items under the successor key, and confirms the original source records remain decryptable.
- A real Chromium/Playwright acceptance test now exercises that interrupted-migration recovery in a browser, including two queue items, durable staged target reuse, secret redaction, and preservation of both old-version source records. The existing Playwright workflow includes this test path; its latest run result was not visible through the connected GitHub Actions status query.

**Still not implemented or accepted:**

1. The database currently stages and independently approves successor public keys, but there is no server RPC that activates the successor after a signed, server-verifiable migration-completion attestation.
2. The Edge gateway has no activation endpoint that verifies a successor-key signature over a complete local migration manifest and binds it to the exact server transition.
3. The client has no end-to-end activation flow that first receives server confirmation, atomically switches the active local identity, then reconciles pending sync receipts and old-version dependencies.
4. Server-side retirement, challenge draining and client-side old-key deletion are not implemented as a coordinated, independently verified lifecycle. Old source records are intentionally retained.
5. Lost browser-profile recovery, storage quota exhaustion, crash injection at every IndexedDB transaction boundary, multi-tab contention, and physical Android browser-profile restore remain unaccepted.
6. Automated checks for the latest commits were not observable through the connected GitHub Actions status query at the time of this update. The new test code is committed but must pass the existing disposable PostgreSQL/Deno/Node CI workflow before acceptance.

Accordingly, the branch provides a **staged, resumable local migration foundation**, not a completed production key-rotation lifecycle. Keep the current version-1 path intact. Do not deploy this migration or gateway, enable real collection, activate successor keys, or retire version 1 until all six gaps are closed and independently verified.


## 12. Server activation foundation — 2026-12-11

A new branch-only migration, `202612110009_research_device_key_rotation_activation.sql`, adds the database activation primitive. The gateway-only RPC accepts a canonical manifest digest, migrated-item count and signature-verification reference; it requires the device's current active version and an independently approved, proof-verified successor. In one transaction it retires the prior registry version, activates the successor, updates the device registration's active public-key pointers, and appends a `key_rotated` audit event. It records the activation attestation metadata on the successor version.

**This is not yet an invocable end-to-end feature.** The gateway endpoint that validates the manifest and successor-key signature has not been implemented, and the client does not yet produce or submit the canonical manifest or switch its local active identity after a server receipt. The RPC is service-role-only and must not be called directly by a client. No migration has been applied to any Supabase project.

The earlier gap list is therefore refined as follows:

1. The database activation primitive now exists on the feature branch; the Edge gateway still must verify the exact transition-bound manifest signature and invoke it safely.
2. The client still needs canonical manifest generation/signing, server-confirmed activation handling, atomic local active-key switch and receipt/dependency reconciliation.
3. Coordinated retirement and safe local deletion of the old key remain unimplemented; old records and key material must be retained until sync reconciliation and retirement proof are complete.
4. Lost-profile recovery, quota exhaustion, transaction-boundary crash injection, multi-tab contention and physical Android restore remain unaccepted.
5. Fresh disposable PostgreSQL, Deno, Node and Playwright CI results remain required; no passing result is claimed here.

Keep this feature branch isolated. Do not deploy the migration, enable fieldwork, or treat key rotation as complete.
