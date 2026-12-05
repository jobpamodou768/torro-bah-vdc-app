# Research module — provider-neutral key-provider contract and test gate

## Status

This is a development-only contract specification. It does not select an encryption trust model, implement production encryption, authorise respondent-data collection, or provision a cloud service. The only executable adapter covered here is a test fixture that keeps randomly generated keys in process memory and is destroyed when the test process exits.

No production key, real respondent data, Supabase secret, cloud credential, or paid provider is used.

## Why this stage is trust-model neutral

The project has not yet decided whether the backend may unwrap a data-encryption key for an authorised device or whether decryption must remain exclusively on enrolled devices. Therefore, this stage defines only the narrow key-provider boundary and its security contract. It does not decide who may call unwrap, where unwrap runs, how a key reaches a device, or who can recover it.

Those decisions remain release blockers. A provider adapter must never be allowed to make an application authorisation decision. Authentication, active VDC membership, study assignment, purpose limitation, device status, dual-custodian recovery approval, and access-event recording belong to separately reviewed application services.

## Provider-neutral interface

A future adapter may implement these operations behind a server-side interface:

| Operation | Contract |
|---|---|
| `createWrappingKey(scope)` | Create a new versioned wrapping key for one explicit VDC scope. Return opaque key/version identifiers and state, never key bytes. |
| `wrapDataKey(scope, keyRef, dataKey, context)` | Wrap a caller-supplied random DEK. Bind VDC, purpose, record/study scope, format version and key version as authenticated context. Reject scope mismatch and non-active keys. |
| `unwrapDataKey(scope, keyRef, envelope, context, authorizationContext)` | Unwrap only after the calling application service has completed its separately reviewed authorization and audit steps. The provider itself must not infer or grant user permissions. |
| `rotateWrappingKey(scope, keyRef)` | Create a new version and make the old version decrypt-only; do not silently rewrite existing envelopes or destroy old versions. |
| `revokeWrappingKey(scope, keyRef, reason)` | Block future wrap and unwrap operations for that version. Revocation is auditable and irreversible through the normal interface. |
| `getKeyStatus(scope, keyRef)` | Return metadata only: scope, opaque version, state and timestamps. Never return key material. |
| `health()` | Return provider availability without exposing secrets. Unavailability must cause protected operations to fail closed. |

The eventual production implementation must use a vetted KMS/HSM or an independently approved device-held design. The test adapter below is not a production fallback and must not be imported by application runtime code.

## Mandatory invariants

1. **Tenant separation:** every key and envelope is bound to exactly one VDC. A key from one VDC cannot wrap or unwrap data for another VDC.
2. **Purpose/context binding:** authenticated context is canonical and must match exactly at unwrap time. Altered VDC, purpose, study, record, or format context is rejected.
3. **No key export:** production adapters expose opaque references and cryptographic operations only; never expose KEK bytes.
4. **No implicit authorization:** successful provider authentication is not proof of VDC membership, assignment, consent, or permission.
5. **Fail closed:** unavailable provider, unknown key, malformed envelope, revoked key, mismatched context, or unsupported version returns an error. No plaintext or weaker algorithm fallback.
6. **Rotation safety:** old versions become decrypt-only; new wraps use the new active version. Old envelopes remain readable only while their version remains authorised and available.
7. **Revocation:** revoked versions cannot wrap or unwrap. Revocation and failed access attempts are recorded without key bytes or plaintext.
8. **Audit minimisation:** events contain actor/service identity, VDC scope, opaque key reference/version, operation, outcome, reason code and timestamp. Never log DEKs, KEKs, recovery material, plaintext or full sensitive envelopes.
9. **Ephemeral testing only:** test keys are generated with a cryptographically secure random source, held only in process memory, never written to disk, environment variables, CI artifacts, logs, or repository secrets.
10. **No production selection:** test adapter is explicitly named and isolated under `tests/`; production code must not import it or select it through a runtime configuration flag.

## Executable contract tests

`tests/helpers/ephemeral-key-provider.mjs` is a deliberately limited Node.js test fixture. It uses AES-256-GCM solely to exercise the adapter contract, creates a fresh random wrapping key in memory, binds canonical context as AAD, and has no persistence or network code.

`tests/research-key-provider-contract.test.mjs` verifies:
- wrap/unwrap round-trip for the correct VDC and context;
- denial for another VDC and for altered purpose/context;
- rejection of revoked key versions;
- rotation to a new active version while retaining the old version as decrypt-only;
- provider outage and unknown-key fail-closed behaviour;
- audit events that do not contain key bytes or plaintext.

These tests validate only the test fixture's contract behaviour. They do not establish production cryptographic assurance, key custody, device security, Supabase integration, real KMS IAM policy, end-to-end encryption, or secure erasure.

## Production gates still required

Before protected real-world data may be collected, the project must separately approve and test:
- the server-authorised or device-held trust model;
- who can request unwrap and the exact authorization checks;
- VDC key-custodian appointment, dual-control recovery and succession;
- provider, region, data-residency and cross-border processing;
- billing, budgets, alerts and operational ownership before any paid provider is activated;
- Android Keystore and PWA WebCrypto/IndexedDB behaviour, including unsupported-device fail-closed handling;
- device enrolment, revocation, offline exposure, lost-device response and multi-device recovery;
- real provider integration, IAM least privilege, audit completeness, rotation, restore and outage drills;
- independent security review and explicit VDC governance approval.

Until those gates pass, the research module remains synthetic-data-only for security testing. The existing Supabase projects, database schemas, role assignments and live app remain unchanged by this contract stage.
