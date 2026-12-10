# Research & Statistics module — acceptance matrix

Updated: 10 December 2026  
Branch: `feature/research-response-architecture-design-2026-12-09`

## Status and release boundary

The Research module is **not yet release-ready**. The core governed study-to-response workflow is implemented on this isolated feature branch and has passed synthetic PostgreSQL and Playwright checks. This is not a production approval. No connected Supabase migration, merge, deployment, or real respondent fieldwork has been authorised.

## Capability matrix

| Area | Current status | Verification / remaining work |
|---|---|---|
| Study/project creation and independent approval | Implemented | PostgreSQL project submission, approval, rejection and VDC isolation tests passed. |
| Governance Decision Register | Implemented | Proposal, Chairperson endorsement/rejection, Auditor read scope, audit history and VDC isolation tests passed. |
| Delegated administrative authority | Implemented | Narrow scope, separation of duties, revocation, self-read and immutable audit tests passed. |
| Questionnaire builder and versioned registry | Implemented | Schema validation and independent approval tests passed. |
| Instrument digest and exact binding | Implemented | SHA-256 digest, exact VDC/study/version binding, approved-content immutability and tamper-denial tests passed. |
| Fieldwork authorization and revocation | Implemented | Separate request/authorization, evidence-reference validation, self-authorization prevention and revocation tests passed. |
| Enumerator assignment and eligibility | Implemented | Assignment, active-member checks, training/safeguarding references, date scope and access tests passed. |
| Consent, withdrawal and re-consent | Implemented | Append-only consent history, one-way withdrawal, active-consent uniqueness, exact instrument binding and re-consent tests passed. |
| Online respondent response capture | Implemented on feature branch | Trusted server RPC, schema validation, atomic writes, idempotency, RLS and concurrency tests passed. No production collection. |
| Withdrawal disposition | Implemented, non-destructive | Auditor recommendation and separate controller decision stages are append-only. No automatic anonymisation or deletion. |
| Answer correction and revision | Implemented on feature branch | Enumerator request → Auditor recommendation → Secretary General decision; immutable revisions; role separation and consent/revocation rechecks passed. |
| Cross-VDC data isolation | Implemented and tested | Cross-VDC submission, correction request, Auditor review and response reads are denied. |
| Browser workflow and failure handling | Implemented and tested | Playwright covers instrument approval, governance, fieldwork, assignment, consent, response review/receipt, withdrawal, Auditor/controller review, correction and safe RPC-failure retry. |
| Offline response collection and device synchronisation | **Disabled / not implemented in active workflow** | No offline answer storage or sync path is connected. Legacy `research-device-sync-runtime.sql` is orphaned from the current schema and is not part of CI or the online response path. |
| Device enrolment and recovery | **Not implemented** | Requires separate design, key-management threat model, implementation and restore/revocation drills. |
| Adaptive branching and question libraries | **Not implemented** | Current instruments use a versioned question schema; branching/adaptive paths need a separate schema and acceptance design. |
| Statistics, dashboards and report generation | **Partially implemented** | Aggregate-only report drafts, question-level counts/missingness, numeric averages, category suppression, source-snapshot digests, report register and role-gated workflow implemented and tested. Indicator definitions, full data-quality dashboard, broader statistics and PDF export remain. |
| Disclosure review and public statistical publication | **Partially implemented** | Small-cell suppression, independent Auditor review and Chairperson endorsement are implemented for aggregate drafts. External publication, public endpoints, partner distribution and release history are disabled pending policy approval. |
| Master Development Record integration | **Not implemented** | Must consume only approved, disclosure-reviewed statistics; never raw respondent answers. |
| Retention, anonymisation and deletion execution | **Not implemented** | Legal/ethics/retention policy and separately authorised execution workflow must be agreed and tested first. |
| Production privacy and operations | **Release gate** | Privacy notice, data-controller ownership, retention schedule, incident response, backup/restore, monitoring, secrets/configuration review and operational runbook remain required. |

## Automated verification completed

- Project/study, fieldwork, enumerator assignment, questionnaire registry, governance and relational consent/instrument suites passed:
  - Project creation release checks: workflow `48488954384`
  - Governance administrative authority: workflow `48488958949`
  - Relational instrument and consent: workflow `48488964430`
- Aggregate reporting backend and snapshot consistency: workflow `48491698161`; report workspace Playwright workflow `48493315831`.
- Response security and cross-VDC isolation: workflow `48488489550`
- Instrument schema/digest/version tamper denial and correction-after-withdrawal denial: workflow `48485792843`
- Playwright correction workflow and safe failure/retry handling: workflow `48488762921`
- The UI copy/cache-version refresh and expanded shell/browser contracts passed in workflows `48489272884` and `48489359749`.
- The full project creation + browser acceptance workflow passed again after the copy/cache update in workflow `48489359763`.

All checks use disposable PostgreSQL and synthetic browser data. They do not verify live Supabase configuration or production deployment.

## Remaining acceptance work before any release

1. Complete a final review of all Research screens for empty, loading, network-error, permission-change and account/VDC-switch states.
2. Decide and document whether the legacy device-sync test is to be archived or removed; do not reconnect it to the active response workflow.
3. Define Gambian legal, ethical, consent, data-controller, retention and data-subject-rights requirements with appropriate competent authorities and independent reviewers.
4. Implement the Statistics & Reports module, including data-quality controls, aggregation reproducibility, disclosure suppression and publication approval.
5. Define whether adaptive questionnaires/question libraries are required for the first release; if so, implement and test them separately.
6. Complete a production security and operations review: RLS and grants, secrets, backup/restore, monitoring, incident response, operational ownership and recovery drills.
7. Obtain explicit approval for production migration, deployment and real-data fieldwork as separate decisions.

## Non-negotiable safeguards

- No real respondent data in preview or CI.
- No respondent collection until production migration, deployment and fieldwork are separately authorised.
- No direct client writes to respondent response or audit tables.
- No automatic deletion or anonymisation on consent withdrawal.
- No raw respondent-answer access for Chairperson or Secretary General by default.
- No merge without explicit user approval.
