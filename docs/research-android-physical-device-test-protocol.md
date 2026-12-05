# Android physical-device verification protocol

**Status:** prepared; not yet executed.  
**Scope:** synthetic-only Android Keystore proof harness on one supported physical Android device.  
**Not a production acceptance test.**

## Safety rules

- Use only the fixed synthetic payload built into the debug test harness.
- Do not enter respondent names, phone numbers, household details, real VDC financial information, passwords or other personal data.
- Install only the artifact named `Torro-Bah-VDC-Research-Security-TEST-APK` from the relevant GitHub Actions run after its CI instrumentation job has completed successfully.
- Do not install this test APK as a replacement for the normal VDC app.
- The **Delete proof key** action is destructive: it permanently makes ciphertext encrypted under that proof key unreadable. Use it only at the final step after all other checks.
- Do not share device serial numbers, IMEI, account details or biometric information in test notes.

## Preconditions

1. The CI Android build and instrumentation job have completed and the artifact belongs to the exact reviewed commit.
2. The device is a physical Android phone, not an emulator.
3. Android reports a supported strong biometric enrolment. If strong biometrics are unavailable, stop and record **unsupported/inconclusive**; do not weaken the key policy or use a fallback.
4. The user understands that this proof uses one direct AES key and does not implement per-record DEK envelope encryption, multi-device access or recovery.

## Test sequence

1. Install the isolated test APK and open the conspicuously labelled **SYNTHETIC SECURITY TEST — DEBUG BUILD ONLY** page.
2. Tap **Create key / status** and complete the device authentication prompt if shown. Record only whether key creation succeeded, whether authentication is required, and the platform-reported security level. Treat a software-backed result as not demonstrating hardware-backed protection.
3. Tap **Encrypt fixed synthetic payload** and complete authentication. Expected: success; ciphertext remains in page memory only.
4. Tap **Decrypt and compare fixed payload** and complete authentication. Expected: exact fixed payload comparison passes; plaintext is not displayed.
5. Tap **Wrong authenticated context** and complete authentication. Expected: authenticated decryption rejects the altered purpose. If authentication is cancelled or any other error occurs, mark inconclusive rather than pass.
6. Tap **Tampered ciphertext** and complete authentication. Expected: authenticated decryption rejects the modified ciphertext. If authentication is cancelled or any other error occurs, mark inconclusive rather than pass.
7. Only after all preceding tests, tap **Delete proof key**.
8. Tap **Confirm deleted key cannot decrypt**. Expected: decryption fails because the proof key no longer exists.
9. Uninstall the test APK after recording the result. Do not attempt to recover ciphertext encrypted by the deleted proof key.

## Result record

Record only:
- Test date (local date; no exact location).
- Android major version and device manufacturer/model (optional).
- App artifact run ID and commit SHA.
- Whether strong biometric authentication was available.
- Whether each step passed, failed, was cancelled or was inconclusive.
- The platform-reported security level (hardware-backed, software-backed, unavailable or unknown).
- Non-sensitive error code only, if a step fails.

Do not record biometric templates, authentication secrets, device identifiers, screenshots containing personal notifications, or plaintext payloads.

## Interpretation

- A successful physical-device test shows only that this proof path operated on that particular device and OS version.
- A reported hardware-backed status is platform evidence, not an independent certification or proof against all device compromise.
- Passing this test does not prove per-record envelope encryption, multi-device enrolment, recovery, revocation, offline lease enforcement, server-side ciphertext-only storage, consent withdrawal, retention/deletion governance or production readiness.
- Any unexpected plaintext exposure, missing authentication prompt, wrong-context acceptance, tamper acceptance, or key-deletion inconsistency is a stop condition. Preserve only non-sensitive error details and do not use the proof with real data.
