# Research & Statistics release-gate audit — 2026-12-11

## Purpose

Record what is actually present in the current feature branch and prevent preview wording or isolated database tests from being mistaken for production-ready Research functionality. This is an engineering acceptance record, not approval to collect real respondent data.

## Verified present

- VDC-scoped Research project creation and approval controls.
- Governance decision register with separate proposal and Chairperson endorsement actions.
- Fieldwork request/authorization and revocation RPCs, enumerator assignment controls, consent recording and withdrawal safeguards.
- Relational instrument/version/content-digest binding for consent and fieldwork authorization.
- Versioned statistical indicator catalogue, exact approved-question binding, metadata validation history and retirement safeguards.
- Research database security posture tests and explicit authenticated RPC allowlist checks.
- Research UI shell and browser tests; corrected browser suite passed in CI.

## Not accepted / implementation gaps

### Offline collection and device security

- The current Research Offline page is a placeholder; it has no respondent-entry form, queue count, retry control, conflict-resolution UI or sync receipt.
- The PWA service worker caches static application assets. Static asset caching is not an encrypted respondent-data queue.
- The current feature branch contains no Supabase Edge Function implementation for Research device proof or batch synchronisation.
- `tests/research-device-sync-runtime.sql` exists as a database runtime exercise, but the current workflow set does not invoke it and the required device/sync migrations are not present in this branch's migration chain.
- The SQL test itself explicitly does not test Edge P-256 signature verification.
- Therefore device enrolment, cryptographic proof verification, encrypted local response storage, key lifecycle, signed HTTP sync, replay-safe retry and restore/recovery are not accepted.

### AI Research Workspace

- No AI Research Workspace UI, backend route/RPC, provider integration, permission boundary, prompt/data minimisation layer, cost control or AI audit log is present in the current Research module.
- AI assistance must not receive identifiable respondent data by default. Before implementation, define approved use cases, permitted data classes, redaction/minimisation, VDC-specific access, provider retention/training terms, user confirmation, cost limits, audit history and a non-AI fallback.
- AI-generated text or analysis must remain a draft and must never approve studies, instruments, fieldwork, consent or publication.

### Statistics, reporting and publication

- The current Statistics & Reports page is a placeholder. No accepted respondent-response aggregation, disclosure-control pipeline, report generation or export workflow is present.
- Indicator metadata approval is not statistical calculation or publication approval.
- A future publication workflow must require independent review and the Chairperson's final endorsement, retain an immutable decision trail, apply small-cell suppression and protect cross-VDC isolation.
- No public release or Master Development Record integration is enabled.

### Privacy and ethics

- Privacy notice, retention/deletion schedule, anonymisation workflow, participant access/withdrawal handling across stored responses, independent ethical review and real-world operational procedures remain release gates.
- The consent withdrawal record's caller-supplied channel is a reported request channel, not independently verified identity evidence.

## Required acceptance sequence

1. Implement and test device cryptography and Edge gateway in a disposable environment; wire every migration, SQL runtime test and HTTP/Playwright test into CI.
2. Implement encrypted offline storage and account/VDC-bound queue lifecycle; test logout, account switching, device revocation, duplicate retry, partial connectivity, corrupted payloads, expiry and recovery.
3. Implement participant-facing fieldwork and consent screens only after the fieldwork authorization gate is complete.
4. Implement response validation, data-quality checks, privacy-safe aggregation, suppression and report export.
5. Implement independent report review and Chairperson final publication endorsement, with cross-VDC isolation tests.
6. Design and implement the AI Research Workspace only after the data-classification, provider privacy, retention, cost, permission and audit controls are approved.
7. Complete end-to-end acceptance and a documented operational/ethical review before authorising real-data fieldwork.

## Release decision

**Not ready for real respondent data, fieldwork, AI processing of research data, statistical publication or production deployment.**

The current work is a protected development foundation. CI passes for specific database and browser suites do not waive the unimplemented release gates above.
