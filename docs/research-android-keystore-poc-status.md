# Android Keystore proof-of-concept status

**Status:** native source and isolated Android Keystore primitive instrumentation harness added. Emulator CI is running; physical-device verification and independent review remain outstanding. Not approved for production.
**Branch:** `feature/research-device-held-encryption-adr`
**Related plan:** `docs/research-android-keystore-poc-plan.md`

## Implemented in this proof

- Repository-owned Capacitor Android plugin source: `android-native/research-device-key/src/main/java/com/torrobah/vdc/ResearchDeviceKeyPlugin.java`.
- Android Keystore AES-256 key creation with GCM mode and non-exportable key material.
- Authentication-bound key use through AndroidX BiometricPrompt with strong-biometric authentication required for each operation.
- AES-256-GCM encryption/decryption with a 96-bit IV and 128-bit authentication tag.
- Additional authenticated data binds VDC ID, study ID, record ID, purpose and format version.
- Key status reports whether Android reports the key as hardware-backed; unknown/not-created is not represented as a positive hardware claim.
- Key deletion is explicit and warns that ciphertext becomes unrecoverable.
- APK workflow injects the maintained native plugin into the generated Capacitor shell and registers it in MainActivity.

## Deliberate limitations

- The plugin is registered natively but is not exposed through a JavaScript wrapper, UI, or normal app workflow. It is an isolated engineering proof.
- The proof encrypts directly with one device-held AES key. It does **not** yet implement the ADR's final per-record random DEK envelope-encryption and device-key wrapping design.
- Strong biometric authentication is required. There is no PIN/device-credential fallback in this proof. Unsupported devices or unavailable strong biometrics fail closed.
- The proof does not implement device enrolment approval, key recovery, dual-custodian recovery, device replacement, remote revocation, offline leases, retention/deletion governance or production data handling.
- Hardware-backed status is reported from Android KeyInfo where available. An emulator or software-backed device result is not proof of hardware-backed protection.
- Android Keystore security properties vary by Android version and device. Physical-device verification and independent review remain mandatory.

## Verification completed

- Final configured GitHub Actions APK build passed on commit `735ce3e9736bebba23dc1f87e14353f5485268f7` (run `47445261603`). This run includes the API 23 minimum-SDK and biometric permission configuration.
- The matching pull-request run `47445268517` also passed.
- APK artifact: `Torro-Bah-VDC-Android-APK`; artifact ID `15898574238`; expires 4 March 2027.
- Research SQL security checks also passed in PR run `47445268507`.
- These earlier runs were build/CI results only. A separate emulator instrumentation workflow has since been added for Android Keystore AES-GCM primitives. It deliberately uses a temporary test-only key without biometric authentication; it does not exercise the production proof plugin's biometric prompt or prove hardware-backed security.

## Required next test evidence

1. Add Android instrumentation tests or an isolated test harness that can invoke the native plugin without enabling it in normal VDC workflows.
2. Run emulator tests for plugin registration, key creation, authenticated encrypt/decrypt, wrong-context rejection, tamper rejection, key deletion and fail-closed behavior. Clearly label emulator results as software/emulator evidence only.
3. Physical-device test confirms strong biometric prompt, synthetic encrypt/decrypt, wrong-context rejection, tamper rejection and biometric-enrolment invalidation behavior.
4. Device report records only Android version, device model family, reported security level and pass/fail outcomes. Do not collect personal identifiers or real VDC/respondent data.
5. Independent security review signs off before any production integration.

## Safety boundary

No live Supabase schema, policy, key, credential or data has been changed. No real VDC or respondent data may be passed to this proof. The plugin must remain disconnected from production app workflows until the remaining architecture, recovery and governance gates are completed.
