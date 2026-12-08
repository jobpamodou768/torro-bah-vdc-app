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

14. **Client-side offline sync orchestration.** The new client coordinator builds response payloads from their storage classification, encrypts protected and sensitive answers before queuing, encrypts the complete batch at rest, claims a batch with an IndexedDB send lease, obtains a server challenge, signs with the non-extractable device key, and deletes the queue entry only after confirmed acceptance. Failed batches remain encrypted and retryable. An exact retry after an uncertain network result resolves through the server's idempotent already-committed response.

## Verification status

Latest fully verified revision at the time of this record: 81a12c6d524acca90fcfba7cd39cfd8290d1f8c7.

All three CI jobs passed on that revision:

- Static security and contract tests, including the new offline sync client and deterministic ciphertext-tampering checks.
- PostgreSQL runtime tests, including study-key registration, rotation, revocation, two-person recovery, concurrency and append-only history.
- Disposable local Supabase Auth/RLS integration, including a real HTTP request through the Research sync Edge Function.

The HTTP integration exercised real local Auth JWT validation, device challenge issuance, P-256 signature verification, valid response commit, invalid-signature rejection, payload-tampering rejection, consumed-challenge replay rejection, exact idempotent retry, and the browser offline queue client sending a batch through the same HTTP endpoint.

The offline queue client contract tests also verify classification-aware encryption, non-extractable device signing, single-tab batch claiming, retry retention and safe deletion after server confirmation.

No live Supabase project was changed. The local test project is isolated under tests/supabase-local and uses synthetic identities and records only.

## Remaining release gates

1. **Integrate the Research UI into the VDC app.** Build role-gated study management, questionnaire builder, adaptive interview forms, consent capture, enumerator assignments, device enrolment/approval, offline queue status and retry, review screens, recovery request/approval and one-time recovery-code backup UI.
2. **Complete PWA and Android platform integration.** Verify service-worker cache boundaries, IndexedDB lifecycle, device revocation UX and Android Keystore integration. The current browser assurance is browser_non_hardware and must not be described as hardware-backed.
3. **Complete recovery and restore drills.** Test reveal-once recovery-code custody, backup confirmation, two-person approval, one-time retrieval, replacement-device rewrap, encrypted queue export/import, rotation and historical-record migration under realistic failure conditions.
4. **Complete consent, retention and respondent protections.** Implement consent and withdrawal workflows, purpose/scope records, retention schedules, deletion/anonymisation, restricted access and audit review.
5. **Complete statistics and reporting.** Validate aggregate calculations, suppression/disclosure controls, publication approval and reports generated from approved research data.
6. **Integrate the Torro Bah VDC Master Development Record.** Only approved, appropriately aggregated results should flow into the village development record; confidential individual responses must remain restricted.
7. **Complete independent privacy, security and ethical review.** Review questionnaire design, sensitive group representation, consent wording, data minimisation, access roles, offline risk and disclosure thresholds.
8. **Obtain explicit deployment approval.** Prepare a separate migration and Edge Function release plan, review production JWT/CORS/service-role settings, test rollback and backups, and obtain the user's approval before changing either connected Preview project.

## Explicit non-goals

No live Supabase migration, Edge Function deployment, production role assignment, real respondent data collection, or public statistical release is authorised. Do not apply any draft SQL to either connected Preview project.
