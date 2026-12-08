# Device-bound sync: implementation status and remaining release gates

**Status:** isolated implementation drafts and synthetic tests only. This document is not a migration, deployment instruction, or approval to collect real respondent data.

Reviewed on 8 December 2026. Work is on the clean-main-based branch `work/research-client-crypto-foundation-2026-12-08`, in draft PR #36. No live Supabase project has been changed.

## Implemented in the isolated drafts

1. **A distinct sync challenge ledger.** `research_device_sync_challenges` is separate from enrolment challenges. It binds VDC, verified actor, registered device and proof-key fingerprint, interview, assignment, questionnaire version, expected revision, batch ID, payload SHA-256, nonce SHA-256, expiry and single-use state. The raw random nonce is returned only to the trusted Edge gateway and is not persisted.

2. **Service-only database gateway.** Challenge issue, acceptance and failure-audit RPCs are SECURITY DEFINER functions with an empty search path. Their EXECUTE grants are revoked from `public`, `anon` and `authenticated`, and granted only to `service_role`. The RPCs require the service-role JWT claim.

3. **Independent actor authorisation.** The sync RPC rechecks the active account, linked approved member, matching VDC, active role assignment, active role, `collect_research` permission, interview ownership, active study and assignment dates. It does not use `auth.uid()` for a service-role call and does not trust a user ID supplied in request JSON.

4. **Trusted Edge gateway draft.** `supabase/functions/research-device-sync/index.ts` validates the bearer token with Supabase Auth `getUser()`, derives the actor from that verified identity, enforces an origin allowlist and request-size limits, canonicalises the response batch with the shared RFC 8785 helper, calculates SHA-256, verifies the registered P-256 ECDSA public key and calls only the service-only RPCs.

5. **Shared signing-message contract.** `research-device-sync-message.mjs` creates the domain-separated canonical bytes. Unit tests generate a P-256 key pair, verify the 64-byte WebCrypto signature and confirm that changing a bound field invalidates the signature. CI also bundles the Edge Function to catch TypeScript/module syntax errors.

6. **Atomic database acceptance draft.** Acceptance locks the challenge, device and interview, rechecks current account/permission/assignment/device state and revision, recomputes SHA-256 from the received canonical bytes, validates the payload, writes aggregate-safe responses and the batch ledger, increments the interview revision, consumes the challenge and appends the audit event in one transaction.

7. **Legacy write-path closure in the draft.** The old unbound response-write RPCs are revoked from client roles, as are direct client INSERT/UPDATE/DELETE/TRUNCATE privileges on the response workflow tables. Post-patch catalogue assertions and real local Auth JWT tests check that clients cannot bypass the signed gateway.

8. **Historical fingerprint compatibility.** Existing 32-character MD5 fingerprints are retained for old rows and compatibility. The new protocol uses a separate 32-byte `payload_sha256` field as the authoritative digest. Existing history is not silently rewritten.

9. **Strict response schema and abuse controls.** General sync accepts only the declared response keys (`question_id`, `answer_status`, `answer_value`), rejects spoofed actor/device/tenant fields, rejects duplicate question IDs and allows only `aggregate_safe` questions. Challenge issuance is capped at 10 per device in 10 minutes. Five failed proof attempts invalidate a challenge and create denial audit events. Replay, expiry, inactive-device and database-rejection attempts are also audited. Protected and sensitive answers remain outside this general plaintext path.

10. **Server-authoritative study-key envelope registry.** The draft stores only ECDH/HKDF/AES-KW wrapped study-key envelopes, never a plaintext study key. Registration is restricted to a VDC research manager and active assigned devices with active accounts, approved membership and matching ECDH key fingerprints. Key versions increment sequentially; rotation retires the prior version, retired envelopes remain available for historical decryption, and revoked versions are blocked. Key version lifecycle, envelope and event history are protected by constraints/triggers and audit events. This is a registry and lifecycle foundation, not yet the complete recovery or sensitive-response collection workflow.

11. **Synthetic database runtime and concurrency tests.** The runtime tests cover valid acceptance, nonce hashing, exact idempotent retry, consumed-challenge replay, payload mutation, undeclared fields, expiry, permission removal, device revocation, five-strike failure lockout, challenge rate limiting, key-envelope registration/retrieval, rotation, revocation and append-only history. A two-session race test proves that exactly one of two simultaneous accepts using the same challenge commits.

## Verification status

- A full push workflow passed on code-tested commit `6241c0fa4374cc18c524a8743bb5c9262a9f2afb`: static security tests, PostgreSQL runtime tests, the two-session concurrency test, study-key envelope runtime tests, local Supabase catalogue checks and local Auth/RLS integration.
- The local Auth/RLS integration run included 49 baseline tests plus the post-patch real-JWT denial check.
- The P-256 signing-message tests and Edge Function bundle/syntax check passed.
- Subsequent small test-fixture and diagnostic-cleanup commits are awaiting their own fresh CI result. Do not treat a prior green commit as proof that a newer head has passed.

## Remaining release gates

1. **Exercise the Edge Function as a running service.** Static contract checks and standalone WebCrypto tests do not yet prove a complete local Edge HTTP round-trip from JWT verification through P-256 signature rejection/acceptance to database commit.
2. **Complete key recovery.** High-entropy or threshold-custodian recovery, dual-control recovery approval, tested restore drills, rotation/re-encryption procedures and lost-device procedures remain incomplete. Revocation cannot erase keys or plaintext already copied to an offline device.
3. **Complete protected/sensitive response integration.** The general sync path deliberately accepts only aggregate-safe answers. A separate device-bound ciphertext-only path must bind the key version, enforce consent/classification and be tested before protected or sensitive field collection.
4. **Complete independent security review and mobile compatibility checks.** The current browser assurance label is `browser_non_hardware`; do not describe it as hardware-backed. Android keystore assurance must be tested separately.
5. **Only then integrate and enable collection UI.** Until all gates pass, keep real field collection disabled and use synthetic test data only.

## Explicit non-goals

No live Supabase migration, Edge Function deployment, production role assignment, real respondent data collection, or public statistical release is authorised. Do not apply any draft SQL to either connected Preview project.
