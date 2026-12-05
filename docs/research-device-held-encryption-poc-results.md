# Device-held encryption proof of concept — test results

## Status

Synthetic cryptographic proof of concept only. This is not production-ready encryption, Android Keystore integration, production device enrolment, recovery, or authorisation to collect real respondent data.

## What is exercised

The fixture creates an in-memory RSA-3072 device identity. It encrypts a synthetic record with a random 256-bit AES-GCM data-encryption key (DEK), then wraps that DEK to the device public key using RSA-OAEP/SHA-256. The simulated device private key is required to unwrap the DEK and decrypt the record.

Authenticated additional data binds ciphertext to the exact VDC, study, record, purpose and format version. The fixture returns a ciphertext envelope only; it does not return or persist the plaintext DEK.

## Automated checks

The new test suite checks:
1. The matching device can decrypt the synthetic record.
2. A different device private key cannot decrypt it.
3. The stored envelope contains no respondent plaintext or device private key.
4. VDC, study, record, purpose and format-context substitution is rejected.
5. Tampered ciphertext, authentication tag and wrapped key are rejected.
6. Missing context fails closed.

## What this does not prove

- The test runs in Node.js and simulates device-held key custody in process memory. It does not prove Android Keystore hardware backing, non-exportability, biometric/device-lock policy or app-process compromise resistance.
- The server is not implemented in this test. It demonstrates that an envelope encrypted to a device public key cannot be decrypted without the corresponding private key; it does not prove the deployed backend never receives plaintext or private-key material.
- Device enrolment, user/VDC authorisation, dual-custodian recovery, key rotation, revocation, offline lease expiry, sync replay protection, backups, retention and deletion are not implemented by this proof.
- RSA-3072 is a prototype transport choice for the DEK, not a final cryptographic suite selection. Production algorithms, key formats, library versions, nonce policy, canonical encoding, side-channel considerations and lifecycle require independent cryptographic review.
- JavaScript buffer clearing is best-effort and cannot guarantee all copies are erased from runtime memory.

## Release decision

This proof is a narrow cryptographic feasibility check. Do not use it for real data, ship it as application code, or interpret passing tests as production approval. The next gate is an Android-native prototype using Android Keystore non-exportable keys, followed by a separate dual-custodian recovery design and independent review.
