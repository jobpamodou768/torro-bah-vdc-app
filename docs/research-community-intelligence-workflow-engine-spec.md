# Research workflow engine — database RPC and lifecycle specification

**Status:** Engineering specification; not executable SQL and not deployed.  
**Branch:** `feature/research-community-intelligence-foundation`  
**Applies to:** Research interviews, questionnaire versions, findings and aggregate publication.

## 1. Why transitions must be database operations

The first schema draft is deliberately a scaffold. Its RLS policies limit row access, but RLS alone does not guarantee a valid multi-step workflow. In particular, direct table updates must not be allowed to set a row's status to `verified`, `approved` or `published`.

The application will call narrow RPC operations. Each RPC must:
- derive the actor from `auth.uid()`; never accept an actor ID from the browser;
- use a fixed, empty `search_path` if `SECURITY DEFINER` is required, and schema-qualify every object;
- check `auth.uid()` is not null and call `public.has_vdc_permission(permission_code, vdc_id)`;
- lock the target row with `SELECT ... FOR UPDATE` before validating and changing state;
- validate VDC ownership, assignment, study state and pinned questionnaire version;
- perform the state change and append its event in the same transaction;
- reject invalid or repeated transitions with a stable error code;
- revoke default execution from `PUBLIC` and `anon`, then grant only to `authenticated`;
- never return private identity or sensitive response values unless that RPC's purpose and permission explicitly permit it.

Supabase guidance recommends invoker security by default; where a definer function is necessary, set a safe search path and restrict execute privileges. RLS and table grants remain separate controls. <Link url="https://supabase.com/docs/guides/database/functions" title="Supabase database functions guidance"/> and <Link url="https://supabase.com/docs/guides/database/postgres/row-level-security" title="Supabase RLS guidance"/>.

## 2. RPC contract catalogue

| RPC operation | Inputs from client | Permission | Result |
|---|---|---|---|
| `research_create_interview` | Study, assignment, pinned version, respondent type/roles, client UUID, consent record | `collect_research` | Interview ID and safe draft metadata |
| `research_save_response_batch` | Interview ID, question IDs, answer payloads, client batch UUID | `collect_research` | Accepted response count and revision |
| `research_submit_interview` | Interview ID, expected revision, idempotency UUID | `collect_research` | Submitted status and server timestamp |
| `research_start_review` | Interview ID | `review_research` | Under-review status |
| `research_return_interview` | Interview ID, written reason | `review_research` | Returned status |
| `research_verify_interview` | Interview ID, verification outcome and reason | `verify_research` | Verified or returned status |
| `research_withdraw_interview` | Interview ID, withdrawal reason and policy code | Specific study authority | Withdrawn status and retention action |
| `research_submit_finding` | Finding ID | `manage_research` | Submitted status |
| `research_review_finding` | Finding ID, written review outcome | `review_research` | Under-review or returned |
| `research_verify_finding` | Finding ID, verification outcome | `verify_research` | Verified or returned |
| `research_approve_finding` | Finding ID | `approve_research_findings` | Approved status |
| `research_publish_snapshot` | Snapshot ID, disclosure statement | `publish_research_statistics` | Published snapshot reference |

Do not expose a generic `set_status(id, status)` RPC. It would bypass the separation of duties.

## 3. Interview state machine

Allowed transitions:

```text
draft --submit--> submitted
submitted --review--> under_review
under_review --return(reason)--> returned
returned --resubmit--> submitted
under_review --verify--> verified
draft/returned --withdraw--> withdrawn
submitted/under_review --withdraw--> withdrawn (authorised study withdrawal only)
```

The `verified` state is a terminal collection state. Findings and statistics are separate records and have their own approval and publication process.

### Submission checks

Before accepting an interview submission, the database must confirm all of the following:

1. Actor is the authenticated enumerator on the interview and holds `collect_research` for that VDC.
2. The assignment is active, assigned to that actor, belongs to the same VDC and study, and is valid for the current date.
3. The study is active and the pinned questionnaire version is published and belongs to the same VDC and questionnaire.
4. Consent was explicitly recorded for this interview; consent timestamp and method are present. If consent is declined or withdrawn, the interview cannot be submitted.
5. All required questions are answered or have an allowed explicit disposition. Branch rules are evaluated server-side; hidden questions are not falsely treated as missing.
6. Response IDs and question IDs belong to the interview's pinned questionnaire version.
7. Sensitive questions are optional unless a documented lawful/ethical necessity is approved for that study. A respondent can choose “prefer not to answer”.
8. `expected_revision` matches the current server revision. A mismatch returns a conflict response; it never silently overwrites newer data.
9. The client submission UUID is idempotent. A retry returns the existing submission result and does not create a duplicate interview or event.
10. A successful submission locks ordinary response editing. Corrections happen only after a reviewer returns the interview.

### Reviewer and verifier independence

- A reviewer cannot review their own enumerated interview.
- A verifier cannot be the enumerator or the reviewer who returned/started review.
- A reviewer cannot mark a record verified unless they separately hold `verify_research`; do not combine capabilities implicitly.
- Review and verification actions must record the actor, timestamp, outcome and reason.
- Repeated verification events are rejected unless the record was formally returned and resubmitted.

## 4. Findings state machine and segregation of duties

```text
draft -> submitted -> under_review -> verified -> approved -> published
                         |               |
                         +-- return -----+-- return to correction
```

Rules:
- Finding preparer cannot verify or approve that finding.
- Verifier cannot approve the same finding.
- Approver cannot publish the aggregate snapshot.
- Publisher cannot alter the approved finding content or the aggregate values after approval.
- A correction creates a new revision or a returned-to-draft cycle with immutable event history; never rewrite the historical decision.
- Every return/rejection requires a written reason.
- Approval records approver and timestamp; publication records publisher and timestamp separately.

The original schema needs a dedicated `research_finding_events` table. Interview review events must not be overloaded to hold finding events. The table must have `vdc_id`, `finding_id`, `event_type`, `actor_user_id`, `reason`, `created_at`, and an optional `revision_number`, with composite VDC foreign keys and append-only enforcement.

## 5. Questionnaire version immutability

- Draft versions may be edited only by `manage_research`.
- Field-test versions may be changed only before any live interview uses them.
- Published versions are immutable.
- Once any interview references a version, its questions, options, rules, consent wording and validation definitions are immutable even if the version is later retired.
- A change creates a new version number; existing interviews remain pinned to the old version.
- The server, not the browser, determines the active published version.

## 6. Append-only event enforcement

Create database triggers that reject UPDATE and DELETE on:
- `research_review_events`
- `research_finding_events`
- `research_access_events`

Only narrowly scoped RPCs may insert events. No authenticated direct UPDATE/DELETE grants are allowed. Event actor IDs are always set from `auth.uid()` inside the database.

For every restricted identity read or export, the audited RPC writes an access event in the same transaction. If the audit insert fails, the identity read/export fails closed.

## 7. Restricted respondent identity and sensitive responses

### Respondent identity
- Direct table SELECT/INSERT/UPDATE/DELETE grants remain revoked.
- Create a private-schema or narrowly scoped RPC boundary for identity operations.
- A field enumerator may create an anonymous respondent key without seeing an existing respondent's name/contact details.
- Linking a respondent to an existing identity requires `view_restricted_research`, a declared purpose and an audit event.
- Do not include names, phone numbers, exact household coordinates or other direct identifiers in interview response JSON.
- Identity retention date and withdrawal policy must be enforced; deletion/anonymisation must be auditable and comply with the study's retention schedule.

### Sensitive answers
- Sensitive response values should be stored separately from ordinary answers, or in a separately protected structure with column/table privileges and restrictive RPC access.
- A boolean `is_sensitive` marker is not enough if every reviewer can read the same JSON payload.
- General review interfaces should receive redacted values or a “restricted answer present” marker.
- Access to an individual sensitive value requires a specific permission, recorded purpose and audit event.
- No sensitive individual-level response is included in exported reports or public statistics.

## 8. Aggregate disclosure gate

A snapshot cannot be published merely because it has been approved.

The server-side disclosure check must:
- require a minimum cell size threshold approved for the study; default design baseline is **5**, but this is a configurable safeguard, not a claim of universal statistical anonymity;
- suppress counts below the threshold and complementary cells where subtraction could reveal a suppressed value;
- exclude names, phone numbers, exact addresses, respondent keys and free-text quotations that could identify a person;
- include denominator, collection period, methodology, questionnaire version and known limitations;
- prevent drill-down from a published aggregate into respondent-level records;
- store the disclosure check version, reviewer and timestamp;
- fail closed when any check is missing.

The threshold must be reviewed for the population size and sensitivity of the data before public release. Small communities can be re-identified even from apparently harmless cross-tabulations.

## 9. Offline and sync contracts

- Offline interview drafts use encrypted IndexedDB; no research respondent identity or response payload is stored in plaintext localStorage.
- Encryption keys must not be hard-coded or persisted beside the ciphertext. Use a device/session-bound key lifecycle and expire keys on sign-out or device revocation.
- If the platform cannot provide a secure key, restricted identity and sensitive answer capture is disabled offline on that device.
- Each interview and response batch has a client-generated UUID for idempotency.
- Each interview pins the server-issued questionnaire version ID and version hash.
- Sync is append/compare-and-swap based on revision number. Conflicts are presented for resolution; last-write-wins is prohibited for submitted or reviewed interviews.
- Server time is authoritative for submission, review, verification, approval and publication.
- A device sign-out, user removal or lost-device report triggers local key invalidation and queued-data handling under a documented recovery process.

## 10. Required database test suite

Use two test VDCs and distinct authenticated test users. Include positive and negative tests:

| Test | Expected result |
|---|---|
| Enumerator A reads an interview assigned to Enumerator B | Denied |
| User from VDC A guesses VDC B interview UUID | Denied |
| Enumerator changes submitted interview status directly | Denied |
| Enumerator submits without consent | Denied |
| Enumerator submits with an unpublished questionnaire version | Denied |
| Enumerator submits a question ID from another questionnaire version | Denied |
| Duplicate client submission UUID is retried | Same result; no duplicate |
| Reviewer reviews their own interview | Denied |
| Reviewer attempts verification without `verify_research` | Denied |
| Verifier attempts to verify their own collected interview | Denied |
| Preparer attempts to approve own finding | Denied |
| Verifier attempts to approve same finding | Denied |
| Publisher attempts to publish an unapproved snapshot | Denied |
| Aggregate contains a small cell or reconstructable complement | Suppressed or denied |
| Direct SELECT on respondent identity table | Denied |
| Restricted identity RPC called without permission/purpose | Denied and access denial event recorded where safe |
| Update/delete on an event row | Denied |
| Questionnaire version edit after first interview | Denied |
| Stale offline revision sync | Conflict returned; no overwrite |
| Sign-out with queued encrypted drafts | Keys invalidated; recovery policy invoked |

## 11. Implementation order

1. Correct schema draft: add finding event log; isolate sensitive responses; define respondent identity RPC boundary.
2. Implement trigger-level immutability and state transition constraints.
3. Implement RPCs one at a time, beginning with create/save/submit interview.
4. Implement review, return, verification and finding approval/publishing RPCs.
5. Add automated cross-VDC and segregation-of-duties tests.
6. Implement encrypted offline storage and idempotent sync.
7. Only after all gates pass, prepare a numbered migration for isolated Preview testing. Production migration requires a separate review and explicit approval.
