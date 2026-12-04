# Research module — application authentication, permissions and device-access review

## Review scope and status

Reviewed the feature-branch application snapshot at commit `1aeaab7852ccca5cefbdd3485693a5284db53574`, including:
- `preview/app.js` authentication, account, role, sign-out and local record handling;
- `preview/research-v1.js` research interface behaviour;
- `preview/sw.js` service-worker caching behaviour;
- the existing VDC permission matrix and selected membership/officer workflow migrations.

This is a source review, not a live penetration test. No live Supabase project, user account, device or respondent data was accessed or changed.

## Findings

### 1. Research interface is currently non-collecting — positive control

The research UI labels itself as a development preview and states that collection is disabled. Its fieldwork example uses fictional selections. The current `preview/research-v1.js` has no references to Supabase, fetch/XHR, localStorage/sessionStorage, IndexedDB, Cache Storage, WebSocket, sendBeacon or service-worker APIs. It does not submit or persist the preview selections.

**Assessment:** The current UI is a display-only prototype. Keep this invariant until the backend, consent, authorisation, encryption and device controls are production-ready.

### 2. Sign-in checks account status and membership — useful foundation, incomplete device assurance

The app signs in through Supabase Auth, then checks `user_accounts.account_status` before showing the dashboard. It resolves the linked member and VDC, and requests active VDC role codes through the existing RPC. Several modules separately call `get_my_vdc_permissions` and use those results to control visible actions.

**Boundary:** Client-side hiding and role loading are not security boundaries. Every research read/write RPC and table policy must independently check the authenticated actor, active account, approved membership, VDC scope, role permission, assignment, purpose and workflow state. A user must not gain access by changing browser JavaScript or calling an RPC directly.

### 3. No device-enrolment or device-revocation workflow was found

In the reviewed application files and migrations, there is no implemented research device registry, device-bound key, device approval/revocation flow, device risk state, or server-side rule requiring an enrolled device for protected offline work.

**Assessment:** A signed-in session is not proof that a device is trusted. Do not enable protected offline research until device identity, enrolment, revocation, lost-device response and key release checks are implemented and tested.

### 4. Existing Officer Toolkit records are stored as plaintext in browser localStorage

The general Officer Toolkit saves records in a user-specific localStorage key and offers JSON export/import. The app's own notice says those records are local to the device and do not sync. The records are not encrypted by the reviewed application code, and the local copy remains in the browser profile after sign-out. The key is scoped by user ID, not by VDC or device trust.

**Risk:** Anyone who can access the unlocked browser profile or its local storage may be able to read or export those records. This is separate from the research module, which currently does not store data. Do not silently migrate, clear or rewrite existing local records in this security stage; doing so could destroy user work. Track this as a separate remediation with backup, migration and recovery tests.

### 5. Sign-out UI cleanup is not a complete session/device lifecycle

The explicit sign-out button calls Supabase sign-out and clears the in-memory records array and dashboard visibility. The auth-state listener currently handles password recovery, but does not centrally handle a `SIGNED_OUT` event or a session revoked/expired state by locking the application and clearing all module state.

**Risk:** An auth event caused outside the sign-out button may leave already-rendered content visible until another operation fails or the page reloads. This should be fixed centrally before protected research access is enabled. The fix must not delete locally saved Officer Toolkit records without a separately approved migration policy.

### 6. Service worker currently caches same-origin GET responses broadly

The current service worker caches same-origin GET responses, in addition to a static asset precache. It does not cache cross-origin Supabase API requests in the current architecture. However, broad same-origin caching is an unsafe default if authenticated same-origin endpoints or private responses are introduced later.

**Requirement:** Before protected research endpoints are served from the app origin, change caching to a strict static-asset allowlist and explicitly bypass all authenticated, private, API, export and respondent-data routes. Add tests proving those routes are never cached.

## Required implementation order

1. Preserve the non-collecting research UI and its regression tests.
2. Implement central auth-state locking for sign-out, expiry and revocation, clearing in-memory protected views without deleting existing local drafts.
3. Design device enrolment and revocation as a server-authoritative workflow. Include device ID, owner, VDC scope, public-key/device-key metadata, status, enrolled/revoked timestamps, last-seen time and audit events. Never treat a client-supplied device label as proof of device identity.
4. Require active enrolled-device status in the server-side key-release and protected research RPC path. A revoked or unknown device must fail closed.
5. Restrict service-worker caching to an explicit static allowlist before any authenticated same-origin API is added.
6. Address existing local Officer Toolkit plaintext storage in a separate, backwards-compatible migration plan. Preserve user data and provide verified export/recovery before any transformation.
7. Run adversarial tests for expired/revoked sessions, stale UI, guessed IDs, cross-VDC access, device revocation while online/offline, replayed sync, cache inspection, backup/export and interrupted sign-out.
8. Only after the chosen encryption trust model, device recovery and the above tests are approved may the research collection lock be reconsidered.

## Release decision

**Research data collection remains disabled.** The source review found a useful authentication and permission foundation and a safely non-collecting research preview, but no device trust layer or protected offline implementation. The existing plaintext local Officer Toolkit storage and auth-state cleanup gaps require separate remediation and must not be confused with a completed research encryption system.

No production code path, Supabase project, role assignment, paid provider, cloud key or deployment was changed by this review.
