# Research device-key vault — implementation note

**Status:** Development implementation; not connected to fieldwork or account enrolment.

The local IndexedDB vault now supports two separate non-extractable P-256 private CryptoKey objects per device:

- **ECDH encryption key:** used only for deriving a wrapping key to unwrap record DEKs.
- **ECDSA proof-signing key:** used only to sign the server-issued device-enrolment challenge.

The corresponding public JWKs and minimal algorithm metadata may be listed. Metadata never returns either private CryptoKey or private JWK material. The vault stores no respondent answers, identity data, ciphertext payloads, authentication tokens or recovery secrets.

The crypto module can generate a separate ECDSA P-256 key pair and sign a 64-character random challenge using ECDSA/SHA-256. It returns the 64-byte P-256 signature in unpadded base64url format expected by the Edge proof verifier. The updated synthetic test stores both keys, discards the original JavaScript references, reloads them from IndexedDB, signs a challenge and verifies the signature using the stored public JWK.

## Security limits

- IndexedDB is origin/profile storage, not a hardware security boundary. A compromised browser profile or same-origin script may invoke a stored CryptoKey even though it cannot export the private bytes.
- This PWA vault is not equivalent to Android Keystore. A native Android build should use Android Keystore for device private keys.
- Browser support for structured-cloning both non-extractable CryptoKey objects must be verified on supported Android browser versions and target devices.
- Deleting an IndexedDB record is best-effort logical deletion, not a forensic secure-erasure guarantee.
- The module is not imported by the application and cannot enable research collection by itself.
- Device registration, signed challenge proof, approval, server-side revocation, session lock, offline leases and VDC recovery are not end-to-end integrated.
- The ECDH and ECDSA key pairs are separate. Do not reuse the ECDH private key for signing or the ECDSA private key for key agreement.
- Key rotation, replacement, backup and dual-custodian recovery are not implemented.

Tests use fake IndexedDB and synthetic keys only. Clean-main CI runs the device-held crypto/vault and Edge proof-verifier tests; a real-device Android Chrome/PWA compatibility check remains required before relying on this vault.