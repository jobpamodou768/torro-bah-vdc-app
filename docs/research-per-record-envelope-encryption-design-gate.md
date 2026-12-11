# Per-record envelope encryption — design gate

**Status:** design requirements only; no production cryptographic suite selected.  
**Related ADR:** `docs/decisions/research-device-held-encryption-architecture-adr.md`  
**Current Android proof:** direct use of one Android Keystore AES key; not this design.

## Purpose

Define the review boundary for replacing the direct device-held AES key proof with per-record envelope encryption. This document intentionally does not prescribe an unreviewed hybrid cryptographic construction or authorise implementation against real data.

## Required envelope properties

A future implementation must satisfy all of the following:

1. Generate an independent, cryptographically random data-encryption key (DEK) for each record or explicitly defined cryptographic object.
2. Encrypt record content using an independently reviewed authenticated-encryption construction with a unique nonce under each DEK.
3. Bind the ciphertext to canonical authenticated context: tenant/VDC identifier, study identifier, record identifier, purpose, schema/format version and key version. Context must be validated and canonicalised identically on encrypt and decrypt.
4. Wrap the DEK to each explicitly authorised device's public wrapping key. The corresponding private key must remain non-exportable in the device's approved secure key store.
5. Store only ciphertext, nonce, authentication tag (or combined ciphertext/tag), wrapped DEKs, public key identifiers, algorithm/version metadata and the minimum operational metadata approved by governance.
6. Ensure the application server, database, analytics, logs, crash reports, support tooling and backups never receive plaintext DEKs, private keys or respondent plaintext during normal collection, sync, storage or retrieval.
7. Fail closed for unknown key versions, revoked devices, missing context, malformed envelopes, authentication failures, unsupported cryptographic capabilities and incomplete enrolment.
8. Support multiple approved devices by adding separately wrapped copies of the same record DEK, without decrypting record content on the server.
9. Make key rotation and device revocation explicit lifecycle operations. Revocation cannot erase plaintext already exported or prevent use by an offline device until it reconnects and receives policy updates.
10. Keep recovery separate from routine device access. A recovery protocol must be reviewed to demonstrate the exact two-custodian policy and prove that neither the application server nor one custodian alone can recover a DEK.

## Decisions that require independent cryptographic review

- Device key type and wrapping algorithm supported consistently by the minimum Android version and approved hardware.
- OAEP parameters, elliptic-curve or other public-key wrapping alternatives, and cross-version interoperability.
- Random number generation, nonce generation, key sizes, tag sizes and canonical envelope serialization.
- Device public-key registration, proof of possession, identity binding, approval, replacement and revocation.
- Whether recovery uses a reviewed threshold cryptographic protocol, two independent recovery recipients, or another construction that meets the no-single-custodian requirement. Do not implement ad-hoc key splitting or custom cryptography.
- Multi-device access, recovery after device loss, and rewrapping after key rotation without exposing plaintext DEKs to the application server.
- Offline leases, clock rollback, replay protection, sync conflict handling and what happens when a device is offline during revocation.
- Secure deletion limitations, retention schedules, backup copies, consent withdrawal and downstream aggregate outputs.

## Minimum test matrix before integration

Use fictional payloads and test identities only.

| Test | Required outcome |
|---|---|
| Correct enrolled device and unchanged context | Decrypt succeeds |
| Unenrolled or wrong device | Decrypt fails |
| Altered VDC, study, record, purpose or version | Authenticated decryption fails |
| Modified ciphertext, tag, nonce or wrapped DEK | Decrypt fails |
| Missing/unknown algorithm or key version | Fail closed |
| Revoked device after policy sync | Decrypt fails |
| Offline device after revocation | Document and enforce the approved lease boundary; do not claim immediate remote revocation |
| Add second approved device | Only separately wrapped DEK is added; server does not see plaintext DEK |
| One recovery custodian acting alone | Recovery fails |
| Both custodians under approved procedure | Recovery succeeds without application-server plaintext DEK exposure |
| Server, logs, analytics and backup inspection | No plaintext DEKs, private keys or respondent plaintext |
| Key rotation | Old/new version handling is explicit and tested |
| Process crash, interrupted sync and replay | No plaintext fallback, duplicate acceptance or unauthenticated state |

## Implementation boundary

- Keep the existing direct AES-key plugin as a labelled proof only; do not retrofit it by adding generic key-management endpoints.
- Do not expose encryption or decryption methods to normal VDC screens until a separate integration change is reviewed.
- Do not add browser/PWA plaintext or key-storage fallback.
- Do not provision a paid KMS/HSM or change live Supabase resources without explicit authorisation.
- Do not collect real respondent data or treat CI success as a production security approval.

## Exit criteria

Implementation may be proposed only after an independent reviewer approves the cryptographic suite and envelope format, device enrolment and revocation protocol, multi-device behaviour, recovery protocol and threat model. The implementation must then have dedicated native tests, server-storage inspection, physical-device verification, adversarial testing and VDC governance approval.
