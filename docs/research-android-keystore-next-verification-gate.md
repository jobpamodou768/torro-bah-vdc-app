# Android Keystore proof: next verification gate

**Scope:** isolated synthetic-data testing only. This is not a production acceptance checklist.

## Current confirmed state

- The native plugin source is injected into the generated Capacitor Android project.
- The final configured APK build and the matching pull-request build passed.
- The plugin is registered natively, but no test-only JavaScript bridge, test screen, or instrumentation test currently invokes it.
- Therefore, do not install this APK expecting to see a biometric test screen. Do not use the plugin with real VDC or respondent data.

## Engineering work required before phone testing

1. Add an Android instrumentation test target using AndroidX Test and the AndroidX Test Runner.
2. Exercise the plugin through a test-only harness, not the normal VDC app interface.
3. Keep the harness unavailable in production builds and prevent it from logging plaintext, key material, biometric data, or sensitive context.
4. Add emulator CI tests for key creation, authentication-required encrypt/decrypt, context mismatch, tamper rejection, deletion and fail-closed behavior.
5. Verify biometric-enrolment invalidation on a supported physical device; emulator success cannot establish hardware-backed security.
6. Record only Android version, device model family, reported key security level and pass/fail outcomes.

## Physical-device test protocol (after the harness is ready)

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
