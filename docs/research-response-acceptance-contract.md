# Research Response Acceptance Contract

Status: implementation contract for future work only. This document creates no respondent-data pathway and does not authorise fieldwork.

## Current-schema findings

The deployed schema already separates the following controls:

- Study approval in `research_studies`.
- Instrument version and approval in `research_instruments`.
- Fieldwork approval/revocation in `research_fieldwork_authorizations`.
- Enumerator assignment, suspension and revocation in `research_enumerator_assignments`.
- Participant consent and withdrawal in `research_participant_consents`.
- Append-only event records for these lifecycle actions.

The existing SQL functions check important parts of this chain, but the relationships are not yet a complete response-submission contract.

## Repository implementation update — 10 December 2026

Migration `202612090014_research_instrument_consent_relational_binding.sql` was merged into the repository through PR #47. It adds exact instrument ID, version and content-digest bindings to fieldwork authorizations and participant consent, with composite foreign keys and server-side revalidation at fieldwork approval and consent recording. It also preserves consent history and permits only one-way withdrawal.

This closes the original fieldwork-to-instrument and consent-to-instrument design gaps in the repository migration chain. It does **not** mean the connected hosted Preview has received the migration: its migration ledger was read-only checked and still ends at `20261209173116`. The hosted migration remains a separately authorised integration step.

The older device-sync prototype in PR #36 is not ready to merge as-is. It uses legacy questionnaire/assignment relationships (`research_questionnaire_versions`, `research_questions`, and `research_assignments`) that do not match the current approved `research_instruments`, `research_fieldwork_authorizations`, `research_enumerator_assignments`, and relationally bound `research_participant_consents` model. Its passing isolated tests validate that prototype's own draft schema; they do not prove compatibility with the current Research foundation. Reconcile the sync model and tests to the current identifiers before any response migration is accepted.

## Gaps to close before response tables or sync RPCs

1. **Question-level privacy classification is not yet represented in the approved-instrument schema.** The current authoring UI captures question ID, wording, answer type, required flag and choice labels, but does not capture explicit storage classification, sensitivity flag/category, a sensitivity justification, or an explicit right-to-decline setting. The isolated offline questionnaire runtime expects these controls, but its legacy question model is not compatible with the current instrument schema. Before any respondent-response table is created, extend the current instrument schema and authoring/approval review to capture these fields, default all unclassified answers to protected encrypted storage, prohibit required sensitive questions, require a justification and decline option for sensitive questions, and allow aggregate-safe storage only for explicitly approved low-risk closed-choice/boolean fields. Add database and browser tests for all rejection cases. Do not infer privacy class from question wording alone.
2. **Consent lifecycle re-check:** a sync acceptance transaction must read the current consent state at commit time. A prior local consent check cannot authorise upload after withdrawal. Declined, withdrawn, missing, mismatched or out-of-scope consent must block new response acceptance.
3. **Current fieldwork and assignment:** acceptance must check fieldwork status and dates, enumerator assignment status and dates, exact user/device binding, same VDC, same study and same authorisation. A device key is not a substitute for an active assignment.
4. **Study and instrument status:** acceptance must require the study and instrument to remain eligible under the approved lifecycle. The exact rule for whether later pause, completion, retirement or supersession blocks a previously collected offline record must be specified and independently reviewed; do not assume that upload date alone decides validity.
5. **Explicit offline-upload deadline:** fieldwork approval may include an optional, explicit `offline_upload_deadline_at` (UTC timestamp), approved and recorded as part of the authorisation. If no deadline is explicitly approved, the upload window ends at the fieldwork/assignment expiry and uploads after expiry are rejected. If a deadline is present, an upload after fieldwork/assignment expiry is eligible only until that deadline, and only when the batch proves it was collected within the authorised fieldwork and assignment windows, using a trusted, tamper-evident collection-time mechanism. The server must still re-check current fieldwork status, assignment status, study/instrument eligibility, device status and consent at acceptance. Revocation or consent withdrawal blocks new acceptance regardless of any upload grace deadline. A deadline never extends permission to collect new responses.
6. **No inferred grace period:** never calculate or silently assume a grace period. The approval workflow must display the proposed deadline, require an explicit approver decision, and preserve the decision in immutable governance history. Missing deadline means no post-expiry upload grace.
4. **Revocation race:** the server must serialize sync acceptance against fieldwork revocation, assignment suspension/revocation and consent withdrawal so concurrent actions cannot allow a response to slip through after a revocation has committed.
7. **Audit minimisation:** lifecycle and sync audit events must not contain answers, participant identifiers, raw device secrets, signatures, access tokens or identifying payload fragments. Record safe references, outcome codes, actor/device IDs and timestamps only as approved by the privacy review.

## Explicit offline-upload deadline decision — 10 December 2026

The policy decision is now implemented as a draft repository change in PR #71 (`202612100009_research_explicit_offline_upload_deadline.sql`):

- A missing `offline_upload_deadline_at` means **no post-expiry upload grace**. No implicit grace period is calculated.
- An independent fieldwork approver may explicitly record a future UTC upload deadline in the authorization decision. The database rejects a deadline that is not in the future or does not fall strictly after the fieldwork-end UTC boundary.
- Rejection cannot carry an upload deadline.
- The chosen deadline is stored in the fieldwork authorization row and immutable decision event.
- The deadline permits upload only; it never extends fieldwork or enumerator collection authority.
- Any later revocation, assignment suspension/revocation, consent withdrawal, device revocation, study/instrument ineligibility, or other failed acceptance check still blocks the batch.

The approval UI now asks for an optional ISO-8601 UTC timestamp ending in `Z`; leaving it blank records no grace. The PR's disposable PostgreSQL 17 workflow and JavaScript syntax step passed on the PR head. PR #71 remains draft and unmerged.

**Important:** the deadline is not yet enforceable at response-ingestion time because the current response/sync endpoint and respondent tables do not exist in the current schema. A future sync acceptance implementation must also establish trusted, tamper-evident collection-time evidence. Client wall-clock timestamps alone are insufficient. Until that is implemented and reviewed, post-expiry batch acceptance must remain disabled.

## Required server transaction order

The trusted server must authenticate the caller and verify the device signature/challenge before opening a narrowly scoped database transaction. Within one transaction, the database must:

1. Lock/check the device record and active public-key version.
2. Lock/check the one-time challenge and verify its binding to the signed batch metadata and payload digest.
3. Verify the authenticated user, device, VDC and approved membership relationship.
4. Verify the study, exact approved instrument version/digest and fieldwork authorisation.
5. Verify the exact enumerator assignment and its collection window. For uploads received after the ordinary fieldwork/assignment expiry, require an explicitly approved, unexpired `offline_upload_deadline_at` and cryptographic evidence that each response was collected within the authorised windows. An expired or revoked authorisation/assignment remains ineligible even if a deadline exists.
6. Verify the consent record, protocol/version compatibility, agreed decision and non-withdrawn status.
7. Validate every question ID and answer value against the exact immutable instrument schema, including required fields, choice options, data types and configured bounds.
8. Enforce batch idempotency and response revision rules.
9. Insert all response data atomically, consume the challenge, and append a minimal immutable audit event.
10. Return a durable receipt with a stable batch identifier and server timestamp.

Any failed condition rolls back the entire batch. A retry with the same batch ID and same digest returns the original receipt. A reused batch ID with a different digest is rejected.

## Design choices still requiring evidence before migration

- Canonical answer/value schema, including safe limits for text length, numeric ranges, date formats and multi-choice semantics.
- Whether a participant can have multiple consent versions or re-consent events, and how withdrawal affects already collected records.
- A trusted, tamper-evident offline collection-time mechanism; client device clocks alone are not trustworthy.
- Whether an explicitly approved upload deadline applies to the fieldwork authorisation, individual enumerator assignments, or both; the stricter applicable deadline must govern.
- Whether the browser's supported key storage meets the required device assurance level on Android PWA browsers.
- Retention, deletion, correction and withdrawal handling for encrypted local queues and server-side responses.
- Independent statistician, privacy and security review of the complete data flow.

## Explicit non-goals

No real respondent data, identity-resolution tokens, production device keys, production response tables, cryptographic secrets, active fieldwork or publication capability are created by this contract. The existing legacy `research-device-sync-runtime.sql` remains unsuitable as an acceptance test until replaced with tests against the current instrument registry and consent/assignment lifecycle.
