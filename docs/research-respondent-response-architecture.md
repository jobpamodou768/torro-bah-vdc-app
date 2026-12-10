# Research respondent-response architecture and implementation record

Status: **response capture, withdrawal disposition, Auditor review, data-controller decision, and answer-correction backend are implemented on an isolated feature branch. PostgreSQL runtime checks passed in workflows `48485792843` and `48488489550`, including approved instrument schema/digest/version tamper denial, denial of final correction approval after consent withdrawal, and cross-VDC correction request/review/read isolation. Playwright correction UI and shell contracts passed in workflows `48452585402` and `48453477106`.** Not merged, not deployed, and not applied to any connected Supabase project. Synthetic test records only. No real respondent data or fieldwork is authorised.

## 1. Repository findings (9 December 2026)

- The modern Research model includes approved studies, fieldwork authorizations, enumerator assignments, participant consents, approved instruments, immutable instrument digests, and exact authorization/consent/instrument binding.
- Migration `202612090014_research_instrument_consent_relational_binding.sql` binds fieldwork authorization and consent records to an exact VDC, study, instrument UUID, version, and SHA-256 digest. Consent history is append-only except for a one-way withdrawal.
- Older `tests/research-device-sync-runtime.sql` refers to a separate `research_interviews` / `research_responses` and device-sync challenge model. It is not invoked by the current Research workflow, and the inspected modern migration chain does not define that model. It remains legacy/orphaned and is not connected to the new capture path.
- The response implementation below is online-only. No offline queue, device registration, sync challenge, or local respondent data store is introduced.

## 2. Implemented response-capture boundary

Migration: `supabase/migrations/202612090015_research_respondent_response_capture.sql`

Tables:
- `research_response_submissions`: immutable submission receipt, VDC/study/authorization, enumerator account, consent reference, pseudonymous participant reference, exact instrument UUID/version/digest, idempotency key, payload digest, and server timestamp.
- `research_response_answers`: one validated answer row per approved question, including a question label/type snapshot.
- `research_response_events`: append-only submission audit event.

Trusted write path:
- `public.research_submit_response(uuid,uuid,uuid,jsonb,text)` is the only client submission entry point.
- The client supplies VDC, authorization, consent, answers, and idempotency key only. Actor identity comes from `auth.uid()`; participant reference and instrument snapshot are derived from trusted consent/authorization/instrument rows.
- The RPC verifies current authorized fieldwork dates/status, the actor's active account and approved VDC membership, active assignment and dates, approved study, agreed non-withdrawn consent, exact consent/authorization/instrument binding, approved non-retired instrument status, and recomputed SHA-256 content digest.
- Authorization, assignment, consent, and instrument rows are locked in a consistent order while the submission is validated and written.
- Every answer key and value is checked against the exact approved question schema. Required values, types, choice options, date values, payload size, and unknown keys are checked server-side.
- Submission, answers, and audit event are committed in one database transaction.
- An advisory transaction lock serializes idempotency attempts in the VDC/study/actor/key scope. Exact retry returns the same receipt; reuse with changed content or another authorization/consent is rejected.
- No direct client INSERT, UPDATE, DELETE, or TRUNCATE privileges are granted. Answer and audit-event mutation triggers also reject updates/deletes.

Read access:
- An enumerator can read only their own submissions while their assignment and fieldwork authorization are active and the associated consent remains agreed and unwithdrawn.
- On consent withdrawal or fieldwork closure, enumerator visibility is removed. The Auditor's existing `audit_research_history` permission provides read-only access for governed review.
- Secretary General assignment-management permission does not itself grant raw response access. Chairperson publication/fieldwork approval does not grant raw response access.
- Anonymous users have no response read or submission access.

Privacy boundary:
- No name, phone, email, national ID, street address, or GPS column is added to the response tables. The participant reference is copied only from the existing pseudonymous consent record.
- Free-text answers remain a residual disclosure risk: field protocols must instruct enumerators not to enter names/contact details, and study-specific question review must minimise free text. A future data-loss-prevention/redaction gate is required before broad real-world use.
- No automated deletion is performed on withdrawal. The Auditor can review the existing response under the existing audit permission; an approved retention/disposition workflow is still required.

Auditor assessment stage:
- Migration `202612090017_research_disposition_auditor_review.sql` grants the Auditor role a dedicated review permission.
- The Auditor can record one independent, append-only recommendation per case: retain under restriction pending a data-controller decision; consider anonymisation subject to legal/ethics review; consider deletion subject to legal/ethics review; or request more information.
- The case opener cannot review their own case. Recommendations and their event history are immutable.
- This is advisory only: it does not close the case, authorise processing, anonymise, delete, or otherwise mutate response data. A separate authorised data-controller decision workflow remains required.

Withdrawal review cases:
- Migration `202612090016_research_withdrawal_disposition_review_cases.sql` creates a pending review case only when the participant selects `future_and_existing_data_review`.
- The case and its opening event are append-only/immutable. Only the Auditor's `audit_research_history` permission can read case details; the Chairperson cannot.
- `future_collection_only` stops future capture without opening an existing-data review case.
- No response is automatically deleted, anonymised, or changed. A governed disposition/retention decision and execution workflow remains a release gate.

## 3. Enumerator response UI

Files: `preview/research-module.js`, `preview/research-module.css`, `preview/index.html`, and `preview/sw-v96.js`.

- The online response workspace is dynamically available only to an authenticated research enumerator / account with `collect_research`.
- It loads only the enumerator's active assignments, current authorizations, active agreed consent records, and the exact approved instrument bound to that authorization.
- The instrument-read RLS policy added by migration 015 exposes the questionnaire only to its active assigned enumerator (or existing instrument managers/approvers/auditors).
- Questions are rendered from the approved immutable schema. The enumerator reviews all answers before submission; reviewed controls are locked until the enumerator explicitly chooses to edit.
- Submission calls only `research_submit_response`; the UI never supplies actor identity or instrument metadata. A confirmed receipt is shown after the server returns a response ID.
- The same idempotency key is retained for a retry of an unchanged payload; editing and reviewing changed answers generates a new key.
- Successful consent recording and withdrawal refresh the response workspace. Withdrawn consent is removed from the enumerator's selection and response history under RLS.
- Offline collection is hidden from enumerators and the page explicitly states that offline response capture/device sync are disabled. No response data is written to local storage or an offline queue.
- Service-worker cache version is now `v133`; Research script/style versions are `v21` / `v4`.
- Playwright + Research shell checks passed in workflow run `48377771763`; the browser test verified review locking/editing, RPC payload, receipt display, and immediate response visibility restriction after consent withdrawal. PostgreSQL run `48378382141` passed a two-session race: concurrent identical submissions returned the same receipt and created exactly one submission. Expanded run `48378773676` passed denial tests for inactive accounts, suspended VDC membership, expired fieldwork, expired assignment, and retired instruments. Run `48379322564` passed the withdrawal review-case migration, Auditor-only case visibility, future-only withdrawal behavior, and immutable case/event checks.

## 4. Automated verification

Workflow: `.github/workflows/research-response-capture.yml`

- Uses a disposable PostgreSQL 17 service and the repository's synthetic Supabase compatibility/governance fixtures.
- Applies the existing study, governance, fieldwork, consent, enumerator, instrument, and relational-binding migrations before the new response migration.
- Runs the previous instrument/consent relational runtime test before enabling response tables, then runs `tests/research-response-capture-runtime.sql`.
- Runtime assertions cover valid submission, server-derived participant identity, answer and audit row creation, exact idempotent retry, changed-payload key rejection, unknown question/type/required-answer rejection, blank required text and empty required multi-choice rejection, atomic absence of partial submissions on invalid input, enumerator questionnaire/response read scopes, Chairperson/Auditor read scopes, withdrawal visibility restriction and Auditor review access, assignment suspension and fieldwork revocation denial, direct-write denial, anonymous privilege denial, answer/event immutability, concurrent idempotency across two PostgreSQL sessions, and denial for inactive accounts, suspended memberships, expired authorizations/assignments, and retired instruments.

Earlier response-capture workflow runs passed the initial submission, withdrawal, assignment and fieldwork safeguards. The expanded PostgreSQL correction workflow passed in runs `48451476892`, `48451900429`, `48452388880`, `48452720815`, `48453282285` and `48453504232`, including correction proposal, Auditor review, Secretary General approval/rejection, immutable answer revision, effective-answer resolution, duplicate review/decision denial, direct-write denial, privacy boundaries, append-only history, two-session race protection, and historic response access for correction.

Additional adversarial checks now pass in PostgreSQL workflow `48485792843`: approved instrument question schema, digest and version are immutable; a correction awaiting final decision cannot be approved after participant consent withdrawal; rejection remains available; and concurrent duplicate submissions/correction requests remain serialized. The current UI code was not changed by this test-only update, so the prior Playwright pass remains the applicable browser verification.

## 5. Data-controller disposition stage

Migration: `202612090018_research_disposition_data_controller_decision.sql`

- The Secretary General has a dedicated proposal permission; the Chairperson has a separate independent endorsement/rejection permission. Neither role receives the other's permission through this migration.
- The proposal RPC requires an existing Auditor recommendation, a pending case, and a proposer distinct from both the case opener and Auditor reviewer.
- The endorsement RPC requires a separate Chairperson actor distinct from the proposer, case opener and Auditor reviewer.
- Proposal and endorsement records are separate append-only tables; each action also creates an immutable disposition event.
- Permitted outcomes are non-destructive: retain under restricted access; request legal/ethics review before any possible anonymisation; request legal/ethics review before any possible deletion; or request further information.
- Endorsement does not change case status or response records and does not itself authorise anonymisation/deletion. Any future execution requires a separate legal/ethics/retention gate and independently tested workflow.
- The Secretary General and Chairperson can read only pseudonymous case and Auditor recommendation details needed for this stage; this does not grant raw respondent answer access.
- Browser workspace is separate from the Auditor screen and is role/permission gated. Playwright is the required browser tester.

## 6. Remaining release gates

1. Complete a module-wide acceptance review across governance approvals, study/instrument lifecycle, fieldwork authorization, assignment, consent/re-consent/withdrawal, response capture, role-based read scopes, correction/revision, withdrawal disposition, audit history, accessibility, and browser error/empty/loading states.
2. Resolve and document the legacy/orphaned device-sync test/model disposition; do not connect it to the online-only response path without a separate security design.
3. Define applicable Gambian legal, ethics, retention, data-subject rights, and independent dual-approval requirements before implementing anonymisation or deletion.
4. Add a production readiness review: secrets/configuration, RLS/privilege audit, backups/restore, monitoring, incident response, retention schedule, and operational ownership.
5. Finish Playwright verification of error-state and retry behavior, then review remaining loading/empty states and stale account/VDC context handling. Keep Playwright as the sole browser tester until the module is complete; user intervention is reserved for actions that cannot be automated.
6. Keep respondent collection disabled in the deployed application until the user separately approves production migration, deployment, and real-data fieldwork.
7. No merge without explicit user approval.

## 7. Respondent-answer correction and revision workflow

Migration: `202612090019_research_response_correction_workflow.sql`

- The original assigned enumerator may request a correction only to an answer in their own submission. The proposed replacement must match the exact instrument question type and options; a reason is mandatory.
- A correction request is append-only. The proposed replacement is not available through ordinary table SELECT privileges; it is returned only through a permission-checked RPC to the original requester or Auditor.
- The Auditor independently recommends approval or rejection and records a reason. The Secretary General has a separate final decision permission and cannot review as Auditor or approve a request they submitted.
- The Secretary General's ordinary workspace displays request metadata and the Auditor's assessment, but never the original respondent answer or proposed replacement value. The Chairperson is not assigned this correction approval permission. Final approval rechecks that consent remains active and the original assignment/fieldwork authorization has not been suspended or revoked; a pending correction cannot be approved after those safeguards change.
- Approval appends a new immutable row to `research_response_answer_revisions`; the original `research_response_answers` row is never updated or deleted. `research_response_effective_answers` resolves the latest approved revision for authorised readers.
- Rejected requests remain in the immutable audit history and do not change the effective answer. Every request, Auditor review, controller decision and applied revision creates a separate audit event.
- Corrections are allowed after the fieldwork date window closes when the response was captured during the valid authorization/assignment period and the authorization remains valid and consent has not been withdrawn. A dedicated RLS helper lets the original enumerator read only their own historic valid submission for correction. Suspended assignments, revoked fieldwork, withdrawn consent and inactive accounts block correction requests; these denial paths passed in PostgreSQL workflow `48453282285`.
- No correction workflow action enables deletion, anonymisation, offline sync or direct client writes.

UI files: `preview/research-module.js`, `preview/index.html`, `preview/sw-v96.js`.
- Enumerator, Auditor and Secretary General correction workspaces are separate and permission-gated.
- The Enumerator sees their own response and enters a replacement using a question-type-aware control.
- The Auditor sees the proposed value and records the independent assessment.
- The Secretary General sees only correction metadata and Auditor rationale; proposed answer values remain hidden.
- Playwright is the sole browser tester. Enumerator request, Auditor review, Secretary General approval, controller privacy separation, shell contract and JavaScript syntax checks passed in workflows `48452585402` and `48453477106`.

## 8. Verification status and next acceptance work

- Instrument content, digest, version, relational binding, and consent-history tamper tests passed in PostgreSQL workflow `48485792843`.
- Pending correction approval after consent withdrawal is denied; rejection remains available and does not revise the original answer. This passed in PostgreSQL workflow `48485792843`.
- Assignment suspension after a correction request also blocks approval while preserving the rejection path; verified in PostgreSQL workflow `48453504232`.
- Concurrent duplicate response submissions and concurrent correction requests remain protected; verified in PostgreSQL workflow `48485792843`.
- Cross-VDC correction request, Auditor review and response read attempts are denied; verified in PostgreSQL workflow `48488489550`.
- A new Playwright failure-state test checks that a failed instrument-draft RPC shows an error receipt, does not show success, and re-enables the form for retry; passed in workflow `48488762921`.
- The existing project/study, fieldwork, enumerator assignment, instrument registry, governance, delegated-authority, and relational consent/instrument CI suites were previously restricted to other branches. Their workflow triggers now include this response feature branch. All passed: project creation release checks `48488954384`, governance administrative authority checks `48488958949`, relational instrument/consent checks `48488964430`, response security/cross-VDC checks `48488489550`, and response Playwright failure-state checks `48488762921`.
- The expanded response Playwright suite passed its Enumerator → Auditor → Secretary General correction workflow, privacy separation, safe failure receipt, form retry availability, shell contracts, and JavaScript syntax checks.
- The last browser/UI code change was verified by Playwright workflow `48453477106`; the latest changes were SQL test-only, so no new browser run was necessary.
- The full module is not yet release-ready. The remaining acceptance gates are listed in section 6.

## 9. Explicit non-goals

- No production migration or deployment.
- No real respondent data or live fieldwork.
- No offline collection or legacy device-sync integration.
- No direct identifiers by default.
- No automatic deletion/retention decision on consent withdrawal.
