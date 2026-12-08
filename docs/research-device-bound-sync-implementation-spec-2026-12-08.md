# Device-bound research sync — implementation specification

Date: 8 December 2026

Status: implementation specification based on read-only schema inspection. This is not an executable migration and does not authorise deployment or respondent collection.

## 1. Verified schema contract

The existing research draft defines:

- `research_device_registrations`: device owner, VDC, ECDH public key, ECDSA proof public key, fingerprints, assurance level and lifecycle status.
- `research_device_events`: append-only device lifecycle audit.
- `research_interviews`: VDC, study, questionnaire version, assignment, enumerator, lifecycle status and revision number.
- `research_assignments`: assigned user, study, VDC, active status and date window.
- `research_response_batches`: current idempotency ledger, currently using a 32-character MD5 fingerprint.
- `research_responses`: aggregate-safe structured answers.
- `research_sensitive_responses`: ciphertext-only answers for protected/sensitive classifications.

The current `research_save_response_batch` and encrypted-response write path are not device-bound. They must not remain callable as an alternate fieldwork write path once the device-bound pathway is introduced.

## 2. Authoritative actor permission check

The two connected Supabase databases were inspected read-only. Both expose the same core columns for the current account and role model:

- `user_accounts(id, member_id, account_status)`
- `members(id, user_id, vdc_id, status)`
- `member_role_assignments(member_id, role_id, vdc_id, start_date, end_date, is_active)`
- `roles(id, is_active)`
- `role_permissions(role_id, permission_id)`
- `permissions(id, permission_code)`

The service-role RPC must not rely on `auth.uid()`, because the database call is executed with service credentials. It must receive an actor UUID only from the trusted Edge Function after that function validates the incoming Supabase JWT with Auth `getUser()`. The service-only RPC must then independently require all of the following:

```sql
exists (
  select 1
  from public.user_accounts ua
  join public.members m on m.id = ua.member_id
  join public.member_role_assignments mra
    on mra.member_id = m.id and mra.vdc_id = m.vdc_id
  join public.roles r on r.id = mra.role_id and r.is_active
  join public.role_permissions rp on rp.role_id = r.id
  join public.permissions p on p.id = rp.permission_id
  where ua.id = p_actor_user_id
    and ua.account_status = 'active'
    and m.user_id = ua.id
    and m.vdc_id = p_vdc_id
    and m.status = 'approved'
    and mra.is_active
    and (mra.start_date is null or mra.start_date <= current_date)
    and (mra.end_date is null or mra.end_date >= current_date)
    and p.permission_code = 'collect_research'
)
```

The actor must additionally match `research_interviews.enumerator_user_id`, and the active assignment must match the interview, study, VDC and actor. This check is repeated inside the final acceptance transaction, not merely at challenge issuance.

## 3. Protocol

### 3.1 Canonical batch bytes

The client serializes the complete batch using RFC 8785 JSON Canonicalization Scheme (JCS), UTF-8 encodes those exact bytes, and computes SHA-256. Ordinary `JSON.stringify` is not a canonicalization contract. The same byte sequence is used for signing and transmission. Enforce a strict maximum batch size (initial proposal: 2 MiB) before hashing or upload.

The server Edge Function computes SHA-256 again from the received raw bytes. It must not trust a client-supplied digest.

### 3.2 Challenge issuance

1. Edge Function accepts POST only, validates Bearer JWT with Supabase Auth `getUser()`, and derives actor UUID from the verified user.
2. It validates request shape and raw payload size, computes SHA-256, and generates a cryptographically random 32-byte nonce.
3. A service-role-only SQL RPC creates a short-lived (maximum five minutes), single-use challenge bound to actor, VDC, device registration, interview, assignment, questionnaire version, expected revision, client batch UUID, SHA-256 digest and nonce hash.
4. Challenge issuance locks/checks the relevant device, interview and assignment and confirms the actor currently has approved membership and `collect_research` permission. Device must be `active`; enrolment proof alone is insufficient.
5. The Edge Function returns challenge ID, raw nonce and expiry to the authenticated device.

Store only the nonce hash in PostgreSQL. Do not log nonce, signature, raw payload, ciphertext or plaintext.

### 3.3 Device proof

The device signs a domain-separated UTF-8 message with its registered ECDSA P-256 proof key. The signed message must contain protocol version, environment/audience, challenge UUID, actor UUID, VDC UUID, device UUID, proof-key fingerprint, interview UUID, assignment UUID, questionnaire-version UUID, expected revision, client batch UUID, SHA-256 digest and nonce.

The Edge Function loads the registered public key and challenge, verifies the ECDSA P-256/SHA-256 signature, and rejects wrong key, wrong actor/device, altered context, expired challenge, consumed challenge or malformed signature. Use one specified signature wire format (64-byte IEEE P1363 r||s); do not silently accept ambiguous DER/P1363 encodings.

### 3.4 Atomic acceptance

After signature verification, the Edge Function calls a service-role-only acceptance RPC with the verified actor, challenge ID, exact raw canonical payload bytes and digest.

Within one database transaction, the acceptance RPC must:

1. Require `auth.role()='service_role'`; reject public, anon and authenticated callers.
2. Lock the challenge, device, interview, assignment, and relevant study rows in a documented, consistent lock order.
3. Recheck challenge unused/not expired, exact actor/device/VDC/interview/assignment/questionnaire/revision/batch/digest binding, and active device state.
4. Recheck active account, approved VDC membership, current `collect_research` permission, interview ownership, active assignment and active study.
5. Recompute SHA-256 over the exact received bytea and compare it to the challenge digest using constant-time comparison in the trusted Edge Function and exact byte equality in SQL.
6. Decode UTF-8 and parse the exact bytes as JSONB. Reject invalid UTF-8, malformed JSON, unexpected object keys, duplicate question IDs, oversized response arrays and unsupported response classifications.
7. Require the parsed payload's declared fields to match the challenge context. Never accept actor, VDC, device, assignment or revision solely from payload fields.
8. Apply the existing server-side question visibility and response validation rules. General answer rows may contain only `aggregate_safe` questions. Encrypted protected/sensitive answers must use a separate ciphertext-only branch and must never be coerced into plaintext JSONB.
9. Consume the challenge, write the response rows, update interview revision, insert the SHA-256 idempotency ledger and append the audit event in the same transaction. Any failure rolls back all writes.

### 3.5 Idempotency and replay

Replace the existing MD5 response-batch fingerprint with SHA-256 (64 lowercase hexadecimal characters or 32 raw bytes). A retry is idempotent only if the actor, device, interview, client batch UUID, expected revision and exact digest all match the already accepted batch. Any changed field or digest is a hard conflict.

A successful challenge is single-use. A second concurrent acceptance must serialize on the challenge row and exactly one transaction may commit. A failed transaction must not leave a consumed challenge without its corresponding accepted batch; define a separate terminal failure/reissue policy for malformed payloads to avoid permanently stranding legitimate batches.

### 3.6 Legacy path closure

Before any fieldwork release:

- Revoke client EXECUTE on legacy unbound batch/encrypted-response RPCs.
- Revoke direct INSERT/UPDATE on response and batch tables from authenticated/anon.
- Route all writes through the verified device-bound Edge Function and service-only acceptance RPC.
- Add catalog assertions proving there is no remaining authenticated write route.
- Confirm no UI control enables field collection before the backend release gate is met.

## 4. Race, isolation and abuse controls

- Use a consistent lock order to avoid deadlocks and ensure device revocation, assignment changes and batch acceptance serialize correctly.
- Recheck status and permission after acquiring locks. A challenge issued before revocation must not authorise acceptance after revocation.
- Recheck assignment and study status at acceptance, not only issuance.
- Use unique constraints for challenge IDs, client batch IDs and accepted batch records.
- Rate-limit challenge issuance and failed proof verification per actor/device/IP at the Edge boundary.
- Persist failure audit events without storing secrets or answer payloads.
- Return generic denial messages externally; keep detailed reason codes in restricted audit.
- Apply strict per-field and per-batch bounds before JSON parsing and database work.
- Ensure tenant isolation in every lookup and write; all joins include VDC and parent IDs.

## 5. Required automated tests

1. Valid signed batch accepted and revision increments exactly once.
2. Invalid signature rejected with no writes.
3. Wrong device, actor, VDC, interview, assignment or questionnaire rejected.
4. Changed payload bytes rejected even if client repeats the old digest.
5. Expired challenge rejected.
6. Consumed challenge replay rejected.
7. Two concurrent accepts for one challenge: exactly one commits.
8. Device revoked/suspended after challenge issuance: acceptance rejected.
9. Assignment paused/revoked/expired after challenge issuance: acceptance rejected.
10. Account disabled or member unapproved after challenge issuance: acceptance rejected.
11. Role/permission removed after challenge issuance: acceptance rejected.
12. Stale interview revision: no partial response, ledger, audit or revision write.
13. Cross-VDC identifier substitution rejected.
14. Exact idempotent retry returns original result; changed digest or batch context conflicts.
15. Legacy unbound RPC is not executable by authenticated/anon and direct writes are denied.
16. Sensitive/protected classifications cannot enter the general JSONB response path.
17. Invalid UTF-8, malformed JSON, duplicate question IDs, unknown fields and size overflow rejected.
18. Failure/expiry handling does not depend on an UPDATE followed by RAISE in the same transaction (which would roll back the UPDATE).

## 6. Release gates

No live Supabase migration, Edge Function deployment, real respondent data or public statistical release is authorised by this document. First implement the RPCs and Edge Function on a disposable local PostgreSQL/Supabase test stack; run the adversarial tests above; then obtain independent security review. Study-key envelope registry, lost-device revocation, key rotation and recovery remain separate mandatory gates. Browser-held keys are currently non-hardware-backed and IndexedDB persistence is not a backup.
