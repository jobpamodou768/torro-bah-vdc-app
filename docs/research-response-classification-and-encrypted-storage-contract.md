# Research response classification and encrypted-storage contract

**Status:** Mandatory backend reconciliation gate. This is a design specification, not a deployment migration. No research tables or live collection are authorised by this document.

## Confirmed schema mismatch

The current draft schema has a general-purpose `research_responses.answer_value jsonb` column. The batch-save RPC writes ordinary answers into that plaintext column, while a separate `research_sensitive_responses` table stores only answers marked sensitive as ciphertext. The automatic statistics calculator reads `research_responses.answer_value`.

That split is insufficient for the selected device-held encryption model. A question marked non-sensitive can still reveal a person or household through free text, exact location, exact dates, precise numeric values, rare occupations, or combinations of answers. A boolean `is_sensitive` flag cannot determine whether an answer is safe to store or aggregate in plaintext.

## Required immutable question classification

Every published question version must have a server-controlled storage classification:

| Classification | Permitted storage | Requirements |
| --- | --- | --- |
| `aggregate_safe` | Structured coded value in the aggregate-safe response path | Closed categories or boolean values only; reviewed as non-identifying and safe for approved aggregate analysis |
| `protected_encrypted` | Authenticated ciphertext in the ciphertext-only response table (`research_sensitive_responses`; legacy table name) | Free text, location, exact numeric/date values, linkage-sensitive or identifying content |
| `sensitive_encrypted` | Authenticated ciphertext envelope plus specific consent | Health, disability, religion, or other sensitive content; voluntary, purpose-specific consent required |

Fail closed: new questions default to `protected_encrypted`. `is_sensitive=true` must imply `sensitive_encrypted`. The client cannot submit or override the classification. Once a questionnaire version is published, its classification cannot be downgraded in place; changes require a new version and fresh review.

Use ranges or bands for age, household size, income and similar measures where possible. Exact values remain protected unless an independent review explicitly establishes a safe, lawful, necessary aggregate use.

## Storage and RPC rules

1. The server loads the published question version and its classification. It ignores any classification supplied by the client.
2. Only `aggregate_safe` questions may write to a structured aggregate-safe answer column. The server validates response type and exact membership in the published option schema.
3. `protected_encrypted` and `sensitive_encrypted` payloads must never enter `research_responses.answer_value` or any other plaintext response column.
4. Encrypted envelopes must bind format/algorithm version, payload nonce and ciphertext, VDC, study, interview, question, field purpose, key version and per-device wrapped data-encryption keys. The server validates envelope shape, size, context, recipient set and key/device status without decrypting.
5. Database constraints and triggers enforce classification-to-storage compatibility. Client-side checks alone are insufficient.
6. Direct authenticated INSERT/UPDATE/DELETE on response, envelope and lifecycle tables remains revoked. Narrow RPCs re-check active account, approved membership, VDC, study assignment, approved device, consent, question visibility, revision and idempotency.
7. Reviewers and verifiers must have an approved recipient-device envelope before decrypting protected answers. Adding a reviewer after capture cannot silently grant access; an authorised device must perform a controlled re-wrap or an approved dual-custodian recovery procedure.
8. Statistical calculators read only `aggregate_safe` coded responses. They never decrypt protected answers or accept caller-supplied aggregate JSON as authoritative.
9. Small-cell suppression, complementary suppression and repeated-query differencing controls remain separate publication gates.

## Current draft implementation status — 8 December 2026

The feature branch now contains a first, disposable-tested implementation of the classification boundary:

- New questions default to `protected_encrypted`; sensitive questions are forced to `sensitive_encrypted`; published classifications cannot be downgraded.
- The general `research_save_response_batch` accepts only `aggregate_safe` questions. Database triggers reject plaintext response rows for protected or sensitive questions.
- The new `research_save_encrypted_response` RPC accepts protected or sensitive questions, checks the authenticated enumerator, active assignment, interview consent snapshot, active route, revision and idempotency key, and writes ciphertext only to `research_sensitive_responses`.
- Protected answers do not falsely require sensitive-data consent. Sensitive answers require separate purpose and scope confirmation. The legacy table name is retained for compatibility, but the table now holds ciphertext for both encrypted classifications.
- The encrypted response RPC shares the interview response-batch revision/idempotency ledger. A protected ciphertext retry returns the original response and revision; stale revisions are rejected.
- The restricted read RPC remains permission-gated and audited. It returns ciphertext, not plaintext.

This is a storage-path foundation, not proof of end-to-end encryption. The server currently receives a client-supplied AES-256-GCM label, ciphertext bytes and a key-version string. It cannot prove that a trusted device encrypted the payload, verify an authenticated envelope's VDC/study/interview/question associated data, establish which devices can decrypt it, or confirm that a recipient key is current. The current ciphertext table is not yet an envelope/recipient-key table.

The RPC, schema, classification patch and tests remain under `docs/sql-drafts/` and disposable CI. No Preview/Main migration has been applied and real research collection remains disabled.

## Device and key lifecycle consequences

At capture, the data-encryption key must be wrapped to the enumerator's approved device and the approved recipient devices required by the review workflow. The server supplies public keys only for currently approved devices; it never receives private keys or plaintext data-encryption keys.

Device enrolment, proof-of-possession, approval, suspension, revocation, short-lived authorisation leases, offline access, reviewer changes and recovery must be implemented as one governed lifecycle. Revocation blocks future authorised server access; it cannot erase plaintext already viewed or a private key already copied.

Android production builds should use Android Keystore, hardware-backed where available. PWA WebCrypto/IndexedDB is a separate assurance boundary and must fail closed when structured cloning of non-extractable CryptoKeys is unsupported. Do not claim that a PWA vault provides Android Keystore protection.

There is no automatic server recovery, password-derived fallback, shared plaintext key or home-grown secret splitting. VDC recovery requires an approved dual-custodian procedure reviewed independently. If all authorised private keys and approved recovery material are lost, protected records may be permanently unrecoverable.

## Required tests before preparing a migration

- Plaintext writes are rejected for protected and sensitive questions.
- Ciphertext-envelope writes are rejected for aggregate-safe questions.
- Free text, location and exact-date questions cannot be classified aggregate-safe.
- Client-supplied classification is ignored.
- Published question classification cannot be downgraded in place.
- Ciphertext cannot be replayed across VDC, study, interview, question, purpose or key version.
- Unapproved, suspended and revoked devices cannot receive new envelopes.
- Reviewers without a recipient envelope cannot decrypt.
- Aggregate calculators exclude all protected and sensitive answers.
- Idempotency, stale revision, consent withdrawal and retention tests cover ciphertext envelopes.
- Real local Supabase Auth/PostgREST tests cover RLS, grants, RPC execution, triggers and cross-VDC isolation.
- Repeated-query differencing and small-cell suppression are tested before publication.

## Release gate

The existing SQL files remain drafts. Do not apply a research migration to Preview or Main until this contract is implemented, the actual local Supabase Auth/RLS path passes, key custody and recovery are approved by VDC governance, and an independent security review is complete. The Research interface must remain non-collecting until then.
