# External Statistics — Migration Preflight Review

**Status:** Draft technical preflight; not a migration and not deployment approval  
**Branch:** `feature/research-community-intelligence-foundation`  
**Scope:** Reconcile the existing external-statistics SQL drafts against the proposed hybrid shared-catalogue target  
**Safety boundary:** No hosted Supabase changes, no live data changes, no migration execution, no role/permission assignment, no deployment, no PR merge.

## 1. Executive finding

The current external-statistics implementation and the proposed hybrid catalogue are different maturity levels.

The existing SQL drafts define three VDC-tenant tables:
- `research_external_sources`
- `research_external_observations`
- `research_external_statistics_events`

The lifecycle and comparison drafts extend those tables and add ten lifecycle functions and two comparison functions (plus one event immutability trigger function), but do not create the proposed shared reference catalogue or persistent comparison-history tables.

The proposed target blueprint inventories **17 tables**: 12 shared catalogue tables and five VDC-owned tables (the three existing tenant tables plus two comparison-history tables). Only the three existing tenant tables are currently present in the reviewed external-statistics SQL drafts. The other 14 target tables are proposed, not implemented.

Therefore:
- Existing CI success supports the existing tested drafts and fixtures only.
- It does not establish that the 14 missing target tables (12 shared catalogue tables and two comparison-history tables), new foreign keys, snapshot semantics, catalogue governance, or v2 RPCs are implemented.
- The migration is not ready for executable SQL authoring or hosted deployment.
- The current pairwise comparison function remains a conservative eligibility gate, not statistical harmonisation or persisted research approval.

## 2. Source files inspected

The review inspected the current branch versions of:
- `docs/sql-drafts/research-external-statistics-register-draft.sql`
- `docs/sql-drafts/research-external-statistics-lifecycle-rpc-draft.sql`
- `docs/sql-drafts/research-external-statistics-comparison-rpc-draft.sql`
- `docs/research-external-statistics-additive-migration-blueprint.md`
- `docs/research-external-statistics-field-mapping.md`
- `docs/research-hybrid-catalogue-rls-security-review.md`
- `docs/research-external-statistics-governance-decision-register.md`

This is a source-level design reconciliation. It is not a database introspection of either hosted Supabase project.

## 3. Existing SQL inventory

### 3.1 Existing tables

| Existing table | Current ownership | Current purpose | Preflight result |
|---|---|---|---|
| `research_external_sources` | VDC tenant | VDC source register, local source metadata and status | Retain; add exact shared-release linkage only after governance and verified matching |
| `research_external_observations` | VDC tenant | Source-reported observation values, metadata, workflow and revision lineage | Retain; add versioned canonical references as nullable transitional fields |
| `research_external_statistics_events` | VDC tenant | Append-only source/observation lifecycle history | Retain; extend only through reviewed additive constraints and tested event paths |

### 3.2 Existing functions

| Draft | Function | Current role |
|---|---|---|
| Register | `research_external_reject_event_mutation` | Rejects event update/delete |
| Lifecycle | `research_external_register_source` | Creates a tenant source |
| Lifecycle | `research_external_transition_source` | Changes source lifecycle state |
| Lifecycle | `research_external_submit_observation` | Creates/submits an observation |
| Lifecycle | `research_external_begin_review` | Starts review |
| Lifecycle | `research_external_return_observation` | Returns observation with reason |
| Lifecycle | `research_external_complete_review` | Completes review |
| Lifecycle | `research_external_approve_observation` | Approves observation |
| Lifecycle | `research_external_reject_observation` | Rejects observation with reason |
| Lifecycle | `research_external_archive_observation` | Archives observation |
| Lifecycle | `research_external_update_source_metadata` | Updates tenant source metadata |
| Comparison | `research_external_set_comparison_metadata` | Sets comparison metadata before review lock |
| Comparison | `research_external_check_pairwise_comparability` | Returns strict pairwise eligibility result |

The lifecycle draft adds the source-target event relationship and the `pending_approval` observation state. The comparison draft adds `canonical_unit_code`, `unit_scale`, `reference_period_type`, `target_population` and `methodology_code` to observations. These are physical extensions in the combined draft sequence, not fields in the original register table alone.

## 4. Target-table reconciliation

### 4.1 Shared catalogue — proposed, not present in current SQL drafts

| Proposed table | Purpose | Required design gate |
|---|---|---|
| `research_catalogue_publishers` | Stable publisher identity | Catalogue owner, curator authority, verification and withdrawal process |
| `research_catalogue_publication_releases` | Immutable publication/release citation snapshots | Licence evidence, release approval, correction/version policy |
| `research_catalogue_indicators` | Stable canonical indicator identity | Indicator governance and accountable domain review |
| `research_catalogue_indicator_versions` | Immutable definition versions | Numerator/denominator semantics and version-compatibility rules |
| `research_catalogue_units` | Stable unit identity | Unit vocabulary owner |
| `research_catalogue_unit_versions` | Versioned unit meaning and optional conversion definitions | Conversion policy and precision/rounding tests; no conversion in initial comparison gate |
| `research_catalogue_geography_systems` | Geography authorities/code systems | Approved authoritative systems by country and use case |
| `research_catalogue_geography_versions` | Versioned geography entities | Code validity, hierarchy and crosswalk governance |
| `research_catalogue_populations` | Stable population identity | Population concept governance |
| `research_catalogue_population_versions` | Versioned population definitions | Age/residency/eligibility semantics and schema validation |
| `research_catalogue_methodologies` | Stable methodology identity | Methodology taxonomy owner |
| `research_catalogue_methodology_versions` | Versioned sampling/weighting/estimation definitions | Estimate-type requirements and approval |

**Preflight status:** 12/12 proposed shared catalogue tables are absent from the three reviewed current SQL drafts. They remain blueprint-level design only.

### 4.2 VDC tenant tables

| Target table | Current state | Required additive work |
|---|---|---|
| `research_external_sources` | Exists | Exact publication-release link, local access result, local review notes and immutable release snapshot |
| `research_external_observations` | Exists | Exact release and optional canonical indicator/unit/population/methodology/geography references; preserve source-reported facts |
| `research_external_statistics_events` | Exists | Preserve append-only event history; extend event vocabulary only with atomic transition tests |
| `research_external_comparisons` | Not present in reviewed drafts | Persist comparison rule version, actor, timestamp, issue-code snapshot and selected observation revisions |
| `research_external_comparison_items` | Not present in reviewed drafts | Immutable membership linking each comparison to exact observation revisions |

The blueprint's target inventory includes 17 tables in total: 12 shared catalogue tables and five VDC-owned tables. Of these, the three existing tenant tables are present in the reviewed drafts; the remaining 14 target tables are not created by those drafts.

## 5. Critical field and integrity gaps

| Gap | Existing condition | Required before migration readiness |
|---|---|---|
| Publisher/release identity | Source publisher/title/URL are tenant-local text fields | Verified shared publisher and immutable exact release reference; retain extraction-time snapshot |
| Indicator identity | Source indicator code/definition are reported fields | Optional exact canonical indicator version; never auto-map from label similarity |
| Numerator/denominator | Numeric observation value does not fully describe its basis | Versioned definitions or preserved snapshots where applicable; applicability rules by indicator/estimate type |
| Unit | Comparison currently requires exact canonical unit code and scale | Exact versioned unit reference; no automatic conversion in initial cutover |
| Geography | Geography code has no issuing-system/version link | Exact geography system and version; no cross-authority code equivalence assumption |
| Population | Comparison uses free-text target population | Versioned population reference or explicitly unmapped status |
| Methodology | Comparison uses a text code and notes | Versioned methodology reference; no assumption that same code means same design without governance |
| Estimate quality | Estimate type and uncertainty/precision are not comprehensively represented | Applicability matrix for standard error, confidence interval, margin of error, weighting, sample design and suppression |
| Source provenance | Tenant source metadata can be updated | Immutable release snapshot and auditable source correction path |
| Comparison history | Pairwise function returns an eligibility result | Persisted comparison decision with rule-set version and exact input revisions |
| Shared/tenant state | Source status is VDC curation status | Separate shared publication status from VDC local access/review state |
| Tenant integrity | Existing tenant tables use VDC-scoped relationships | Composite tenant FKs and negative cross-VDC tests for every new tenant relation |

Unknown values must remain unknown. Null canonical references must mean unmapped or not applicable according to an explicit field contract, not an inferred match.

## 6. Additive migration dependency sequence

This is a future sequencing proposal, not permission to execute:

1. **Governance gate:** Resolve relevant GOV decision-register items for catalogue ownership, curator authority, read access, rights, indicator/geography standards, permissions, comparison approval, correction and retention.
2. **Schema contract freeze:** Approve exact table/field names, types, nullability, constraints, deletion rules, version immutability and actor provenance.
3. **Shared catalogue foundation:** Add stable publisher, publication-release, indicator, unit, geography, population and methodology identities/versions. Keep client writes disabled until the approved curator workflow and authority exist.
4. **Tenant extension:** Add nullable references and immutable provenance snapshots to existing source and observation tables. Preserve every legacy field.
5. **Unmatched-data classification:** Classify each legacy source/observation as verified-linked, intentionally-unlinked, or manual-review-required. Never infer missing identifiers.
6. **Comparison persistence:** Add comparison and comparison-item tables only after comparison decision authority, rule-version semantics and immutable input revision rules are approved.
7. **RPC v2:** Add narrowly scoped RPCs with authenticated actor derivation, VDC permission checks, independent review/approval, row locks, revision checks and atomic events.
8. **RLS/grants:** Apply explicit shared/tenant access boundaries. No VDC capability grants shared catalogue write access.
9. **Local Supabase integration:** Test with real local Auth JWTs and PostgREST, two VDCs and adversarial roles; test views, RPCs, Realtime, exports and any Storage path.
10. **Reconciliation and restore rehearsal:** Verify counts, references, snapshots, unmatched rows, backups and restore.
11. **Independent review and explicit approval:** Only after all previous gates may a separately authorised deployment plan be considered.

## 7. Required test additions before a migration can be called ready

### Catalogue and versioning
- Unapproved publisher/release/indicator/unit/geography/population/methodology versions are not exposed as approved catalogue data.
- Published/approved versions cannot be edited or deleted by ordinary roles or direct API calls.
- Corrections create a new version and preserve old observation provenance.
- Duplicate stable codes and duplicate version numbers are rejected.
- Validity date ranges and parent/version relationships are enforced.

### Tenant isolation and authorisation
- VDC A cannot read, link, compare, mutate or enumerate VDC B source reviews, observations, comparisons, comparison items or events.
- Composite foreign keys reject cross-VDC links even if a caller bypasses the intended UI.
- A VDC manager cannot write shared catalogue tables.
- Anonymous access is denied unless a separate approved public-access policy is explicitly designed.
- Forged actor IDs are ignored/rejected; actor comes from Auth.
- Inactive account, pending membership, inactive role and expired assignment are denied through actual local Auth/PostgREST integration.

### Workflow, provenance and comparison
- Source correction/withdrawal never silently rewrites a VDC's historical observation or review.
- Event append is atomic with every state transition and direct event mutation fails.
- Comparison record pins exact observation IDs and revision numbers plus rule-set version.
- Any missing or incompatible required definition blocks comparison with stable issue codes.
- No unit conversion, geography roll-up/down, period alignment or denominator substitution occurs without a separately approved and tested contract.
- A comparison eligibility result cannot be mistaken for a formal research finding or VDC approval.

### Privacy, disclosure and operations
- Private quality notes are visible only to explicitly authorised roles.
- Export, view, RPC, Realtime and Storage paths enforce the same boundaries.
- Retention, correction, withdrawal and backup/restore behaviour are tested against approved policy.
- Representative query plans and tenant-sized fixtures are checked.
- Restore rehearsal and post-migration reconciliation are recorded.

## 8. Stop conditions

Do not author or run an executable migration while any of these remains unresolved:
- Catalogue owner/curator authority is not approved.
- Required licences/attribution rules are unknown.
- Geography and indicator version authorities are not selected.
- Permission boundaries and comparison decision authority are not approved.
- Existing source rows cannot be reconciled without guessing.
- New shared or tenant RLS policies have not passed local Auth/PostgREST tests.
- No verified backup/restore rehearsal exists.
- Independent review and explicit deployment approval are absent.

A passing CI suite for current drafts does not waive any stop condition.

## 9. Current result and next work

**Preflight result: NOT READY FOR MIGRATION.** This is an expected design-stage result, not a failure of the existing tested implementation.

The next safe task is to complete governance and technical reconciliation against `docs/research-external-statistics-integrated-catalogue-schema-reconciliation.md`, then produce a frozen field/relationship dictionary and independently reviewed test plan. Do not begin executable SQL or place files in `supabase/migrations/` while any stop condition remains unresolved.

## 10. Change log

- Initial review: reconciled three existing SQL drafts against the hybrid catalogue blueprint and governance decision register.
- Confirmed current draft inventory: three tenant tables and ten lifecycle functions and two comparison functions, plus the event immutability trigger.
- Identified 12 proposed shared catalogue tables and two proposed comparison-history tables not yet created by the reviewed drafts (14 proposed tables absent from the reviewed drafts in total).
- No schema, permission, role, policy, database, deployment or governance state was changed.


## 11. Re-preflight after integrated catalogue reconciliation

**Rechecked:** 5 December 2026  
**Reconciliation document:** `docs/research-external-statistics-integrated-catalogue-schema-reconciliation.md`

The integrated reconciliation preserves the original target inventory and proposes a consistent `id uuid` primary-key convention, descriptive foreign-key names, composite exact-version parent integrity, tenant composite relationships, and separate source-reported, extraction-snapshot, canonical-reference and VDC-private decision layers.

### 11.1 Inventory result

| Item | Reconciled result |
|---|---:|
| Shared catalogue target tables | 12 |
| VDC tenant target tables | 5 |
| Total target tables | 17 |
| Existing tenant tables in reviewed SQL drafts | 3 |
| Proposed target tables absent from reviewed SQL drafts | 14 |
| Target inventory changes | 0 |

No shared catalogue table, comparison-history table or shared-catalogue audit mechanism is claimed to exist in the reviewed SQL drafts. The audit mechanism remains a separately specified blocker and is not silently added to the 17-table inventory.

### 11.2 Reconciliation improvements

- Primary-key naming is consolidated as a proposal: `id` on each table, with descriptive FK columns.
- Stable identity/version relationships now have a common composite-key pattern in the design proposal.
- Publication family lineage, unit dimension-safe base references, geography same-edition parent references, and tenant-scoped source/observation/comparison relationships are explicitly identified.
- Observation provenance is separated into source-reported facts, extraction-time release snapshots, optional canonical version references and VDC-private decisions.
- Comparison inputs are required to pin exact observation revisions, canonical version IDs and rule-set version.
- Estimate type, methodology type and indicator calculation method are kept semantically distinct.
- The geography system-family versus edition question remains unresolved and blocks implementation of its exact relationship.
- Shared-catalogue audit storage, effective-date semantics, lifecycle transitions, full comparison snapshot layout and RLS/RPC contracts remain incomplete.

### 11.3 Updated stop conditions

In addition to the original stop conditions, do not author executable migration SQL until:
- the proposed primary-key and FK map is approved and checked against every existing SQL draft and application caller;
- GOV-05 resolves geography system-family/edition semantics;
- every version domain has approved composite FK and deletion behaviour;
- lifecycle and effective-date/null/overlap rules are specified per entity type;
- shared-catalogue audit storage, trusted actor provenance, access, retention and backup are approved;
- observation provenance and comparison input snapshot schemas are frozen;
- GOV-07 defines estimate-type metadata applicability;
- all shared/tenant RLS, grants, RPC signatures and bypass-path tests are independently reviewed;
- disposable PostgreSQL and local Supabase Auth/PostgREST adversarial tests pass for the actual proposed schema;
- backup/restore rehearsal and explicit deployment approval are documented.

### 11.4 Re-preflight decision

**Preflight result remains: NOT READY FOR MIGRATION.**

The integrated reconciliation is a documentation proposal, not a schema freeze. No SQL was authored or executed, no database or permission state was changed, no data was backfilled, and no deployment was performed. Existing CI results for current drafts do not validate the proposed 17-table target schema.



## 12. Geography system identity versus edition decision proposal

A separate proposal now compares three models for GOV-05: exact-edition rows within the existing two-table design (Option A), stable family plus explicit edition (Option B, recommended engineering model but not approved), and edition metadata embedded in entity rows (Option C, not recommended).

See `docs/research-external-statistics-geography-system-identity-edition-decision-proposal.md`. No option has been approved. The target inventory remains 17 tables pending a formal decision. Option B would increase the proposed target to 18 tables (13 shared, 5 tenant-owned) and requires coordinated revisions to all geography references and the migration preflight.

GOV-05 remains open; no SQL or implementation work is authorised by this proposal. Migration readiness remains NOT READY.


## Additional GOV-05 response-evaluation control

A draft geography source response evaluation and approval procedure is now available at:
`docs/research-external-statistics-geography-source-response-evaluation-and-approval-procedure.md`.

It is a governance proposal only. It does not alter the migration inventory or readiness decision. Before any source ingestion or schema implementation, the authorised governance body must adopt the procedure, define approval authority and resolve the applicable ownership, licensing, exact-edition and audit controls. **Migration readiness remains NOT READY.**

## Additional GOV-05 evidence archive control

The draft geography evidence archive and review register design is documented at:
`docs/research-external-statistics-geography-evidence-archive-and-review-register.md`.

It adds no database objects and does not change the 17-table target inventory. No archive service has been provisioned and no source files have been ingested. Governance, licence, security, retention and source-approval controls remain unresolved. **Migration readiness remains NOT READY.**


## Additional GOV-05 adversarial archive review

The documentation-only review `docs/research-external-statistics-geography-evidence-archive-adversarial-review.md` records 25 proposed, **NOT EXECUTED** scenarios. It identifies critical/high gaps in legal-conflict escalation, licence-change response, hostile GIS intake, restricted-data exposure response, approval/quorum governance, tenant/shared-catalogue isolation, crosswalk enforcement, historical reproducibility, backup/restore and approval-bypass resistance.

These findings add acceptance work; they do not add or remove database objects. The 17-table target inventory is unchanged. No SQL was executed, no archive was provisioned, no source files were ingested, and no RLS/RPC/grant/permission or hosted Supabase change occurred. Migration readiness remains **NOT READY**.


## Additional GOV-05 critical-control remediation specification

The proposed control response is documented in `docs/research-external-statistics-geography-evidence-archive-critical-control-remediation-specification.md`. It adds no database objects. It defines future acceptance requirements for quarantine, licensing, hostile GIS intake, restricted-data incidents, approval governance, tenant isolation, geography-join binding, historical reproducibility and backup/restore.

These controls are not implemented or tested. The 17-table target inventory is unchanged. No SQL was executed and no database, RLS, RPC, grant, permission, hosted Supabase or production setting was changed. Migration readiness remains **NOT READY**.


## Additional GOV-05 control-to-test traceability review

The matrix `docs/research-external-statistics-geography-evidence-archive-control-to-test-traceability-matrix.md` maps the 25 archive adversarial scenarios to proposed controls, tests and governance dependencies. It identifies 10 scenarios with no dedicated test in the current proposed suite, plus partial test mappings requiring expansion. All tests remain NOT EXECUTED. This adds acceptance work only; the 17-table target inventory is unchanged and migration readiness remains **NOT READY**.


## Expanded geography archive acceptance specification — 5 December 2026

The expanded test plan is documented at `docs/research-external-statistics-geography-evidence-archive-expanded-acceptance-test-specification.md`. It specifies 25 dedicated GEO-ADV scenario cases and five cross-cutting cases (30 total), covering all 25 adversarial scenarios. The ten former dedicated-test gaps now have explicit case definitions.

This is a specification-only improvement. **30/30 cases remain NOT EXECUTED**; no test environment or build/schema/config version has been designated, and governance/ownership prerequisites remain open. The 17-table target inventory is unchanged. No SQL, database, RLS, RPC, grants, permissions, hosted Supabase or production state was changed. Migration readiness remains **NOT READY**.


## Synthetic fixture and execution evidence plan — 5 December 2026

The follow-on plan is documented in `docs/research-external-statistics-geography-evidence-archive-synthetic-fixture-and-execution-evidence-plan.md`. It specifies 21 synthetic fixture recipes and maps them to all 30 acceptance cases, with execution gates, evidence capture, defect/retest handling and reporting. This remains documentation only: no fixture files have been generated, no test has run, and the environment/toolchain/owners/evidence location are not approved. The 17-table inventory is unchanged; migration remains **NOT READY**. No SQL, database, RLS, RPC, grants, permissions, hosted Supabase or production state was changed.

## Additional geography evidence archive execution-readiness gate

The readiness assessment is documented in `docs/research-external-statistics-geography-evidence-archive-test-execution-readiness-and-governance-gate-register.md`. It maps all 30 acceptance cases to their declared governance dependencies and separates governance blockers from environment/build/toolchain, identity, fixture, evidence, operator/reviewer, recovery and execution-authorisation gates. **0 cases are runtime-ready; 30/30 remain NOT EXECUTED.** No fixtures were generated and no runtime tests were run. This adds no database objects and does not change the 17-table target inventory. No SQL, database, RLS, RPC, grants, permissions, hosted Supabase or production state was changed. Migration readiness remains **NOT READY**.

## Additional governance decision closure plan

The GOV-01–GOV-12 decision closure plan is documented at `docs/research-external-statistics-governance-decision-closure-plan.md`. It distinguishes platform-wide and VDC-specific authority, specifies per-decision evidence and closure criteria, and preserves the rule that governance approval is separate from technical implementation and deployment approval. It does not change the 17-table inventory or migration status. Migration remains **NOT READY**.


## 12. Branch-verified audit infrastructure and provenance recheck (5 December 2026)

A direct static inspection was completed against the current PR #14 head for:
- `docs/sql-drafts/research-external-statistics-register-draft.sql`;
- `docs/sql-drafts/research-external-statistics-lifecycle-rpc-draft.sql`;
- `docs/sql-drafts/research-external-statistics-comparison-rpc-draft.sql`;
- `docs/sql-drafts/research-study-management-rpc-draft.sql`;
- the integrated catalogue reconciliation and governance decision register.

Findings:

1. The external-statistics draft contains a tenant-owned `research_external_statistics_events` ledger for VDC source/observation workflow. It is append-only by trigger and has VDC-scoped source/observation targets.
2. The separate `research_study_events` ledger covers VDC study-management events. It is not a shared catalogue audit mechanism.
3. No shared publisher/release/indicator/unit/geography/population/methodology audit ledger or global curation RPC was found in the reviewed SQL drafts. This remains a distinct blocker. Do not count the tenant event table as shared audit and do not add a table to the 17-table inventory without an explicit architecture/governance decision.
4. `research_external_update_source_metadata` updates source metadata in place and records before/after values in the tenant event ledger. That provides an auditable mutation record but does not freeze the source row or pin the exact release and citation snapshot used by each observation.
5. The proposed `publication_release_id` and immutable `catalogue_release_snapshot` are present in the documentation model but absent from the reviewed external-statistics SQL drafts. Historical observation attribution is therefore not physically implemented in these drafts.
6. The future schema must preserve immutable observation-level release identity and extraction snapshot. Corrections, metadata changes and withdrawals must create new governed versions/events and must never silently rewrite historical observation citations or VDC approval decisions.

### Updated stop conditions

Do not proceed to executable SQL authoring or migration until:
- the platform-wide shared catalogue owner and curator authority are evidenced (GOV-01/02);
- a shared audit/event mechanism, trusted actor provenance, access, retention, legal hold and backup behaviour are approved;
- source metadata versioning and immutable observation-level release snapshot strategy is frozen;
- publisher/release correction and withdrawal semantics are approved (GOV-04/10/11);
- exact catalogue PK/FK conventions, geography edition model, lifecycle/date semantics and comparison snapshot contracts are reconciled;
- the complete schema dictionary, RLS/grants/RPC matrix and adversarial tests are independently reviewed;
- local Auth/PostgREST, migration/restore rehearsal and explicit implementation approval are complete.

This recheck did not execute SQL, run tests, alter a database, create a permission, modify a role, change a hosted Supabase project, deploy, or merge PR #14.

**Preflight remains NOT READY FOR MIGRATION.**


## 13. Consolidated final migration-readiness checklist (5 December 2026)

This is the single operational checklist for deciding whether the proposed shared catalogue and tenant external-statistics extensions may advance to executable migration design. It consolidates the preflight, cross-contract review, governance register, relationship reconciliation, hybrid RLS review and geography evidence execution gates. It does not supersede the detailed source contracts.

**Current decision: NOT READY — DO NOT AUTHOR OR APPLY MIGRATION SQL.**  
A gate is closed only when its required evidence exists, the competent authority has approved it where required, and an independent reviewer has verified it. A draft, recommendation, passing test of a different scope, or verbal preference does not close a gate.

### A. Governance authority and policy gates

| Gate | Required closure evidence | Current status |
|---|---|---|
| A-01 Shared catalogue accountability (GOV-01) | Adopted charter naming the accountable platform-wide authority, mandate, membership, quorum, conflicts, appeals and continuity | OPEN — authority not evidenced |
| A-02 Catalogue stewardship (GOV-02) | Approved proposer/verifier/reviewer/approver/publisher/correction/withdrawal matrix and transition authority | OPEN — no global write authority |
| A-03 Catalogue read policy (GOV-03) | Approved state-to-audience matrix, privacy review and anonymous/authenticated access decision | OPEN — retain authenticated-only; no new grants |
| A-04 Rights and reuse (GOV-04) | Action-specific rights matrix and evidence for acquire/store/transform/display/analyse/export/redistribute; attribution and withdrawal rules | OPEN — do not assume redistribution rights |
| A-05 Geography authority and edition (GOV-05) | Competent authority, exact system/edition, country/use scope, code/hierarchy/effective-date rules, correction history and signed decision record | OPEN — no authority or edition approved |
| A-06 Canonical indicator policy (GOV-06) | Approved identity/version criteria, mapping evidence, independent verification and explicit no-match outcome | OPEN — no automatic mapping |
| A-07 Estimate metadata (GOV-07) | Versioned estimate-type applicability matrix for denominator, sampling, weighting, uncertainty, suppression, precision and missingness | OPEN — unknown values remain unknown |
| A-08 VDC access policy (GOV-08) | Torro Bah capability matrix for private notes, drafts, observations, comparisons, exports and audit history; approved role mapping | OPEN — no role/permission changes |
| A-09 Comparison use (GOV-09) | Separation between technical eligibility, independent review, persistence and formal VDC approval/use | OPEN — comparison remains screening only |
| A-10 Correction and withdrawal (GOV-10) | Immutable release/source correction, supersession, withdrawal, historical citation and downstream impact policy | OPEN — no destructive overwrite |
| A-11 Shared/tenant lifecycle boundary (GOV-11) | Independent state machines, notification and VDC re-review contract; no automatic transfer of approval | OPEN |
| A-12 Audit and retention (GOV-12) | Separate shared and tenant audit classes, retention schedule, legal hold, access, backup expiry and disposal rules | OPEN |

### B. Physical schema and cross-contract freeze gates

| Gate | Required closure evidence | Current status |
|---|---|---|
| B-01 Canonical inventory | One approved table inventory and ownership matrix; resolve whether GOV-05 selects the 17-table or 18-table geography model | OPEN — 17-table proposal only; Option B would make 18 |
| B-02 Primary-key convention (CR-01) | One PK/FK map for all shared identities and versions; reconcile publisher/release and indicator domain-specific keys with the proposed all-`id` convention | OPEN — recommendation is not approval |
| B-03 Exact-version FK integrity (CR-02/03) | Complete parent/version composite keys, all child target columns, family/edition discriminators and RESTRICT/NO ACTION rules | OPEN — relationship inventory is a proposal |
| B-04 Geography exact-edition model (CR-04/05) | Formal Option A/B/C decision; exact same-edition observation and hierarchy FKs; both-null-or-both-present mapping semantics | OPEN — depends on GOV-05 |
| B-05 Population and methodology integration (CR-06) | Frozen field types, parent/version references, applicability/missingness, estimate-type distinction and numerator/denominator compatibility | OPEN |
| B-06 Lifecycle state machines (CR-07/14/15) | Per-entity identity standing, version workflow, release state, transition evidence, historical-use and correction-lineage matrices | OPEN |
| B-07 Effective-date semantics (CR-08) | Per-domain interval inclusivity, null endpoints, overlap, retroactive correction and approval/effective-date rules | OPEN |
| B-08 Shared audit mechanism (CR-09/15) | Approved architecture for global catalogue events, trusted actor/service identity, append-only enforcement, transactional coupling, access, retention and recovery | OPEN — no shared ledger in reviewed drafts |
| B-09 Source and observation provenance (CR-10) | Frozen source metadata version/snapshot strategy; immutable observation-level release/citation snapshot; source facts kept separate from canonical links and private decisions | OPEN — proposed fields not implemented |
| B-10 Comparison persistence (CR-11) | Exact observation revision identity, exact catalogue version references, rule-set authority/version, two-item atomicity, decision snapshots and persistence permissions | OPEN — relationship design proposed; final revision/rule-set contract not frozen |
| B-11 Statistical and unit semantics (CR-12/13) | Estimate type separated from methodology; numerator/denominator and measure bridge; dimension-safe unit relationships | OPEN |
| B-12 Field mapping and schema dictionary (CR-16) | Reconciled dictionary of every column/type/nullability/PK/unique/FK/check/index/transition/owner/RLS/grant/RPC/test reference | OPEN |
| B-13 Delete and historical preservation | Independently reviewed RESTRICT/NO ACTION and immutability rules for source, release, observation revisions, comparisons and audit evidence | OPEN |

### C. Security, test and operational gates

| Gate | Required closure evidence | Current status |
|---|---|---|
| C-01 Shared/tenant RLS and grants | Complete object-by-object matrix for tables, views, materialized views, functions, sequences, Storage, Realtime and exports; independent review | PARTIAL — target principles documented; future objects not implemented |
| C-02 RPC contract | Complete function inventory, trusted actor derivation, permission checks, search_path, locking, error semantics and grant review | PARTIAL — current draft RPCs tested; future catalogue/comparison RPCs not implemented |
| C-03 New-schema test suite | Disposable PostgreSQL and real local Auth/JWT/PostgREST tests for every future table, FK, lifecycle, provenance, RLS and negative access path | NOT WRITTEN/NOT EXECUTED for proposed future objects |
| C-04 Geography archive acceptance | Approved environment and execution authority; execute the 30 mapped acceptance cases with evidence and independent review | 0/30 executed; all blocked |
| C-05 Build and environment identity | Frozen application commit, schema/config/dependency/tool versions and isolated disposable environment/reset proof | NOT APPROVED for the proposed archive test programme |
| C-06 Synthetic identities and fixtures | Approved least-privilege test identities, tenant A/B fixture manifest and reviewed fictional fixtures | Recipes/mappings exist; fixture files and identities not prepared |
| C-07 Evidence handling | Approved evidence repository, access, classification, redaction and retention | NOT APPROVED |
| C-08 Test accountability | Named operator, independent reviewer, defect owner and authorising authority | NOT ASSIGNED |
| C-09 Backup and restore | Recoverable backup plus successful isolated restore, integrity and access verification | NOT PREPARED for the proposed migration |
| C-10 Explicit implementation approval | Written approval of exact schema revision, scope, migration window, rollback and responsible operators | NOT AUTHORISED |

### D. Existing evidence — scope must not be overstated

1. The current external-statistics register, lifecycle and comparison drafts have been executed in disposable PostgreSQL and local Supabase test environments. The latest successful workflow checked for this review is run `47410428666`, on code commit `76998bb9d45e0b9dd8aa2ee64f714f5779d09937`: static security checks, PostgreSQL runtime checks and local Supabase Auth/RLS integration all completed successfully. The Auth/RLS job log reports 39 tests, 39 passed, 0 failed. This is evidence for that exact code commit and existing draft scope only.
2. This does not validate the proposed 12 shared catalogue tables, the two comparison-history tables, the future shared audit mechanism, the immutable release snapshot, or the full future schema/RLS/RPC matrix.
3. The geography archive acceptance specification maps 30 cases and 21 synthetic fixture recipes, but 0/30 cases have been executed. This is a separate programme and must not be conflated with the existing 39-test integration run.
4. The three external-statistics SQL drafts physically create 3 of the proposed 17 target tables (17.6% of that proposed inventory). The other 14 target tables are not implemented in those drafts. This is a table-inventory measure, not an overall project completion percentage.
5. The successful tests are synthetic and local. They do not authorise hosted Supabase access, real-data ingestion, permissions changes, migration, deployment or PR merge.

### E. Mandatory sequence after this checklist

1. Obtain and record the authorised GOV-01 platform governance decision and separate evidence of Torro Bah's authority for tenant-specific decisions.
2. Resolve the remaining GOV-02 through GOV-12 decisions in their dependency order; GOV-05 must determine the geography model before the table inventory is frozen.
3. Obtain technical-owner approval of the PK/FK map, lifecycle/date contracts, shared audit architecture, immutable source/observation provenance and comparison revision/rule-set contract.
4. Publish one reconciled schema dictionary and update the blueprint, field mapping, RLS review, RPC matrix and preflight together.
5. Write new disposable PostgreSQL and local Supabase Auth/RLS tests for the complete proposed schema; independently review the tests and negative cases.
6. Complete the approved test-environment, fixture, evidence, accountability and restore gates. Execute the 30 geography archive cases only under a separately authorised test plan.
7. Prepare a new migration proposal with backup/restore evidence, additive rollout, backfill validation, rollback/forward-recovery and monitoring.
8. Obtain explicit implementation approval before any database change. Hosted Supabase, deployment and PR merge each remain separate approval actions.

### F. Stop rule and current decision

If any required authority, key relationship, historical provenance, permission boundary, rights condition, test evidence or recovery control is unknown, record it as OPEN/UNKNOWN and stop at that gate. Do not replace missing evidence with a default, guessed mapping, permissive grant, invented value or verbal assumption.

**Final checklist result: 0 governance decisions closed in this review; critical schema contracts remain open; 30/30 geography archive cases remain unexecuted; migration readiness NOT READY.** This checklist is a controlled planning artifact, not an approval, executable migration, deployment instruction or change to the 17-table proposal.


## 14. GOV-01 formal decision package prepared (5 December 2026)

Section 17 of `docs/research-external-statistics-governance-decision-register.md` now contains the GOV-01 decision package for circulation and review by the competent platform-wide parties. It defines the decision sought, distinguishes accountable authority from technical custodian and delegated steward, presents alternative governance models without selecting one, specifies minimum charter/evidence requirements, and provides a formal decision-record template and draft resolution.

**Status: PREPARED FOR REVIEW — NOT SUBMITTED — NOT APPROVED.** No authority has been named, appointed or presumed. GOV-01 remains OPEN. This preparation does not authorise shared-catalogue writes, role/permission changes, SQL, migration, deployment or PR merge. Migration readiness remains **NOT READY**.


## 15. GOV-01 circulation evidence checklist

The companion checklist at `docs/research-external-statistics-gov01-circulation-and-decision-evidence-checklist.md` now records the controlled circulation, stakeholder consultation, meeting/quorum, signatory-authority, decision-record and stop-condition requirements for GOV-01. It is not evidence that circulation occurred or that any authority has approved a charter.

**GOV-01 remains OPEN — NOT SUBMITTED — NOT APPROVED.** No global curator permission, shared-catalogue write, schema change or migration is authorised. Migration readiness remains **NOT READY**.
