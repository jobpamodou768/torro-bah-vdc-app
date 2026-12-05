# Android Keystore proof: next verification gate

**Scope:** isolated synthetic-data testing only. This is not a production acceptance checklist.

## Current confirmed state

- The native `ResearchDeviceKeyPlugin` source is injected into the generated Capacitor Android project and registered natively.
- A test-only JavaScript page and bundled bridge are maintained under `android-native/research-device-key/test-harness/`.
- The build workflow injects that page into the generated **debug/test APK only** and adds a conspicuous `SYNTHETIC SECURITY TEST — DEBUG BUILD ONLY` link. The normal repository web/PWA files are not modified by this injection.
- The test page calls the actual native plugin methods: create/status, encrypt, decrypt, changed-context rejection, ciphertext-tamper rejection, and key deletion / missing-key rejection. It uses fixed synthetic identifiers and a fixed synthetic payload; it never displays or logs decrypted plaintext or key material.
- The encrypted envelope is held only in page memory, not local storage. Reloading the page clears the test envelope.
- The test page is a manual device-test harness. It does not automate biometric prompts in CI.
- The AndroidX instrumentation harness remains a separate provider-level test. Its temporary test key deliberately has user authentication disabled so CI can exercise AES-GCM on an emulator without interactive biometric setup. It does **not** test the production proof key or biometric prompt.
- CI runs `connectedDebugAndroidTest` on an API 30 Google APIs x86_64 emulator. The first build attempt failed during dependency resolution because Maven Central returned HTTP 429; a subsequent mirror-edit attempt failed because it inserted a literal backslash-n into Gradle source. Both workflow issues were corrected. On 2026-12-05, pull-request workflow run `47542728638` on commit `ef7cb253cb751b4d5f66e7315352966ca9683be0` completed successfully: APK build, APK artifact upload, KVM setup, and the Android Keystore primitive instrumentation step all reported success. This is emulator/provider-level AES-GCM evidence only; it does not verify the plugin biometric prompt, authentication-bound proof key, or hardware-backed protection on a physical device.
- The research SQL security workflow on commit `6ffabc2a` completed successfully: disposable local Supabase Auth/RLS integration, PostgreSQL runtime/catalog and grant checks, and static contract checks all passed. These tests use disposable/synthetic infrastructure only and do not imply production deployment or governance approval.
- The test APK artifact is named `Torro-Bah-VDC-Research-Security-TEST-APK`. It is not a production release and must not be used for VDC operations.

## Manual physical-device test sequence

1. Install only the explicitly named research security TEST APK when its build has completed successfully.
2. Open the prominent **SYNTHETIC SECURITY TEST — DEBUG BUILD ONLY** link.
3. Create/inspect the key. Record the reported security level, but do not treat the report alone as independent proof of hardware backing.
4. Encrypt the fixed synthetic payload and confirm Android displays its biometric prompt.
5. Decrypt and verify the fixed payload; the page reports only pass/fail and never displays the payload.
6. Test changed-context rejection and ciphertext tamper rejection. Complete the biometric prompt before interpreting the result; cancellation is inconclusive, not a pass.
7. Delete the proof key and confirm the retained in-memory test envelope can no longer be decrypted.
8. Record only Android version, device model family, reported key security level and pass/fail outcomes.

Do not alter everyday biometric enrollment solely for this test. If enrollment-invalidation testing is later approved, use a dedicated test profile/device and an explicit test plan.

## Stop conditions

Stop and report a failure if the app falls back to browser storage, logs plaintext/key material, accepts a wrong context, decrypts tampered ciphertext, bypasses biometric authentication, or reports hardware-backed protection without reliable platform evidence.

## Known proof-of-concept limitations

- One device-held AES key is used directly. This is not the final per-record random DEK + device-key envelope encryption design.
- The plugin is registered in the test APK but is not exposed through ordinary VDC screens.
- No device enrolment approval, dual-custodian recovery, rotation/revocation, lost-device process, offline leases, retention/consent governance or independent security review is implemented.
- The delete method is destructive and is present only for synthetic proof testing. This is not an approved production key-management workflow.

## Production gate

Passing build, emulator or manual device tests does not authorise production use. Production remains blocked until the final per-record DEK envelope design, approved device enrolment, dual-custodian recovery, rotation/revocation, lost-device and offline policies, governance approvals, and independent security review are complete.
