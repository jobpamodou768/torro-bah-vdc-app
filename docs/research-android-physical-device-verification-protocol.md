# Physical Android device verification protocol

**Status:** Manual checklist only; not yet executed. Synthetic data only. Not production-ready and does not authorise fieldwork or protected offline collection.

## Purpose

CI passed AES-GCM primitive tests on an API 30 x86_64 emulator. A physical Android device is still needed to assess the plugin's actual BiometricPrompt integration and the Android Keystore security level reported by that device.

The current plugin uses one fixed proof-of-concept key alias (`torro_bah_research_poc_v1`). It is not scoped per VDC, study, user or device. Deleting or invalidating the key makes existing ciphertext unreadable.

## Safe test setup

- Use a spare/test Android device, not a daily-use device holding important data.
- Install only the dedicated debug/test APK from the reviewed branch.
- Use the fixed fictional payload built into the harness. Never enter real VDC, respondent, household, financial or personal data.
- Record device model, Android version/build, app commit, workflow run and whether strong biometrics are enrolled.
- Do not capture biometric information, decrypted content, secrets or private prompt screenshots.
- Stop if the device is rooted, unlocked or otherwise unsuitable.

## Manual test sequence

| ID | Action | Expected outcome |
|---|---|---|
| PHY-01 | Create/inspect key | Key exists; authentication-required policy reported; productionReady remains false |
| PHY-02 | Start encryption, then cancel biometric prompt | Operation fails closed; no ciphertext returned |
| PHY-03 | Retry encryption and complete strong biometric authentication | Encryption succeeds; harness says ciphertext remains in page memory |
| PHY-04 | Decrypt and authenticate | Fixed synthetic payload is verified internally, never displayed |
| PHY-05 | Change purpose/context and attempt decrypt | Authenticated decryption rejected; unrelated errors are inconclusive |
| PHY-06 | Modify ciphertext and attempt decrypt | Authenticated decryption rejected; unrelated errors are inconclusive |
| PHY-07 | Delete proof key | Key reports absent; old ciphertext becomes unreadable |
| PHY-08 | Attempt decrypt after deletion | Decryption fails because key is absent |
| PHY-09 | Recreate and inspect key | New key created; record reported security level without treating it as certification |
| PHY-10 | Repeat with biometric unavailable, failed or cancelled | No protected operation succeeds without required authentication |

Do not add/remove biometrics on a personal device. Enrollment-invalidation testing requires a spare resettable test device and explicit owner permission.

## Evidence format

For each test record only: test ID, PASS/FAIL/INCONCLUSIVE/BLOCKED, device model, Android version, app commit, workflow run, reported security level (`HARDWARE_BACKED_REPORTED`, `SOFTWARE_BACKED_REPORTED`, or `NOT_REPORTED`), whether the prompt appeared, and a sanitised error code.

## Stop conditions

Mark FAIL if an operation succeeds after authentication is cancelled, wrong context or modified ciphertext is accepted, a deleted key still decrypts, or plaintext is unexpectedly displayed/logged. Mark INCONCLUSIVE if a permission, device, plugin-loading or platform error prevents the cryptographic assertion from being reached. Never turn an inconclusive result into a pass.

## Limits of a successful run

A successful physical run is device- and OS-specific evidence for this proof only. A reported hardware-backed level is not independent hardware-security certification. It does not prove per-VDC/study/device key separation, per-record envelope encryption, multi-device wrapping, dual-custodian recovery, safe offline sync, backup/restore, rotation, revocation, or production readiness.

## Required gates before implementation or release

1. Replace the fixed alias with an approved device/key identity and lifecycle model.
2. Independently review the cryptographic suite and canonical envelope format.
3. Prove dual-custodian recovery without server-side plaintext DEK exposure.
4. Test device enrolment, proof-of-possession, approval, replacement, revocation and multi-device access.
5. Inspect persistence, logs, crash reports, backups, exports and sync for plaintext/key leakage.
6. Complete physical-device tests across supported Android versions and hardware classes.
7. Obtain independent security review and formal VDC governance approval.

No production key, provider account, billing, Supabase schema or live project is changed by this checklist.
