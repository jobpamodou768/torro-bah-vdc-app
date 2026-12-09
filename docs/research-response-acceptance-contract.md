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

## Gaps to close before response tables or sync RPCs

1. **Fieldwork-to-instrument binding:** the fieldwork request currently requires an `approved_instrument_ref` safeguard value, but that value is a JSON reference string. The request path does not itself prove that it identifies an approved `research_instruments` row for the same VDC and study. A future migration must introduce a verifiable FK or server-validated instrument identifier/version binding; free text alone is insufficient.
2. **Consent-to-instrument binding:** consent stores a protocol reference and consent version, but not a structured link to the exact approved instrument version and its digest. The future response session must bind consent protocol/version and instrument ID/version/digest, and the server must reject any mismatch.
3. **Consent lifecycle re-check:** a sync acceptance transaction must read the current consent state at commit time. A prior local consent check cannot authorise upload after withdrawal. Declined, withdrawn, missing, mismatched or out-of-scope consent must block the response.
4. **Current fieldwork and assignment:** acceptance must check fieldwork status and dates, enumerator assignment status and dates, exact user/device binding, same VDC, same study and same authorisation. A device key is not a substitute for an active assignment.
5. **Study and instrument status:** acceptance must require the study and instrument to remain eligible under the approved lifecycle. The exact rule for whether later pause, completion, retirement or supersession blocks a previously collected offline record must be specified and independently reviewed; do not assume that upload date alone decides validity.
6. **Revocation race:** the server must serialize sync acceptance against fieldwork revocation, assignment suspension/revocation and consent withdrawal so concurrent actions cannot allow a response to slip through after a revocation has committed.
7. **Audit minimisation:** lifecycle and sync audit events must not contain answers, participant identifiers, raw device secrets, signatures, access tokens or identifying payload fragments. Record safe references, outcome codes, actor/device IDs and timestamps only as approved by the privacy review.

## Required server transaction order

The trusted server must authenticate the caller and verify the device signature/challenge before opening a narrowly scoped database transaction. Within one transaction, the database must:

1. Lock/check the device record and active public-key version.
2. Lock/check the one-time challenge and verify its binding to the signed batch metadata and payload digest.
3. Verify the authenticated user, device, VDC and approved membership relationship.
4. Verify the study, exact approved instrument version/digest and fieldwork authorisation.
5. Verify the exact active enumerator assignment and its date range.
6. Verify the consent record, protocol/version compatibility, agreed decision and non-withdrawn status.
7. Validate every question ID and answer value against the exact immutable instrument schema, including required fields, choice options, data types and configured bounds.
8. Enforce batch idempotency and response revision rules.
9. Insert all response data atomically, consume the challenge, and append a minimal immutable audit event.
10. Return a durable receipt with a stable batch identifier and server timestamp.

Any failed condition rolls back the entire batch. A retry with the same batch ID and same digest returns the original receipt. A reused batch ID with a different digest is rejected.

## Design choices still requiring evidence before migration

- Canonical answer/value schema, including safe limits for text length, numeric ranges, date formats and multi-choice semantics.
- Whether a participant can have multiple consent versions or re-consent events, and how withdrawal affects already collected records.
- Offline collection date semantics and treatment of batches uploaded after fieldwork or assignment expiry.
- Whether the browser's supported key storage meets the required device assurance level on Android PWA browsers.
- Retention, deletion, correction and withdrawal handling for encrypted local queues and server-side responses.
- Independent statistician, privacy and security review of the complete data flow.

## Explicit non-goals

No real respondent data, identity-resolution tokens, production device keys, production response tables, cryptographic secrets, active fieldwork or publication capability are created by this contract. The existing legacy `research-device-sync-runtime.sql` remains unsuitable as an acceptance test until replaced with tests against the current instrument registry and consent/assignment lifecycle.
