# Research response architecture reconciliation — 10 December 2026

**Status:** documentation-only reconciliation on top of the stable-option-ID draft (PR #74). This is not an implementation approval. No respondent-response tables, response RPCs, Edge Functions, offline queue, live fieldwork, or deployment are created or activated by this document.

## 1. Decision summary

The repository contains two materially different response designs:

1. **Modern relational online capture prototype** on `feature/research-response-architecture-design-2026-12-09` (migrations `202612090015` through `202612090019`). It has useful governance, consent, exact-instrument binding, atomic submission, idempotency, correction, withdrawal-review and Auditor/controller separation. It is online-only.
2. **Device-bound encrypted offline-sync prototype** on `work/research-client-crypto-foundation-2026-12-08`. It has a stronger cryptographic/device-sync concept, service-only gateway, challenge/replay protection, key envelopes, dual-control recovery and encrypted queue, but it was built against an older response/interview model and is not connected to the modern approved-instrument/consent model.

**Neither prototype is approved for wholesale merge or activation.** The online prototype's answer-row model predates question-level privacy classification and stable option IDs. In particular, storing every answer in a normal answer row is incompatible with the new `protected_encrypted` requirement unless that row contains only ciphertext and authenticated context. It also cannot treat `aggregate_only` as an ordinary respondent-level answer row. The crypto prototype's legacy interview/questionnaire bindings must not be carried forward as a second source of authority.

The safe direction is to preserve the modern relational governance records as the only source of authority, and selectively port reviewed security mechanisms from the crypto prototype only after adapting and testing them against the current schema.

## 2. Current authoritative binding chain

Every future submission must be resolved by server-side foreign keys and current permission checks to this chain:

- VDC tenant and approved study.
- Immutable approved instrument UUID, version, and recomputed content digest.
- Exact fieldwork authorization bound to that instrument and VDC.
- Active enumerator assignment under that authorization.
- Exact participant consent record, protocol/version, scope and status, including withdrawal history.
- Registered device, only if a later device-bound path is explicitly approved.

Client-supplied codes, labels, role names, VDC IDs, actor IDs, instrument versions, consent state, collection timestamps or permission claims are never authoritative. The authenticated actor comes from verified Supabase Auth identity; all other relationships are independently resolved and checked server-side. No legacy `research_interviews` or legacy questionnaire row may replace the current relational chain.

The current instrument digest includes the complete normalized question schema. Explicit option IDs and labels are therefore version-bound. Legacy approved string options remain immutable; validation may map them deterministically but must not rewrite historical approved instrument content.

## 3. Required answer-storage behavior

The server must apply the current question classification to each answer before any persistence:

### `protected_encrypted`

- Encrypt on the trusted client before network submission using the approved study key.
- Persist ciphertext only, plus the minimum metadata needed for authorization, integrity, key lifecycle and audit.
- Authenticate the ciphertext with additional data binding at least the VDC, study, submission/interview identifier, instrument UUID/version/digest, question ID, schema version and key version.
- Reject plaintext answer values at the protected persistence boundary. Never place plaintext in ordinary logs, traces, analytics, error payloads, browser storage, service-worker caches or retry metadata.
- A server cannot prove that client ciphertext was honestly produced from a particular plaintext answer; the server can validate envelope shape, cryptographic context and authorization, but must not overstate that assurance.

### `aggregate_only`

- No participant-level answer row, reversible individual value, per-person ciphertext, or persistent raw contribution may be stored.
- A client-computed aggregate is not authoritative. Any future server aggregation path must validate the contribution against the exact approved question and perform aggregation transiently without request-body logging or durable raw payload retention.
- Persist only approved aggregate outputs and limited provenance. Apply minimum-cell suppression, differencing protection, purpose limitation and publication endorsement before disclosure.
- If a safe transient aggregation path cannot be demonstrated, do not activate collection for this classification; keep the study blocked rather than silently storing individual answers.

### Declines and unanswered questions

Store only the minimum status needed to distinguish answered, declined and not presented where the protocol requires it. Do not create empty ciphertext or placeholder values that could be mistaken for an answer. Required/decline behavior is validated against the approved schema and consent scope.

## 4. What can be reused from each prototype

| Capability | Modern online prototype | Device-sync prototype | Reconciliation decision |
|---|---|---|---|
| Exact study/VDC/instrument/consent binding | Present | Legacy binding model | Keep modern relational chain; rebind any device path to it |
| Immutable instrument digest/version | Present | Older questionnaire binding | Keep current digest/version and option IDs |
| Atomic submission and idempotency | Present | Challenge-based atomic acceptance | Retain transaction atomicity; use one idempotency contract |
| Enumerator assignment and withdrawal rechecks | Present | Older assignment/interview model | Reuse checks only after mapping to current assignment/consent records |
| Answer privacy classification | Predates current classification | Older answer classes | Rebuild from current `protected_encrypted` / `aggregate_only` definitions |
| Correction and disposition governance | Present | Not equivalent | Preserve as a separate governed workflow; recheck consent/status at every decision |
| Device proof, challenge, replay protection | Not present | Present in isolated prototype | Candidate for later adaptation; no legacy tables copied |
| Study-key envelopes and recovery | Not present | Present in isolated prototype | Candidate only after independent cryptographic review and restore drills |
| Offline encrypted queue | Not present | Present in isolated prototype | Defer; browser/PWA time limitation remains a hard gate |
| Playwright response UI | Online UI exists | Sync coordinator exists | Rebuild/integrate only after backend contract and privacy behavior are settled |

No legacy migration should be applied merely because its historical CI passed. A passing workflow proves the tested branch revision under its fixture, not compatibility with the newer privacy/option schema or production readiness.

## 5. Offline time and device assurance

A browser signature proves possession of a signing key, not the time an answer was collected. A client clock, even when signed, is not trusted time. Browser IndexedDB and non-extractable WebCrypto keys are not equivalent to Android Keystore, StrongBox or hardware-backed attestation.

Accordingly:

- Online submission during the authorised fieldwork window is the only acceptable initial capture mode.
- Do not accept post-expiry offline batches based solely on client timestamps.
- Do not describe browser/PWA device identity as hardware-backed.
- Device revocation blocks future server access but cannot recall keys or plaintext already copied to a compromised device.
- Offline capture remains disabled until a verifiable time/attestation approach or an explicitly approved alternative collection procedure is independently reviewed.

## 6. Consent withdrawal, correction and disposition

The existing consent and governance history remains append-only. Withdrawal must block future collection and be rechecked atomically at submission, correction request, correction approval, retrieval and any later processing step.

Withdrawal does not itself decide whether previously collected records are retained, restricted, anonymised or deleted. The existing Auditor recommendation and separate Secretary General proposal / Chairperson endorsement stages are useful separation-of-duties concepts, but they are not legal authority to destroy or disclose records. Any execution requires a separately approved data-controller, legal/ethics, retention and technical workflow. No automatic deletion or anonymisation is permitted.

Correction must append a proposed change, independent Auditor review and separately authorised decision; it must never overwrite the original answer. Any final approval must recheck current consent, assignment, authorization, instrument and VDC state.

## 7. Security and operational controls required before implementation

1. **Tenant isolation:** every row, foreign key, RPC and read policy is VDC-scoped; test cross-VDC ID substitution and confused-deputy paths.
2. **Authorization:** service-only write gateway; verified Auth identity; recheck account, membership, role permission, assignment, fieldwork authorization, consent and instrument at commit time.
3. **Atomicity:** submission, accepted-answer envelopes/aggregate output, idempotency receipt and minimal audit event commit together or not at all.
4. **Replay and retry:** canonical payload digest, unique idempotency scope, server-issued single-use challenge if device signing is later enabled, expiry and concurrent duplicate tests. Exact retry returns the original receipt; changed payload under the same key is rejected.
5. **Key lifecycle:** per-study key versions; device-specific envelopes; no plaintext key or private key in the database; dual-control recovery; documented loss, rotation, revocation and historical-decryption behavior. Independent review is required before relying on the proposed ECDH/HKDF/AES-KW construction.
6. **Data minimisation:** no direct identifiers in response records by default; free text is a residual disclosure risk and needs protocol controls, review and future DLP/redaction assessment.
7. **Logging:** no answer bodies, plaintext, recovery codes, bearer tokens, signing nonces or private key material in logs, traces or analytics. Rejection logs contain only minimal non-sensitive reason codes and correlation IDs.
8. **Retention and incident response:** documented retention schedule, access review, backup/restore, breach response, key compromise and legal hold procedures before real data.
9. **Independent review:** privacy/ethics and security review of the data flow, cryptographic implementation, role matrix and operational recovery procedure.
10. **Release control:** no hosted migration, Edge deployment, live collection or public publication without a separate explicit release decision.

## 8. Required implementation and verification sequence

1. Complete review and merge of prerequisite instrument/consent/privacy/option-ID changes only after their independent review; PRs #71, #73 and #74 remain separate gates and must not be treated as merged by this document.
2. Create a fresh response-capture implementation branch from the approved current mainline, not from the legacy response or crypto branches.
3. Port the online atomic submission and idempotency concepts while replacing ordinary answer persistence with classification-aware ciphertext/aggregate handling.
4. Keep the initial implementation online-only. Do not create offline queues or device-key tables in the first capture slice.
5. Add PostgreSQL tests for exact relational binding, privacy-class enforcement, atomic rollback, cross-VDC denial, permission revocation, expiry, withdrawal races, changed-payload retries, concurrent idempotency and append-only audit history.
6. Add local Supabase Auth/RLS/Edge integration tests using synthetic identities and no production secrets.
7. Add Playwright coverage for consent, answer review, safe submission receipt, errors/retry, role separation and immediate withdrawal behavior. Playwright remains the sole browser tester where feasible.
8. Only after the online privacy-safe path passes, design device registration and signed challenge acceptance as a separate slice.
9. Only after device security passes, evaluate key recovery/rotation and offline queue integration; keep post-expiry offline acceptance disabled absent trustworthy time evidence.
10. Complete independent security/privacy/ethics review and a tested backup/restore/recovery drill before any live fieldwork release.

## 9. Explicit stop conditions

Do not proceed to real respondent data or production if any of these remain true:

- A protected answer can be persisted or logged in plaintext.
- An aggregate-only contribution can be reconstructed or linked to an individual.
- Any client can bypass the trusted submission gateway.
- Consent, authorization, assignment, instrument or VDC state is not rechecked atomically.
- A replay or changed-payload retry can create a second accepted submission.
- Cross-VDC access or mutation succeeds.
- Offline acceptance relies only on a browser timestamp.
- Recovery can be approved by one person acting alone, or keys are escrowed in plaintext.
- Withdrawal/correction/disposition can mutate historic answers without an append-only governed decision.
- Automated tests, independent review, operational controls or explicit deployment approval are incomplete.

**Release boundary:** this document authorizes design reconciliation only. It does not authorize response tables, response endpoints, real data collection, deployment or publication.
