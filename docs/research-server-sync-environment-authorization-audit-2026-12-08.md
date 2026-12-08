# Research server-side sync implementation — environment and authorization audit

Date: 8 December 2026

Status: source/database inspection only. No SQL, migration, deployment, or respondent-data operation was performed.

## Verified database state

Two connected Supabase projects were inspected read-only:

- `jobpamodou768's Project`
- `Torro Bah Finance Preview`

Both are active PostgreSQL 17 projects. Their current public/private table inventories contain the membership, role, permission, VDC and finance foundations, but **no `research_*` tables**. Their migration histories likewise contain no research schema migration. The research schema and RPC files in the GitHub research branches are therefore still design drafts; they have not been installed in either connected project.

This distinction is a release gate: do not run the research sync SQL against either connected project. A disposable local PostgreSQL test workflow is the appropriate next validation environment unless a separately priced Supabase development branch is explicitly approved.

## Existing identity and permission model

Read-only inspection confirms the current account-to-member relationship is represented by both:

- `public.user_accounts.member_id -> public.members.id`
- `public.members.user_id -> auth.users.id`

The existing permission helper requires all of the following: authenticated user ID, active user account, the account's linked member, `members.user_id = user_accounts.id`, approved member status, matching VDC, active role assignment for that VDC and date, active role, and matching permission code.

The two connected projects have slightly different deployed definitions of `get_my_vdc_permissions` / `get_my_vdc_role_codes`; do not assume their helper functions are byte-for-byte identical. Any research authorization implementation must use the actual common membership invariants and be covered by tests against both schema snapshots.

## Critical consequence for device-bound sync

The proposed acceptance RPC will execute as `service_role`. Under that role, `auth.uid()` is not the authenticated enumerator. It is unsafe to call `public.has_vdc_permission` and assume it authorizes a caller when the service role is executing.

The trusted Edge Function must authenticate the incoming Supabase JWT and derive the actor ID from verified claims. The service-only database acceptance RPC must then explicitly re-check, in its own transaction, that this actor:
1. has an active `user_accounts` row;
2. is linked to the specified approved `members` row;
3. belongs to the interview's VDC;
4. currently has the `collect_research` permission through an active, in-date role assignment;
5. owns the active assignment for the study/interview.

The database function must not accept a client-supplied actor ID as proof of identity. Its actor argument is trusted only because the function is executable exclusively by the authenticated Edge Function's service-role client, which first validates the JWT; the database still independently rechecks the actor's current membership and permission.

## Required implementation sequence

1. Build the sync challenge table and authenticated challenge-issuance RPC in the research SQL draft. Challenges are short-lived, single-use, and bind actor, VDC, device, interview, assignment, questionnaire version, expected revision, client batch ID and SHA-256 payload digest.
2. In the Edge Function, authenticate the JWT, verify the active registered device's P-256 signature over a domain-separated canonical request, and pass only the verified context and exact canonical payload bytes to a service-only acceptance RPC.
3. In one database transaction, lock and recheck challenge, device, membership, permission, assignment, interview and revision; recompute SHA-256 over the exact payload bytes; parse and validate that payload; consume the challenge; write ciphertext, idempotency ledger, revision and audit event atomically.
4. Remove or revoke the legacy authenticated encrypted-response write path before any collection pathway can be enabled. The existing RPC is explicitly not device-bound and currently uses an MD5 idempotency fingerprint.
5. Add adversarial PostgreSQL tests for concurrent challenge use, replay, altered payload, stale revision, revoked/suspended device, changed assignment, disabled account, unapproved member, cross-VDC access, exact idempotent retry and partial-write rollback.
6. Run the test suite in isolated CI. Do not apply migrations to either connected Supabase project until the draft has passed tests, review and explicit deployment approval.

## Explicit non-goals

This audit does not authorise a migration, create a Supabase branch, deploy an Edge Function, enable field collection, or use real respondent data. Existing browser device-key storage remains non-hardware-backed and still requires a separately implemented recovery and rotation lifecycle.
