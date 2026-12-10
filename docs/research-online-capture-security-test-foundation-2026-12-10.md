# Research online-capture security test foundation

**Status: test foundation only. Not production cryptography, not an endpoint test, and not an approval to collect respondent data.**

This work prepares reusable synthetic test vectors and a release-gated verification sequence. It does not create response tables, database functions, Edge Functions, application encryption code, response UI, offline queues or live database changes.

## What is executable now

The Node.js WebCrypto tests use ephemeral synthetic AES-GCM-256 keys and fake study identifiers. They check:
- 256-bit AES-GCM key type and 96-bit nonce framing;
- authenticated additional data (AAD) binds VDC, study, submission, immutable instrument UUID/version/digest, question ID, answer schema version and key version;
- ciphertext envelopes expose no plaintext answer property;
- ciphertext cannot be moved to another VDC, question or instrument digest;
- ciphertext tampering fails authenticated decryption;
- missing required AAD binding fails closed;
- a small random-nonce sample has no duplicates.

These tests validate test-vector assumptions only. They do **not** verify a production encryption module, key custody, Android hardware protection, nonce persistence across devices/processes, cryptographic review, network transmission, database storage or access controls. The nonce sample is a smoke test, not proof of uniqueness. The eventual production implementation must have a reviewed nonce strategy and independent test vectors.

## Test layers and activation gates

| Layer | Planned verification | Required before meaningful execution |
|---|---|---|
| PostgreSQL runtime | transaction rollback, constraints, immutable instrument binding, consent/assignment recheck, VDC isolation, append-only events | approved schema and trusted submission routine in a disposable local PostgreSQL/Supabase environment |
| Concurrency | same idempotency key + same payload produces one receipt; altered payload reuse rejects; simultaneous sessions produce one accepted result | real transaction implementation and two independent database sessions |
| Supabase Auth/RLS | verified JWT identity; anonymous denial; Enumerator, Auditor, Secretary General, Chairperson and Research Manager permission matrix; direct client writes denied | local Supabase CLI/configuration, disposable Auth users, actual policies and Edge gateway |
| Gateway | origin/CORS, body limits, rate limits, safe errors, no body/secret logging | actual local Edge Function and test-only environment |
| Playwright | role-gated UI, exact approved instrument, consent, review-before-submit, ciphertext-only request, no persistent plaintext, safe retry and receipt | implemented UI and local gateway; synthetic test accounts only |

## Required negative and adversarial cases

1. Plaintext answer submitted where ciphertext is required.
2. Aggregate-only individual answer submitted.
3. Missing or unexpected fields, duplicate question IDs, invalid option IDs, malformed nonce/ciphertext and oversized payload.
4. Mismatched VDC/study/instrument/version/digest/authorization/assignment/consent/key identifiers.
5. Consent withdrawn, assignment suspended, membership disabled, permission removed, authorization expired/revoked or key revoked after form load but before commit.
6. Direct table writes, anonymous submission and service-only operations attempted from an ordinary client.
7. Same idempotency key replayed with altered payload or binding.
8. Concurrent duplicate submissions, forced transaction failure and partial-write inspection.
9. Logs, traces, browser storage, service-worker caches and error surfaces scanned for plaintext, tokens, keys and recovery material.
10. Mobile viewport, stale session, keyboard/accessibility, loading, failure and retry journeys.

## Required test data and privacy rules

Use synthetic VDCs A and B, synthetic members for each role, synthetic study/instrument/authorization/assignment/consent records, and synthetic answer values only. Never import real member or respondent data. Do not use production credentials or service-role secrets in browser tests. Keep request-body logging disabled.

The two-VDC fixture must be deliberately adversarial: each relational ID should be independently substituted across tenants, not only the top-level VDC ID.

## Release sequence

1. Review and accept prerequisite privacy, option-ID, relational binding and capture-contract changes in dependency order.
2. Implement and independently review the client encryption/key lifecycle separately from the test fixture helpers.
3. Implement the narrow trusted online gateway and database transaction in a disposable local Supabase environment.
4. Run PostgreSQL tests, including two-session concurrency and rollback checks.
5. Run real local Auth/RLS/Edge integration tests with disposable synthetic identities.
6. Integrate the online-only UI and run Playwright as the browser acceptance tester.
7. Inspect network requests, browser storage, service-worker caches and logs for plaintext or secrets.
8. Complete independent security/privacy/ethics review and documented recovery/incident-response readiness.
9. Obtain explicit release approval before any hosted migration or real-data fieldwork.

## Stop conditions

Any plaintext persistence/logging, aggregate-only individual storage, cross-VDC access, client-trusted identity, stale consent/assignment acceptance, duplicate durable submission, direct client write, unsafe key/nonce handling, failed rollback, or missing review/approval blocks release.

**No response storage, capture endpoint, offline capture, live fieldwork or production deployment is authorised by this test foundation.**
