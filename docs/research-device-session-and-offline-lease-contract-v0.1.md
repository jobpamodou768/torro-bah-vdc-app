# Research device session binding and offline lease contract

**Status:** Engineering contract draft — not a deployment or fieldwork approval.  
**Date:** 8 December 2026  
**Scope:** Research device trust, Auth session revocation, protected RPC access and offline operation.

## 1. Implemented session-revocation guard

The current device-proof Edge Function now:

1. Validates the bearer token with Supabase Auth `getUser`.
2. Reads the `session_id` claim only after Auth has validated the JWT.
3. Calls the service-role-only `research_device_auth_session_active(session_id,user_id)` RPC.
4. Fails closed if the session check errors, the claim is missing, or the matching `auth.sessions` row no longer exists.

The SQL function has an empty search path and EXECUTE is revoked from PUBLIC, anon and authenticated; only service_role may call it. The PostgreSQL compatibility harness and local Supabase Auth/PostgREST integration test active and deleted session rows, verify the service-role API result, and confirm that a revoked session cannot continue device proof. Clean-main run #1226 passed all three SQL/security jobs; Edge proof Deno run #68 also passed.

This closes the logout/revocation gap for the device-proof endpoint. It is **not yet a complete device-to-session binding for every Research API**. Existing Research RPCs and RLS policies still need a common active-device-session guard before the app can rely on device revocation as a platform-wide access control.

## 2. Required active device-session binding

The target relationship is:

- One Supabase Auth session is bound to exactly one approved device registration.
- The session owner, device owner, VDC and approved membership must all match.
- The device must remain in `active` status.
- The Auth session must still exist in `auth.sessions`.
- The binding itself must be active and not revoked.
- The current user must still hold the required VDC permission for the requested operation.

The binding must be created only after a fresh device-key proof that is bound to the exact Auth `session_id`, device registration and VDC. A user token alone must never be sufficient to bind an arbitrary device. The session-binding challenge must be one-time, short-lived, replay-resistant and recorded in the append-only device event history.

The database should store only the Auth session UUID and relationship metadata. It must never store access tokens, refresh tokens or bearer credentials. Auth sign-out/session deletion should invalidate the binding on the next sensitive request. Device suspension/revocation should invalidate all associated bindings for Research operations without unnecessarily terminating the user's unrelated VDC sessions.

## 3. Enforcement coverage required before app integration

A single helper should express the active-device-session invariant and be called from:

- every sensitive Research write, review, approval, export and publication RPC;
- every Research read path that exposes restricted or protected material;
- RLS policies for any direct authenticated read path that remains;
- Edge Functions, background jobs and scheduled exports where user/device context applies.

Service-role and owner-context paths must be separately inventoried and audited. They must not become bypasses merely because they do not carry a normal user JWT. Public/anonymous routes remain denied unless explicitly approved for a narrowly defined public output.

The final integration test matrix must include: missing binding, another user's session, another VDC, expired or deleted Auth session, disabled account, unapproved membership, suspended device, revoked device, permission withdrawal, concurrent revocation during a write, service-role route coverage and attempts to replay a prior device-binding challenge.

## 4. Offline lease design — not implemented

Offline collection needs a separate, server-issued authorisation lease. A device must never be able to mint its own lease or extend an expired lease by changing its local clock.

A future lease should be signed by a dedicated server-side asymmetric signing key, with the verification public key pinned in the application. It should bind at minimum:

- VDC, study and approved fieldwork assignment;
- device registration and Auth session binding;
- permitted operation set and approved questionnaire/version;
- lease identifier and monotonic anti-replay/anti-rollback counter;
- issue time, not-before time and strict expiry;
- issuer key identifier and policy version.

A lease is not an Auth session and cannot extend a user login. It grants only a narrow, time-bounded offline capture capability. Once the lease expires, the device must stop new protected collection and must not upload until it can re-establish an authorised session and pass server checks. Encrypted local queues must be ciphertext-only, replay-resistant, idempotent and conflict-audited.

Offline devices cannot receive immediate remote revocation while disconnected. A strict expiry bounds this exposure but does not erase keys or plaintext already available to a compromised/offline device. The app must clearly show lease state, remaining validity and blocked actions.

## 5. Unresolved trust and governance decisions

No server-side lease signing key, private-key custody arrangement, key rotation process or production issuer has been created or approved. A signing service introduces a new trust root and must not reuse device ECDH or ECDSA private keys. Before implementation, independently review whether the issuer key should be held by a managed HSM/KMS or another approved custody arrangement, who can authorise issuance, how key compromise is handled and how public-key rotation reaches offline devices.

VDC governance must approve the offline fieldwork purpose, permitted forms/data, maximum lease duration, device assurance requirements, responsible custodians, lost-device process and participant-consent constraints. Engineering must not choose these as silent defaults.

## 6. Explicit hold points

- Keep Research collection disabled and all questionnaire instruments draft-only.
- Do not issue production device/session bindings or offline leases.
- Do not create a production lease signing key or store private signing material in Preview.
- Do not treat a successful device-proof CI run as Android Keystore assurance.
- Do not enable offline collection until the session-binding checks cover all relevant RPC/RLS/export paths and the lease issuer and recovery model receive independent security and VDC governance approval.

**Conclusion:** Auth-session revocation is now checked by the device-proof endpoint and has isolated PostgreSQL coverage. Complete session-to-device binding across all Research access paths and a governed server-signed offline lease remain separate, required engineering stages.