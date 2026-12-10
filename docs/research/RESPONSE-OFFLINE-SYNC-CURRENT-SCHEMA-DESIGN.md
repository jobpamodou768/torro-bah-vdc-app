# Research response and offline-sync architecture — current schema alignment

**Status:** Design contract only. No response tables, sync acceptance RPCs, or Edge Functions are created by this document. The legacy offline prototype remains isolated and incompatible until this contract is implemented and tested.

## 1. Current authoritative records

The response system must bind to the current approved records, not the legacy questionnaire model:

- `research_studies`: approved study and VDC scope.
- `research_instruments`: immutable approved instrument, exact version and content digest, including question-level privacy classification.
- `research_fieldwork_authorizations`: approved fieldwork window, safeguards, exact instrument binding, revocation state and optional explicit offline-upload deadline.
- `research_enumerator_assignments`: enumerator, fieldwork authorization, assignment window, training and safeguarding evidence, suspension/revocation state.
- `research_participant_consents`: participant pseudonymous reference, exact study/fieldwork/instrument binding, protocol/version, consent decision and one-way withdrawal history.
- Append-only event tables for governance, authorization, assignment, instrument and consent decisions.

Never accept a human-readable instrument code, study code or client-supplied role as a substitute for the exact relational IDs and content digest.

## 2. Proposed logical entities — design only

1. **Device registry:** VDC, enumerator, device public-key fingerprint, enrolment status, approval/revocation events and key version. A device is not trusted merely because it has a browser-generated key.
2. **Interview envelope:** random interview ID, VDC, study, exact instrument ID/version/digest, fieldwork authorization, active enumerator assignment, consent record ID, device ID and status. Do not store direct names, phone numbers, email addresses or street addresses in the response envelope.
3. **Encrypted protected-answer envelope:** question IDs and answer payload encrypted before persistence, with authenticated additional data binding VDC, study, interview, instrument ID/version/digest, question ID, schema version and key version.
4. **Response batch:** unique batch ID, device sequence, signed manifest, encrypted payload digest, exact authorisation/assignment/instrument bindings, idempotency key, server receipt and append-only acceptance/rejection audit.
5. **Aggregate-only contribution:** transiently validated low-risk closed-choice/Boolean contribution. Persist only approved grouped aggregates and provenance; never persist a participant-level raw answer, response row, or recoverable individual value for this class.
6. **Key envelope and lifecycle:** device/study key version, recipient key fingerprint, rotation/revocation state, recovery approval and audit. Recovery must use dual control; no single officer can silently recover or replace study keys.

These entities must be tenant-bound and must not introduce a cross-VDC join path.

## 3. Atomic server acceptance order

A future batch-acceptance transaction must fail closed and perform all checks in one transaction or equivalent atomic acceptance boundary:

1. Authenticate the submitting user and verify the device's approved, active VDC enrolment and signature.
2. Verify batch signature, canonical manifest, payload digest, schema version, sequence and idempotency key; reject replay or altered payload.
3. Resolve the exact study, instrument ID/version/digest, fieldwork authorization, enumerator assignment, consent record and VDC from server-side foreign keys.
4. Recompute the current instrument digest and confirm the instrument and study remain approved and unchanged.
5. Confirm the fieldwork authorization is currently valid and not revoked; verify collection occurred within the approved fieldwork window.
6. Confirm the submitting enumerator had an active assignment for that authorization and the collection event falls within that assignment window; reject suspended/revoked assignments.
7. Confirm the participant has active agreement to the exact consent protocol and instrument; re-check withdrawal state at acceptance. Withdrawal blocks future collection and invokes the defined existing-data review workflow.
8. Validate each answer against the approved question schema, including question ID, type, option identifier, required/decline behaviour, range/length/date constraints and privacy class.
9. For `protected_encrypted`, accept only ciphertext and authenticated context; reject plaintext for protected answers. Verify cryptographic envelope structure before persisting ciphertext.
10. For `aggregate_only`, validate and aggregate in transient memory, store only permitted grouped counts/totals and discard individual contributions. Request-body logging, tracing and error reporting must not retain raw contributions.
11. Persist encrypted protected envelopes, aggregate outputs, batch receipt and minimal audit metadata atomically. On any failure, persist no partial answer data; record a minimal rejection event without respondent answers.
12. Return a signed receipt containing batch ID, accepted/rejected status, server time, instrument digest and accepted sequence range. A client receipt is not proof that the client collected data at a particular time.

## 4. Critical offline-time limitation

A browser/PWA clock is user-controlled. A browser-generated signature proves possession of a key, not when an answer was collected. IndexedDB key persistence is not hardware-backed device assurance. A client timestamp, even inside a signed batch, is not trusted time evidence.

Therefore:

- The optional upload deadline recorded in fieldwork authorization is only an upload-policy field; it does not prove that a batch was collected during the authorised period.
- Until a supported device platform can provide independently verifiable time/attestation evidence, the system must not accept post-expiry offline batches as valid fieldwork merely because their client timestamps claim earlier collection.
- If reliable time proof cannot be provided on the chosen Android/PWA deployment, keep post-expiry batch acceptance disabled and require online submission during the authorised window or an explicitly reviewed alternative collection procedure.
- Never describe browser storage as Android Keystore, StrongBox or hardware-backed security.

## 5. Aggregate-only privacy trade-off

Aggregate-only means no participant-level raw answer is retained. The implementation still needs a trustworthy way to validate and aggregate a transient contribution. Client-computed totals alone are not authoritative because the client can be modified. A server-side transient aggregation path must be separately threat-modelled, use TLS, avoid payload logs, enforce strict memory/retention controls, and persist only approved aggregates. If that cannot be assured, do not offer aggregate-only as an active collection mode; retain protected/encrypted classification and defer collection.

## 6. Required next implementation batches

- Complete option identifiers, display ordering and explicit answer-validation constraints in the current instrument schema, preserving immutable version digests.
- Reconcile the legacy cryptography/offline queue prototype with these exact current-model bindings; do not merge its legacy schema wholesale.
- Build disposable PostgreSQL tests for tenant isolation, foreign-key binding, atomicity, concurrency, replay, stale instrument, expiry, revocation, assignment changes, consent withdrawal and all question privacy classes.
- Build local Supabase Auth/PostgREST/RLS/Edge integration tests with synthetic data and no production keys.
- Build Playwright tests for enrolment, consent, offline queue, retry, conflict/rejection, receipts and account/VDC switching.
- Complete key rotation/recovery, retention, correction, anonymisation, withdrawal, restore and Android-device assurance drills.
- Obtain independent privacy, security, statistical and ethical review before any production response schema, hosted migration or live fieldwork activation.

## Safety boundary

This design is not an authorisation to create response tables, deploy an Edge Function, issue production keys, activate fieldwork, collect respondent data, or publish findings. Those steps remain separate release gates.
