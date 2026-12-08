# Research device trust implementation record

Prepared 8 December 2026. Working branch:
`work/research-integration-reconciliation-2026-12-08`.

## Scope delivered in source

The Research device-proof endpoint is implemented as source code at:

- `supabase/functions/research-device-proof/index.ts`
- `supabase/functions/_shared/device-proof-crypto.mjs`

The endpoint does not activate a device. It verifies possession of the registered ECDSA P-256 signing key and advances a valid registration from `pending_proof` to `pending_approval`. A separate authorised VDC officer must still approve the device through the existing `research_approve_device_enrolment` RPC.

## Proof protocol

1. An authenticated collector requests device enrolment through `research_request_device_enrolment`.
2. The database creates a pending device registration and a five-minute, single-use challenge bound to the VDC, user, device registration, encryption-key fingerprint and signing-key fingerprint.
3. The client signs the exact UTF-8 challenge value with its ECDSA P-256 private signing key using SHA-256. The signature is submitted as base64url IEEE-P1363 `r || s` bytes.
4. The Edge Function validates the caller JWT with Supabase Auth, loads the challenge and device using the server-only service client, and checks user, VDC, device and fingerprint bindings.
5. It recomputes each public-key fingerprint from canonical JSON containing `crv`, `kty`, `x` and `y`, in that order. The fingerprint is lowercase SHA-256 hex. Private JWK material is rejected.
6. Web Crypto verifies the ECDSA signature over the exact challenge. Invalid proofs are recorded through the service-only failure RPC; valid proofs are consumed through the service-only completion RPC.
7. A verified device remains pending until independent VDC approval.

## Security boundaries

- The service-role key is read only from the Edge Function environment and is never returned to clients.
- The Edge Function authenticates the end-user JWT and binds both the challenge and device registration to that authenticated user.
- Challenge values, signatures, private keys and respondent plaintext are not logged.
- Challenge rows have no authenticated direct read policy or grant.
- The proof completion and failed-proof RPCs are executable only by `service_role`.
- The database failure recorder locks the challenge row, expires challenges terminally and invalidates after five failed attempts.
- Device registration, approval, suspension, reactivation and revocation remain separate lifecycle actions.
- The enrolment RPC deliberately stores every new device as `unverified`, even if a client claims `android_hardware_backed` or another assurance level. Hardware-backed assurance requires a future server-validated platform-attestation flow and real-device validation; the client label is never proof.

## Tests now in the working branch

- Node Web Crypto tests cover valid P-256 signatures, altered challenges, private-key rejection, malformed signature length and deterministic public-key fingerprint derivation.
- Static contract tests check JWT authentication, challenge/device/user binding, key fingerprint recomputation and absence of sensitive logging.
- Deno type-check of the Edge Function is included in Research CI.
- Local Supabase Auth/RLS tests verify that authenticated clients cannot read challenge rows, directly write device registrations or call service-only proof RPCs.
- PostgreSQL tests verify service-role-only failure recording, five-attempt terminal lockout, consumed-challenge replay denial and expiry handling.

## Not yet complete

- This source has not been deployed to Preview or production.
- No device-enrolment user interface or client-side secure key-generation/storage workflow has been integrated.
- No Android hardware-backed key attestation has been implemented or certified.
- The encryption/decryption key lifecycle, recovery, rotation, lost-device response and encrypted offline cache remain separate release gates.
- Full end-to-end tests must exercise an actual Edge Function request against a disposable Supabase stack, including concurrent replay attempts and real P-256 browser/device keys.
- VDC permission-to-role mappings remain intentionally absent pending a VDC-approved authority matrix.

This record documents source implementation and test scope; it is not a production security certification.

## PWA client key helpers

Additional source helpers now exist at `research-client/device-keys.mjs` and `research-client/device-key-store.mjs`. They generate separate P-256 ECDH and ECDSA key pairs with non-extractable private CryptoKeys, derive public-key fingerprints, prepare the authenticated enrolment RPC payload, sign the exact challenge and persist/reload the CryptoKey objects through a separate IndexedDB store. Tests verify signing after IndexedDB restoration and reject extractable private signing keys.

These helpers are not yet wired into the Research interface or enrolment flow. Non-extractability is not equivalent to encrypted-at-rest storage: same-origin code can still invoke a stored key, browser profile compromise remains a risk, and no backup/recovery or key-wrapping process exists. The PWA assurance level is always labelled `browser_non_hardware`; it must not be represented as hardware-backed security.


## Study-key and response-encryption helpers

The client library now also contains `research-client/key-wrapping.mjs` and `research-client/response-encryption.mjs`. Study data keys are distributed to individual device public keys with ephemeral P-256 ECDH, HKDF-SHA-256 and AES-KW-256. The resulting envelopes are bound to VDC, study, key version and recipient device. Local response values can be encrypted with AES-256-GCM using a fresh random IV and AAD binding the record and question context. Sensitive answer encryption requires specific purpose/scope consent.

Study-key versions can be persisted in the separate IndexedDB study-key store. Unit tests cover multiple recipients, wrong-device/context rejection, non-extractable key persistence, response round-trips, anti-swapping AAD and RPC payload mapping.

No wrapped-key database table/RPC, consent workflow UI, recovery backup or verified key-rotation process has been integrated. These helpers remain un-deployed source. IndexedDB persistence is not equivalent to application-level at-rest encryption or protection against same-origin script compromise.


## Server-side encrypted-response device gate

A device-bound RPC draft now wraps all four protected identity/ciphertext paths: encrypted-response submission, single sensitive-response submission, private respondent identity creation, and restricted ciphertext reads. Authenticated clients call the corresponding `*_from_device` RPCs and must supply the registered device ID. The wrapper verifies that the device is active, belongs to the authenticated enumerator and the interview's VDC, and that the owning account and VDC membership remain active/approved. It holds share locks on the device, account and membership rows while each operation runs, so concurrent suspension, revocation or membership/account deactivation serializes against the protected-data operation.

The legacy `research_save_encrypted_response`, `research_save_sensitive_response`, `research_create_private_respondent`, `research_read_private_respondent` and `research_read_sensitive_response` implementations are revoked from direct authenticated and anonymous execution and retained only as internal functions called by their device-bound wrappers. The client API now targets the device-bound RPCs. This closes the direct-RPC bypass for encrypted-response submission; it does not yet implement wrapped-key persistence/distribution, device-bound reads of all protected records, or offline reconnect enforcement. The SQL remains a draft and must pass disposable PostgreSQL and local Supabase tests before any deployment.


## Server-side study-key envelope lifecycle

The separate draft `docs/sql-drafts/research-study-key-envelope-lifecycle.sql` adds server-side lifecycle metadata and per-device envelope storage. PostgreSQL stores only wrapped AES-KW envelopes; it never receives or stores the plaintext study data key.

- Key versions progress through `staging`, `active`, `retired` and `revoked`; only one version can be active for a study.
- A manager with `manage_research` creates a sequential version and stores one envelope per active, approved device. The server checks the recipient device fingerprint against its registered public key.
- Activation is blocked until every currently active assigned user has an active approved device and each such device has an envelope.
- Envelope uploads are idempotent for an exact retry. A conflicting replacement for the same device/version is rejected.
- Retrieval requires the authenticated owner’s own active device, approved membership, and either an active study assignment with `collect_research` or `view_restricted_research`.
- Retired envelopes remain available for historical decryption. Revocation is allowed only for a retired version with no remaining protected respondent-identity or sensitive-response records referencing it.
- Direct client table access is revoked and both new tables use fail-closed RLS policies. All lifecycle actions are recorded in the Research access ledger.

The client API now maps server envelope fields to the existing unwrap format, and the device lifecycle helpers can upload a complete distribution or fetch and persist the authenticated device’s own envelope. These are still draft/application components: no hosted Supabase migration has been applied, and no officer role assignments have been changed.


### Protected-data enforcement and current recovery boundary

The device-bound encrypted-response RPC draft now checks the key-version registry and the matching device envelope before protected writes. Restricted ciphertext reads check that the device owns an envelope for the exact stored key version; only active or retired versions are accepted for reads. These checks hold shared row locks on the key-version and envelope records while the operation runs, so rotation or revocation serializes against in-flight access.

The latest isolated CI run (#1449) passed all three jobs: PostgreSQL runtime, static security, and local Supabase Auth/RLS integration. The local integration tests used synthetic users, VDCs, devices, and ciphertext only.

Recovery remains a deliberate release gate:
- Retired keys are retained for historical decryption; the system does not re-encrypt historical records automatically.
- Revocation is blocked while protected records still reference that key version.
- Device revocation blocks future server operations, but cannot remotely erase a previously cached non-extractable key from a lost or compromised device.
- There is no administrator plaintext-key escrow or complete offline recovery ceremony yet. If every authorised device and its protected local key are lost, the server-held wrapped envelopes alone cannot restore the plaintext key. A separately approved recovery design, backup protection, and key-rotation runbook are required before production use.


### Authenticated VDC app integration status

The Research & Statistics workspace has been added to the authenticated VDC app with separate Overview, Studies, Questionnaires, Assignments, aggregate Reports and a published-only Research contributions section for the Master Development Record. The UI obtains the current authenticated Supabase client and VDC context from the app; it checks the permission catalogue before showing Research access or management controls. It does not grant officer permissions or expose private respondent identity or sensitive-response tables directly.

Study and questionnaire authoring call the existing SECURITY DEFINER RPCs. Questionnaire templates are bundled for offline catalogue access, and the template preview shows base questions, sensitive classifications and occupation-dependent adaptive branches before a manager creates a draft. Publication remains a separate confirmation and validated RPC operation; published versions are immutable. Enumerator assignment calls the audited RPC, which independently checks approved membership, active device registration, study/instrument state and required key-envelope eligibility.

The aggregate Reports page calls `research_list_aggregate_snapshots`. The database RPC controls which statuses a manager/reviewer or aggregate viewer can see; aggregate viewers receive only approved or published snapshots. The UI does not read respondent identities or individual sensitive answers for reporting.

The PWA service worker precaches the Research module and questionnaire catalogue and uses versioned app/cache assets. Automated CI run #1476 passed PostgreSQL runtime, static security and local Supabase Auth/RLS checks for the Research app integration and adaptive questionnaire preview. The later aggregate Reports page and subsequent UI edits are pending a new validation run. Browser-level Playwright testing has not yet been completed. Run #1480 passed all three automated jobs for the reports and published-only Master Development Record contribution view. Run #1481 also passed PostgreSQL runtime, static security (including Edge Function type-check) and local Supabase Auth/RLS checks after the device-enrolment release-gate notice was added.

The UI is still an integration stage, not a production release. Remaining Research completion work includes the interactive device-enrolment and key-envelope onboarding experience (the UI currently displays a clear disabled/release-gate notice), field interview/response workflow, review/verification/approval and disclosure workflow screens, a unified Master Development Record beyond its published Research contribution view, recovery/rotation runbooks, and browser-level tests. No real respondent data, officer permission assignments or hosted Supabase migrations were performed.
