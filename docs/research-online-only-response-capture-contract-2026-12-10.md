# Online-only privacy-aware Research response capture — implementation contract

**Status:** technical design only, stacked after the architecture-reconciliation draft. No database migration, respondent-response table, RPC, Edge Function, UI activation, fieldwork or deployment is included. This contract must be reviewed against the approved mainline after prerequisite PRs are accepted.

## 1. Scope and release decision

The first response-capture implementation is online-only. It must use the current relational governance model and must not import legacy response tables or device-sync tables.

The initial implementation may accept only questions classified `protected_encrypted`, and only when the client can encrypt the answer before transmission using an approved study key. Questions classified `aggregate_only` must fail closed in the first implementation: they are not submitted as individual values, not stored as ciphertext per respondent, and not silently converted to protected storage. A separate server-side transient aggregation design and privacy review are required before that class can be activated.

No response is accepted unless the exact approved instrument, fieldwork authorization, enumerator assignment, active consent and VDC all match at commit time.

## 2. Authoritative identity and relationship resolution

The trusted gateway derives the actor from a verified Supabase Auth session. It must not accept an actor ID, role, membership, VDC, participant reference, study, instrument version, consent status or assignment status as authoritative client claims.

The server resolves and verifies this relationship chain:

1. Authenticated account is active and linked to an approved member.
2. Member has an active role in the same VDC with the specific collection permission.
3. Study is active/approved and belongs to that VDC.
4. Fieldwork authorization is active, within its permitted window, not revoked, and bound to the exact instrument UUID, version and digest.
5. Enumerator assignment is active, belongs to the authenticated member, and is bound to that authorization.
6. Consent record belongs to the same VDC, study, participant reference, authorization and exact instrument version/digest; consent protocol and scope are current and consent is not withdrawn.
7. Instrument is independently approved, not retired, and its server-recomputed content digest matches the approved immutable version.

Every foreign key and tenant relationship is checked server-side. A client-supplied human-readable code is never a substitute for a relational identifier.

## 3. Proposed logical records — not a migration

The first implementation should keep the durable model as small as possible:

### Submission receipt

One immutable receipt per accepted submission, containing only:
- random submission UUID;
- VDC, study and fieldwork authorization IDs;
- assigned enumerator account/member reference;
- consent record ID and pseudonymous participant reference where operationally necessary;
- exact instrument UUID, version and content digest;
- idempotency scope/key and canonical payload digest;
- server-generated accepted timestamp;
- status and schema version.

Do not add names, phone numbers, email addresses, national IDs, GPS, street addresses, browser fingerprints or free-form respondent metadata.

### Protected answer envelope

One row per answered `protected_encrypted` question, containing:
- submission UUID and stable question ID;
- instrument UUID/version/digest;
- ciphertext, nonce/IV and authenticated-encryption algorithm/version;
- study-key version identifier;
- ciphertext digest and minimal validation metadata;
- answer state only where needed to distinguish answered, declined and not presented.

The row must not contain plaintext answer values or a plaintext question response snapshot. Question labels may change in later versions; use the exact immutable instrument version for authorised rendering rather than copying labels into answer rows.

### Append-only event / receipt audit

Record minimal events such as accepted, rejected, correction-requested, reviewed and decided. Events must not contain answer bodies, ciphertext plaintext, consent narrative, recovery material, tokens or secrets. Rejection events use controlled reason codes and correlation IDs.

The exact schema, indexes, retention and RLS policies are to be designed in a separate migration review after this contract is approved. Do not create these tables now.

## 4. Client encryption contract

- Encrypt each protected answer before it leaves the trusted application context using an approved AES-GCM-256 study key.
- Generate a unique cryptographically random nonce for every encryption under a given key. Never reuse a nonce with the same key.
- Authenticate context as additional authenticated data (AAD), including VDC ID, study ID, submission UUID, instrument UUID, instrument version, content digest, stable question ID, answer schema version and key version.
- Bind the submission manifest to the exact encrypted answer set and canonical payload digest.
- Reject missing, malformed, oversized, duplicate-question, unexpected-question and plaintext answer fields.
- Server verifies envelope framing, required metadata, ciphertext digest, current key-version status and all relational authorizations. It must not claim it has verified the plaintext's meaning merely by validating ciphertext.
- Never store plaintext answers in localStorage, sessionStorage, IndexedDB, service-worker caches, analytics, browser crash reporting, request logs or error messages. The online-only UI should clear transient plaintext state after confirmed receipt or explicit cancellation, while warning that the user must not use an untrusted/shared device.
- Browser WebCrypto non-extractable keys are not hardware-backed protection. Do not describe them as Android Keystore or StrongBox.

The cryptographic implementation must receive independent review and test vectors before use with real respondent data.

## 5. Atomic submission contract

A future trusted submission endpoint must execute the following as one atomic acceptance boundary:

1. Verify Auth bearer token with Supabase Auth and derive actor identity.
2. Validate request size, schema version, canonical manifest and idempotency key.
3. Lock or otherwise serialize the idempotency scope.
4. Resolve and lock current study, instrument, authorization, assignment, consent, membership and key-version records in a consistent order.
5. Recheck active account, VDC role/permission, study status, instrument approval/digest, fieldwork dates/revocation, assignment dates/status and consent scope/withdrawal.
6. Validate every stable question ID and answer state against the exact approved instrument schema and the option IDs/type constraints.
7. Require ciphertext-only payloads for every answered protected question.
8. Reject any individual response for an `aggregate_only` question in this first release.
9. Reject all unknown fields, duplicate question IDs, duplicate answer entries, invalid option IDs, disallowed declines and mismatched instrument digests.
10. Persist the receipt, encrypted envelopes and minimal append-only audit event together; on any error, commit none of the answer data.
11. Return a server-generated receipt with submission UUID, accepted status, server time, instrument digest and request correlation ID. Do not return or log plaintext answer values.

A network retry with the same idempotency key and identical canonical payload returns the original receipt without another submission. Reusing the key with altered content or different authorization/consent/instrument binding is rejected. Two concurrent identical submissions must produce exactly one durable submission.

## 6. Consent, withdrawal and correction behavior

Consent and withdrawal are rechecked at the final transaction boundary, not only when the form is opened.

- A withdrawn or mismatched consent blocks new submission.
- A change to authorization, assignment, account, membership, instrument or key status between form load and submit blocks the write.
- Withdrawal blocks future collection immediately. It does not silently delete or anonymise previously accepted records.
- Existing correction concepts must be redesigned for encrypted answers: the proposal path must not expose plaintext to unauthorised reviewers or persist an unencrypted proposed answer. A correction must preserve the original ciphertext and append a new encrypted revision plus separate Auditor and decision records.
- Final correction approval rechecks consent, assignment, authorization and instrument state. A withdrawn consent or revoked assignment blocks approval.
- Disposition recommendations and controller decisions remain separate, non-destructive governance actions. Deletion/anonymisation is out of scope for this implementation slice.

## 7. Access model

- Enumerator: submit for their own active assignment; read only their own permitted submission receipt/status while current policy permits. No broad raw-answer listing.
- Auditor: governed, read-only access only through a separately authorised review path; no ordinary collection or mutation rights.
- Secretary General: assignment and workflow administration does not grant raw answer access.
- Chairperson: approval/publication endorsement does not grant raw answer access.
- Research Manager: study administration does not automatically grant raw answer access.
- Anonymous and unauthenticated users: no response access or submission.
- Service role: only through a narrow trusted gateway; never expose service-role credentials to browser code.

RLS is defence in depth, not a replacement for gateway checks. Direct client INSERT/UPDATE/DELETE/TRUNCATE on response storage is denied. Append-only triggers and database constraints back up the permission model.

## 8. Failure handling and privacy-safe observability

- Return generic user-safe errors that do not reveal another VDC's records or consent existence.
- Use controlled reason codes for expired authorization, inactive assignment, withdrawn consent, instrument mismatch, key revocation, invalid ciphertext and duplicate/replay attempts.
- Never log request bodies or answer JSON. Disable body capture in gateway logs, tracing, analytics and error monitoring.
- Do not log bearer tokens, nonce values, recovery codes, private keys or decrypted content.
- Rejections may record actor, tenant, correlation ID, endpoint, reason code and server time only when necessary and permitted.
- A failed transaction leaves no partial receipt or answer rows. The UI must show a clear failure state and allow a safe retry using the same idempotency key only when the payload is unchanged.

## 9. Required automated verification

### PostgreSQL runtime and concurrency
- Valid encrypted protected answer accepted once.
- Plaintext protected answer rejected.
- Aggregate-only individual answer rejected.
- Stable question ID and option ID validation against the exact immutable instrument version.
- Changed instrument digest/version, authorization, consent or assignment rejected.
- Consent withdrawal between form load and submission rejected.
- Assignment suspension, member deactivation, role removal, fieldwork expiry/revocation and key revocation between load and submit rejected.
- Cross-VDC substitution denied for every linked identifier.
- Duplicate question IDs, unknown keys, malformed ciphertext, invalid nonce/IV, oversized payload and unsupported schema rejected.
- Transaction rollback leaves no partial receipt, envelope or event.
- Exact idempotent retry returns original receipt; changed-payload key reuse rejected.
- Two-session concurrent retry produces exactly one accepted submission.
- Direct client table writes and service-only RPC invocation denied.
- Append-only audit and answer revision controls cannot be bypassed.

### Local Supabase integration
- Real local Auth JWT validation through the Edge gateway.
- RLS tests for enumerator, Auditor, Secretary General, Chairperson, Research Manager and anonymous access.
- CORS/origin allowlist, body-size limit, rate limit and safe error handling.
- No request-body logging or secret leakage in captured logs.
- No production credentials; disposable synthetic identities and records only.

### Playwright browser acceptance
- Correct role-gated form loading and exact instrument display.
- Consent and participant confirmation before answers.
- Question-type and stable option-ID validation.
- Review-before-submit and explicit edit path.
- Protected answers encrypted before request; network payload contains no plaintext.
- Aggregate-only question is blocked with a clear explanation.
- Success receipt only after server confirmation.
- Failed request shows failure, no false success, and safe retry behavior.
- Withdrawal or stale assignment prevents submission and refreshes the workspace.
- No offline queue or local persistent response data is created.
- Keyboard/accessibility, loading, empty, stale-session and mobile viewport behavior.

Playwright remains the sole browser tester where feasible. Human intervention is reserved for legal/ethics decisions, security review, recovery custody and explicit release approval.

## 10. Implementation sequence after prerequisite review

1. Confirm PRs #71, #73 and #74 are independently reviewed and merged in the correct dependency order; this document does not merge or approve them.
2. Rebase a fresh implementation branch on the resulting approved mainline.
3. Implement only the schema and trusted online endpoint needed for protected encrypted submissions.
4. Keep aggregate-only questions blocked and keep all offline/device-sync paths disabled.
5. Add PostgreSQL tests first, then local Supabase Auth/RLS/Edge integration tests.
6. Integrate the role-gated online UI and run Playwright acceptance tests.
7. Reconcile correction/revision workflows with ciphertext-only answer storage before enabling corrections.
8. Obtain independent security/privacy/ethics review and a tested backup/restore and incident-response plan.
9. Prepare a separate production migration/deployment plan. No hosted changes or real-data fieldwork without explicit approval.

## 11. Stop conditions

Do not activate capture if plaintext can reach durable storage or logs; aggregate-only answers can be stored per respondent; client-supplied identity or permissions are trusted; consent/authorization/assignment/instrument state is not rechecked atomically; idempotency or replay tests fail; cross-VDC access succeeds; direct client writes are possible; cryptographic review is incomplete; or the release and ethics approvals are absent.

**Release boundary:** this contract is design-only. It does not authorise schema creation, response capture, live fieldwork, deployment or publication.
