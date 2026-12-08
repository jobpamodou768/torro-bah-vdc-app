# Research protected-access coverage audit v0.1

**Status:** Engineering audit — draft; no migration or hosted database changes.  
**Reviewed ref:** `work/research-device-proof-e2e-local-2026-12-08`  
**Scope:** Auth session, trusted-device binding, Research RPCs, RLS and direct Data API access.

## Executive finding

The device-proof Edge Function now checks that the Supabase Auth session still exists. That is a useful, tested control for that endpoint only. It does not yet make the Research module device-bound.

The current Research SQL drafts do not establish a durable relationship between an Auth `session_id` and an approved Research device. The device-enrolment challenge table contains device, VDC, user, challenge and key-fingerprint fields, but no Auth session identifier. The existing Research RLS policies and authenticated RPCs check VDC permissions and workflow ownership, but do not consistently require a current Auth session plus an active approved device registration.

Therefore a user with an otherwise valid authenticated session and Research permission may reach some direct RLS-protected Research read paths or authenticated RPCs without proving that the request comes from an approved, active device. Device suspension/revocation is not yet a module-wide access revocation mechanism.

## Evidence in the reviewed draft

1. `docs/sql-drafts/research-community-intelligence-schema-draft.sql`
   - `research_device_registrations` stores user, VDC, device public keys, assurance and device status.
   - `research_device_enrolment_challenges` binds a challenge to a device, VDC, user and key fingerprints, but not to an Auth session.
   - The 27 Research tables have RLS enabled in the draft.
   - The 38 draft policies use VDC permissions, assignment ownership and workflow status; they do not call a shared active-device-session guard.
   - Direct authenticated reads are intentionally available on selected tables through RLS, so protecting RPCs alone would not close the access paths.

2. `docs/sql-drafts/research-community-intelligence-rpc-draft.sql`
   - Authenticated RPCs perform VDC permission, ownership, consent and workflow checks.
   - The device-proof service-only helper checks the existence of a matching row in `auth.sessions`, but it is called by the Edge Function for device proof and is not the common guard for Research RPCs.
   - The SQL grants allow authenticated execution of multiple Research workflow functions. Each must be checked for the shared session/device invariant before being exposed to the app.

3. `supabase/functions/research-device-proof/index.ts`
   - Auth validates the bearer token first; the function then reads the validated JWT's `session_id` and calls the service-only session existence RPC.
   - This does not bind the challenge to that session or establish an approved-device session binding for subsequent requests.

4. `docs/research-device-session-and-offline-lease-contract-v0.1.md`
   - Correctly records that module-wide device/session enforcement and offline lease issuance remain unimplemented and explicitly held.

## Required implementation design

### A. Session-bound enrolment proof

- Capture the validated request's `auth.jwt()->>'session_id'` when creating a device-enrolment challenge.
- Store the session UUID with the challenge; do not store access or refresh tokens.
- Require the same user and same live Auth session when completing proof.
- Consume the challenge once, with expiry and replay protection.
- Do not treat a proof-verified device as active until the independent device approver grants approval.

### B. Explicit device-session binding

Create an append-only/auditable binding record linking exactly one Auth session to one Research device registration, user and VDC. Enforce uniqueness for active Auth-session bindings. The binding is usable only when:
- Auth session still exists and belongs to the user;
- device registration is active and belongs to that user and VDC;
- membership/account remains active and approved in that VDC;
- binding is not revoked;
- request actor/session claims match the binding; and
- the caller still has the specific VDC permission for the requested operation.

Suspending or revoking a device must make every associated binding unusable immediately on the next protected request. Signing out/deleting the Auth session must do the same. A session binding must never grant permissions by itself.

### C. One common guard, applied at every boundary

Implement one narrowly scoped Research helper that fails closed for authenticated user requests and validates the complete binding. Apply it to:
- every authenticated SECURITY DEFINER Research RPC that reads or changes protected Research data;
- every direct authenticated RLS policy on Research tables, including restricted identity/answer data, assignments, instruments, interviews, responses, events, findings, snapshots and device records;
- every Edge Function and export/download path carrying a user context.

Do not force user-device binding on separately inventoried trusted service-role jobs that have no user session. Those paths need their own narrow service identity, purpose, tenant checks, explicit allowlist and audit trail. Never create a broad service-role bypass for user-originated requests.

### D. RLS and RPC inventory gate

Before changing policy/function bodies, produce a complete machine-checked inventory of:
- every Research table and every permissive RLS policy;
- every authenticated EXECUTE grant for a Research function;
- every Research Edge Function and export route;
- every service-role-only function and background path.

A permissive policy can allow access when any permissive policy evaluates true. The guard must therefore be included in each relevant permissive policy, not added as a separate permissive policy that accidentally broadens access. Test both direct PostgREST access and RPC calls.

### E. Offline leases remain separate

Do not issue offline leases as part of this work. First complete online session/device binding. Offline leases require separately approved governance, key custody, expiry, revocation limits, encrypted local queue and recovery controls.

## Required synthetic test matrix

1. No session claim, malformed session claim and missing Auth session are denied.
2. Auth session belonging to another user is denied.
3. Valid session with no device binding is denied.
4. Binding to a pending-proof or pending-approval device is denied.
5. Suspended and revoked devices are denied on the next request.
6. Device bound to another VDC or another user is denied.
7. Inactive account or unapproved membership is denied.
8. Removed Research permission is denied even when session and device remain active.
9. Another VDC's studies, interviews, response rows, sensitive ciphertext, events and snapshots remain inaccessible.
10. Every direct SELECT/INSERT/UPDATE/DELETE path is tested through PostgREST under authenticated JWTs.
11. Every authenticated Research RPC is tested with valid and invalid session/device bindings.
12. Consent withdrawal and restricted-answer purpose checks remain enforced.
13. Concurrent revocation during a write is tested for race safety and transaction semantics.
14. Service-role jobs are tested independently and cannot be invoked by anon/authenticated users.
15. Challenge replay, expiry, wrong session and wrong device proof are rejected.
16. Audit events are append-only and do not disclose sensitive answers.

## Release gates

- All tests use synthetic data in disposable local PostgreSQL/Supabase environments.
- Do not apply these drafts to hosted Preview or production.
- Do not add Research permission codes or assign them to roles without VDC governance approval.
- Do not authorise fieldwork, publish official statistics, create production encryption/signing keys or issue offline leases as part of this engineering change.
- Keep PR #35 a draft until the complete Research access-path inventory, implementation and test suite pass review.
