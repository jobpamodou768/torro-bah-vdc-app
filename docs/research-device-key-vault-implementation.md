# Research device-key vault — implementation note

**Status:** Development implementation; not connected to fieldwork or account enrolment.

The device-held cryptography now has a local IndexedDB vault for non-extractable P-256 ECDH private CryptoKey objects. The vault stores only the private CryptoKey object, its public JWK and minimal local metadata. It does not store respondent answers, identity data, ciphertext payloads, authentication tokens or recovery secrets.

The vault rejects extractable keys and unsupported key algorithms. Metadata listing never returns the private key. The stored key can be loaded and used to decrypt a synthetic test envelope after the original JavaScript object has been discarded.

## Security limits

- IndexedDB is origin/profile storage, not a hardware security boundary. A compromised browser profile or same-origin script may invoke a stored CryptoKey even though it cannot export the private bytes.
- This PWA vault is not equivalent to Android Keystore. A native Android build should use Android Keystore for device private keys.
- Browser support for structured-cloning CryptoKey objects must be verified on the supported Android browser versions and target devices.
- Deleting an IndexedDB record is best-effort logical deletion, not a forensic secure-erasure guarantee.
- The module is not imported by the application and cannot enable research collection by itself.
- Device registration, signed challenge proof, approval, server-side revocation, session lock, offline leases and VDC recovery are not implemented here.

Tests use fake IndexedDB and synthetic keys only. A real-device Android Chrome/PWA compatibility check remains required before relying on this vault.
