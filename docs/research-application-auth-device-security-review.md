# Research module — application authentication, permissions and device-access review

## Review scope and status

Reviewed the active Preview entry points at commit `e2c6d3169cad9a04fc58ddae7266b3609d401983`:
- `preview/index.html` loads `preview/app-v80.js`, `preview/config-v51.js`, `preview/research-v1.js`, and registers `preview/sw-v95.js`;
- `preview/app-v80.js` authentication, account, role, sign-out, Officer Toolkit local/cloud record handling;
- `preview/research-v1.js` research interface behaviour;
- `preview/sw-v95.js` service-worker caching behaviour;
- the existing VDC permission matrix and selected membership/officer workflow migrations, including the Officer Toolkit record RLS policies.

Earlier source review initially inspected `preview/app.js` and `preview/sw.js`, which are not the active files referenced by the current Preview HTML. This document corrects that scope and records findings from the actual loaded versions. The service-worker restriction described below was subsequently implemented in the same active file and tested in CI.

This is a source review, not a live penetration test. No live Supabase project, user account, device or respondent data was accessed or changed.

## Findings

### 1. Research interface is currently non-collecting — positive control

The research UI labels itself as a development preview and states that collection is disabled. Its fieldwork example uses fictional selections. The current `preview/research-v1.js` has no references to Supabase, fetch/XHR, localStorage/sessionStorage, IndexedDB, Cache Storage, WebSocket, sendBeacon or service-worker APIs. It does not submit or persist the preview selections.

**Assessment:** The current research UI is a display-only prototype. Keep this invariant until the backend, consent, authorisation, encryption and device controls are production-ready.

### 2. Sign-in checks account status and membership — useful foundation, incomplete device assurance

The active app signs in through Supabase Auth, checks `user_accounts.account_status` before showing the dashboard, resolves the linked member and VDC, and requests active VDC role codes through the existing RPC. Several modules separately call the VDC permission RPC to control visible actions.

**Boundary:** Client-side hiding and role loading are not security boundaries. Every research read/write RPC and table policy must independently check the authenticated actor, active account, approved membership, VDC scope, role permission, assignment, purpose and workflow state. A user must not gain access by changing browser JavaScript or calling an RPC directly.

### 3. No device-enrolment or device-revocation workflow was found

The reviewed active app files and migrations do not show an implemented research device registry, device-bound key, device approval/revocation flow, device risk state, or server-side rule requiring an enrolled device for protected offline work.

**Assessment:** A signed-in session is not proof that a device is trusted. Do not enable protected offline research until device identity, enrolment, revocation, lost-device response and key-release checks are implemented and tested.

### 4. Officer Toolkit records use plaintext local storage and a cloud JSON record path

The active `app-v80.js` stores local Officer Toolkit copies in a user-specific localStorage key. It also syncs pending records to `vdc_officer_toolkit_records.record_data` in Supabase and loads shared records back from that table. JSON export/import functions are present. No client-side encryption layer was found around this record payload in the reviewed code.

The reviewed table migrations do provide meaningful database-side controls: RLS is enabled; reads are limited to the creator or the Secretary General, Chairperson and Auditor, with a later policy also requiring an active account and approved membership in the same VDC. Inserts require the authenticated creator to have an active account, approved membership and matching VDC role. Updates are limited to the creator's own draft records. The reviewed migration grants no delete privilege to authenticated users.

**Risk:** Local browser-profile access may expose locally saved records. The cloud JSON record path is protected by these RLS policies and Supabase's platform controls, but the reviewed app does not add client-side field encryption. This finding concerns the general Officer Toolkit, not the research UI, which currently does not store data. Do not silently clear, migrate or rewrite existing records in this security stage; doing so could destroy user work. Track remediation separately with a backwards-compatible migration, verified export/recovery and access-policy review.

### 5. Sign-out UI cleanup is not a complete auth-state lifecycle

The explicit sign-out button calls Supabase sign-out, hides the dashboard and clears the in-memory `records` array. The auth-state listener currently handles password recovery but does not centrally handle a `SIGNED_OUT` event or a session revoked/expired state by locking the app and clearing all module state. Local Officer Toolkit records are intentionally retained in browser storage.

**Risk:** An auth event caused outside the sign-out button may leave already-rendered content visible until another operation fails or the page reloads. This should be fixed centrally before protected research access is enabled. The fix must not delete locally saved Officer Toolkit records.

### 6. Active service worker originally cached arbitrary same-origin GET responses

The active `sw-v95.js` precached a static file list, but its fetch handler also cached any successful same-origin GET response not already cached. Cross-origin Supabase API requests were not intercepted by that same-origin check in the current configuration. Broad same-origin caching was nevertheless an unsafe default if authenticated same-origin endpoints or private responses were introduced later.

**Change made:** Runtime caching is now restricted to the exact static-asset path allowlist. Unknown same-origin routes, including future authenticated/API routes, bypass Cache Storage. The cache version was incremented so installed clients can activate the revised worker. A regression test guards this boundary.

## Changes made in this review stage

- Added a regression test ensuring the research preview does not acquire direct persistence or network APIs.
- Restricted the active service worker's runtime cache to the existing static asset allowlist. Other same-origin GET requests are fetched normally and are not written to Cache Storage.
- Reviewed the Officer Toolkit RLS policies; no policy change was made.
- No change was made to local Officer Toolkit record storage, cloud sync, authentication, permissions or live databases.

## Required implementation order

1. Preserve the non-collecting research UI and its regression tests.
2. Complete central auth-state locking for sign-out, expiry and revocation, clearing in-memory protected views without deleting existing local drafts.
3. Design device enrolment and revocation as a server-authoritative workflow. Include device identity/public-key proof, owner, VDC scope, key metadata, status, enrolled/revoked timestamps, last-seen time and audit events. A client-supplied device label is not proof of device identity.
4. Require active enrolled-device status in the server-side key-release and protected research RPC path. An unknown or revoked device must fail closed.
5. Plan a backwards-compatible encryption/remediation path for local and cloud Officer Toolkit payloads, without weakening the existing RLS controls.
6. Run adversarial tests for expired/revoked sessions, stale UI, guessed IDs, cross-VDC access, device revocation while online/offline, replayed sync, cache inspection, backup/export and interrupted sign-out.
7. Only after the chosen encryption trust model, device recovery and the above tests are approved may the research collection lock be reconsidered.

## Release decision

**Research data collection remains disabled.** The active Preview has an account/membership/role foundation and a safely non-collecting research prototype, but no device trust layer or protected offline implementation. Existing Officer Toolkit data has local and cloud persistence paths without a client-side field-encryption layer in the reviewed code; database RLS provides role and tenant restrictions, but it does not replace field encryption.

No production data path, Supabase project, role assignment, paid provider, cloud key or deployment was changed by this review.

## Central authentication-state locking — implementation stage (2026-12-04)

The central session lifecycle remediation has now been implemented in the active `preview/app-v80.js` entry point:

- A synchronous `onAuthStateChange` handler locks the protected workspace on `SIGNED_OUT` and preserves the password-recovery path. It does not await Supabase operations inside the auth callback.
- Explicit sign-out uses the same lock routine. The lock closes open dialogs, hides the protected workspace, clears the signed-in identity display and clears in-memory membership, finance, report, document, applicant, role and Officer Toolkit record state.
- The lock does **not** call `localStorage.clear()`, `removeItem()` or delete IndexedDB. Existing per-user Officer Toolkit drafts remain on the device and are reloaded from that user's existing storage key after successful reauthentication. No cloud rows are deleted.
- Account bootstrap and session restoration use a generation guard so results from an earlier session cannot continue the normal bootstrap after a sign-out event. The linked VDC membership must resolve before the protected workspace remains open; failed or missing account/membership verification locks access.
- When the app returns to the foreground, it rechecks `user_accounts.account_status`. An inactive or unverifiable account is locked and the Supabase session is signed out. Server-side RLS and RPC authorisation remain the actual security boundary; this client check is a UI/session safeguard, not a replacement.
- Password recovery now displays its reset form within the visible login shell and restores the ordinary login card after the password update.

The new `tests/research-auth-session-lock.test.mjs` suite covers central lock behaviour, local draft preservation, external and explicit sign-out, stale bootstrap guards, fail-closed account/membership checks, foreground account revalidation, reauthentication and password-recovery visibility. CI results are tracked on this PR; a passing static test does not replace live Supabase integration or device-level testing.

**Limitations retained:** this is not a remote wipe of a lost device; local drafts remain on that device by design. A revoked account can only be detected by the client when an auth event occurs or the app returns to the foreground; protected server operations must continue to enforce account and membership status on every request.
