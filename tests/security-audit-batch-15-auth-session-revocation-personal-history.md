# Batch 15 — Auth session revocation and personal-history access review

Date: 2026-12-16
Environment: connected Supabase Preview, read-only inspection
PR: #186

## 1. Current Supabase Auth session model (current documentation review)

Supabase documents a session as an access-token JWT plus a refresh token. Access JWTs are normally short-lived (commonly 5 minutes to 1 hour); refresh tokens maintain the session and are rotated on use. A JWT contains a `session_id` claim corresponding to `auth.sessions.id`.

Important consequences:
- Revoking refresh/session state does not cryptographically invalidate an already-issued JWT until it expires.
- Supabase documents checking that JWT `session_id` still corresponds to a row in `auth.sessions` for stronger post-sign-out rejection.
- Supabase's JavaScript Auth Admin `updateUserById` supports `ban_duration`; this is a server-side administrative operation and must never be exposed to a browser.
- Supabase documents global sign-out/revocation of refresh tokens and notes there is no way to revoke an access-token JWT before its expiry through ordinary sign-out.
- The project must not assume a global ban alone proves every already-issued JWT or every Storage signed URL is invalidated. Verify the exact deployed Auth behaviour in hosted tests.

References reviewed:
- https://supabase.com/docs/guides/auth/sessions
- https://supabase.com/docs/reference/javascript/auth-admin-updateuserbyid
- https://supabase.com/docs/reference/javascript/auth-signout

## 2. Current project findings

- Connected Preview currently has one ACTIVE Edge Function: `research-device-enrolment-gateway`, version 3, with JWT verification enabled.
- Its deployed source uses separate user-scoped and service-role Supabase clients. It calls `auth.getUser()`, checks current VDC permission through the user client, and verifies account status, membership, assignment, fieldwork authorisation, study and instrument state using the service client.
- This is useful architecture precedent, not an account administration endpoint. It does not implement platform-wide account suspension or session revocation.
- No account-lifecycle Edge Function was deployed or added in this batch.
- The existing database permission helpers `has_vdc_permission`, `has_vdc_financial_permission`, `get_my_vdc_permissions`, `get_my_vdc_role_codes`, and `private.is_approved_vdc_member` check active account and approved membership as appropriate.
- The twelve targeted identity-read policies were tightened in Batch 14 and the disposable PostgreSQL regression passed.

## 3. Remaining identity-only SELECT exceptions

A broader Preview policy scan found additional self-identity SELECT branches that are not covered by the Batch 14 migration:

| Table / policy | Self access | Data exposed by table |
|---|---|---|
| `user_accounts` / `authorised_officers_can_view_pending_accounts` | Own account row | Account status, linked member ID, timestamps, approval actor/time and status reason |
| `membership_applications` / `membership_applications_scoped_select` | Applicant or submitter | Name, phone, email, residence, category, application status, rejection reason and decision history |
| `vdc_officer_position_applications` / `vdc_officer_position_applications_select` | Applicant | Motivation, experience, qualifications, review notes and decision history |
| `vdc_officer_termination_requests` / `vdc_officer_termination_requests_select` | Requester | Request type, reason, appointment, decision reason and status |
| `vdc_officer_vacancy_notifications` / `vdc_officer_vacancy_notifications_select_own` | Recipient | Notification title, message and vacancy references |

These paths may continue to expose personal VDC case information to a suspended/deactivated user with a still-valid JWT. This is not broad VDC access, but it conflicts with the proposed rule that operational access ends immediately and that any appeal channel must be separately limited.

The insert policies scanned in the same query generally require the established active-account/VDC permission helpers. They are not treated as equivalent SELECT exceptions.

The report-event and report SELECT policies use `get_my_vdc_permissions` / `get_my_vdc_role_codes`, which were inspected and require active account and approved membership. The officer-toolkit policies directly check active account and approved membership.

## 4. Recommended handling of personal history

Do not simply remove all personal history access without providing an appeal path, and do not leave the existing full-row identity branches as an accidental archive.

Recommended approach:
1. Ordinary membership/application/officer-request/notification SELECT access requires active account and the applicable VDC context.
2. A distinct appeal/status endpoint exposes only a minimal, allowlisted set of fields, such as case reference, case type, decision status, decision date, safe reason and appeal status.
3. The endpoint must not return applicant contact/residence details, full motivation/qualification statements, internal reviewer notes, unrelated appointment details or full notification message content unless specifically necessary.
4. Deactivated/suspended users authenticate through a controlled limited-access flow; it must not restore general authenticated PostgREST or Storage access.
5. Every appeal access is rate-limited, audited, and bound to the exact user's own case. No caller-supplied user ID may select another person's cases.
6. VDC membership suspension in one VDC must not remove valid access in another VDC; account-wide suspension/deactivation denies all ordinary access.
7. Keep `user_accounts` self-status visibility separate from business data. If the table's full row is too broad, replace self-read with a narrow status RPC rather than hiding the status reason from the account holder.

No personal rows were queried. This review inspected only policy expressions, function definitions and column names.

## 5. Recommended session-revocation architecture

Implement only after platform-level authority is formally approved.

A. Database-first fail-closed transition:
- A narrowly authorised platform-security workflow locks the account row.
- It changes account status and appends one immutable history event atomically.
- Every RLS helper and sensitive RPC checks active account status on the server.
- If Auth administration is temporarily unavailable, database access remains denied and a durable retry task is recorded.

B. Auth Admin action in a private server-side Edge Function:
- Require a valid caller JWT and independently verify it with `auth.getUser()`.
- Verify the caller's platform-level authority from a protected server-side policy/table; never accept a caller-supplied actor ID or role.
- Accept only a target account reference and a bounded reason/reference; never accept arbitrary Auth Admin options.
- Apply a finite, policy-defined Auth ban duration for temporary suspension; permanent deactivation must be a distinct, reviewed operation.
- Revoke target refresh sessions using the supported Supabase Auth Admin operation available to the deployed SDK/API. Confirm the exact semantics for all sessions in hosted tests before claiming success.
- Use the service-role key only from Edge Function environment secrets; never return it or log it.
- Use a durable outbox/action record with idempotency key, attempts, last error, next retry, and completion timestamp. Do not store tokens or secrets in the outbox.
- Return a pending/retry state if Auth revocation fails; do not report successful session revocation until Auth confirms it.
- On reactivation, remove the ban only after the database reactivation decision; do not reactivate old VDC memberships, expired roles, revoked delegations or devices.

C. Existing access JWTs:
- Do not promise immediate JWT cryptographic invalidation. Keep RLS and RPC active-account checks as the immediate data-access barrier.
- For especially sensitive RPCs, validate JWT `session_id` against current `auth.sessions` state where this extra check is justified and tested.
- Set/retain a short, reasonable JWT lifetime; do not reduce below recommended operational limits without load and clock-skew testing.
- Test Storage separately: an already-issued signed URL may remain usable until expiry, so use short signed-URL TTLs and document the residual window.

D. Avoid unsafe shortcuts:
- Do not directly mutate Supabase-managed `auth.sessions` or refresh-token tables with custom SQL.
- Do not rotate the project's JWT signing secret to suspend one user; that affects unrelated users/services.
- Do not place the service-role key in browser code, GitHub files, logs or client-visible settings.
- Do not create a publicly callable, unauthenticated account-admin endpoint.

## 6. Hosted acceptance required

Use disposable test users and synthetic VDCs only:
- Active test account: confirm normal access.
- Suspend account: database status update blocks all VDC tables, finance identity branches, personal case SELECT branches, Storage object reads and privileged RPCs even when the old JWT is still unexpired.
- Auth ban: new sign-in and refresh are denied; verify every existing session is revoked as intended.
- Existing JWT: verify it cannot read or mutate protected PostgREST data after status change; verify sensitive RPC session_id check if implemented.
- Deactivation: same denial plus durable permanent status and audit event.
- Auth Admin outage/failure: database remains fail-closed, action remains pending, retry completes once without duplicate history events.
- Reactivation: fresh sign-in allowed only after authorised reactivation; old VDC roles/delegations/devices remain revoked/expired.
- Signed URL: measure access before and after suspension and confirm actual expiry window.
- Appeal: suspended/deactivated user can see only their own minimal appeal fields, never ordinary VDC records.
- Cross-VDC: membership suspension in VDC A does not remove active VDC B access; global account suspension removes both.

## 7. Status and safety

- Batch 14 migration remains PR-branch only; not applied to Preview.
- No Auth ban, sign-out, account row, session, refresh token, Storage URL, role or membership was changed.
- No account lifecycle Edge Function was deployed.
- Global platform-security authority remains a proposal and must be approved before privileged account actions are implemented.
- PR #186 remains draft/unmerged.
