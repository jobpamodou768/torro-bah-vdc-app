# Research & Statistics — device-held encryption integration gate

Prepared 8 December 2026. This is a source-level security review, not deployment approval or independent cryptographic certification.

## Verified foundations

- The SQL draft stores protected and sensitive answers as AES-256-GCM ciphertext, with question classification, interview consent, specific sensitive-data consent, revision checks and idempotent batches.
- Device enrolment uses separate P-256 ECDH and ECDSA public keys, server-side challenge verification, pending approval and a separate device-management permission.
- Failed proof attempts are capped at five and generate audit events.
- Client helper source exists on a separate working branch for non-extractable PWA device keys, per-device study-key wrapping (ECDH P-256 + HKDF-SHA-256 + AES-KW-256), AES-256-GCM envelopes and IndexedDB persistence.
- Draft PR #33 passed static security tests, PostgreSQL runtime checks and isolated local Supabase Auth/RLS integration.

## Release blockers

### 1. Encrypted-response RPC is not device-bound

`research_save_encrypted_response` checks the authenticated enumerator and active assignment, but its contract does not include a device-registration ID or proof of possession. Its SQL comment explicitly states that it does not authenticate device keys or prove end-to-end encryption.

A signed enrolment challenge proves possession at enrolment only. It does not prove later submissions originate from that device.

**Required:** bind each sync batch to an active approved device and verify fresh proof of possession over a canonical request digest containing VDC, study, interview, device ID, batch ID, expected revision and payload digest, plus a server-issued nonce or equivalent replay defence. Recheck authoritatively and atomically when accepting the batch.

### 2. Study-key distribution has no integrated server lifecycle

Client helpers can create device-specific wrapped-key envelopes, but the inspected schema/RPC drafts do not provide a complete persisted envelope registry and authorised distribution lifecycle.

**Required:** immutable study-key versions and per-device wrapped-envelope records; distribution only to active approved devices; audited issue, replacement, rotation and retirement. Never store plaintext study keys or private device keys on the server.

### 3. Revocation must block future sync and key access

Device status can be revoked and audited, but revocation cannot erase keys or plaintext already copied to a device. The current encrypted-response RPC does not check active device status, and there is no complete key-envelope retrieval lifecycle.

**Required:** enforce active-device status on every signed sync and every key-envelope retrieval. On loss, revoke promptly, stop future distribution, rotate affected study keys and re-encrypt retained records where policy requires. Explain that previously copied offline data cannot be remotely recalled.

### 4. Recovery and rotation are not implemented

IndexedDB persistence of non-extractable CryptoKey objects is not backup or recovery. Browser storage can be cleared, a handset can be lost, and same-origin malicious script may still invoke a non-extractable key. The PWA assurance level is explicitly `browser_non_hardware`, not hardware-backed.

**Required:** VDC-approved high-entropy recovery or threshold-custodian design, tested restore drill, immutable key-version history, dual-control recovery approval, rotation/re-encryption workflow and a clear warning that data may be unrecoverable if all authorised copies are lost. Recovery secrets must not be stored beside the device keys they recover.

### 5. Crypto helper tests are outside PR #33's green evidence

Key-generation, key-store, key-wrapping and encrypted-response unit tests are on a separate working branch. PR #33's passing workflow validates its SQL/static/RLS work; it does not prove those crypto tests ran against PR #33's head or that the helpers are integrated into the application.

**Required:** reconcile the client crypto source and tests onto a clean branch based on current `main`, run the complete crypto suite and Android-browser compatibility checks, then integrate it with signed sync and key-distribution backend contracts. Do not wholesale-merge divergent branches.

## Safe integration sequence

1. Keep field collection disabled.
2. Port reviewed client crypto modules and tests onto a clean `main`-based branch; run the full client crypto suite and Android-browser compatibility checks.
3. Add signed, replay-resistant device-bound sync and enforce active-device status server-side.
4. Add persisted wrapped study-key envelopes and approved-device-only retrieval.
5. Implement recovery, lost-device revocation response and key rotation, including interruption/retry tests.
6. Connect the UI only after backend contracts are complete; test consent, ciphertext-only offline queues, conflict review and lost-device scenarios with synthetic data.
7. Obtain independent security review and complete a recovery drill before enabling real fieldwork.

## Deployment boundary

No live Supabase migration, production deployment, real respondent collection or public statistical release is authorised by this review. PR #33's successful CI run used disposable synthetic fixtures and is evidence for the SQL branch only.
