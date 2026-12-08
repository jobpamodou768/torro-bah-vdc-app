# Research encryption and device-trust integration readiness

**Status:** Technical readiness audit; no live key, device or collection authorisation.  
**Date:** 8 December 2026  
**Scope:** Research device-held encryption, IndexedDB vault, device proof verifier and response-storage classification.

## 1. Trust-model reconciliation

The 8 December 2026 device-held key custody decision selects public-key wrapping for the first implementation stage: each authorised device holds a non-extractable P-256 ECDH private key; each protected record uses a fresh random 256-bit DEK and AES-256-GCM; the DEK is wrapped separately to each approved recipient device using ephemeral P-256 ECDH, HKDF-SHA-256 and AES-256-GCM. Context binds VDC, study, interview, field purpose, format and key version.

This is the selected engineering direction for the first implementation stage. It supersedes the older provider-neutral contract's statement that the trust model was still undecided. It does **not** settle VDC-specific recovery, custodians, production key creation, device assurance or real-data use. No server-side unwrap or universal master-key fallback is part of this selected direction.

## 2. Existing prototype code and test evidence

The feature branch contains:

- `preview/research-crypto-v1.mjs`: pure WebCrypto envelope primitives; no persistence, network, enrolment, authorisation or collection.
- `preview/research-key-vault-v1.mjs`: IndexedDB storage for non-extractable P-256 ECDH private CryptoKey objects and minimal metadata; no respondent payloads, tokens or recovery secrets.
- `supabase/functions/research-device-proof/index.ts` and `supabase/functions/_shared/research-device-proof.ts`: an Edge Function that authenticates the user, checks device/challenge ownership and fingerprints, verifies a P-256 ECDSA challenge proof, and completes/fails the proof through service-role-only RPCs.
- Automated synthetic tests for envelope confidentiality/context binding/tamper rejection, IndexedDB CryptoKey persistence and metadata minimisation, and ECDSA proof verification/type-checking.

The original feature-branch CI runs for device-held crypto and device-proof verification both passed on 8 December 2026. These prototypes were then selectively ported to clean-main PR #34. Both clean-main workflows passed: device-held encryption/vault run #59 and device-proof verifier run #31. This remains automated test evidence, not physical-device assurance or end-to-end application integration.

## 3. Critical integration gaps

1. **Not imported by the active application.** The crypto and vault modules are not wired into the Research UI, forms, local persistence, upload/sync or account lifecycle. The Research UI remains display-only and non-collecting.
2. **No Android Keystore implementation.** The current vault is IndexedDB/WebCrypto only. It is not equivalent to Android Keystore and has not been verified on physical target Android devices.
3. **Separate signing-key prototype now exists; app integration remains missing.** Clean-main PR #34 adds a distinct non-extractable P-256 ECDSA proof-signing key to the IndexedDB vault and a client challenge-signing function. The updated synthetic test reloads that key from IndexedDB and verifies its signature. It remains prototype-only: it is not wired to device enrolment, and signing-key rotation, recovery and re-enrolment are not implemented. Do not reuse an ECDH key with deriveBits-only usage for signing.
4. **No end-to-end device lifecycle integration.** Device registration, proof, independent approval, suspension, reactivation, terminal revocation, short-lived online authorisation and offline lease expiry are not connected to the app's login/session state or cryptographic key use.
5. **No approved recovery and custody process.** At least two VDC key custodians, dual-control recovery, succession, device loss, key rotation/revocation, backup and outage procedures remain unapproved. Loss of every authorised device key may make protected records unrecoverable.
6. **No physical-device/browser compatibility evidence.** IndexedDB structured cloning of non-extractable CryptoKeys must be tested on supported Android Chrome versions and actual devices. Browser-profile/XSS compromise remains a residual risk; deleting IndexedDB is not forensic secure erasure.
7. **No production sync boundary.** Ciphertext-only RPCs and database validation are drafted, but no integrated client sync path demonstrates that plaintext never reaches localStorage, Cache Storage, service-worker caches, logs, analytics, crash reporting, URLs or network payloads.
8. **No session-to-device enforcement.** Revoking an account/device must block future key distribution and sync. An already authorised offline device may retain plaintext or keys until it reconnects; the system cannot remotely erase disconnected or unmanaged devices.
9. **No live key material.** No production keys, secrets, provider credentials or real respondent data may be created or used during this work.

## 4. Response-storage classification alignment

The SQL storage-classification patch defaults every new question to `protected_encrypted`. Sensitive questions are forced to `sensitive_encrypted`. The plaintext `research_responses` path accepts only questions explicitly classified `aggregate_safe`, and that classification is restricted to non-sensitive boolean/single-choice/multiple-choice questions. Protected and sensitive answers use the encrypted response table; sensitive encrypted writes require explicit purpose/scope consent.

This is a useful fail-closed database boundary. It does not replace an approved questionnaire classification review, client encryption integration, or field-by-field proof that no identifying information can be inferred from an apparently aggregate-safe answer. The exact set of aggregate-safe fields must be approved per questionnaire/version before collection.

## 5. Required implementation order

1. Keep Research non-collecting and the existing UI display-only.
2. Keep the clean-main crypto/vault/device-proof prototypes in draft PR #34 until independent review.
3. Integrate the separate non-extractable ECDSA proof-signing key from PR #34 with the device-enrolment challenge flow; define its scope, rotation, recovery and deletion rules.
4. Integrate device creation, public-key registration, signed challenge proof, independent VDC approval, suspension, revocation and offline lease checks.
5. Add Android Keystore implementation and physical-device verification; maintain a lower-assurance PWA profile that fails closed where required capabilities are absent.
6. Connect ciphertext-only client encryption/decryption to the Research forms and sync RPCs. Test that plaintext is never persisted or logged and that server-side membership, assignment, consent, tenant and version checks remain authoritative.
7. Approve VDC custodians and recovery/succession; independently review cryptographic architecture and provider/data-residency implications.
8. Run lost-device, compromised-account, revocation-while-offline, backup/restore, key rotation, sync replay, conflict and tenant-isolation drills with synthetic data.
9. Obtain formal governance and independent security approval before considering real-data fieldwork.

## 6. Explicit non-authorisations

This audit does not authorise real-data collection, production key generation, enabling Research UI persistence, creating a hosted key provider, deploying the Edge Function, applying SQL to hosted Supabase, or assigning Research permissions. The interim Torro Bah Record-Keeping App remains separate and frozen.

**Conclusion:** Cryptographic primitives, an IndexedDB ECDH key vault and a server-side ECDSA proof verifier exist as development prototypes and have passed clean-main automated checks, including a separate ECDSA proof-signing key round trip. They are not integrated into the active application, do not provide Android Keystore assurance, and do not complete the device lifecycle or recovery model. Research collection remains disabled.