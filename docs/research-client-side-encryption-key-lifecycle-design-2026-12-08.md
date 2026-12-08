# Research & Statistics — client-side encryption and key lifecycle design

Prepared 8 December 2026 for the working Research integration branch. This is a technical design baseline, not an implemented or certified encryption system.

## Security goals

- Respondent identity, protected answers and sensitive answers must be encrypted before they leave the authorised collection device.
- Supabase stores ciphertext and the minimum metadata needed for validation, review routing and statistics.
- The platform service role must not be able to decrypt respondent identity or protected answer content.
- Access is granted to a VDC through explicitly approved device enrolment and key distribution, not by copying a shared plaintext key into every browser.
- Device loss, staff changes, consent withdrawal, key rotation and offline sync must have documented recovery and audit paths.

## Proposed key hierarchy

1. **VDC research root key (VRK):** 256 bits generated with a cryptographically secure random generator. Never derive it directly from a human password.
2. **Study data-encryption key (SDEK):** one random 256-bit key per study and key version. Separate study keys limit the effect of a single compromised key.
3. **Sensitive-data key:** a separate key or separately scoped key version for respondent identity and specially classified sensitive answers. Ordinary enumerators should not automatically receive access to it.
4. **Device wrapping keys:** each approved device has a P-256 ECDH public key. A sender creates an ephemeral ECDH key pair, derives a wrapping key with HKDF-SHA-256 using a context bound to VDC, study, device and key version, then wraps the study key with AES-256-GCM.
5. **Recovery material:** a high-entropy recovery secret or VDC-approved threshold recovery process wraps the VRK. It is generated separately from user login passwords and is stored offline under VDC custody. The final custodian count and recovery threshold are governance decisions, not assumptions made by the application.

The server stores public keys, wrapped keys, key-version metadata, nonces and ciphertext only. Private ECDH keys and unwrapped data keys remain on authorised devices.

## Encrypted record envelope

Each protected record should carry:

- algorithm identifier: AES-256-GCM;
- random 96-bit nonce (never reused with the same key);
- ciphertext including the authentication tag;
- key ID and key version;
- VDC, study, interview, questionnaire version and question identifiers;
- storage classification;
- a canonical additional-authenticated-data (AAD) binding to those identifiers.

AAD prevents ciphertext from being moved between VDCs, studies, interviews, questions or classification levels without authentication failure. Sensitive identity records must use a separately controlled key and access path. Plaintext free-text and identity fields must never be passed to the aggregate calculator.

## Key creation, backup and recovery

- Generate root and study keys using Web Crypto or an equivalent platform CSPRNG.
- Generate device ECDH and ECDSA key pairs separately; never reuse a signing key as an encryption key.
- Store only public JWKs in the database. Private key material must be encrypted at rest on the device or protected by platform hardware where available.
- Exportable private-key material may exist only transiently during a deliberately designed backup/wrapping operation; clear temporary byte buffers as soon as practical.
- Recovery material must be high entropy, displayed once, verified by a restore exercise and held offline by VDC-designated custodians.
- A lost device must be revoked promptly. Recovery must use an independently held recovery copy or another approved device; support staff must not be able to reset or retrieve the user's private keys.
- If all authorised device and recovery copies are lost, encrypted data may be unrecoverable. The application must state this plainly rather than promise a password-reset recovery.

## Rotation and lost-device response

- Create a new study key version and distribute wrapped copies only to currently approved devices.
- Re-encrypt active records with the new key version, verify the new ciphertext and audit completion before retiring the old key.
- On device loss or compromise: revoke the device, stop future key distribution, rotate affected study keys, re-encrypt records, and assess previously synced/offline copies. Revocation cannot erase plaintext or keys already copied from a compromised device.
- Preserve immutable key-version and rotation events. Do not silently overwrite old ciphertext or key history.
- Consent withdrawal, retention expiry and anonymisation remain distinct from cryptographic key rotation and must be governed by the data-retention policy.

## Offline and platform constraints

- Offline response queues contain ciphertext only; no plaintext backup, export or browser cache is permitted for protected data.
- Sync is idempotent and revision-aware. Conflicting edits are returned for review rather than silently overwritten.
- A PWA browser key is not automatically hardware-backed. Hardware assurance must be separately verified on supported Android devices; a client-provided assurance label is not proof.
- A device screen lock reduces casual access but is not a substitute for cryptographic protection, secure key storage, server-side authorisation or timely revocation.

## Release gates

The following are not yet implemented or certified:

1. Client-side P-256 key generation and challenge signing now exist as source helpers. IndexedDB persistence of non-extractable CryptoKey objects also exists as a separate, unintegrated source helper; browser storage-at-rest protection and same-origin script/XSS exposure are not solved by non-extractability.
2. Device-key wrapping, encrypted-at-rest key persistence, recovery and restore flows.
3. AES-GCM record envelopes and AAD binding, including separate sensitive-data access.
4. Study key distribution to approved devices and secure key rotation.
5. A VDC-approved recovery-custodian and threshold policy.
6. Real Android hardware-backed attestation where supported.
7. Adversarial tests for key substitution, nonce reuse, cross-record ciphertext swaps, lost-device revocation, offline cache exposure and interrupted rotation.
8. Independent security review and recovery drills using synthetic data.

**Current status:** P-256 device proof and PWA key-generation helpers are implemented as un-deployed source with unit/type-check coverage. Non-extractable private CryptoKeys can be persisted in a separate IndexedDB store, but the helper is not integrated into the app and is not yet a complete at-rest protection or recovery solution. This does not yet implement or certify end-to-end encryption of research records.


## Additional client-side cryptography source added

The working branch now includes:

- Study-key distribution using ephemeral P-256 ECDH, HKDF-SHA-256 and AES-KW-256. Each recipient device receives a distinct envelope bound to VDC, study, key version and device registration ID.
- Study data keys are imported as non-extractable AES-256-GCM keys for local use. Wrapped envelopes contain no plaintext key bytes.
- AES-256-GCM response encryption uses a fresh random 96-bit IV and a 128-bit authentication tag. AAD binds VDC, study, interview, questionnaire version, question, storage classification and key version.
- Sensitive responses require explicit purpose and scope consent; those values are also bound into AAD.
- A compact versioned payload is prepared for the existing encrypted-response RPC, including the IV and GCM ciphertext/tag. Client API wrappers expose only the approved RPC.

Unit tests cover two-device key distribution, wrong-device and wrong-context rejection, AES-GCM round trips, cross-question/interview/study ciphertext swapping, sensitive-consent checks and RPC payload mapping.

These are client-side source helpers, not a deployed system. Wrapped-key envelopes do not yet have their final database persistence and lifecycle RPC integration. The IndexedDB key stores are not encrypted by an application recovery key and do not defeat same-origin script compromise. Key recovery, verified rotation, offline sync integration, UI wiring and independent review remain release gates.

## Device-scoped local key cache hardening

The working branch now scopes each cached study-key record to the tuple of device registration, VDC, study and immutable key version. A device can persist only the wrapped envelope addressed to its own registration ID; the local record no longer stores the full recipient-envelope list. Loading and listing keys require the same device registration context. Local device-key removal deletes that device's cached study-key records in the same IndexedDB transaction while leaving other device registrations' caches intact.

The IndexedDB schema is version 3. On upgrade from version 2, unscoped study-key cache records are cleared because they cannot safely be attributed to a particular device. This is a deliberate local cache reset; study keys can only be restored after a fresh authorised distribution flow.

This is local browser hygiene, not remote wipe or revocation enforcement. A device that is offline, compromised, or has already copied a usable key may retain access to previously downloaded ciphertext. Server-side revocation, key rotation, reconnect enforcement, backup/recovery and re-encryption remain required. The new behaviour must pass isolated IndexedDB tests before it is considered reliable.
