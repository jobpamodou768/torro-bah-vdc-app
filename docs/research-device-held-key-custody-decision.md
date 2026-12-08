# Research encryption decision — device-held keys

**Decision status:** Selected for the first implementation stage on 8 December 2026.  
**Scope:** Device-held encryption for protected Research & Statistics payloads.  
**Not a release approval:** Live collection, key recovery, device enrolment and server sync remain disabled.

## Selected trust model

Use device-held public-key wrapping. Each authorised device creates a P-256 ECDH key pair. Its private key is non-extractable and remains on that device. The public key may be registered with the VDC backend only after a separately approved device-enrolment workflow.

For each protected record, the client generates a fresh random 256-bit data-encryption key (DEK), encrypts the JSON payload with AES-256-GCM and a fresh 96-bit nonce, and wraps the DEK separately to each approved recipient device public key. Key agreement uses ephemeral P-256 ECDH; HKDF-SHA-256 derives a wrapping key; AES-256-GCM wraps the DEK. Both payload and wrapped DEK use authenticated additional data bound to VDC, study, interview, field purpose, format version and key version.

No server-side service receives plaintext DEKs or protected payloads. The server stores and forwards ciphertext. A recipient device decrypts only with its own non-extractable private key and the exact matching context.

## Device and recovery boundaries

- Android production builds should use Android Keystore, hardware-backed where available. A PWA may use WebCrypto and IndexedDB only after browser-specific structured-clone and security tests; it must not claim Android Keystore assurance.
- The cryptographic module does not persist private keys. The IndexedDB vault, device proof-of-possession, server enrolment/approval/revocation and online/offline lease controls are separate implementation gates.
- There is no automatic server recovery, master key, password-derived fallback or shared plaintext key.
- VDC-level recovery requires a separately approved dual-custodian process. A threshold scheme or managed platform recovery facility must be independently reviewed; no home-grown secret splitting will be implemented.
- If all authorised device private keys and approved recovery material are lost, protected records may be permanently unrecoverable.
- Revoking a device blocks future server-authorised sync and future key distribution. It cannot erase data already decrypted or copied while that device was authorised.

## Statistical processing boundary

The database cannot calculate aggregates from device-encrypted answers. Before enabling statistics, each questionnaire field must be classified. Direct identifiers, sensitive answers and fields that can identify people by linkage remain encrypted. Only explicitly approved, non-identifying structured values may enter a separately governed statistical contribution path. The server must validate questionnaire version, field classification, respondent eligibility and publication policy; the client cannot declare its own data safe. The existing draft's plaintext research_responses.answer_value path must be reconciled with this decision before any research migration is prepared.

## Implemented in this stage

The preview/research-crypto-v1.mjs module provides browser WebCrypto primitives:
- non-extractable P-256 ECDH device private keys;
- random per-record 256-bit DEKs;
- AES-256-GCM payload encryption;
- per-device DEK wrapping using ephemeral ECDH, HKDF-SHA-256 and AES-256-GCM;
- context binding to VDC, study, interview, field purpose, key version and format version;
- multiple approved recipient device envelopes;
- strict envelope validation and fail-closed decryption.

Automated tests use synthetic data only. This module is not yet loaded by the app and has no storage, network or database integration.

## Remaining release gates

1. Implement and browser-test a private-key vault using IndexedDB structured cloning of non-extractable CryptoKeys; fail closed if unsupported.
2. Implement device enrolment, signed proof-of-possession, approval, suspension and terminal revocation.
3. Define short-lived online authorisation and offline lease expiry; define lost-device and compromised-device response.
4. Approve at least two VDC key custodians and the recovery/succession procedure before creating production key material.
5. Reconcile questionnaire field classifications and remove plaintext storage for every identifying or sensitive response.
6. Implement ciphertext-only sync RPCs, idempotency, replay protection and strict RLS; no direct authenticated writes to research lifecycle tables.
7. Resolve repeated-query differencing before enabling aggregate publication.
8. Run independent security review and obtain explicit VDC governance approval.

Until all gates pass, the Research module remains non-collecting and uses synthetic test fixtures only.
