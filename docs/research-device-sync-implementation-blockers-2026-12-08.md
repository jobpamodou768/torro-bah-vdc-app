# Device-bound sync: implementation blockers found in the existing drafts

**Status:** engineering review only. This is not a migration, deployment instruction, or permission to collect real respondent data.

Reviewed on 8 December 2026:
- `docs/sql-drafts/research-community-intelligence-schema-draft.sql`
- `docs/sql-drafts/research-community-intelligence-rpc-draft.sql`
- `docs/research-device-bound-sync-implementation-spec-2026-12-08.md`

## Confirmed existing contracts

The research draft already defines:
- `research_interviews` with VDC, study, questionnaire version, assignment, enumerator, status and revision.
- `research_assignments` with assigned user, study, VDC, active status and start/end window.
- `research_device_registrations` with separate ECDH and ECDSA P-256 public keys, fingerprints, assurance level and lifecycle status.
- `research_device_enrolment_challenges` and append-only `research_device_events`.
- `research_responses` for aggregate-safe structured answers and `research_sensitive_responses` for ciphertext-only protected/sensitive answers.

The existing assignment check binds assignment to the interview's VDC, study and enumerator, and checks active dates and study status. The new service path must preserve these conditions and recheck them atomically.

## Release-blocking gaps to close

1. **Legacy authenticated write RPCs remain callable.** The current draft grants `authenticated` EXECUTE on `research_save_response_batch` and `research_save_encrypted_response`. A new signed Edge path is not secure while these older unbound paths remain usable. Before fieldwork, revoke client EXECUTE on both and verify there is no direct table-write route or alternate RPC that can bypass the device proof.

2. **The current batch ledger is MD5-shaped.** `research_response_batches.payload_fingerprint` is constrained to 32 lowercase hex characters, and existing RPCs calculate MD5 fingerprints. The new protocol requires SHA-256 over the exact canonical UTF-8 bytes. The isolated schema draft must be updated to a 64-character SHA-256 fingerprint and the new acceptance path must recompute the digest from the raw bytes it receives. Do not compare a client-supplied digest alone.

3. **The existing device enrolment challenge is not a sync challenge.** Its `challenge_value` is stored as plaintext and it is designed for enrolment proof, not per-batch replay prevention. Do not reuse it for sync. Add a separate sync-challenge table storing only a hash of a cryptographically random nonce and binding actor, VDC, active device/key fingerprint, interview, assignment, questionnaire version, expected revision, client batch ID and payload digest.

4. **Service-role calls cannot use `auth.uid()` as the actor.** Edge must validate the bearer token through Supabase Auth `getUser()`, derive the actor from that verified user, and pass that actor to a service-only RPC. The RPC must independently recheck active account, approved member link, same VDC, current `collect_research` permission, interview ownership and active assignment. Never accept a client-supplied actor as authoritative.

5. **Challenge consumption and writes must be one transaction.** Acceptance must lock the challenge, device, interview and relevant assignment; recheck expiry, single-use state, device status, membership, permission, study, assignment and revision; recompute SHA-256 over the exact received bytes; validate the parsed payload; consume the challenge; write responses, idempotency ledger, revision and audit event atomically. A concurrent replay must result in exactly one successful commit.

6. **Sensitive answers must remain ciphertext-only.** The general answer batch must accept only `aggregate_safe` questions. Protected/sensitive answers may enter only the encrypted branch, with the existing consent rules preserved. The server must never receive or persist their plaintext.

7. **Existing draft test paths need discovery before CI wiring.** The earlier handover referenced `tests/research-postgres-runtime.test.mjs`, but that exact path did not resolve on the reviewed branch. Locate the current runtime test entry point from the repository tree before adding new tests or workflow references; do not create a parallel test runner by assumption.

## Safe implementation order

1. Update the isolated schema draft for SHA-256 batch fingerprints and a distinct sync-challenge table.
2. Add service-only challenge-issue and acceptance RPCs with explicit actor permission checks and strict EXECUTE grants.
3. Add the Edge Function that verifies JWTs, canonical payload bytes, nonce binding and P-256 signatures before calling those RPCs.
4. Revoke the legacy authenticated write RPCs and test that all alternate write paths are denied.
5. Add adversarial PostgreSQL/Auth tests for replay, concurrent acceptance, changed payload, wrong actor/device/VDC, revoked device, expired assignment, permission removal, stale revision, idempotent retry, sensitive classification and legacy-path denial.
6. Run the full isolated PostgreSQL/Supabase suite. Keep fieldwork disabled until every gate passes and recovery/key-envelope lifecycle is separately implemented and tested.

## Explicit non-goals

No live Supabase migration, Edge Function deployment, role permission assignment, real respondent data collection, or public statistical release is authorised by this draft.
