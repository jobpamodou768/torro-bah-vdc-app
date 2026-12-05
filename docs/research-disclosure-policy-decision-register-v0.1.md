# Research disclosure policy — decision register v0.1

**Status:** Open decision register. No policy decision is implied by this document.
**Date opened:** 5 December 2026.
**Applies to:** Torro Bah VDC Research and Statistics disclosure control.
**Evidence:** Repository design and synthetic tests only.

## Decision protocol

Each decision must be recorded with its exact wording, options considered, rationale, scope, effective version, approver(s), decision date and supporting evidence. Where an independent privacy/statistical/security review is required, that review must be separately recorded and must not be replaced by the same person's VDC approval.

A blank, pending, uncirculated or unsigned entry means **not approved**. Engineering must fail closed and must not infer a default from the current database schema or synthetic test fixtures.

## Open decisions

| ID | Decision required | Current status | Required review |
|---|---|---|---|
| G1 | Protected disclosure unit for each reporting profile | OPEN — no unit approved | VDC + independent statistician/privacy reviewer |
| G2 | Repeat-visit/household deduplication and permitted cross-study linkage | OPEN — no linkage rule approved | VDC + independent privacy/legal/statistical review |
| G3 | Lawful purpose, consent compatibility, proportionality and data-subject rights for retained cohort evidence | OPEN — no purpose/authority approved | VDC + appropriate privacy/legal reviewer |
| G4 | Membership evidence representation and linkability/collision analysis | OPEN — no method approved | Independent security/cryptography reviewer |
| G5 | Key custody, non-exportability, backup, rotation, compromise and revocation | OPEN — no key architecture approved | Security owner + independent reviewer |
| G6 | Retention, deletion, withdrawal, correction and anonymisation rules | OPEN — no retention rule approved | VDC + privacy reviewer |
| G7 | Approved reporting catalogue, periods, dimensions, frequency and thresholds | OPEN — no release catalogue approved | VDC + statistician |
| G8 | Approval roles, independent review, audit evidence and permitted publication channels | OPEN — no release authority approved | VDC governance |
| G9 | Artifact binding, renderer inventory, service-role paths and bypass threat model | OPEN — no final acceptance approval | Engineering + security reviewer |

## Decision record template

For each G-ID, append a dated decision entry containing:

- **Decision ID and version:**
- **Exact decision wording:**
- **Options considered:**
- **Selected option and rationale:**
- **Scope and exclusions:**
- **Privacy/statistical/security impact:**
- **Required controls and test evidence:**
- **VDC resolution/minutes reference:**
- **VDC approver(s), role(s), and date:**
- **Independent reviewer, qualification/role, and date:**
- **Effective date and review/expiry date:**
- **Supersedes / superseded by:**

Do not fill these fields using assumed approval, verbal inference or test data. Attach evidence through the VDC's approved records process.

## Interim engineering rules while decisions remain open

1. Do not choose person, household or other protected-unit semantics by inference.
2. Do not enable cross-study linkage or create persistent identity tokens.
3. Do not create a production cohort-evidence table or key.
4. Do not treat a synthetic test namespace or sample rule as an approved VDC reporting profile.
5. Keep manual aggregate payloads non-publishable.
6. Keep the formal publication evidence gate enabled and publication disabled absent the required evidence.
7. Continue only synthetic tests in disposable PostgreSQL/local Supabase.
8. Preserve the distinction between technical CI success and VDC/privacy/statistical approval.

## Current governance state

- Questionnaire schemas drafted: 20/20.
- Formal questionnaire approvals: 0/20.
- Real-data fieldwork: not authorised.
- Repeated-query production enforcement: not implemented.
- Protected-unit and cross-study identity policy: not approved.
- Production migration, deployment, merge and publication enablement: not authorised.

This register does not request or record approval by itself. A future decision must be made through the VDC's formal governance process and independently reviewed where stated.
