# Research device sync, recovery and offline collection — implementation status

**Status:** isolated implementation drafts, synthetic data and CI tests only. This document is not a migration, deployment instruction, or approval to collect real respondent data.

Reviewed 8 December 2026. Work remains on draft PR #36 in branch `work/research-client-crypto-foundation-2026-12-08`. No live Supabase project has been changed.

## Implemented in the isolated drafts

1. **Device-bound sync challenge ledger.** A challenge binds the VDC, verified actor, registered device and proof-key fingerprint, interview, assignment, questionnaire version, expected revision, batch ID, payload SHA-256, nonce SHA-256, expiry and single-use state. The raw nonce is returned only to the trusted Edge gateway and is not persisted.

2. **Service-only database gateway.** Challenge issue, acceptance and failure-audit RPCs are SECURITY DEFINER functions with an empty search path. Their EXECUTE grants are revoked from `public`, `anon` and `authenticated`, and granted only to `service_role`. The RPCs require the service-role JWT claim.

3. **Independent actor authorisation.** The sync RPC rechecks the active account, linked approved member, matching VDC, active role assignment, active role, `collect_research` permission, interview ownership, active study and assignment dates. It does not trust a user ID supplied in request JSON.

4. **Trusted Edge gateway draft.** `supabase/functions/research-device-sync/index.ts` validates the bearer token with Supabase Auth `getUser()`, derives the actor from that verified identity, enforces an origin allowlist and request-size limits, canonicalises the response batch with the shared RFC 8785 helper, calculates SHA-256, verifies the registered P-256 ECDSA public key and calls only the service-only RPCs.

5. **Shared signing-message contract.** `research-device-sync-message.mjs` creates domain-separated canonical bytes. Unit tests generate a P-256 key pair, verify WebCrypto signatures and confirm that changing a bound field invalidates the signature. CI bundles the Edge Function to catch module and syntax errors.

6. **Atomic database acceptance.** Acceptance locks the challenge, device and interview, rechecks current account/permission/assignment/device state and revision, recomputes SHA-256 from the received canonical bytes, validates the response batch, writes response rows and the batch ledger, increments the interview revision, consumes the challenge and appends the audit event in one transaction.

7. **Ciphertext-only protected and sensitive sync.** The signed sync path now supports:
   - `aggregate_safe` answers in the validated general response table;
   - `protected_encrypted` and `sensitive_encrypted` answers only as packed AES-GCM ciphertext;
   - specific purpose/scope consent for answered sensitive questions;
   - status-only rows for unanswered protected/sensitive questions, with no answer value or ciphertext.
   
   Encrypted answers require a non-revoked study-key version and a matching envelope for the current registered device. The key-version row is locked while the batch is accepted, preventing a concurrent revocation race. Runtime tests verify no plaintext row is created for encrypted answers and that invalid consent cannot partially commit a batch.

8. **Legacy write-path closure.** The old unbound response-write RPCs are revoked from client roles, as are direct client INSERT/UPDATE/DELETE/TRUNCATE privileges on the response workflow tables. Catalogue assertions and local Auth JWT tests check that clients cannot bypass the signed gateway.

9. **Strict response schema and abuse controls.** The server rejects spoofed actor/device/tenant fields, undeclared response fields, duplicate question IDs, malformed ciphertext framing and oversized batches. Challenge issuance is capped at 10 per device in 10 minutes. Five failed proof attempts invalidate a challenge and create denial audit events. Replay, expiry, inactive-device and database-rejection attempts are audited.

10. **Study-key envelope registry and rotation.** Study keys are generated on the client and distributed as ECDH P-256 / HKDF-SHA-256 / AES-KW-256 envelopes. The database stores no plaintext study key or device private key. Key versions increase sequentially; rotation retires the prior version, retired envelopes remain available for historical decryption, and revoked versions are blocked. Key-version and envelope history are append-only and audited.

11. **Recovery code and dual control.** Each key version has a client-generated 256-bit recovery secret and an AES-KW recovery envelope. Only the encrypted envelope is stored; the recovery code is never sent to the server. Recovery requires a reasoned request by one authorised manager and approval by a different authorised manager. The requester receives a single-use retrieval grant; self-approval and repeat retrieval are blocked. A recovered key can be rewrapped to a newly approved, active device with an active study assignment.

12. **Encrypted offline batch queue.** The client encrypts the complete response batch with the non-extractable study data key before writing it to IndexedDB. The AES-GCM authenticated context binds VDC, study, interview, original device, batch ID, key version, expected revision and schema version. IndexedDB stores only the encrypted envelope and operational metadata, not the response payload. Export/import preserves the encrypted envelope so an authorised replacement device can restore it after recovering the corresponding study key.

13. **Synthetic runtime and concurrency tests.** Tests cover valid acceptance, exact idempotent retry, consumed-challenge replay, payload mutation, undeclared fields, expiry, permission removal, device revocation, five-strike failure lockout, challenge rate limiting, encrypted response consent, key-envelope lifecycle, recovery approval, replacement-device access, append-only history and offline queue encryption/export/import. A two-session race test proves that exactly one of two simultaneous accepts using the same challenge commits.

## Verification status

- Full static security, PostgreSQL runtime and local Supabase Auth/RLS integration passed on tested revision `437cb79f8f94bcf015dc0295af06b9bd5519f07c` before the latest encrypted-sync/offline-queue additions.
- The subsequent encrypted-sync runtime run passed, including protected/sensitive response handling and the concurrent acceptance race.
- The offline queue encryption/export/import contract tests and the static security suite passed on the newer CI run.
- The latest local Supabase Auth/RLS job was still running at the last check. Do not treat the previous green commit as proof that the newest head has passed every job.

## Remaining release gates

1. **Run the Edge Function as a local service.** Static checks and direct PostgreSQL tests do not yet prove a complete HTTP round-trip from real JWT verification through P-256 signature acceptance/rejection to database commit.
2. **Integrate the collection UI.** The current app screens do not yet expose the full research workflow: study/questionnaire management, consent capture, adaptive interviews, device enrolment, recovery request/approval, one-time recovery-code reveal/backup, pending offline count, queue retry/acknowledgement, and encrypted queue export/import.
3. **Complete PWA and Android integration.** Confirm service-worker lifecycle, offline cache boundaries, IndexedDB key handling, device revocation UX and Android Keystore assurance. The current browser assurance label is `browser_non_hardware`; do not describe it as hardware-backed.
4. **Complete recovery and restore drills.** Test recovery-code custody, two-person approval, one-time retrieval, replacement-device rewrap, export/import of pending offline batches, rotation and historical-data migration under realistic failure conditions.
5. **Complete end-to-end research and reporting integration.** Validate questionnaire branching, consent, field interviews, statistics, disclosure/publication gates and the Torro Bah VDC Master Development Record with synthetic data.
6. **Complete independent privacy/security and ethical review.** Confirm data minimisation, consent wording, retention/deletion, access roles, audit review and respondent protections before any real collection.
7. **Obtain final acceptance before release.** Keep real field collection disabled until all gates pass and the user explicitly approves deployment.

## Explicit non-goals

No live Supabase migration, Edge Function deployment, production role assignment, real respondent data collection, or public statistical release is authorised. Do not apply any draft SQL to either connected Preview project.
