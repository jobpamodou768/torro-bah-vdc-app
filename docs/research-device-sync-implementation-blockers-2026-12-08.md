# Device-bound sync: implementation status and remaining release gates

**Status:** isolated implementation draft and test work only. This document is not a migration, deployment instruction, or approval to collect real respondent data.

Reviewed on 8 December 2026. The implementation is being developed on the clean-main-based branch `work/research-client-crypto-foundation-2026-12-08`, in draft PR #36. No live Supabase project has been changed.

## Implemented in the isolated draft

1. **A distinct sync challenge ledger.** `research_device_sync_challenges` is separate from enrolment challenges. It binds VDC, verified actor, registered device and proof-key fingerprint, interview, assignment, questionnaire version, expected revision, batch ID, payload SHA-256, nonce SHA-256, expiry and single-use state. The raw random nonce is returned only to the trusted Edge gateway and is not persisted.

2. **Service-only database gateway.** Challenge issue and acceptance RPCs are SECURITY DEFINER functions with an empty search path. Their EXECUTE grants are revoked from `public`, `anon` and `authenticated`, and granted only to `service_role`. The RPCs require the service-role JWT claim.

3. **Independent actor authorisation.** The RPC rechecks the active account, linked approved member, matching VDC, active role assignment, active role, `collect_research` permission, interview ownership, active study and assignment dates. It does not use `auth.uid()` for a service-role call and does not trust a user ID supplied in request JSON.

4. **Trusted Edge gateway draft.** `supabase/functions/research-device-sync/index.ts` validates the bearer token with Supabase Auth `getUser()`, derives the actor from that verified identity, enforces an origin allowlist and request-size limits, canonicalises the response batch with the shared RFC 8785 helper, calculates SHA-256, verifies the registered P-256 ECDSA public key and calls only the service-only RPCs.

5. **Shared signing-message contract.** `research-device-sync-message.mjs` creates the domain-separated canonical bytes. Unit tests generate a P-256 key pair, verify the 64-byte WebCrypto signature and confirm that changing a bound field invalidates the signature.

6. **Atomic database acceptance draft.** Acceptance locks the challenge, device and interview, rechecks current account/permission/assignment/device state and revision, recomputes SHA-256 from the received canonical bytes, validates the payload, writes aggregate-safe responses and the batch ledger, increments the interview revision, consumes the challenge and appends the audit event in one transaction.

7. **Legacy write-path closure in the draft.** The old unbound response-write RPCs are revoked from client roles, as are direct client INSERT/UPDATE/DELETE/TRUNCATE privileges on the response workflow tables. Post-patch catalogue assertions and real local Auth JWT tests check that clients cannot bypass the signed gateway.

8. **Historical fingerprint compatibility.** Existing 32-character MD5 fingerprints are retained for old rows and compatibility. The new protocol uses a separate 32-byte `payload_sha256` field as the authoritative digest. Existing history is not silently rewritten.

9. **Strict response schema.** General sync accepts only the declared response keys (`question_id`, `answer_status`, `answer_value`), rejects spoofed actor/device/tenant fields, rejects duplicate question IDs and allows only `aggregate_safe` questions. Protected and sensitive answers remain outside this general plaintext path.

10. **Synthetic database runtime tests.** `tests/research-device-sync-runtime.sql` seeds synthetic identities and records inside a transaction and rolls the test data back. It covers valid acceptance, nonce hashing, exact idempotent retry, consumed-challenge replay, payload mutation, undeclared fields, expiry, permission removal and device revocation. It does not claim to test the Edge signature path or true concurrent requests.

## Verification status

- The client cryptography foundation workflow has passed, including the shared signing-message P-256 unit tests.
- Static SQL/security contract tests have passed on the recent implementation revisions.
- The baseline local Supabase Auth/RLS suite and post-patch denial checks passed before the latest runtime-test additions.
- The new PostgreSQL runtime exercise exposed an expiry-fixture issue: the challenge table's original check constraint prevented a test from moving an issued challenge into the expired state. That constraint has been removed; the issue RPC still sets a five-minute future expiry and acceptance rejects expired challenges. The corrected runtime run is pending verification.
- Do not treat a workflow still running, or a prior commit's green workflow, as proof that the latest branch head has passed.

## Remaining release gates

1. **Complete the corrected runtime suite.** The newest PostgreSQL run must pass on the current branch head, including the expiry, permission-removal, revocation and replay cases.
2. **Prove real concurrency.** Add a two-session test where two accepts race on the same challenge and exactly one commits. The current row-lock contract and sequential replay test are not a substitute for this.
3. **Exercise the Edge Function as a running service.** Static contract checks and standalone WebCrypto tests do not yet prove a deployed/local Edge request round-trip, JWT verification, P-256 signature rejection and database response end-to-end.
4. **Complete device/key lifecycle.** Persisted wrapped study-key envelopes, approved-device distribution, lost-device revocation, key rotation, recovery, dual-control recovery and tested restore drills remain incomplete. Revocation cannot erase keys or plaintext already copied to an offline device.
5. **Add operational abuse controls and failure audit.** Challenge issuance throttling, bounded failure counters and durable logging of invalid-signature/denied sync attempts need implementation and tests.
6. **Complete independent security review and mobile compatibility checks.** The current browser assurance label is `browser_non_hardware`; do not describe it as hardware-backed. Android keystore assurance must be tested separately.
7. **Only then integrate collection UI.** Until all gates pass, keep real field collection disabled and use synthetic test data only.

## Explicit non-goals

No live Supabase migration, Edge Function deployment, production role assignment, real respondent data collection, or public statistical release is authorised. Do not apply any draft SQL to either connected Preview project.
