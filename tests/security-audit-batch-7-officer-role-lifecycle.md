# Security audit batch 7 — officer role assignment lifecycle and concurrency

Date: 16 December 2026  
Repository: `jobpamodou768/torro-bah-vdc-app`  
Branch: `finance/runtime-verification-mainline`  
Environment: read-only Supabase Preview catalog/function/policy inspection  
Safety: no member rows, appointment rows, role assignments, accounts or other live records were queried or changed.

## 1. Role-assignment write boundary

- `member_role_assignments` has RLS enabled.
- Authenticated users have SELECT only; no authenticated INSERT, UPDATE or DELETE table grants were found.
- The SELECT policy requires VDC-scoped `view_members`.
- The only public-schema function found inserting into this table is `record_officer_appointment_decision`, a SECURITY DEFINER workflow RPC.
- The only reviewed public-schema function updating this table is `decide_officer_appointment_termination`, also a SECURITY DEFINER workflow RPC.
- The BEFORE INSERT/UPDATE validation trigger requires the assigned member and assignment to belong to the same VDC, and requires the selected role to be active. Assigning `system_admin` additionally requires `manage_roles`.
- The approval workflow rechecks approved membership in the exact VDC and validates active role/custom position eligibility before creating an official role assignment. It excludes the `system_admin` role from ordinary appointment approval.
- The role permission helper requires active account, approved membership, matching VDC, active/in-date assignment and active role before granting a permission.

This is a sound separation between read access and controlled role lifecycle writes at the inspected schema level.

## 2. Concurrent and duplicate active role assignment protection

The Preview schema has a partial unique index:

`member_role_assignments_one_active_role_idx` on `(member_id, role_id, vdc_id) WHERE is_active = true`.

This prevents two active assignments for the same member, role and VDC, including concurrent inserts that might arise from two distinct appointment requests. The appointment-decision RPC also locks the individual appointment row with `FOR UPDATE`, preventing two simultaneous decisions on the same appointment. The unique index is the cross-request backstop; a conflicting approval should fail atomically rather than leave a second active assignment.

The appointment table also has a unique partial index on non-null `role_assignment_id`, preventing one role assignment from being linked to multiple appointment records.

**Concurrency conclusion:** no duplicate active assignment path was identified in the reviewed constraints and workflow. A disposable runtime test should still exercise two different pending appointments for the same member/role/VDC and assert that only one can be approved and no orphan appointment/assignment state remains.

## 3. Termination lifecycle and duplicate-request protection

- Resignation requests require the appointed officer's active account; removal requests require VDC `manage_members` and cannot be initiated by the appointed officer.
- Both require a written reason of at least 10 characters.
- The request function locks the appointment row, requires an official active approved appointment and checks for an existing pending termination request before inserting. The appointment-row lock serializes simultaneous requests for the same appointment, even though no partial unique index on pending requests was found.
- The decision function locks the pending request and appointment, requires VDC `approve_members`, blocks the requester and appointed officer from deciding, and requires a written reason for rejection.
- On approval, it deactivates the exact linked assignment, verifies exactly one row was updated, then ends the appointment. If the linked assignment is missing or mismatched, the exception aborts the transaction; it does not record a partial termination.
- Authenticated users have SELECT only on termination requests. The SELECT policy permits the requester to view their own request or VDC members/approvers with the appropriate permission. No direct authenticated write grant or policy was found.

These are positive controls. Runtime concurrency testing remains desirable for simultaneous request creation and simultaneous decisions.

## 4. Important lifecycle edge case — expired assignment still marked active

The uniqueness index predicate checks only `is_active = true`; it does not consider whether `end_date` is before the current date. The permission helper correctly checks the date window, so an expired assignment with `is_active=true` no longer grants permissions. However, that same stale row still occupies the unique index key and can prevent a new appointment for the same member/role/VDC.

The normal approved termination workflow sets `is_active=false`, but a naturally elapsed appointment end date does not, by itself, prove that the linked assignment was deactivated. No live assignment rows were inspected to determine whether such stale records currently exist.

**Severity:** medium availability / governance lifecycle risk, not a privilege escalation finding.

Recommended remediation and tests:
1. Define an explicit scheduled or transaction-time expiry process that marks assignments inactive once their end date has passed, while preserving history.
2. Ensure the process is idempotent and cannot deactivate a renewed assignment or a different VDC's assignment.
3. Add a safe reappointment path for expired assignments; do not weaken the unique index or permission date checks.
4. Add disposable tests for end-date expiry, reappointment, overlapping assignments, concurrent approval of two distinct appointments, and termination racing with permission checks.
5. Confirm the audit trail retains who ended/deactivated an assignment and why. The current assignment table has no dedicated ended-by/ended-at columns in the inspected schema; the linked appointment/termination records provide some context, but an explicit immutable event trail should be evaluated before redesigning.

No live rows were queried to test for stale assignments, and no trigger, index, migration or scheduler was changed.

## 5. Related group appointment workflow

The group appointment decision RPC locks the pending membership row, requires VDC `approve_group_appointments`, blocks the submitting user from deciding their own request, requires a written rejection reason, and rechecks that the selected member is still approved in the same VDC before approval. Its decision is a group membership assignment, not an officer role assignment, and must not be treated as granting application permissions.

The group membership table permits authenticated INSERT and SELECT under RLS, but the inspected insert policy allows only a pending request submitted by the current actor with `manage_groups`; approved/decision fields must be null at insertion. The decision RPC controls approval.

## 6. Batch outcome

- Direct client role-assignment writes: denied by grants and RLS posture.
- Same-appointment concurrent decision: row lock.
- Distinct-appointment duplicate active assignment: partial unique index backstop.
- Termination approval: exact linked assignment deactivation checked for one-row success; transaction atomicity protects against partial termination.
- Remaining lifecycle issue: naturally expired assignments may remain `is_active=true`, blocking reappointment until explicitly deactivated.
- Hosted Auth/JWT/PostgREST concurrency tests remain outstanding; this was catalog/function inspection only.

PR #186 must remain draft and unmerged until outstanding privacy, officer-report integrity, deactivation-visibility, hosted acceptance, independent review and CI gates are resolved.
