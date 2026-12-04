# Android Keystore proof — engineering security review

**Review date:** 2026-12-04  
**Review scope:** repository source and CI wiring on `feature/research-device-held-encryption-adr`  
**Decision:** prototype only; not approved for production or real VDC/respondent data.

## Executive result

The current change is useful as an isolated feasibility experiment, but it does not yet implement the approved target architecture. The APK build and upload completed in the latest recorded run. The Android emulator instrumentation step was still running when this review was written; its result is not assumed.

## Findings

### 1. The Android plugin uses one direct AES key, not per-record envelope encryption

The native plugin creates a single alias, `torro_bah_research_poc_v1`, and uses that AES-256-GCM key directly for payload encryption and decryption. This demonstrates a non-exportable-key operation path, but it is not the target design of a fresh random DEK per record wrapped to an enrolled device key.

**Required before production:** design and independently review the envelope format, device public-key registration and authentication, per-record DEK lifecycle, key versioning, rotation, revocation and recovery. Do not simply extend the current direct-key API into production.

### 2. The CI instrumentation test does not exercise the native plugin

The Android instrumentation test creates a separate temporary AES-GCM Keystore key with user authentication disabled. This is a reasonable emulator-compatible primitive test, but it does not test plugin registration, BiometricPrompt, authentication-bound key use, key invalidation, or hardware-backed protection.

**Required next:** keep the primitive test labelled narrowly. Add a separate test strategy for the actual plugin and run the synthetic harness on a supported physical Android device. Record unsupported capabilities as inconclusive or unsupported, not as a pass.

### 3. The debug APK exposes a destructive proof-key deletion control

The test harness includes a delete operation. Deleting the proof key makes data encrypted under that key unrecoverable. This control must remain confined to the synthetic test harness and must never be presented as a normal VDC administrator or user feature.

### 4. Device security claims must remain evidence-based

A Keystore security-level report on an emulator is not evidence of hardware-backed protection on a physical device. Device-specific results must be recorded without personal identifiers. No claim of StrongBox or hardware backing should be made unless the platform reports it reliably and the result is independently checked.

### 5. Important lifecycle and governance controls are absent

The prototype does not implement approved device enrolment, device replacement, dual-custodian recovery, revocation, offline leases, consent withdrawal, retention/deletion, backup governance or independent security review. Remote revocation cannot erase plaintext already copied or prevent use by a device that remains offline.

## Verification boundaries

- Latest known SQL/RLS/static checks: 3/3 passed on disposable test infrastructure.
- Latest known Android debug APK build and artifact upload: passed.
- Android emulator instrumentation: in progress at the time of this review; no pass/fail conclusion.
- Physical-device BiometricPrompt test: not performed.
- Production database changes, production keys and real-data collection: not authorised and not performed.

## Release gate

Keep PR #16 in draft and do not merge it without explicit approval. Do not deploy research SQL, connect this plugin to normal VDC workflows, or use the test APK with real data. Before production consideration, complete the reviewed per-record envelope design, physical-device verification, device/recovery lifecycle, governance approvals and independent security review.
