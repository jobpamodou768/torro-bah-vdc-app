# Research client cryptography and sync foundation — integration boundary

**Status:** isolated development foundation; not approved for field collection or production.

This branch now contains a tested client/server security foundation for Research & Statistics. It includes browser cryptographic helpers, encrypted offline queue orchestration, the study-key envelope registry and recovery RPCs, the signed Edge sync gateway, and synthetic local integration tests.

No live Supabase project has been changed. No real respondent data has been collected.

## Implemented and tested

- AES-256-GCM response encryption with context-bound authenticated additional data.
- Non-extractable P-256 ECDH and ECDSA device private keys.
- Per-device study-key wrapping using ECDH, HKDF-SHA-256 and AES-KW-256.
- IndexedDB persistence helpers for device and study CryptoKey objects.
- Encrypted offline response batches with context-bound AES-GCM envelopes.
- Atomic offline batch claim leases to prevent two tabs from synchronising the same batch concurrently.
- A client sync orchestrator that prepares classification-aware responses, obtains a server challenge, signs it with the device private key, accepts the batch, retains failed batches for retry and deletes a batch only after confirmed acceptance.
- Server-authoritative device-bound sync challenge and acceptance RPCs, with current membership, permission, assignment, device and revision rechecks.
- A Supabase Edge Function that validates Auth identity, enforces an origin allowlist, canonicalises payloads, verifies P-256 signatures and calls only service-role RPCs.
- Study-key version registry, device-specific wrapped-key envelopes, revocation and rotation controls.
- Reasoned two-person recovery requests: a different authorised manager approves; the requester can retrieve the encrypted recovery envelope once, within a 15-minute window. Self-approval and repeat retrieval are rejected.
- Replacement-device envelope registration and retrieval safeguards.
- Audit events, append-only key history, RLS and restrictive grants.
- Synthetic tests for encryption/decryption, context binding, device proof signatures, key wrapping, IndexedDB persistence, offline queue retry, and HTTP synchronisation.

## Security boundary and limitations

- aggregate_safe answers may be sent as validated plaintext over TLS and stored in the general response table.
- protected_encrypted and sensitive_encrypted answers are encrypted with the study key before transmission. Sensitive answers require purpose/scope consent.
- Unanswered protected or sensitive questions carry status only, with no answer value or ciphertext.
- The entire offline batch is separately encrypted at rest in IndexedDB. The caller must load the correct study-key version from the protected key store before queueing or synchronising.
- Browser-held non-extractable CryptoKeys are labelled browser_non_hardware. They are not hardware-backed, and IndexedDB can be cleared or lost.
- A device revoked while offline cannot be made to forget plaintext or keys it copied earlier.
- The recovery RPCs enforce two distinct authorised manager identities. The collection app still needs a clear governance UI and role assignment policy for who may request and who may approve recovery.
- The current tests use synthetic records and a disposable local Supabase project. They do not prove Android Keystore behaviour, real device loss recovery, service-worker cache safety, or production configuration.

## Verification status

Latest verified branch revision: 81a12c6d524acca90fcfba7cd39cfd8290d1f8c7.

All three CI jobs passed on that revision:

1. Static security and contract tests.
2. PostgreSQL runtime, key lifecycle, concurrency and recovery tests.
3. Disposable local Supabase Auth/RLS and real HTTP Edge Function integration.

The HTTP test exercised real local Auth JWT verification, challenge issuance, P-256 device signing, response commit, invalid-signature rejection, payload-tampering rejection, replay rejection, exact idempotent retry, and the encrypted offline queue client sending through the same HTTP gateway.

The local Supabase test project is isolated under tests/supabase-local; its configuration is not a production migration. No live Preview project was changed.

## Not yet implemented

- Research & Statistics UI inside the VDC app.
- Study creation and management screens.
- Detailed questionnaire builder, adaptive interview branching and enumerator workflow.
- Consent capture, withdrawal and privacy notice UI.
- Device enrolment, device approval, lost-device revocation and replacement-device UX.
- Recovery-code reveal-once screen, backup confirmation, two-person request/approval screens and guided restore drill.
- Offline queue count, retry, conflict resolution and acknowledgement screens.
- PWA service-worker cache review and Android Keystore integration.
- Statistics dashboards, privacy-preserving reports, disclosure/publication workflow and Master Development Record integration.
- Full retention/deletion, anonymisation, independent privacy and ethical review.

## Acceptance boundary

Passing the current tests establishes only that the isolated code behaves as tested with synthetic data in the supported CI environment. It does not establish full module completion, production readiness, Android hardware-backed security, or approval to collect real community data.

Keep field collection disabled until the UI, governance, privacy, reporting and platform integration gates are complete, reviewed and explicitly approved. Do not apply the draft SQL to either connected Preview project.
