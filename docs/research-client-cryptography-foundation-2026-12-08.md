# Research client cryptography foundation — integration boundary

Status: isolated development foundation; not approved for field collection or production.

This branch selectively carries the browser-side cryptographic helpers and their focused tests from the research prototype onto a clean `main`-based branch. It does not port the prototype's SQL drafts, Supabase Edge Function, app UI, or fieldwork workflow.

## Included

- AES-256-GCM response encryption with context-bound authenticated additional data.
- Non-extractable P-256 ECDH and ECDSA device private keys.
- Per-device study-key wrapping using ECDH, HKDF-SHA-256 and AES-KW.
- IndexedDB persistence helpers for device and study CryptoKey objects.
- Synthetic tests for encryption/decryption, context binding, device proof signatures, key wrapping, and IndexedDB persistence.

## Explicitly not implemented by this branch

- Server-authoritative registration approval or proof-of-possession on every sync.
- Fresh nonce / canonical request-digest signing and replay prevention for response batches.
- Atomic enforcement of active device status and current enumerator assignment during response acceptance.
- A server-side study-key envelope registry, immutable issue/revoke history, or approved-device-only envelope retrieval.
- Lost-device revocation propagation, study-key rotation and retained-record re-encryption.
- Recovery, dual-control restore, or a tested recovery drill.
- UI integration, offline queue integration, real respondent data collection, or production deployment.

The key-wrapping helper accepts recipient public keys supplied by its caller. It does not decide whether a device is approved. A future server integration must source recipients from an authoritative approved-device registry and must enforce access again when retrieving envelopes.

IndexedDB persistence of non-extractable CryptoKey objects is not a backup or recovery mechanism. Browser storage can be cleared or lost. The declared assurance level is `browser_non_hardware`; it is not hardware-backed. A revoked device cannot be made to forget plaintext or keys it copied while offline.

## Acceptance boundary

Passing the focused client tests establishes only that these isolated cryptographic helpers behave as tested in the supported CI runtime. It does not establish end-to-end security, production readiness, device trust, secure sync, recovery, or approval to collect real community data.

Keep field collection disabled until the server-side device-bound sync, authorised key-envelope lifecycle, revocation, rotation and recovery controls are implemented and independently reviewed.
