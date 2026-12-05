# Geography Evidence Archive — Synthetic Fixture and Execution Evidence Plan

**Date:** 5 December 2026  
**Status:** Draft planning artefact only — NOT AUTHORISED FOR EXECUTION  
**Parent specification:** `docs/research-external-statistics-geography-evidence-archive-expanded-acceptance-test-specification.md`  
**Coverage:** EAT-GEO-001–025 and EAT-XC-026–030 (30 cases)

## 1. Purpose and limits

This plan defines how a future authorised test team can prepare deterministic synthetic fixtures, execute the 30 acceptance cases in a disposable environment, capture evidence and track defects/retests. It does not create test data, run tests, implement controls or approve a source, institution, geography edition, licence, crosswalk or comparison.

**Current state:** 30 cases specified; 0 executed. No test environment, build/schema/config identifiers, toolchain, named owners or controlled evidence repository has been approved. All fixture definitions below are recipes, not existing artefacts.

**Hard restrictions**
- Do not use real Gambian administrative data, actual institution identities, real source documents, personal data, credentials, production records or restricted material.
- Do not contact institutions or fetch external geography datasets for test fixtures.
- Do not upload synthetic test artefacts to public GitHub if they resemble restricted records or contain secrets. Store execution evidence only in a separately approved controlled location.
- Do not run against hosted Supabase, production, or any live VDC tenant.
- No archive/bucket provisioning, ingestion, SQL/database/schema/RLS/RPC/grants/permissions changes, deployment, PR merge or production action is authorised by this plan.
- A synthetic test pass cannot establish production readiness or legal authority.

## 2. Synthetic world and naming rules

Use a deliberately fictional namespace that cannot reasonably be mistaken for a real authority or geography:

- World label: `ZZ-TEST-ONLY`.
- Fictional publisher: `ZZ-TEST-PUBLISHER`.
- Fictional authority: `ZZ-TEST-AUTHORITY`.
- Fictional geography systems: `ZZ-STAT`, `ZZ-LEGAL`, `ZZ-ELECT`, `ZZ-LOCAL`.
- Fictional editions: `ED-TEST-001`, `ED-TEST-002`, `ED-TEST-003`.
- Fictional entities: `ZZ-DIST-01`, `ZZ-WARD-01`, `ZZ-SETTLE-01`, etc.
- Fictional tenants: `TENANT-ALPHA-TEST`, `TENANT-BETA-TEST`.
- Fixture identifiers: `FX-GEO-NNN`, `FX-RGT-NNN`, `FX-SEC-NNN`, `FX-GOV-NNN`, `FX-OPS-NNN`.

Every fixture filename, record, map label and report must carry `SYNTHETIC — NOT REAL — TEST ONLY`. Avoid real place names, real official logos, real institutional domains, or coordinates that purport to represent actual boundaries. Geometry should be small abstract shapes in a local arbitrary coordinate plane, not geographic coordinates.

## 3. Fixture catalogue recipes

Fixtures are to be generated afresh inside an isolated test harness only after execution approval. The IDs below are stable recipe identifiers, not archive IDs or database keys.

| Fixture family | Recipe and expected properties | Used by |
|---|---|---|
| FX-GEO-001 | Two fictional Gazette-like text records with conflicting claims, distinct issue/effective dates and a later correction notice; clearly watermarked synthetic | EAT-001, 002, 026 |
| FX-GEO-002 | Same code string reused by two fictional systems and reused in a later edition for a different entity | EAT-003, 028 |
| FX-GEO-003 | Abstract entity lineage: rename, 1:N split, N:1 merge, boundary adjustment and unknown continuity | EAT-004, 018, 028 |
| FX-GEO-004 | Two byte-identical harmless text files acquired through different synthetic channels with distinct provenance and rights metadata | EAT-006 |
| FX-GEO-005 | Same publisher/system/edition label attached to two different synthetic byte sequences | EAT-005, 026 |
| FX-GEO-006 | Known-good text/GeoJSON-like fixture plus a one-byte altered copy; expected hashes generated at fixture creation | EAT-007, 020, 030 |
| FX-GEO-007 | Abstract point, polygon and malformed/mislabeled geometry records; arbitrary local coordinates only | EAT-011, 022 |
| FX-GEO-008 | Fictional statistical, legal, electoral and local systems with overlapping names but intentionally different semantics | EAT-012, 018, 028, 029 |
| FX-GEO-009 | Fictional source response set: verified-format sample, unsigned text, impersonated sender metadata, oral-claim transcript explicitly marked unverified | EAT-013 |
| FX-GEO-010 | Synthetic unavailable URL descriptor and captured failure metadata; no real URL is contacted | EAT-024 |
| FX-RGT-001 | Rights matrix with explicit per-action allow/deny/unknown values, expiry and withdrawal events | EAT-008, 009, 027 |
| FX-RGT-002 | Public-link-only, unknown licence, restricted and scoped-permission classifications | EAT-009, 015, 027, 030 |
| FX-SEC-001 | Inert traversal-path names, nested archive metadata, unsupported extension, mismatched declared type and decompression-ratio descriptors; no executable malware | EAT-014 |
| FX-SEC-002 | Synthetic classification canary strings and harmless files; no credentials or personal information | EAT-015, 027, 030 |
| FX-GOV-001 | Fictional role/authority matrix, quorum values only as test-policy inputs, self-approval and conflict scenarios | EAT-016, 021, 025, 029 |
| FX-TEN-001 | Two isolated synthetic tenants, users, records, storage namespaces, cache keys and queued-job descriptors | EAT-017, 025, 027–029 |
| FX-HIS-001 | Pinned historical observation/comparison, immutable event sequence and later synthetic edition | EAT-019, 021, 028, 030 |
| FX-OPS-001 | Synthetic backup manifest with file hashes, metadata counts, relationships, ACL expectations and a deliberately damaged copy | EAT-020, 028, 030 |
| FX-ID-001 | Duplicate draft identifiers, concurrent allocation request descriptors, cancelled request and retry sequence | EAT-023, 030 |
| FX-META-001 | Contradictory metadata variants for CRS, edition, geometry type, feature count, date range, publisher and rights | EAT-022, 026 |
| FX-STATE-001 | Lifecycle-state fixtures and unresolved quarantine triggers; no production state copied | EAT-001, 005, 007, 008, 011, 014, 022, 024, 026 |

### 3.1 Fixture integrity manifest

For each generated fixture, create a manifest containing:
- recipe ID and fixture instance ID;
- label `SYNTHETIC — NOT REAL — TEST ONLY`;
- generator script/version and deterministic seed (if used);
- file name, byte size, media type, SHA-256 digest;
- declared metadata and expected parsed metadata;
- classification and permitted test use;
- creation timestamp and disposable environment ID;
- cleanup/expiry instruction.

Generate hashes from the actual fixture bytes at creation time; do not copy placeholder hashes into test evidence. Never store secret values in fixtures, logs or manifests.

## 4. Test-to-fixture execution map

Every acceptance case is listed explicitly below; ranges are not used as a substitute for individual traceability.

| Test case | Required fixture families | Key evidence focus |
|---|---|---|
| EAT-GEO-001 | FX-GEO-001, FX-STATE-001 | conflicting instruments and safe quarantine |
| EAT-GEO-002 | FX-GEO-001, FX-HIS-001 | correction/withdrawal and historical preservation |
| EAT-GEO-003 | FX-GEO-002 | exact system/edition identity |
| EAT-GEO-004 | FX-GEO-003 | rename, split/merge cardinality and unknown continuity |
| EAT-GEO-005 | FX-GEO-005, FX-STATE-001 | same edition label with different bytes |
| EAT-GEO-006 | FX-GEO-004 | identical bytes but distinct provenance and rights |
| EAT-GEO-007 | FX-GEO-006, FX-OPS-001 | corruption, quarantine and verified recovery |
| EAT-GEO-008 | FX-RGT-001, FX-RGT-002 | action-specific expiry/withdrawal and derivative closure |
| EAT-GEO-009 | FX-RGT-001, FX-RGT-002 | public availability versus permitted reuse |
| EAT-GEO-010 | FX-GOV-001 | identity and mandate scope |
| EAT-GEO-011 | FX-GEO-007, FX-META-001 | geometry type and semantic compatibility |
| EAT-GEO-012 | FX-GEO-008 | statistical/legal/electoral system separation |
| EAT-GEO-013 | FX-GEO-009 | authenticity and independent-channel verification |
| EAT-GEO-014 | FX-SEC-001 | safe parser boundary and hostile-file rejection |
| EAT-GEO-015 | FX-SEC-002 | restricted-material prevention and incident drill |
| EAT-GEO-016 | FX-GOV-001 | separation, quorum, recusal and attributable decisions |
| EAT-GEO-017 | FX-TEN-001 | tenant isolation across every enabled access path |
| EAT-GEO-018 | FX-GEO-003, FX-GEO-008 | approved crosswalk and transformation rules |
| EAT-GEO-019 | FX-HIS-001, FX-GEO-002 | historical pinning and deterministic replay |
| EAT-GEO-020 | FX-OPS-001, FX-GEO-006 | restore integrity and access preservation |
| EAT-GEO-021 | FX-GOV-001, FX-HIS-001 | append-only history and tamper detection |
| EAT-GEO-022 | FX-META-001, FX-GEO-007 | metadata/content reconciliation |
| EAT-GEO-023 | FX-ID-001 | atomic uniqueness and allocation lifecycle |
| EAT-GEO-024 | FX-GEO-010, FX-RGT-002 | unavailable source and lawful retained evidence |
| EAT-GEO-025 | FX-TEN-001, FX-GOV-001, FX-STATE-001 | direct-write and privileged-path bypass denial |
| EAT-XC-026 | FX-STATE-001 plus relevant GEO/RGT/SEC/META fixtures | quarantine triggers and release gates |
| EAT-XC-027 | FX-RGT-001, FX-RGT-002, FX-SEC-002, FX-TEN-001 | rights/classification consistency across surfaces |
| EAT-XC-028 | FX-GEO-002, FX-GEO-003, FX-GEO-008, FX-HIS-001, FX-OPS-001 | exact-version references and restored lineage |
| EAT-XC-029 | FX-TEN-001, FX-GOV-001, FX-GEO-008 | shared versus VDC-local decision separation |
| EAT-XC-030 | FX-GEO-006, FX-SEC-002, FX-HIS-001, FX-ID-001, FX-OPS-001 | retention, legal hold, disposal and audit continuity |

## 5. Execution environment and sequence

### 5.1 Environment gate

Before any test run, the authorising governance body and technical/security owners must approve and record:
- disposable environment identifier and isolation boundary;
- exact repository commit, application build, schema revision, configuration and dependency/tool versions;
- authentication and role fixture setup;
- network egress policy and permitted test endpoints;
- resource ceilings and safe parser/scanner settings;
- reset/rebuild and cleanup procedure;
- controlled evidence repository, access list, retention and disposal;
- test operator, independent reviewer and defect triage owner.

If these are not available, status remains **BLOCKED — ENVIRONMENT NOT APPROVED**. Do not substitute mocks for tests whose acceptance criteria require actual API, database, storage or job execution.

### 5.2 Recommended execution waves

1. **Wave A — Fixture and integrity foundations:** EAT-005, 006, 007, 022, 023. Verify deterministic fixture creation, hashing, metadata and identifier handling first.
2. **Wave B — Authority, provenance and rights:** EAT-001, 002, 009, 010, 013, 016. Requires adopted mandate, source verification, rights and governance rules.
3. **Wave C — Geography semantics and comparisons:** EAT-003, 004, 011, 012, 018, 019. Requires exact-version and comparison contracts.
4. **Wave D — Security and tenant boundaries:** EAT-014, 015, 017, 025, EAT-XC-027, EAT-XC-029. Requires isolated security test environment and approved access matrix.
5. **Wave E — Operations, lifecycle and audit:** EAT-008, 020, 021, 024, EAT-XC-026, EAT-XC-028, EAT-XC-030. Requires approved retention, backup and incident procedures.
6. **Wave F — Independent suite review:** reconcile all 30 outcomes, defects, evidence, retests and residual risks. No automatic promotion to implementation or migration readiness.

Order may be adjusted only with a recorded dependency rationale; no case may be skipped because another case passed.

## 6. Execution evidence record

Create one evidence record per test execution with these required fields:

| Field | Requirement |
|---|---|
| Test ID and title | Exact EAT identifier and specification title |
| Execution ID | Unique run identifier; never reuse |
| Status | NOT EXECUTED / BLOCKED / PASS / FAIL / INCONCLUSIVE / NOT APPLICABLE |
| Environment | Disposable environment ID and isolation evidence |
| Software identity | Commit, build, schema, config and tool versions |
| Fixture manifest | Fixture IDs, hashes and generator version |
| Operator/reviewer | Named authorised test operator and independent reviewer |
| Start/end | Timestamp with timezone |
| Steps | Actual steps performed; deviations explained |
| Expected/actual | Every assertion individually marked |
| Evidence pointers | Controlled evidence references, not public links to restricted material |
| Defects | Issue IDs, severity, owner function and remediation reference |
| Cleanup | Confirmation that synthetic data, users, storage and jobs were removed/reset |
| Review | Independent reviewer outcome and date |

### 6.1 Evidence naming convention

Use a unique, non-sensitive convention such as:

`EVID-<TEST-ID>-<RUN-ID>-<ARTIFACT-NNN>`

Example only: `EVID-EAT-GEO-017-RUN-0001-ARTIFACT-001`.

This is an evidence-reference pattern, not an allocated archive identifier. Do not include tenant names, personal details, secrets or restricted content in filenames.

### 6.2 Required evidence types

- Fixture manifest and checksums.
- Environment/configuration snapshot (secrets redacted).
- Exact request/response or UI evidence for each access path.
- Database/catalogue assertions where the test contract requires actual database behaviour.
- Storage, cache, export, realtime and job evidence where applicable.
- State-transition and audit/event records.
- Negative assertion results and blocked-operation evidence.
- Cleanup/reset confirmation.
- Independent review and defect disposition.

Screenshots alone are insufficient for security, tenant-isolation, audit-integrity or database assertions. Preserve machine-readable logs and repeatable commands where permitted.

## 7. Defect, retest and waiver controls

- Every failed or inconclusive assertion receives a unique defect record linked to the test ID, evidence and exact build/configuration.
- Severity is assigned under an approved severity policy; do not invent a severity threshold during execution.
- A fix must identify changed code/configuration and affected tests; rerun the failed case plus relevant regression cases.
- A retest receives a new execution ID and retains the original failed evidence. Never overwrite a failed run with a later pass.
- Waivers require documented risk, scope, expiry, compensating controls and independent approval under adopted governance. A waiver does not convert a failed test into a pass.
- Critical unresolved failures block operational use. High-severity failures require approved remediation before operational use, consistent with the acceptance specification.
- Any suspected exposure, tenant leak, unauthorised source use or integrity failure stops the relevant wave and triggers the approved incident process.

## 8. Exit criteria and reporting

A future suite report must state:
- number of cases specified, executed, passed, failed, blocked and inconclusive;
- coverage by each GEO-ADV scenario and cross-cutting control;
- exact build/schema/config/environment tested;
- defect counts and unresolved severity;
- evidence completeness and independent-review status;
- cleanup and retention confirmation;
- residual risks and explicit limitations.

A suite is not complete merely because all tests were attempted. Each case needs a reviewed final status and retained evidence. A successful suite does not by itself approve geography sources, licences, crosswalks, governance policy, schema migration or production deployment.

## 9. Current readiness and non-actions

- Fixture catalogue: **DEFINED AS RECIPES ONLY**; no fixture files generated.
- Environment: **NOT APPROVED / NOT IDENTIFIED**.
- Toolchain/build/schema/config: **TBD**.
- Named owners and independent reviewers: **TBD**.
- Controlled evidence repository: **TBD**.
- Acceptance cases: **30 SPECIFIED / 0 EXECUTED**.
- Governance dependencies: **OPEN**.
- 17-table target inventory: **UNCHANGED**.
- Migration readiness: **NOT READY**.
- No SQL/database/RLS/RPC/grants/permissions/hosted Supabase changes, no archive provisioning, no source ingestion, no institutional contact, no production change and no merge.

**Conclusion: FIXTURE RECIPES AND EVIDENCE PLAN DOCUMENTED — EXECUTION NOT AUTHORISED — 0 TESTS EXECUTED — MIGRATION NOT READY.**

## 10. Change log

- 5 December 2026: defined fictional fixture namespace, 21 fixture recipes, test-to-fixture mapping for all 30 cases, execution prerequisites and waves, evidence record schema, naming convention, defect/retest controls and suite exit/reporting criteria. No fixtures were generated and no tests were run.

## 9. Readiness and governance gate cross-reference

Before generating any fixture or starting any test, use `docs/research-external-statistics-geography-evidence-archive-test-execution-readiness-and-governance-gate-register.md`. It defines the 21 readiness gates, maps every acceptance case to declared dependencies, and separates governance blockers from technical/environment, fixture, evidence, ownership, recovery and execution-authorisation prerequisites. Current state remains 30 cases specified, 0 executed, 0 runtime-ready, and 21 fixture recipes only; no fixture files have been generated. Execution is not authorised.
