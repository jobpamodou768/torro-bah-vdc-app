# Research study-key recovery and rotation — draft operating contract

**Status:** design documentation for the draft implementation. Not an approval to enable live collection.

## Key creation and storage

- A study data key is generated on an authorised client as AES-GCM-256.
- Each approved, active device receives a separate envelope. The envelope uses ephemeral ECDH P-256, HKDF-SHA-256 and AES-KW-256, with the VDC, study, key version and recipient device registration ID bound into the derivation context.
- The database stores ciphertext envelopes and public-key fingerprints only. It never receives the plaintext study key or device private keys.
- The client imports the working study key as non-extractable for normal encryption and decryption.

## Recovery code

- A fresh 256-bit recovery secret is generated on the client for each study-key version and displayed as a 43-character Base64URL code.
- The client uses that secret as an AES-KW-256 wrapping key to create a recovery envelope. The database stores only that envelope in the key-version record.
- The recovery code itself is not sent to the server, stored in the database, or written into the ordinary device key store.
- The code must be shown once and backed up offline by the authorised VDC custodian. It must not be sent through ordinary chat, email or an untrusted device.

## Replacement-device recovery

1. Verify the requester and approve/register the replacement device through the device-trust workflow.
2. Confirm the replacement device belongs to an active approved member with an active assignment to the study.
3. A Research Manager submits a reasoned recovery request for the specific VDC, study and key version. The request expires after 15 minutes.
4. A second, different active Research Manager reviews and approves the request. Self-approval is rejected; the approval action does not return the recovery envelope.
5. The original requester re-authenticates and retrieves the encrypted recovery envelope once. Retrieval rechecks the requester's current permission and atomically marks the approval as consumed.
6. On the replacement device, the user enters the offline recovery code. The client unwraps the key locally and immediately creates a device-specific envelope for the replacement device.
7. The manager submits that envelope through the audited recipient-registration RPC.
8. Confirm that the replacement device can retrieve its own envelope and decrypt a synthetic test record before restoring any real offline queue.

The database never sees the recovery code or plaintext data key during this process.

## Lost-code and lost-device limits

- Before replacing a device, export its pending offline batches. The export contains only an AES-GCM-encrypted batch envelope; it can be imported on the replacement device and decrypted after the relevant study key is recovered. The original device ID remains bound into the local envelope's authenticated context, while the replacement device signs the new sync request.
- If the recovery code is lost but another trusted device still has the study key, the VDC can use that device to create a new key version and migrate/re-encrypt the relevant data under a controlled process.
- If every trusted device and the recovery code are lost, the server cannot reconstruct the study key. If the device's pending offline queue was not exported before loss, those unsynced records are also unrecoverable. This is intentional: there is no plaintext key escrow or administrator backdoor.
- Revoking a device or key version blocks future authorised retrieval and sync. It cannot remotely erase a key already cached or previously unlocked on a compromised device.
- After suspected compromise, revoke the affected device/key version, issue a new key version, and plan migration of historical data. Do not assume revocation alone makes old ciphertext safe.

## Rotation rules

- Key versions increase sequentially; only one version is active for new collection.
- A new version retires the previous version. Retired keys remain retrievable only for historical decryption by currently assigned users/devices that already have an envelope.
- Revoked versions are terminal and cannot be reactivated or retrieved.
- Before revoking a version needed for historical records, complete and verify the migration plan.

## Current assurance boundary

This is a PWA/browser design. Non-extractable WebCrypto keys reduce accidental export but are not equivalent to hardware-backed device keys: malicious same-origin script or a compromised browser session may still use an unlocked key. Device status, assignment checks, tenant isolation, CSP, dependency control, secure sign-in and offline queue protections remain required.

**Recovery approval control:** the SQL draft now requires a reasoned request, a different active Research Manager to approve, requester-only retrieval, current-permission revalidation, a 15-minute approval window, and one-time envelope retrieval. The recovery request and approval are audited separately. This remains a draft until the updated PostgreSQL and local Supabase integration tests pass.

**Live collection remains blocked** until the recovery-code reveal/backup UI, replacement-device workflow, encrypted offline storage, lost-device handling, key rotation migration, and end-to-end acceptance checks are all integrated and reviewed.
