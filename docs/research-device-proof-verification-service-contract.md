# Research device proof-verification service contract

**Status:** implementation contract only. No Edge Function or production device activation is included yet. Research collection remains disabled.

## Key separation

Every device holds two unrelated, non-exportable P-256 key pairs:

- **ECDH P-256:** used only for per-record DEK wrapping in the device-held encryption protocol.
- **ECDSA P-256 / SHA-256:** used only to prove possession during device enrolment.

Never attempt to sign an enrolment challenge with the ECDH key. The registration stores both public JWKs and separate RFC 7638 thumbprints. The verifier recomputes both thumbprints from canonical public JWK members; it never trusts client-supplied thumbprints.

## Enrolment request

The authenticated client calls `research_request_device_enrolment` with VDC scope, a display-only label, platform, ECDH public JWK/thumbprint, ECDSA proof public JWK/thumbprint and an assurance claim.

The SQL RPC:
1. derives the actor only from `auth.uid()`;
2. requires `collect_research` permission for the requested VDC;
3. validates both public P-256 JWK shapes and rejects private `d` members;
4. creates a `pending_proof` registration;
5. creates a random challenge bound in the database to the user, VDC, device registration and both key thumbprints;
6. expires the challenge after five minutes; and
7. appends an enrolment-request event.

The returned challenge is public, single-use and short-lived. It is not a credential and does not authorise collection, offline access, sync or key distribution.

## Trusted Edge verifier — required implementation

A dedicated Edge Function must:

1. Require a valid Supabase user access token and derive user identity from verified JWT claims, never request JSON.
2. Fetch the pending challenge and registration using a narrowly scoped server-side service client; do not expose challenge-table reads to clients.
3. Confirm challenge is unused, unexpired and matches the authenticated user, requested VDC, registration ID, ECDH thumbprint and proof-key thumbprint.
4. Recompute RFC 7638 thumbprints for both stored public JWKs and compare them to the stored values.
5. Verify the ECDSA P-256/SHA-256 signature over the exact UTF-8 challenge value using the stored proof-signing public key. Reject malformed signatures, wrong keys, wrong scope, replay and expired challenges.
6. Invoke a separate service-role-only database RPC that atomically locks and consumes the challenge, verifies its bindings again, stamps proof verification, moves the registration from `pending_proof` to `pending_approval`, and appends a `proof_verified` event.
7. Return only the resulting pending state. Never return keys, private material or respondent data.

The service-only completion RPC must check `auth.role() = 'service_role'`, have an empty search path, accept the exact challenge and registration identifiers, lock both rows, re-check expiry and one-time use, and fail if any status or fingerprint differs. Do not accept a client-supplied boolean such as `proof_verified=true`.

## Human approval and revocation

The SQL draft includes:
- `research_approve_device_enrolment`: requires the new `manage_research_devices` permission, a verified `pending_approval` registration, an active account linked to an approved member in the same VDC, and a reason. The approver must be a different user from the device owner. It records the approver and reason.
- `research_suspend_device_registration`: permits a reasoned temporary suspension only for an active device.
- `research_reactivate_device_registration`: permits reactivation only after the owner's account and approved VDC membership are current again.
- `research_revoke_device_registration`: requires the same explicit permission, requires a reason, and makes revocation terminal.

The permission is added to the permission catalogue only. No role is granted this permission by this draft. VDC authority mapping and separation of duties must be separately approved. A device cannot approve itself; the device owner must not gain approval authority merely by requesting enrolment.

Suspension/reactivation, membership-loss checks on every protected operation, short-lived device assertions, offline leases, key-envelope delivery and recovery remain separate gates. No device is considered production-active merely because these draft functions exist.

## Required adversarial tests

- invalid JWT, wrong user and wrong VDC;
- altered ECDH or ECDSA public key and thumbprint mismatch;
- private JWK member or unsupported curve/algorithm;
- wrong signature, altered challenge and signature verified against wrong key;
- challenge replay, expiry race and concurrent completion attempts;
- proof verified after registration status changes;
- approval before proof verification, missing approval reason and unapproved role;
- cross-VDC approval/revocation attempt;
- revoked registration cannot be reactivated;
- audit trail is append-only and contains no key bytes, signatures, challenge values or respondent plaintext.

## Data handling

Do not log challenge values, signatures, public JWK bodies, key material, session tokens or research payloads. Audit events should contain identifiers, action, reason code, outcome and timestamp only. Retain device metadata only under an approved retention policy.

## Runtime configuration

- Configure `APP_ALLOWED_ORIGINS` as a comma-separated allowlist of the actual production and approved preview web origins. Browser-origin requests fail closed when the origin is not listed.
- Native Android requests without a browser Origin header still require a valid Supabase user bearer token.
- Configure `SUPABASE_URL`, `SUPABASE_ANON_KEY` and `SUPABASE_SERVICE_ROLE_KEY` only in the Edge Function's server-side secrets. Never expose the service-role key to the PWA, Android app, logs or repository.
- The function has not been deployed. No production or Preview environment variables have been changed.
