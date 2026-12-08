# Research device bootstrap and repeat-session ceremony v0.1

**Status:** Design hold point; no production keys, live device enrolments or fieldwork authorised.

## Why this is required

The session-bound Research access model requires an approved device registration for each Auth session and VDC. Ordinary device approval is intentionally independent: an officer cannot approve their own newly enrolled device, and the approving officer must already use an active trusted device.

A brand-new VDC has no active device yet. Without a separately governed initial trust ceremony, its first devices cannot be approved. Weakening ordinary approval or allowing self-approval would create a bootstrap bypass.

## Required first-device ceremony

The initial trust process must:
1. Confirm the VDC tenant identity and its recognised governing authority.
2. Confirm the names and current appointments of the initial device custodians.
3. Require two independent VDC-authorised approvers or an explicitly authorised external onboarding attestor.
4. Issue a one-time, short-lived enrolment authorisation bound to the VDC, named officer, device public-key fingerprint and approved purpose.
5. Require the officer to complete the same cryptographic device proof used by ordinary enrolment.
6. Record who authorised the bootstrap, the evidence reference, device fingerprint, session binding, time, expiry and outcome.
7. Immediately invalidate unused authorisation after expiry, cancellation or successful use.
8. Ensure the platform operator cannot use the ceremony to read or own the VDC's research records.

No permanent shared password, universal master code, or reusable platform-wide bypass is acceptable.

## Options requiring governance and security review

- **Two-person VDC bootstrap:** Chairperson and Secretary General (or formally delegated replacements) attest the initial device; a separately scoped onboarding function activates only the first designated device.
- **Independent onboarding attestor:** A named regional/national VDC authority verifies the VDC and initial office holders and signs a one-time authorisation.
- **Existing trusted-device transfer:** For later device replacement, an already active device plus an independent device manager approves the replacement. This does not solve first-ever onboarding by itself.

The preferred option must be formally approved and have a documented fallback for loss of both initial devices.

## Repeat-login/session binding

A new Auth session must not inherit trust merely because the user has an account. It must prove possession of the registered device key and create a fresh session-to-device binding.

The current draft binds the first proof-verified session to the new device registration. A separate, narrowly scoped rebind flow is still needed so that an already approved device can prove possession and bind a later Auth session without creating duplicate device registrations or requiring the full new-device approval process again.

The rebind flow must verify:
- the current Auth session is live and belongs to the authenticated user;
- the existing device is active, approved and owned by that user in that VDC;
- the proof is signed by the registered device key;
- the new session has no conflicting active device binding for that VDC;
- the binding is one-time, replay-resistant and auditable.

## Governance and security hold points

- Do not self-approve initial or replacement devices.
- Do not permit an untrusted session to access Research records while waiting for device approval.
- Do not issue a production signing key, offline lease or universal bootstrap credential before key custody and recovery are approved.
- Do not add Research permissions to VDC roles without the separate governance decision.
- Keep all development tests synthetic and local until the ceremony and rebind flow pass review.
