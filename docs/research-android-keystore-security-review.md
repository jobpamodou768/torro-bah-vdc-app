# Android Keystore proof — engineering security review

**Review date:** 2026-12-05  
**Review scope:** repository source and CI wiring on `feature/research-device-held-encryption-adr`  
**Decision:** prototype only; not approved for production or real VDC/respondent data.

## Executive result

The current change is an isolated feasibility experiment, not the approved target architecture. On commit `4ac9118479e1e78d29d080a2f133f5090ecb0875`, the Android debug APK compiled and uploaded successfully. The new emulator run `47465855627` reached the instrumentation-test step; its final result is not yet known at this review update. The previous run failed in emulator setup while the runner attempted to change emulator settings after boot; that run did not establish a test assertion failure.

## Findings

### 1. The Android plugin uses one direct AES key, not per-record envelope encryption

The native plugin creates a single alias, `torro_bah_research_poc_v1`, and uses that AES-256-GCM key directly for payload encryption and decryption. This demonstrates a non-exportable-key operation path, but it is not the target design of a fresh random DEK per record wrapped to an enrolled device key.

**Required before production:** independently review the envelope format, device public-key registration and authentication, per-record DEK lifecycle, key versioning, rotation, revocation and recovery. Do not simply extend the current direct-key API into production.

### 2. The CI instrumentation test does not exercise the native plugin

The Android instrumentation test creates a separate temporary AES-GCM Keystore key with user authentication disabled. This is a reasonable emulator-compatible primitive test, but it does not test plugin registration, BiometricPrompt, authentication-bound key use, key invalidation, or hardware-backed protection.

**Required next:** keep the primitive test labelled narrowly. Add a separate test strategy for the actual plugin and run the synthetic harness on a supported physical Android device. Record unsupported capabilities as inconclusive or unsupported, not as a pass.

### 3. The debug APK exposes a destructive proof-key deletion control

The test harness includes a delete operation. Deleting the proof key makes data encrypted under that key unrecoverable. This control must remain confined to the synthetic test harness and must never be presented as a normal VDC administrator or user feature.

### 4. Device security claims must remain evidence-based

A Keystore security-level report on an emulator is not evidence of hardware-backed protection on a physical device. Device-specific results must be recorded without personal identifiers. No claim of StrongBox or hardware backing should be made unless the platform reports it reliably and the result is independently checked.

### 5. Lifecycle and input-hardening review items

The following items require targeted tests and/or hardening before this proof can be considered for wider use. They are review findings and questions to resolve, not claims that exploitation has been demonstrated.

- **Biometric callback null/lifecycle handling:** the success callback obtains the cipher from `result.getCryptoObject()`; add explicit null checks and verify that the activity and plugin call remain valid before completing the operation.
- **Concurrent prompts and pending calls:** determine and enforce a safe policy for simultaneous encrypt/decrypt requests, prompt cancellation, activity recreation and callbacks arriving after a call has been released. The current source creates a new prompt for each call and has no explicit in-flight prompt registry.
- **Activity availability:** guard access to `getActivity()` and the UI executor so calls fail closed with a controlled error when the activity is unavailable.
- **Strict envelope parsing:** Android Base64 decoding can be permissive. Require canonical Base64 and reject unexpected characters, padding, oversized input and non-canonical encodings before crypto work.
- **Input and output handling:** preserve strict size limits on ciphertext as well as plaintext; consider clearing temporary byte arrays on a best-effort basis and document that Java/Android cannot guarantee memory zeroisation.
- **Key invalidation and missing-key states:** test biometric-enrolment changes, key invalidation, missing/deleted aliases, app reinstall/restore and device lock-state transitions. Ensure no fallback key or storage path is used.
- **Destructive operation boundary:** confirm key deletion is reachable only from the synthetic test harness and cannot be invoked through ordinary VDC screens or remote untrusted content.

### 6. Important lifecycle and governance controls are absent

The prototype does not implement approved device enrolment, device replacement, dual-custodian recovery, revocation, offline leases, consent withdrawal, retention/deletion, backup governance or independent security review. Remote revocation cannot erase plaintext already copied or prevent use by a device that remains offline.

## Verification boundaries

- Latest SQL/RLS/static checks on commit `4ac9118479e1e78d29d080a2f133f5090ecb0875`: 3/3 passed on disposable test infrastructure.
- Android debug APK build and artifact upload on that commit: passed.
- Android emulator instrumentation run `47465855627`: reached instrumentation step; final result pending at this review update.
- Previous Android run `47464381454`: failed during emulator settings/ADB handling after emulator boot; no test assertion result was established.
- Physical-device BiometricPrompt test: not performed.
- Production database changes, production keys and real-data collection: not authorised and not performed.

## Release gate

Keep PR #16 in draft and do not merge it without explicit approval. Do not deploy research SQL, connect this plugin to normal VDC workflows, or use the test APK with real data. Before production consideration, complete the reviewed per-record envelope design, targeted lifecycle/input hardening, physical-device verification, device/recovery lifecycle, governance approvals and independent security review.
