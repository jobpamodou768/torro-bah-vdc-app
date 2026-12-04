# Android Keystore proof: next verification gate

**Scope:** isolated synthetic-data testing only. This is not a production acceptance checklist.

## Current confirmed state

- The native `ResearchDeviceKeyPlugin` source is injected into the generated Capacitor Android project and registered natively.
- The configured Android APK build previously passed.
- An AndroidX instrumentation harness now exists at `android-native/research-device-key/src/androidTest/java/com/torrobah/vdc/ResearchKeystorePrimitiveTest.java`.
- The harness tests AES-GCM provider-level round-trip, authenticated-context mismatch rejection, and ciphertext tamper rejection. It deletes its temporary test key during teardown.
- The temporary test key deliberately has user authentication disabled so the emulator can test the cryptographic primitive without interactive biometric setup.
- **The harness does not invoke `ResearchDeviceKeyPlugin`, test biometric prompts, test the authentication-bound proof key, or establish hardware-backed security.**
- CI runs `connectedDebugAndroidTest` on an API 30 Google APIs x86_64 emulator. At the time of this update, the latest push and pull-request emulator jobs are still running; no pass result is claimed yet.
- Do not install an APK expecting a biometric test screen. No test-only JavaScript bridge or test screen currently exists. Do not use the plugin with real VDC or respondent data.

## Remaining engineering work before phone testing

1. Complete and verify the current primitive instrumentation CI run.
2. Design a separate, explicitly test-only invocation path for the actual plugin. It must not be exposed in production builds or normal VDC workflows.
3. Add safe tests for authentication-required key creation, per-operation biometric prompt, encrypt/decrypt, context mismatch, tamper rejection, deletion, cancellation and fail-closed behavior.
4. Keep test payloads synthetic and fixed; never log plaintext, key material, biometric data or sensitive context.
5. Verify biometric-enrolment invalidation on a supported physical device; emulator success cannot establish hardware-backed security.
6. Record only Android version, device model family, reported key security level and pass/fail outcomes.

## Physical-device test protocol (only after a suitable test harness exists)

- Use a test build explicitly labelled **SYNTHETIC SECURITY TEST — NOT FOR VDC DATA**.
- Use only the fixed synthetic payload supplied by the test harness.
- Confirm the Android biometric prompt appears for every protected operation.
- Confirm an authenticated encrypt/decrypt round trip succeeds.
- Confirm a changed VDC/study/record/purpose context is rejected.
- Confirm modified ciphertext or authentication tag is rejected.
- Confirm cancellation or failed authentication does not return plaintext.
- Confirm key deletion makes the test ciphertext undecryptable.
- If supported, enrol a new biometric only in a dedicated test profile and confirm invalidation is handled safely. Do not alter the user's everyday biometric setup solely for this test.
- Record pass/fail only. Never capture biometric images, fingerprints, personal identifiers, real community records or decrypted payloads.

## Stop conditions

Stop and report a failure if the app falls back to browser storage, logs plaintext/key material, accepts a wrong context, decrypts tampered ciphertext, bypasses biometric authentication, or reports hardware-backed protection without reliable platform evidence.

## Production gate

Passing build or emulator tests does not authorise production use. Production remains blocked until the final per-record DEK envelope design, approved device enrolment, dual-custodian recovery, rotation/revocation, lost-device and offline policies, governance approvals, and independent security review are complete.
