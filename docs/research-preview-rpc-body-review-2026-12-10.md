# Research RPC body review — preview project — 2026-12-10

## Scope

This is a static, read-only review of selected Research SECURITY DEFINER RPC definitions and their catalog privilege metadata. No RPC was invoked and no application rows, participant references, consent records, Auth users, secrets, or Vault values were read. No hosted changes were made.

## Catalog-level findings

- Research workflow RPCs are SECURITY DEFINER and explicitly set an empty search_path.
- The workflow RPCs inspected are executable by authenticated users and not by anon.
- Research append-only event trigger functions are not SECURITY DEFINER and should remain trigger-only.
- The Research authority-event immutable trigger function is an exception in its current ACL: it is executable by anon/authenticated. PR #83 proposes revoking direct API EXECUTE. That change has not been applied to the hosted project.

A function's use of `auth.uid()`, permission helper, or a VDC identifier is only a static indicator. It is not proof that every caller, target row, and state transition is safely constrained.

## RPC body review

### 1. `research_governance_record_admin_decision` — legacy function deliberately disabled

The current body always raises SQLSTATE `42501` with the message `RESEARCH_ADMIN_RECORD_REQUIRES_VERIFIED_AUTHORITY_ID`. It performs no insert.

Assessment:
- This is a safe fail-closed compatibility stub.
- Do not replace it with a permissive legacy path.
- New administrative decisions should use the authority-bound v2 RPC.

### 2. `research_governance_record_admin_decision_v2` — delegated authority path

The inspected body:
- Rejects a null Auth identity.
- Requires the caller to be an active account linked to an approved member in the exact requested VDC.
- Locks the specified authority row for share and requires matching VDC, active status, the exact `record_research_admin_decision` action code, delegation to the current user, current date within the authority dates, and an approval by someone distinct from the grantor and delegate.
- Validates decision code, title, decision text, evidence array type, and effective date ordering.
- Writes the administrative decision and an audit event containing the authority reference.

Assessment:
- The explicit delegated-authority check is the intended narrow capability; a broad generic role permission is not required if the authority record itself is securely issued and enforced.
- Required tests: cross-VDC authority ID, wrong delegate, expired/not-yet-active authority, revoked authority, wrong action code, self-approval, inactive account, unapproved member, malformed input, duplicate decision code handling, and atomic rollback if the event insert fails.
- Verify authority approval/revocation history and event immutability in local API-level tests.

### 3. `research_record_participant_consent` — enumerator consent metadata path

The inspected body:
- Requires an authenticated actor and validates participant reference format, protocol reference, consent version, decision, and method.
- Requires a currently authorized fieldwork record matching the exact VDC and study and within its date window.
- Locks the authorization row for update.
- Requires the supplied protocol reference to match the authorization safeguards.
- Requires an active enumerator assignment for the same VDC, study, and authorization, assigned to the current Auth user and within its date window.
- Requires the study to be approved in the same VDC.
- Rejects a duplicate participant reference within the same VDC/study.
- Inserts consent metadata and an append-only consent event.

Assessment:
- The function does not persist respondent answers and does not create a response-capture path.
- It is guarded by current fieldwork authorization, assignment, and approved-study checks rather than a generic `has_vdc_permission` check.
- Required tests: cross-VDC study/authorization/assignment, wrong enumerator, expired assignment, revoked or out-of-window authorization, unapproved study, protocol mismatch, duplicate reference, decline path, withdrawal path, and concurrent duplicate submissions.
- Confirm consent event actor and participant reference treatment meet the approved privacy classification; participant references must not be directly identifying.
- Ensure authorization revocation and consent withdrawal take effect for any later operations that might be added.

## Review boundaries and follow-up

This was a targeted body review, not a full audit of all Research RPCs. The remaining functions still require a systematic review of authorization, state transitions, cross-VDC constraints, append-only event behaviour, and return values.

Before any response-capture work:
1. Complete real local Supabase Auth/JWT tests for two synthetic VDCs.
2. Test consent grant, decline, and withdrawal under concurrent and revoked authorization conditions.
3. Verify instrument/study versions and digest bindings, and confirm the exact immutable instrument version is tied to each approved fieldwork authorization.
4. Confirm no endpoint, RPC, function, or table accepts or persists respondent answers.
5. Keep fieldwork disabled until separate explicit governance approval.

No response tables, submission endpoints, answer-capture RPCs, Edge Functions, response UI, offline response queue, fieldwork activation, merge, deployment, or hosted DDL were introduced or authorised.
