# Geography Evidence Archive — Test Execution Readiness and Governance Gate Register

**Date:** 5 December 2026  
**Status:** Draft readiness assessment only — execution NOT AUTHORISED  
**Parent:** `docs/research-external-statistics-geography-evidence-archive-expanded-acceptance-test-specification.md`  
**Fixture plan:** `docs/research-external-statistics-geography-evidence-archive-synthetic-fixture-and-execution-evidence-plan.md`

## 1. Executive readiness decision

The proposed acceptance suite contains **30 cases**. All remain **NOT EXECUTED**. At this review, **0 cases are authorised for runtime execution** because there is no approved disposable environment, no recorded build/schema/config/toolchain identity, no designated operator and independent reviewer, and no controlled evidence repository. Governance decisions and operational policies also remain unresolved.

This register is a sequencing and readiness aid. It does not adopt policy, assign authority, approve a source or geography edition, approve a licence, create an environment, generate fixtures, execute tests, or authorise implementation or deployment.

**Current readiness:** DESIGN COMPLETE FOR PLANNING / EXECUTION BLOCKED.  
**Migration readiness:** NOT READY.  
**Target schema inventory:** 17 tables (12 shared catalogue + 5 VDC-owned), unchanged.

## 2. Gate register

A gate is closed only when the evidence listed below is documented, approved by the competent authority, and independently checked. Functional owner labels are placeholders; names and authority remain TBD.

| Gate | Required decision or evidence | Owner function (TBD) | Evidence required | Current status / stop condition |
|---|---|---|---|---|
| G-01 Governance authority | Resolve GOV-01: accountable shared-catalogue governance body and decision process | Governance sponsor / secretariat | Adopted terms of reference, authority, quorum, conflict and appeal rules | OPEN — no authority may be inferred |
| G-02 Catalogue stewardship | Resolve GOV-02: proposer, verifier, approver, correction and withdrawal responsibilities | Catalogue steward | Adopted role separation and workflow | OPEN — no catalogue publication/write authority |
| G-03 Read access | Resolve GOV-03: catalogue visibility by state and user class | Data governance / privacy reviewer | Approved access classification and publication policy | OPEN — no anonymous access or new access grants |
| G-04 Rights | Resolve GOV-04: copyright, licence, attribution and action-specific reuse evidence | Rights/legal reviewer | Rights matrix and evidence standard for link/acquire/store/transform/display/analyse/export/redistribute/commercial use | OPEN — no reuse or redistribution assumption |
| G-05 Geography authority | Resolve GOV-05: authoritative systems, exact editions, intended uses and crosswalk rules | Geography authority reviewer | Mandate, exact edition, dates, hierarchy/code rules, correction history, independent validation and decision record | OPEN — no authority, edition or crosswalk approved |
| G-06 Indicator identity | Resolve GOV-06: canonical indicator identity and compatibility | Statistical/domain reviewer | Definition/version mapping policy and independent validation | OPEN — no automatic harmonisation |
| G-07 Estimate metadata | Resolve GOV-07: metadata required by estimate type | Statistical methods reviewer | Applicability matrix for sampling, weighting, uncertainty, suppression and precision | OPEN — unknowns remain unknown |
| G-08 VDC permissions | Resolve GOV-08: access to drafts, notes, comparisons and audit history | VDC governance / security reviewer | Approved capability matrix and least-privilege role mapping | OPEN — no role or permission changes |
| G-09 Comparison approval | Resolve GOV-09: who may save technical assessment and approve use | Research governance approver | Adopted separation of technical review and formal approval | OPEN — comparisons remain screening only |
| G-10 Corrections and history | Resolve GOV-10: source correction, withdrawal, immutable citations and historical use | Source-monitoring steward | Version/withdrawal policy, event and downstream impact rules | OPEN — no destructive overwrite |
| G-11 Tenant/shared boundary | Resolve GOV-11: separation of shared release status and VDC decisions | Platform/data governance | Adopted lifecycle and notification contract | OPEN — no automatic propagation of approval |
| G-12 Retention and audit | Resolve GOV-12: comparison/audit retention, holds and disposal | Records/privacy officer | Approved retention schedule, audit and backup obligations | OPEN — no invented retention or purge rules |
| G-13 Security and incident response | Approve classification, quarantine, hostile-file intake, restricted-data incident and escalation procedures | Security officer | Approved threat controls, response runbook, escalation contacts and recovery criteria | OPEN — no hostile or restricted material |
| G-14 Disposable environment | Provision and approve isolated, non-production environment with verified reset/cleanup | Test environment owner | Environment identifier, isolation proof, reset rehearsal, egress controls and cleanup evidence | NOT AVAILABLE / NOT APPROVED — no runtime tests |
| G-15 Software identity | Freeze exact application commit, schema revision, configuration, dependencies and test runner versions | Engineering lead | Reproducible build manifest and hashes | TBD — results cannot be attributed to a known build |
| G-16 Test identities and isolation | Create synthetic least-privilege identities and tenant A/B fixtures in the disposable environment | Security/test engineer | Identity matrix and negative cross-tenant access assertions | NOT PREPARED — no live VDC identities |
| G-17 Fixture preparation | Generate the 21 fictional fixture recipes only after approval | Test-data custodian | Fixture manifest, hashes, synthetic watermark and review | RECIPES ONLY — no fixture files exist |
| G-18 Evidence handling | Approve controlled evidence repository, classification, access and retention | Evidence custodian / privacy reviewer | Repository location, permissions, retention and redaction rules | TBD — no evidence destination approved |
| G-19 Test accountability | Designate operator, independent reviewer, defect triage owner and approval authority | Test governance lead | Named assignments, independence and conflict declarations | TBD — functional labels are placeholders |
| G-20 Recovery | Approve and rehearse backup/restore and integrity validation in the disposable environment | Recovery owner / independent verifier | Backup manifest, restore report, hash checks and access review | NOT PREPARED — recovery tests blocked |
| G-21 Execution authorisation | Approve a bounded test run after all applicable gates close | Authorising governance body | Written scope, commit, environment, cases, dates, operators, stop conditions | NOT AUTHORISED |

### 2.1 Governance dependencies

The twelve existing decision IDs are retained exactly as defined in the governance decision register. This document does not reinterpret or close them. GOV-01 through GOV-12 remain open until formally decided. In particular, GOV-05 remains OPEN — NOT SUBMITTED — NOT APPROVED; no Gambian geography authority or edition is selected.

### 2.2 Technical/environment dependencies

Even if a particular governance decision is not relevant to a narrow synthetic unit test, no archive/API/database/storage/job runtime test may proceed until G-14 through G-19 and G-21 are satisfied. Hosted Supabase and production are expressly excluded.

## 3. Case-by-case readiness

The dependency column reproduces each case's declared dependency line from the expanded acceptance specification. The common environment, identity, evidence, accountability and execution-approval gates apply in addition to those case-specific dependencies.

| Acceptance case | Declared governance / policy dependencies | Readiness |
|---|---|---|
| EAT-GEO-001 | GOV-01, GOV-02, GOV-05; adopted legal-conflict and quorum rules. | BLOCKED — governance and approved environment not established |
| EAT-GEO-002 | GOV-05, GOV-10, GOV-11, GOV-12. | BLOCKED — governance and approved environment not established |
| EAT-GEO-003 | GOV-05, GOV-09, GOV-10. | BLOCKED — governance and approved environment not established |
| EAT-GEO-004 | GOV-05, GOV-09, GOV-10. | BLOCKED — governance and approved environment not established |
| EAT-GEO-005 | GOV-02, GOV-05, GOV-10. | BLOCKED — governance and approved environment not established |
| EAT-GEO-006 | GOV-02, GOV-04, GOV-05, GOV-10. | BLOCKED — governance and approved environment not established |
| EAT-GEO-007 | GOV-02, GOV-10, GOV-12; security and recovery policies. | BLOCKED — governance and approved environment not established |
| EAT-GEO-008 | GOV-03, GOV-04, GOV-10, GOV-11, GOV-12. | BLOCKED — governance and approved environment not established |
| EAT-GEO-009 | GOV-03, GOV-04. | BLOCKED — governance and approved environment not established |
| EAT-GEO-010 | GOV-01, GOV-02, GOV-05. | BLOCKED — governance and approved environment not established |
| EAT-GEO-011 | GOV-05; approved GIS intake/validation policy. | BLOCKED — governance and approved environment not established |
| EAT-GEO-012 | GOV-05, GOV-09, GOV-11. | BLOCKED — governance and approved environment not established |
| EAT-GEO-013 | GOV-01, GOV-02, GOV-05. | BLOCKED — governance and approved environment not established |
| EAT-GEO-014 | GOV-01, GOV-02; approved security policy and selected tooling. | BLOCKED — governance and approved environment not established |
| EAT-GEO-015 | GOV-01, GOV-03, GOV-04, GOV-12; security/privacy/incident policies. | BLOCKED — governance and approved environment not established |
| EAT-GEO-016 | GOV-01, GOV-02, GOV-05; adopted quorum/COI policy. | BLOCKED — governance and approved environment not established |
| EAT-GEO-017 | GOV-01, GOV-02, GOV-03, GOV-08, GOV-11; approved RLS/RPC/storage design. | BLOCKED — governance and approved environment not established |
| EAT-GEO-018 | GOV-05, GOV-09, GOV-11. | BLOCKED — governance and approved environment not established |
| EAT-GEO-019 | GOV-05, GOV-09, GOV-10, GOV-11, GOV-12. | BLOCKED — governance and approved environment not established |
| EAT-GEO-020 | GOV-10, GOV-12; approved backup, retention and recovery policy. | BLOCKED — governance and approved environment not established |
| EAT-GEO-021 | GOV-01, GOV-02, GOV-10, GOV-12; approved audit architecture. | BLOCKED — governance and approved environment not established |
| EAT-GEO-022 | GOV-02, GOV-04, GOV-05. | BLOCKED — governance and approved environment not established |
| EAT-GEO-023 | GOV-01, GOV-02, GOV-05. | BLOCKED — governance and approved environment not established |
| EAT-GEO-024 | GOV-03, GOV-04, GOV-05, GOV-10, GOV-12. | BLOCKED — governance and approved environment not established |
| EAT-GEO-025 | GOV-01, GOV-02, GOV-08, GOV-11; approved privileged-access policy. | BLOCKED — governance and approved environment not established |
| EAT-XC-026 | GOV-01, GOV-02, GOV-04, GOV-05, GOV-12. | BLOCKED — governance and approved environment not established |
| EAT-XC-027 | GOV-03, GOV-04, GOV-08, GOV-11, GOV-12. | BLOCKED — governance and approved environment not established |
| EAT-XC-028 | GOV-05, GOV-08, GOV-09, GOV-10, GOV-12. | BLOCKED — governance and approved environment not established |
| EAT-XC-029 | GOV-01, GOV-02, GOV-03, GOV-08, GOV-09, GOV-11. | BLOCKED — governance and approved environment not established |
| EAT-XC-030 | GOV-01, GOV-10, GOV-12; adopted privacy/retention policy. | BLOCKED — governance and approved environment not established |

**Status reconciliation:** 30 cases mapped; every case remains NOT EXECUTED. Readiness BLOCKED does not mean FAIL; it means prerequisites are not established.

## 4. What can be prepared first

The following are documentation or offline preparation tasks, not runtime acceptance tests and not evidence of application security:

1. Validate the internal consistency of the 30-case specification and its test-to-fixture mapping.
2. Review the 21 fixture recipes for complete synthetic labels, deterministic construction instructions and absence of real-world identifiers.
3. Prepare a blank evidence-record template and defect/retest log without creating or storing test evidence.
4. Draft the environment manifest, reset checklist, egress restrictions and cleanup checklist for later approval.
5. Assign proposed test waves and identify independent reviewers, without treating functional placeholders as appointments.

No case is presently classified as runtime-ready. Pure deterministic checks may later be executed in an approved local harness, but only after the test owner records the exact harness/toolchain and obtains the required bounded authorisation. A mock or unit result cannot substitute for API, database, storage, tenant, export, cache, background-job or hosted-configuration tests.

## 5. Recommended execution sequence after approval

| Wave | Scope | Entry gates | Stop condition |
|---|---|---|---|
| 0 — Readiness and policy | Close applicable governance gates; approve environment and identities | G-01–G-21 as applicable | Any unresolved authority, rights, privacy, security or environment gate |
| 1 — Deterministic integrity | Fixture hashes, metadata validation, identifier collision and specification consistency | G-14, G-15, G-17–G-19, G-21 | Non-deterministic fixture or missing provenance |
| 2 — Source and geography semantics | Authority, edition, Gazette conflict, code reuse, geometry and lineage cases | G-01–G-07, G-10, G-19, G-21 | Any unapproved authority or ambiguous identity |
| 3 — Rights, security and quarantine | Licence scope/withdrawal, hostile-file controls, restricted-data handling | G-04, G-13–G-19, G-21 | Any prohibited access, uncontained file or rights ambiguity |
| 4 — Governance, audit and history | Separation of duties, immutable history, corrections and approval bypass | G-01–G-02, G-08–G-12, G-19–G-21 | Self-approval, missing actor/reason, silent mutation |
| 5 — Tenant isolation and operations | Tenant A/B isolation across API/RPC/storage/export/cache/jobs; backup/restore | G-08, G-11–G-20, G-21 | Any cross-tenant disclosure or failed recovery integrity |
| 6 — Independent close-out | Retest defects, inspect evidence, record residual risk and recommendation | All applicable gates and prior waves | Unresolved critical/high defect or incomplete evidence |

Waves are a proposed order, not an assertion that the current architecture is implemented or that these tests are runnable.

## 6. Execution, evidence and stop rules

- Every run must identify the exact case, execution ID, operator, independent reviewer, environment, commit/build, schema/config/toolchain, fixture hashes and evidence location.
- Record expected and actual outcomes, positive and negative assertions, audit events, defects, cleanup and reviewer disposition.
- Stop immediately for any real personal data, credentials, real institutional material, unexpected network egress, cross-tenant visibility, unauthorised write, integrity mismatch, uncontrolled file processing or evidence leakage.
- A failure must be recorded as FAIL; a missing prerequisite as BLOCKED; insufficient evidence as INCONCLUSIVE. Do not downgrade a failure to pass by waiver.
- Retests must link to the original execution and defect; preserve failed evidence and record the fix/build identity.
- A suite-level conclusion requires all in-scope cases to have reviewed outcomes, all critical/high defects resolved or formally dispositioned under adopted policy, cleanup verified, and residual risks explicitly accepted by the competent authority.

## 7. Explicit non-actions and current conclusion

This register authorises none of the following: generating fixture files; contacting institutions; acquiring or ingesting real sources; approving any publisher, geography system, edition, licence or crosswalk; provisioning an archive or storage bucket; running against hosted Supabase or production; changing SQL, database schema, RLS, RPCs, grants or permissions; deploying; merging PR #14; or changing any VDC data.

- Acceptance cases specified: **30**
- Cases executed: **0**
- Cases runtime-ready now: **0**
- Fixture recipes: **21; none generated**
- Governance decisions GOV-01–GOV-12: **open / unresolved**
- Environment, build/schema/config/toolchain, named owners and evidence repository: **TBD / not approved**
- Target inventory: **17 tables, unchanged**
- Migration readiness: **NOT READY**
- PR #14: remains open, draft and unmerged

**Conclusion: EXECUTION READINESS BLOCKED — NO TESTS EXECUTED — MIGRATION NOT READY.**

## 8. Change history

- 5 December 2026: created the readiness and governance gate register; mapped all acceptance cases to their declared dependencies; separated governance, technical/environment, fixture, evidence, accountability and execution-approval gates; proposed conditional execution waves. No fixtures generated and no tests run.

## 9. Governance decision closure planning

The GOV-01–GOV-12 closure process is specified in `docs/research-external-statistics-governance-decision-closure-plan.md`. That document provides the evidence, authority, scope and record-completeness criteria for each decision. Closing a governance item does not by itself close the separate technical/environment gates or authorise any test run. All 30 cases remain NOT EXECUTED and execution remains unauthorised.
