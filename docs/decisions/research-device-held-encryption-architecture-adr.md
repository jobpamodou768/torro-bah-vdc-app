# Architecture Decision Record: Research data encryption and device trust

- Status: Proposed target architecture; implementation and governance approval pending
- Scope: Research, Statistics & Community Intelligence module
- Applies to: Android native client, PWA client, backend services, encrypted backups and device recovery
- Safety state: Synthetic data only; no production keys, provider account, billing, schema change or live Supabase operation is authorised by this ADR

## Context

The research module may eventually process household-level and respondent-level information. Database encryption at rest alone is insufficient because privileged database access, backups, exports or a compromised server could expose plaintext if the backend routinely decrypts records.

The project already has design-only documents for key lifecycle, device enrolment, provider selection and a provider-neutral test contract. Those documents explicitly leave the encryption trust model, recovery implementation, provider and device policy unresolved.

The objective is to minimise who can ever decrypt respondent content, while retaining a recoverable and supportable system. No design can remotely recall plaintext already viewed, photographed, copied or decrypted on a disconnected device. That residual risk must be disclosed and controlled.

## Decision proposed

### 1. Target trust model: device-held end-to-end encryption

Adopt device-held end-to-end encryption as the target for protected respondent identity and answer content.

- Encryption and decryption of protected content occur on an enrolled, authorised client device.
- The backend stores, routes and backs up ciphertext and non-secret envelope metadata only.
- Ordinary application servers, database administrators and platform operators must not receive plaintext data-encryption keys (DEKs) or respondent plaintext as part of normal operation.
- The backend must not expose a general-purpose DEK unwrap endpoint.
- Server-side authorisation remains mandatory for every operation. Encryption is not a replacement for membership, study assignment, consent, purpose, role, tenant or workflow checks.
- Public questionnaire configuration and minimised operational metadata may remain server-readable where justified and protected by tenant-scoped RLS.

This is a target, not a claim that end-to-end encryption is implemented today. It may only be claimed after the full client, recovery and adversarial test suite passes independent review.

### 2. Envelope encryption and tenant isolation

- Generate cryptographically random 256-bit DEKs using a vetted cryptographic API.
- Scope keys to one VDC and a narrowly defined study/data purpose. Never share a DEK across VDCs.
- Use a reviewed authenticated-encryption implementation, such as AES-256-GCM with a fresh unique 96-bit nonce per encryption, or another independently approved modern AEAD construction.
- Bind VDC ID, study ID, record/interview ID, field purpose, schema version and key version as authenticated context. Reject wrong-context or altered ciphertext.
- Wrap each DEK for each authorised enrolled device using a vetted hybrid public-key envelope mechanism. Do not invent cryptography or write custom split-key algorithms.
- Keep key bytes out of Supabase tables, browser storage, source code, repository secrets, logs, analytics, URLs and CI artifacts.
- Store only ciphertext, nonce, algorithm/format identifiers, opaque key references, key versions and required non-sensitive sync metadata.

### 3. Device trust

- Android native is the preferred first protected-offline platform. Use Android Keystore non-exportable private keys; prefer hardware-backed keys when available and record the assurance level.
- Device enrolment must use a fresh key pair and server-issued, single-use, short-lived challenge signed by the device private key.
- A device remains pending until a separately authorised VDC approval is recorded. Registration alone never grants key access.
- Bind every device to one user, one VDC and a specific public-key fingerprint.
- Re-check active account, approved membership, VDC, device state, study assignment, permission, consent, purpose, questionnaire version and replay/idempotency controls on every protected online operation.
- Device name, browser user-agent, IMEI, advertising ID or editable client identifier is never proof of device identity.
- A suspended, revoked, unsupported or untrusted device fails closed.

### 4. PWA policy

The PWA must not silently claim Android Keystore-equivalent assurance.

- Until browser key persistence, profile compromise, logout, browser reset, device loss and recovery are independently validated, disable protected offline collection on PWA-only devices.
- Do not persist plaintext protected fields in localStorage, sessionStorage, Cache Storage, service-worker assets, logs or analytics.
- WebCrypto and IndexedDB may be used only after a browser-specific security review proves that only ciphertext and properly wrapped/non-extractable key material persist.
- If browser capabilities do not meet the approved security contract, protected offline mode remains unavailable. No plaintext or hard-coded-key fallback is permitted.

### 5. Recovery and key custody

Recovery must preserve the device-held trust boundary.

- Appoint at least two VDC-approved key custodians through a formal governance decision. No existing executive role automatically becomes a custodian.
- Require dual control for recovery and succession. Custodians must not be able to recover data unilaterally.
- Recovery material must be generated by a cryptographically secure process, held separately from ciphertext backups and never sent by email, SMS, chat or stored beside the encrypted data.
- Preferred recovery outcome: a vetted HSM/secure hardware or independently reviewed threshold-custody mechanism re-wraps the affected DEK to the replacement device's public key without exposing plaintext DEKs to the application server or either custodian.
- The recovery proof of concept must demonstrate that the backend cannot obtain the plaintext DEK during recovery. A conventional server-side KMS unwrap that returns a plaintext DEK to application memory does not meet this end-to-end requirement.
- Do not implement home-grown Shamir sharing, split-key logic or a custom cryptographic protocol. Use an independently reviewed mechanism and external security review.
- If no practical provider/mechanism can meet this requirement, stop and present the trade-off for an explicit governance decision. Do not quietly weaken the architecture or market server-authorised encryption as end-to-end encryption.
- Test clean-device recovery, one custodian unavailable, custodian offboarding, lost recovery material, provider outage and corrupted backup. If all approved recovery material is lost, protected content may be permanently unrecoverable; disclose this plainly.

### 6. Backup

- Back up ciphertext, envelope metadata and audit records with encryption, access controls and retention limits.
- Back up recovery material separately under dual control and a distinct custody boundary.
- A database or object-store administrator must not gain respondent plaintext from a backup restore.
- Test restoring ciphertext and key-version metadata into an isolated environment, then recover access only through the approved device/custodian process.
- Document backup expiry and downstream-copy handling. Never claim immediate secure erasure from immutable backups, exports, screenshots or offline devices without evidence.

### 7. Rotation and revocation

Use explicit key states: pending, active, decrypt-only, revoked and destroyed (only where destruction is verifiable).

- Routine wrapping-key/recovery-key rotation should re-wrap DEKs where possible, without exposing plaintext DEKs to application servers.
- Rotate DEKs and re-encrypt affected content when compromise or policy requires it.
- New writes use only active key versions. Older versions remain decrypt-only only for a documented recovery window.
- Revoked keys cannot encrypt or decrypt. Revocation is audited and cannot be reversed through the normal lifecycle API.
- Record actor, approver, VDC scope, key reference/version, reason, time, result and correlation ID. Never log key bytes, recovery secrets or plaintext.
- Verify record counts, integrity and restore dependencies before retiring old versions.

### 8. Lost-device response and offline limits

On a loss report:

1. Suspend or revoke the device registration immediately on the server.
2. Revoke associated sessions/refresh credentials where supported.
3. Deny future key enrolment, key-envelope retrieval, protected RPCs and sync from that device.
4. Assess whether the device private key or any DEK may have been exposed; rotate affected keys under the approved process.
5. Identify unsynced encrypted work and recover it only through the approved recovery path.
6. Record the incident and unresolved exposure in the audit trail.

Revocation cannot reach a disconnected device until it reconnects. The app cannot guarantee remote erasure from an offline or unmanaged device, nor recall content already decrypted or copied. Offline access therefore requires a signed, device/user/VDC/study/assignment-bound lease with an explicit expiry and monotonic counter.

The maximum offline lease duration and permitted offline data classes remain a VDC/business policy decision. Do not invent a duration in code. Until approved, protected offline collection remains disabled.

## Provider strategy

- Continue development with the existing ephemeral in-memory test adapter only. It must remain test-only and must never be selectable by production application code.
- Do not create a cloud account, enable billing, provision a key or commit credentials as part of this ADR.
- Google Cloud KMS may remain a candidate for narrowly scoped HSM-backed recovery/custody functions only if the proof of concept demonstrates the required non-exporting re-wrap operation and policy controls. A normal KMS decrypt operation returning plaintext to the backend does not satisfy the target trust model.
- AWS KMS and other providers may be assessed against the same criteria. Supabase Vault is not a substitute for device-held respondent-data encryption.
- Provider, region, residency, cross-border processing, cost, availability, IAM policy and incident ownership require a separate approval.

## Required implementation sequence

1. Finalise threat model and trust-boundary diagrams.
2. Prototype client-side encryption/decryption with synthetic records and vetted libraries only.
3. Prove DEK envelope creation, per-device wrapping, AAD binding, tamper rejection and VDC isolation.
4. Prove Android Keystore device enrolment and proof-of-possession.
5. Prove dual-custodian recovery re-wrap without backend plaintext-key exposure.
6. Prove rotation, revocation, device loss, offline lease expiry and multi-device enrolment.
7. Prove ciphertext-only persistence, sync idempotency, backup/restore and retention/deletion behaviour.
8. Add adversarial tenant, replay, stale-device, compromised-session and provider-outage tests.
9. Obtain independent cryptographic/security review and VDC governance approval.
10. Only then consider enabling a controlled pilot with synthetic data, followed by a separately approved real-data release.

## Acceptance tests

The design is not accepted until tests demonstrate:

- database, backup and ordinary backend access reveal no protected plaintext or DEK;
- a device can decrypt only envelopes intended for its key and exact VDC/study/record/field context;
- another VDC's identifiers, keys, envelopes or device registrations cannot be substituted;
- altered ciphertext, nonce, AAD, version or envelope is rejected;
- revoked/suspended devices and inactive users/memberships cannot obtain new envelopes or sync;
- offline leases expire and stale/replayed requests are rejected;
- recovery requires dual custody and never exposes a plaintext DEK to application-server memory;
- key rotation preserves approved old-record access while preventing new writes under retired keys;
- backup restore works only through the authorised recovery path;
- audit logs contain no secrets or respondent content;
- PWA unsupported-key cases fail closed;
- no production key, credential or real respondent data appears in source control, CI output or test fixtures.

## Open governance decisions

These decisions must be approved before field use:

1. Named key custodians, dual-control threshold, succession and emergency recovery authority.
2. Which authority approves device enrolment, suspension and revocation.
3. Whether protected offline collection is Android-only for the initial release (recommended) or later permitted on validated PWA devices.
4. Maximum offline lease duration and allowed offline data classes.
5. Backup retention, downstream-copy handling and respondent retention policy.
6. Provider, region, data residency, cross-border processing and any paid-service budget.
7. Whether the VDC accepts the possibility of permanent data loss if all approved recovery material is lost.

## Explicit non-authorisations

This ADR does not deploy code, create keys, provision a KMS, change Supabase, create production tables or permissions, approve a retention period, appoint custodians, enable fieldwork or authorise collection of real respondent data.
