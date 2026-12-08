# Research module — device enrolment, trust and revocation workflow design

## Status and scope

Design only. This document does not create device tables, permissions, production credentials, device registrations or production integrations. It defines the security contract before implementation.

The encryption trust model has since been selected for the first implementation stage: device-held end-to-end encryption using per-record DEKs wrapped to separately approved device public keys. See [the device-held key custody decision](research-device-held-key-custody-decision.md). This selection does not approve production key creation, fieldwork, offline collection or a key-release service.

The Research module remains non-collecting. Use synthetic test identities only.

## Security objectives

1. A valid user session alone does not authorise protected offline research.
2. Every enrolled device belongs to one authenticated user and one VDC scope.
3. Device identity is proved by possession of a device-held private key, not by a client-supplied device name, browser string, IMEI or editable identifier.
4. Device approval, suspension, revocation and key-release decisions are server-authoritative and audited.
5. A device in one VDC cannot use its enrolment to access another VDC.
6. Lost, shared, rooted, jailbroken, compromised, unsupported or untrusted devices can be denied protected offline access.
7. Revocation blocks future online operations immediately. Offline copies already decrypted or exported cannot be remotely recalled; this limitation must be explicit.

## Device identity model

Each device registration should have:
- a random, opaque device-registration UUID;
- authenticated owner user ID;
- VDC ID;
- platform class (Android native or browser/PWA);
- public-key algorithm and public-key material or approved public-key reference;
- public-key fingerprint;
- device-key version;
- lifecycle status;
- created, approved, last-seen, suspended and revoked timestamps;
- approval/revocation actor and reason references;
- app version and security capability metadata, minimised to what is necessary;
- an append-only device event history.

Do not collect IMEI, advertising ID, contact lists, location history or unrelated device identifiers. A friendly device label is display metadata only and must never be used as an authenticator.

## Proposed lifecycle

`unregistered → pending_approval → active → suspended → active` (only after a new, audited approval)

Terminal path: `active/suspended → revoked`.

- **Unregistered:** no protected operation or offline key access.
- **Pending approval:** device public key is registered, but protected data remains inaccessible.
- **Active:** the device has proved possession of its private key and received approval for the named user and VDC.
- **Suspended:** temporary deny state for investigation, overdue review, account suspension or risk response. No key release or protected sync.
- **Revoked:** terminal registration state. No reactivation; a new enrolment is required.

An account suspension, loss of approved membership, removal from the VDC, role/assignment removal where relevant, or VDC closure must deny protected operations even if the device record still says active.

## Enrolment sequence

1. User signs in through the existing authentication provider.
2. Server verifies active account, approved VDC membership and the authority to request a device enrolment.
3. Device creates two distinct key pairs using the strongest supported platform facility. The ECDH key is exclusively for DEK wrapping; a separate ECDSA key is exclusively for proof-of-possession. Never attempt to sign with the ECDH key:
   - Android native: Android Keystore, non-exportable private key, hardware-backed where available;
   - PWA: WebCrypto non-extractable private key persisted only where browser structured-clone support and security testing permit.
4. Device submits both public keys, separate algorithm identifiers and RFC 7638 public-key thumbprints, VDC scope and minimal platform capability data. The server recomputes both thumbprints from canonical public JWKs; it does not trust client-supplied fingerprints.
5. Server issues a single-use, five-minute enrolment challenge bound to user ID, VDC ID, device-registration ID, ECDH-key thumbprint, ECDSA proof-key thumbprint and expiry.
6. Device signs the challenge with its separate ECDSA private key; a trusted Edge verifier recomputes key thumbprints and verifies the signature, one-time use, expiry and exact scope. The database does not pretend to verify ECDSA itself.
7. Device remains pending until the VDC-approved authority completes the required approval. Do not assume a particular executive officer is a device custodian or approver.
8. On approval, server marks the registration active and records the approver, reason, timestamp and device event.
9. Only after the encryption trust model is approved may a separate key-release service consider this active device. Enrolment by itself never returns a DEK or KEK.

## Every protected operation must re-check

- current authenticated user and active session;
- active user account;
- approved membership and current VDC membership;
- requested VDC matches the device registration VDC;
- device status is active and not revoked/suspended;
- proof of possession or a fresh, scoped device assertion is valid;
- research permission and assignment are valid for the specific study/interview;
- consent, purpose, questionnaire version and workflow state are valid;
- request nonce/idempotency identifier has not been replayed;
- required access event is recorded.

Do not rely on a permission list or device status cached in the browser as the final authorisation decision.

## Device revocation and incident response

1. An authorised VDC device administrator or approved incident authority records the reason and revokes/suspends the registration.
2. Server rejects future key release, protected RPCs and sync requests for that registration.
3. Revoke associated refresh/session credentials where policy and provider support permit; do not assume this erases local content.
4. Mark affected device keys and any potentially exposed DEK scope for security review. Rotate/re-wrap keys only under the separately approved key lifecycle.
5. Identify unsynced encrypted records and use only the approved recovery path. Never bypass key protections to rescue data.
6. Append an audit event containing actor, target user/device, VDC, reason, operation, timestamp and outcome—never key bytes or respondent plaintext.
7. For a disconnected device, revocation takes effect when it reconnects. The system cannot guarantee remote erasure from an offline or unmanaged device.

## Offline authorisation and leases

Offline use creates a residual exposure window. It must not be enabled until the trust model is chosen and tested.

The implementation must use a server-issued, signed offline capability bound to:
- one user;
- one device registration and key fingerprint;
- one VDC;
- one study and enumerator assignment;
- permitted operation set;
- questionnaire version;
- issue and expiry times;
- unique lease identifier and monotonic counter.

The app must fail closed when the lease expires, the device key cannot be unlocked, the assignment is withdrawn, or the local security capability is inadequate. Do not invent a lease duration in code: the maximum offline window must be an explicit VDC/business security decision based on risk and field conditions.

Offline revocation cannot be instantaneous on a disconnected device. The residual risk must be documented and controlled by the maximum approved lease, minimal local data, encryption, device lock requirements and incident response.

## Android and PWA assurance differences

- Android Keystore should be the preferred path for a native Android client. Use non-exportable keys and verify hardware-backed support where available; record assurance level without collecting unrelated device identifiers.
- PWA WebCrypto is not equivalent to hardware-backed Android Keystore. Browser profile compromise, device compromise, browser reset and key persistence differences remain risks.
- If the PWA cannot safely protect a device key or persist an approved non-extractable key, disable protected offline access on that browser. Never fall back to plaintext or a hard-coded key.
- A browser/PWA enrolment must not be presented as a fully hardware-bound device identity.

## Audit and privacy

Device events should be append-only and include:
- enrolment requested, challenge issued, challenge verified, approval granted/denied;
- activation, suspension, reactivation, revocation;
- failed proof-of-possession, wrong-VDC request, expired lease and denied key release;
- actor/service, device registration ID, VDC, reason code, timestamp and result.

Never log private keys, DEKs, KEKs, recovery secrets, challenge signatures beyond what is strictly required for verification, plaintext respondent data or full sensitive payloads. Retain the minimum device metadata required for security, accountability and approved retention rules.

## Required tests before field use

- user cannot register a device for another user or VDC;
- guessed/altered device UUID cannot grant access;
- wrong key, wrong challenge, replayed challenge and expired challenge are denied;
- pending, suspended, revoked and unknown devices are denied;
- active device with inactive account or unapproved membership is denied;
- revoked role or study assignment is denied even if device remains active;
- key-release and sync reject a device from another VDC;
- revocation blocks online operations and is enforced when a device reconnects;
- expired offline lease denies protected access;
- PWA unsupported-key persistence fails closed;
- Android hardware-backed and software-backed assurance levels are distinguished;
- logs and audit events contain no key material or respondent plaintext;
- restore, lost-device and unsynced-interview recovery paths work without bypasses.

## Decisions still required

- Whether a second approved device can be enrolled for recovery and how recipient envelopes are rewrapped.
- Which VDC authority may approve device enrolment and revocation, with separation of duties.
- Whether the VDC permits PWA offline protected work or limits it to the Android native app.
- Maximum offline lease duration and what data classes may be taken offline.
- Key recovery custodians, dual-control threshold and succession procedure.
- Provider, data-residency region, costs and any paid service approval.

Until authority mapping, the proof-verification Edge Function, service-only proof completion, key custody/recovery and adversarial tests are complete, device enrolment and protected offline collection remain disabled. No role mapping or production schema change is authorised by this design.
