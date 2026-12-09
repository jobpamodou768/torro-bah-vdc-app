# Research respondent-response architecture — design gate

Status: design proposal only. No response schema, submission endpoint, real fieldwork, or live migration is authorised by this document.

## 1. Repository findings (9 December 2026)

- The current Research migration chain builds the newer model: approved studies, fieldwork authorizations, enumerator assignments, participant consents, approved instruments, immutable instrument digests, and exact authorization/consent/instrument binding.
- Migration `202612090014_research_instrument_consent_relational_binding.sql` binds fieldwork authorization and consent records to an exact VDC, study, instrument UUID, version, and SHA-256 digest. Consent history is append-only except for a one-way withdrawal.
- The current PostgreSQL CI workflow applies migrations `202612080001` through `202612090014` and tests the new consent/authorization chain. Its disposable bootstrap does not define `research_interviews` or `research_responses`.
- `tests/research-device-sync-runtime.sql` refers to `research_interviews`, `research_responses`, questionnaire-version IDs, device registrations, and a separate device-sync challenge API. That test is not invoked by either current Research workflow, and the current tracked migration chain / bootstrap inspected for this design does not define that legacy model. Treat it as an orphaned/legacy test pending separate disposition—not as the implementation contract for the new response system.
- Therefore, do not connect the legacy interview/device-sync model to the newly secured consent model without a deliberate migration and compatibility plan.

## 2. Recommended architecture boundary

Create a new response-capture path that depends on the modern approved study → approved instrument → authorized fieldwork → active enumerator assignment → active consent chain. Keep it isolated from the legacy device-sync test until that path is either formally retired or separately reconciled.

### Submission aggregate

A submission should be a server-created record containing:
- immutable VDC, study, fieldwork-authorization, instrument ID/version/digest, consent-record, and enumerator-account references;
- a random, study-scoped pseudonymous participant reference (never a name, phone number, national ID, or address by default);
- server receipt time, submission status, schema version, and an idempotency key;
- only the minimum operational metadata needed for audit and sync.

Answer values should be stored as child rows keyed by submission and approved question key, with validated typed values. Do not accept arbitrary client-supplied SQL identifiers, actor IDs, VDC IDs, instrument versions, or audit metadata. Do not copy direct identifiers into answers unless a separately approved question explicitly requires them and has a documented purpose, access restriction, retention period, and disclosure in consent.

### Trusted write path

- No direct client INSERT, UPDATE, or DELETE on submission, answer, or audit tables.
- One narrowly scoped authenticated RPC (or server-side Edge Function calling a private database routine) performs the entire submission transaction.
- Derive actor identity from `auth.uid()`; derive/validate VDC and study from server-side records, not client claims.
- Recheck at submission time: active user/account; active enumerator assignment for the exact authorization; authorization status and current fieldwork dates; approved study; approved, non-retired instrument; recomputed digest equals the exact bound digest; consent decision is agreed, not withdrawn, and bound to the same participant reference, authorization, study, and instrument snapshot.
- Lock the relevant authorization, assignment, consent and instrument rows for the transaction to reduce race conditions with revocation/withdrawal/retirement. If any prerequisite changes or is revoked, reject the submission.
- Validate every question key against the exact immutable approved schema; enforce requiredness, response type, allowed options, bounds, and sensitive-data classification on the server.
- Commit submission, answers, and audit event atomically. A failed validation must leave no partial rows.
- Enforce unique idempotency within the VDC/study/actor scope. An exact retry returns the original receipt; reuse of the key with a different payload is rejected.

### Read and administration permissions

- RLS enabled on every new table; deny anonymous access and default-deny direct client writes.
- Enumerator reads limited to submissions they created within their active assignment and authorised VDC/study; no broad cross-enumerator participant lookup.
- Research managers may access only their VDC and permitted studies, subject to the data classification. Auditors receive a separate, read-only audit/aggregate view—not unrestricted raw answers by default.
- Chairperson publication endorsement remains a separate governance decision; it must not silently grant access to identifiable/raw responses.
- Service-role access is server-only and must never be embedded in browser code or exposed to a user device.

## 3. Privacy, withdrawal, correction, and retention

- Pseudonymisation is the default; keep any re-identification key (if genuinely necessary) in a separately permissioned store, not alongside answer rows.
- Do not collect precise GPS, contact details, photos, health, political, religious, or other sensitive data unless the study purpose and consent explicitly justify it and a specific control set is approved.
- A withdrawal event must stop future collection immediately. The existing consent record's withdrawal scope `future_and_existing_data_review` requires a governed review of previously collected data; do not silently interpret it as either automatic deletion or permission to retain everything.
- Implement a controlled disposition workflow for existing data after withdrawal: identify affected submissions by consent reference; place them on restricted hold; decide anonymisation, deletion, or justified retention under an approved policy; record actor, reason, scope, timestamps, and outcome in an append-only audit trail. Preserve only the minimum legally/operationally necessary evidence of the withdrawal itself.
- Corrections must be append-only revisions with reason and actor, never silent overwrites. Preserve a verifiable link to the prior version while restricting access to superseded sensitive content.
- Define study-specific retention and disposal dates before enabling submissions. No indefinite retention by default.

## 4. Offline and device-sync boundary

The first release should be online-only unless the offline security design is separately completed and tested. Do not reuse the old device-sync path by assumption.

Before offline capture is enabled, require: device-bound cryptographic proof; encrypted local storage; key lifecycle and revocation; signed payload integrity; replay protection; bounded challenge expiry; duplicate/idempotency handling; conflict rules; remote wipe or key invalidation strategy; and proof that consent withdrawal, assignment revocation, and fieldwork suspension are enforced at sync time. Offline data on a lost or shared phone is a material privacy risk.

## 5. Required test gates before any response schema or endpoint

Use synthetic records only in disposable PostgreSQL and Playwright:
1. Valid submission succeeds only with an active, exact authorization + assignment + approved instrument + matching active consent.
2. Deny declined, withdrawn, mismatched, expired, future-dated, revoked, retired, digest-mismatched, or cross-VDC/study consent/authorization/instrument combinations.
3. Deny unassigned enumerators, inactive accounts, role escalation, spoofed actor/VDC/study/question IDs, and direct table writes.
4. Reject unknown answer keys, wrong types, invalid options, missing required answers, out-of-range values, undeclared fields, and oversized payloads.
5. Atomic rollback on any failure; no partial answers or orphaned audit rows.
6. Exact idempotent retry returns one receipt; changed-payload retry is rejected; concurrent duplicate requests create one submission.
7. Withdrawal/revocation racing with submission has a deterministic safe outcome; after withdrawal/revocation commits, new submissions are denied.
8. VDC isolation and least-privilege read policies are tested for enumerator, manager, auditor, Chairperson, anonymous, authenticated-but-unassigned, and service roles.
9. Append-only audit, correction, retention, and withdrawal-disposition workflows are tested.
10. Browser tests confirm no real data, no service credentials in client assets, and no submission UI/path before backend acceptance.

## 6. Explicit non-goals and release gates

- No real respondent data or live fieldwork.
- No production migration or deployment.
- No offline collection in the first response-capture release.
- No direct identifiers by default.
- No merge without the user's explicit approval.
- Do not create response tables or submission endpoints until the design is reviewed against the full migration chain and all gates above are executable in CI.
