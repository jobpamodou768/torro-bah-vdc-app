# External Statistics — Cross-Contract Consistency Review

**Status:** Documentation-only design review; findings are not approved schema changes  
**Reviewed:** 5 December 2026  
**Branch:** `feature/research-community-intelligence-foundation`  
**Scope:** Publisher/release, indicator, unit, geography, population, methodology, tenant observation, comparison, governance and security contracts  
**Safety boundary:** No SQL migration, database object, role, permission, grant, RLS policy, RPC, hosted Supabase change, real-data ingestion, respondent collection, deployment or PR merge is authorised.

## 1. Executive conclusion

**Result: CROSS-CONTRACT ALIGNMENT INCOMPLETE — NOT READY FOR SQL AUTHORING OR MIGRATION.**

The contracts share the correct high-level principles:

- Stable catalogue identity is separate from immutable, numbered definition/release versions.
- Source-reported values, labels, units, geography and methodology remain preserved independently of canonical interpretation.
- Canonical references point to exact versions; missing or ambiguous mappings remain unmapped.
- Shared catalogue ownership is separate from VDC-owned source review, observations, decisions and audit history.
- VDC-to-VDC relationships remain tenant-scoped and use composite keys.
- No implicit unit conversion, geography roll-up, denominator substitution, period alignment or statistical harmonisation is enabled.
- Governance decisions remain open; technical proposals do not confer authority.

However, the physical contracts and blueprint do not yet agree on several key names, identifiers, lifecycle vocabularies and relationship rules. Some required versioned dictionaries (population and methodology) have only abbreviated blueprint definitions and lack full contracts. The current comparison metadata also retains legacy/free-text concepts that do not consistently pin the new exact-version records.

These are resolvable design issues, not evidence that existing production data is corrupt. They must be reconciled before executable SQL is authored.

No issue in this review is silently resolved. Recommendations below are proposed engineering resolutions requiring review.

## 2. Documents reviewed

The review used the current branch versions of:

1. `docs/research-external-statistics-additive-migration-blueprint.md`
2. `docs/research-external-statistics-field-mapping.md`
3. `docs/research-external-statistics-publisher-release-schema-contract.md`
4. `docs/research-external-statistics-indicator-identity-versioning-schema-contract.md`
5. `docs/research-external-statistics-unit-identity-versioning-schema-contract.md`
6. `docs/research-external-statistics-geography-authority-versioning-schema-contract.md`
7. `docs/research-external-statistics-governance-decision-register.md`
8. `docs/research-hybrid-catalogue-rls-security-review.md`
9. `docs/research-external-statistics-migration-preflight-review.md`
10. `docs/research-external-statistics-population-identity-versioning-schema-contract.md`
11. `docs/research-external-statistics-methodology-identity-versioning-schema-contract.md`

This is a static documentation review. It is not a database introspection, migration simulation, runtime test or legal/licensing opinion.

## 3. Consistency matrix

| Domain | Stable identity / version model | Exact-reference expectation | Review result |
|---|---|---|---|
| Publisher | Stable publisher / publication release | Release must belong to the intended publisher and publication family | Conceptually aligned; physical key names differ from blueprint |
| Indicator | Stable indicator / immutable indicator definition | Exact indicator version, plus exact population and unit versions where applicable | Conceptually aligned; key names and lifecycle vocabulary need reconciliation |
| Unit | Stable unit / immutable unit definition | Exact unit version must belong to the intended unit; dimension-safe base reference | Conceptually aligned; field naming and parent/version key strategy need reconciliation |
| Geography | Authority/code-system edition / geography entity version | Entity must belong to the exact system edition; parent must be in same edition | Strong safety rules; system-family versus edition identity remains unresolved |
| Population | Stable population / immutable population definition | Exact population version | Proposed detailed contract exists; final keys, lifecycle/date/audit and applicability integration remain open |
| Methodology | Stable methodology / immutable methodology definition | Exact methodology version | Proposed detailed contract exists; final keys, lifecycle/date/audit and estimate-type integration remain open |
| VDC source review | Tenant-owned selection and local review | Exact shared publication release, validated within tenant source link | Ownership aligned; physical key naming and cross-link invariant need reconciliation |
| VDC observation | Tenant-owned reported evidence and workflow | Exact release and optional exact indicator/unit/population/methodology/geography versions | Concept aligned; complete composite-FK and snapshot rules need one integrated specification |
| Comparison | Tenant-owned immutable decision snapshot | Exact observation revisions and rule-set version; exact catalogue versions used by the decision | Incomplete: legacy comparison fields do not fully pin the new versioned definitions |
| Audit | Tenant append-only events; shared catalogue audit still unresolved | Actor, timestamp, reason, prior state and immutable target identity | Blocker across shared contracts; retention and read policy remain open |

## 4. Findings and required resolutions

Severity meanings:
- **Critical:** prevents a safe, unambiguous physical schema or exact-version relationship.
- **High:** material integrity, security, provenance or reproducibility gap that must be resolved before migration approval.
- **Medium:** controlled vocabulary, lifecycle or operational specification that must be settled before implementation.
- **Low:** documentation clarity or maintainability improvement.

### CR-01 — Primary-key naming conflicts between blueprint and contracts

**Severity: Critical**

The publisher/release section of the additive blueprint has now been aligned to its detailed contract for descriptive field names and domain-specific primary keys (`publisher_id` and `release_id`). The remaining blueprint catalogue tables generally use `id`; the indicator contract uses `indicator_id` and `indicator_version_id`; other domain contracts have their own conventions. The integrated catalogue reconciliation separately proposes `id` for all 17 tables. The naming conflict therefore remains open, but its current state is more specific than the original review:

- Publisher contract and current publisher/release blueprint: `publisher_id`, `release_id`.
- Indicator contract: `indicator_id` and `indicator_version_id`; blueprint uses `id` for those rows.
- Unit and geography contracts/blueprint: predominantly `id`, with domain-specific FK names.
- Population and methodology blueprint: `id` for identity and version rows.
- Integrated catalogue reconciliation: proposes `id` for every table, including publisher and release.

Both approaches can work, but the contracts cannot be translated together while these names remain ambiguous. Existing FK names such as `publication_release_id`, `indicator_version_id`, `unit_version_id`, `population_version_id`, `methodology_version_id` and `geography_version_id` need explicit targets.

**Recommendation for decision (not yet approved):** Prefer `id` as the primary-key column on all 12 shared catalogue tables, while retaining descriptive foreign-key names such as `publisher_id`, `publication_release_id`, `indicator_version_id` and `unit_version_id`. Reasons: this matches the integrated reconciliation proposal and the majority of the current domain contracts; it also keeps generic row identity separate from the semantic role expressed by each FK column. It avoids a mixed PK convention across adjacent identity/version tables.

To adopt this recommendation, the publisher/release contract must change its PK columns from `publisher_id`/`release_id` to `id`, and the indicator contract must change `indicator_id`/`indicator_version_id` PK columns to `id`; their parent FK columns remain descriptive (`publisher_id`, `indicator_id`). All unique and composite target keys must then be updated consistently. If the governance/design owner prefers domain-specific PKs, the integrated reconciliation and all FK targets must instead be revised together.

Do not rename existing live columns as part of this documentation task. This recommendation is not approval to implement or author SQL. Record every final FK target in the single relationship inventory. The recent publisher/release alignment is a provisional contract-level alignment only; it does not close CR-01 or authorise SQL.

### CR-02 — Publication release FK naming and ownership need one canonical map

**Severity: Critical**

The publisher contract and current publisher/release blueprint use `release_id` as the shared release PK; the field mapping and tenant extensions use `publication_release_id` as the tenant-side FK. These names are now explicitly distinguished in the blueprint. The remaining unresolved issue is whether the final global PK convention will retain `release_id` or use `id` under the integrated reconciliation proposal.

**Proposed resolution:** Specify separately:
1. shared release PK column and exact table;
2. tenant source-review FK column;
3. tenant observation FK column;
4. composite tenant source-review key used by the observation;
5. invariant that the observation's release is the same release selected by its source-review record.

Use RESTRICT/NO ACTION for historical provenance. Do not infer or backfill a release link from publisher/title text alone.

### CR-03 — Exact-version references need a uniform parent/version integrity pattern

**Severity: Critical**

The indicator contract correctly requires population and unit references to resolve to exact immutable version rows and notes that parent/version consistency needs composite keys. The unit contract proposes a dimension-safe composite key for base-unit references. The geography contract requires `(id, system_id)` for exact same-edition parent references. The publisher contract requires a composite family-aware self-reference for `supersedes_release_id`.

The blueprint's general unique `(identity_id, version_number)` rule is not sufficient by itself to prove that a version UUID belongs to the intended parent identity.

**Proposed resolution:** For every version table, define:
- PK of the version row;
- unique `(parent_identity_id, version_number)`;
- a composite unique key `(version_id, parent_identity_id)` (and any additional discriminator required);
- all child FKs that must prove both exact version and parent identity;
- RESTRICT/NO ACTION delete behaviour.

For unit base references, include the dimension discriminator in the composite relationship as required by the unit contract. For geography parent links, include the exact system-edition ID. For publication correction lineage, include publisher and publication-family identity. Do not rely on application-only UUID checks.

**Relationship-audit refinement (5 December 2026):** the integrated reconciliation now contains a table-by-table relationship inventory in section 4.1. It distinguishes the detailed contract's current key names from the proposed all-`id` convention and records the intended child columns, target keys, composite proofs and delete behaviour. That audit found an important distinction: a child that stores only an exact version UUID can prove the version row exists, but cannot independently assert a parent identity it does not store. The indicator-version references to population and unit are currently version-only. The population and methodology contracts now exist and each proposes a composite parent/version key for cases where a child stores both identifiers; the unit contract separately requires the dimension composite `(base_unit_version_id, quantity_dimension) → (id, quantity_dimension)`. Geography parent and observation references require same-edition composite relationships, but GOV-05 still blocks finalisation. Population and methodology are no longer missing contracts; their integration, lifecycle/date/audit decisions and final key map remain open. These are design decisions, not runtime failures.

### CR-04 — Geography system identity versus edition semantics remain unresolved

**Severity: Critical**

The blueprint describes `research_catalogue_geography_systems` as a stable authority/code-system identity while storing `system_version`. The geography contract identifies a structural ambiguity: a globally unique `system_code` cannot naturally represent multiple editions under one stable system code unless each row is treated as an edition-specific record or a separate system-family identity is introduced.

The contract proposes a conservative interpretation in which each system row represents one exact edition. It explicitly does not approve that interpretation.

**Proposed resolution:** Governance must choose one of two designs:
- a stable system-family identity plus separately versioned edition records; or
- one system row per exact edition, with an edition-specific catalogue code and clearly documented continuity rules.

If the first is chosen, amend the blueprint inventory and all observation/parent FK paths. If the second is chosen, update the blueprint's description of the system table and ensure every geography reference points to that exact edition. Do not silently choose either design.

### CR-05 — Observation geography fields need one enforceable exact-edition rule

**Severity: Critical**

The blueprint adds both `geography_system_id` and `geography_version_id` to an observation. The geography contract requires the referenced geography entity version to belong to the supplied system edition. A simple FK to each UUID independently does not enforce that relationship.

**Proposed resolution:** Use a composite FK from the observation's geography version and system ID to a unique pair on the geography-version table, or an equivalently strong database-enforced constraint. Nullability must be coordinated: either both fields are null (unmapped) or both are present and consistent. A version must never default to the latest system edition.

### CR-06 — Population and methodology contracts exist but remain unintegrated

**Severity: High**

Separate proposed contracts now exist:
- `research-external-statistics-population-identity-versioning-schema-contract.md`
- `research-external-statistics-methodology-identity-versioning-schema-contract.md`

They define stable identity rows, immutable version rows, positive per-parent version numbering, RESTRICT/NO ACTION deletion, candidate lifecycle and trusted actor fields. Both also describe a composite parent/version key pattern: population `(id, population_id)`; methodology `(id, methodology_id)`. The population contract preserves the distinction between unknown, not supplied, not applicable and withheld; it also leaves age-bound JSON versus typed columns unresolved. The methodology contract separates methodology type from estimate type and documents sampling, weighting, estimation, collection, processing, adjustment and uncertainty concepts.

The contracts are meaningful progress, but they are not yet a frozen physical schema. Remaining integration points include:
- final PK naming under CR-01 and exact FK target columns;
- whether child rows store only exact version IDs or also parent identity IDs (the current indicator population/unit references are version-only);
- effective-date interval, null and overlap semantics;
- approved identity/version lifecycle vocabularies and transition authority;
- shared catalogue audit storage, retention and access;
- controlled vocabularies and structured missingness/applicability for population and methodology fields;
- population/indicator numerator-denominator compatibility and methodology/estimate-type applicability;
- exact observation and comparison snapshot relationships.

**Updated resolution:** Keep both contracts in the existing two-table-per-domain target. Reconcile them into the integrated relationship map and final key matrix; do not create SQL until the above cross-contract and governance decisions are resolved. No population or methodology identity should be inferred from free-text labels.
### CR-07 — Lifecycle vocabularies are inconsistent across shared catalogue domains

**Severity: High**

The contracts currently propose different identity and version state sets:

- Publisher identity: `proposed`, `verified`, `disputed`, `withdrawn`.
- Publication release: `draft`, `pending_review`, `published`, `corrected`, `withdrawn`.
- Indicator identity: `proposed`, `active`, `deprecated`, `withdrawn`, `disputed`.
- Indicator version: `draft`, `pending_review`, `approved`, `deprecated`, `rejected`, `withdrawn`.
- Unit identity: at least `active`, `deprecated`, `withdrawn`; unit version: `pending`, `approved`, `deprecated`, `rejected`.
- Geography system edition: `pending`, `active`, `deprecated`, `withdrawn`; geography version: `pending`, `approved`, `deprecated`, `rejected`, `withdrawn`.
- Population identity: candidate `proposed`, `active`, `deprecated`, `withdrawn`, `disputed`; population version: `draft`, `pending_review`, `approved`, `rejected`, with later deprecation/withdrawal under policy.
- Methodology identity: candidate `proposed`, `active`, `deprecated`, `withdrawn`, `disputed`; methodology version: candidate `draft`, `pending_review`, `approved`, with return/rejection and later deprecation/withdrawal.

These differences may be domain-appropriate, but the meaning of identity state versus version approval state is not consistently separated. For example, a publisher's verification state is not the same as a release's publication state; a unit identity being active does not imply every unit version is approved. The vocabulary inventory is also incomplete unless population and methodology are included, and the unit/geography contracts use `pending` where other contracts use `draft` or `pending_review`.

**Proposed resolution:** Define a shared lifecycle vocabulary framework with separate state dimensions:
1. **Identity standing** — whether a stable concept/authority may receive new mappings (for example proposed, active, deprecated, disputed, withdrawn).
2. **Version workflow** — whether a definition is draft, pending review, approved or rejected.
3. **Release publication state** — whether a publication snapshot is draft, pending review, published, corrected or withdrawn.
4. **Verification state** — whether a publisher/authority identity has been verified; do not reuse this as a release or definition approval.
5. **Historical-use rule** — whether a state blocks new links while retaining exact historical references.
6. **Transition evidence** — trusted actor, timestamp, reason, prior/new state and audit event for every consequential transition.

The terms `pending` and `pending_review` should not be treated as equivalent until their allowed transitions are specified. Do not force every domain into one identical enum. Publish a per-entity state-transition matrix and a shared set of semantic definitions, including whether deprecated/withdrawn versions remain readable for historical observations and whether new links are blocked. This remains a governance/design proposal, not an approved enum set.

### CR-08 — Effective-date semantics are not uniform

**Severity: High**

The blueprint's general date check permits null endpoints and treats `valid_to >= valid_from` as valid. The indicator contract leaves inclusive/exclusive boundary semantics and overlapping periods open. The geography contract uses authority-effective dates and highlights ambiguity for duplicate geography codes with null `valid_from`. Unit versions do not yet have a settled effective-date model. Population and methodology versions include validity dates but only a generic validity-period check.

Additional domain-specific distinction: geography dates describe authority-effective validity of a code/entity within one exact edition; population and methodology dates describe evidence-backed applicability of a definition; indicator dates describe the operational definition's validity; publication release dates describe publication chronology and reference-period coverage. These are not interchangeable. Unit versions currently have no settled effective-date fields, so they must not inherit `created_at` as a substitute.

**Proposed resolution:** Specify for every versioned domain:
- whether intervals are closed, open or half-open;
- meaning of null start and null end;
- whether overlaps are permitted;
- how retroactive corrections are represented;
- whether approval date and effective date may differ;
- how two undated versions for the same key are disambiguated;
- whether historical validity is determined from source evidence or catalogue record creation.

Do not add a guessed no-overlap constraint or use `created_at` as an effective date.

### CR-09 — Shared catalogue actor provenance and audit storage are incomplete

**Severity: High**

Publisher and indicator contracts include some actor/time workflow columns. Unit and geography contracts describe governance/audit requirements but their proposed field tables do not fully specify the same proposer, reviewer, approver, reason and transition provenance. Population and methodology are similarly abbreviated. The blueprint does not inventory a shared catalogue audit-event table. The RLS review explicitly distinguishes tenant event history from shared catalogue mutation history.

**Proposed resolution:** Before executable schema design, specify a shared-catalogue audit mechanism or an explicitly governed alternative. It must capture immutable entity/version identity, action, prior and new state, reason/evidence, trusted actor, timestamp and correlation to the approval/correction. Define read access, retention, backup and correction policy. Do not treat `updated_at`/`updated_by` as an audit trail, and do not put global catalogue events into a VDC's tenant event table.

### CR-10 — Source-reported snapshots and canonical links need a unified observation provenance contract

**Severity: High**

The field mapping and contracts consistently require preservation of original source values and labels. The blueprint includes a source-review `catalogue_release_snapshot` and observation-level source-value text, but the full snapshot boundary is not yet consistent across all linked domains.

A historical observation may need to reproduce the exact publisher/release citation, source indicator label/definition, reported unit, geography label/code/system, population/methodology wording, period, locator, caveats and the exact canonical version references that were used at extraction/review time.

**Proposed resolution:** Define one observation provenance matrix distinguishing:
- immutable source-reported facts;
- extraction-time publication/citation snapshot;
- optional canonical version links;
- VDC-private quality/relevance decisions;
- subsequent remapping/review history.

A later catalogue correction must not rewrite the snapshot or repoint the historical observation. Any remapping must be an explicit authorised action with prior and new link history.

### CR-11 — Comparison fields do not yet pin all canonical version identities

**Severity: Critical**

The field mapping describes legacy comparison fields such as `canonical_unit_code`, `unit_scale`, `target_population` and `methodology_code`. The blueprint and newer contracts instead introduce exact version IDs for unit, population, methodology, indicator and geography. The current strict comparison gate is exact-match-only, but its persisted decision must identify the exact input revisions and the exact rule-set version.

**Proposed resolution:** Before expanding comparison functionality, specify a versioned comparison input contract. At minimum it should pin:
- both tenant observation IDs and immutable revision numbers;
- exact canonical indicator version IDs;
- exact unit version IDs;
- exact population version IDs;
- exact methodology version IDs;
- exact geography system-edition and geography-version IDs;
- exact period bounds/type and estimate-quality metadata as applicable;
- rule-set code and version;
- issue-code and explanation snapshots;
- actor and decision timestamp.

Retain source-reported labels independently. The legacy fields may remain for a transition period, but their relationship to the exact-version references must be explicit. No conversion, roll-up, denominator substitution or other harmonisation is introduced by this recommendation.

**Update (5 December 2026):** the integrated reconciliation now includes a proposed comparison-history relationship contract in section 6.4. It specifies the two existing target tables, tenant-scoped comparison/item FKs, exact observation-revision pinning, exact catalogue-version references, immutable input/issue snapshots, actor provenance, RESTRICT/NO ACTION behaviour and exactly two distinct items per pairwise decision. This closes the *documentation gap for a first-pass relationship design*, not the underlying CR-11 issue. The final revision key, rule-set definition authority/storage, reference applicability, comparison persistence permission and visibility remain unresolved. No comparison-history SQL or persistence RPC is authorised.

### CR-12 — Estimate type and methodology concepts are not cleanly separated

**Severity: High**

The blueprint stores `estimate_type` on observations and separately links a `methodology_version_id`. The field mapping correctly warns that `evidence_type` is not a methodology code. However, the methodology dictionary includes `methodology_type`, while the observation also has `estimate_type`. Their semantic boundary is not fully specified.

**Proposed resolution:** Define estimate type as the statistical nature of the reported result (for example, census count, sample estimate, administrative count or modelled estimate) and methodology version as the documented process/design used to produce it, only if that distinction is accepted by the research governance authority. Define the controlled vocabulary and applicability rules under GOV-07. Do not derive one from the other.

### CR-13 — Unit dimension and observation measure semantics need an explicit bridge

**Severity: High**

The unit contract correctly separates quantity dimension from contextual meanings such as household, rate, percentage, currency and index. The indicator contract contains numerator/denominator definitions and a default unit version. The observation blueprint contains a unit version link and source numerator/denominator values, but it does not yet specify a complete relationship between the indicator's default unit, the observation's actual unit, the numerator/denominator semantics and any contextual observation basis.

**Proposed resolution:** Define when the observation unit must equal the indicator default unit version, when a separately reviewed alternative is permissible, and what evidence is required. A unit match alone must not establish indicator comparability. Keep currency exchange and financial calculations outside generic unit conversion.

### CR-14 — Correction lineage rules vary by domain and need a common minimum

**Severity: Medium**

Publication releases define `supersedes_release_id` and a same-publisher/publication-family lineage. Indicator versions describe successor creation but do not specify a dedicated predecessor FK. Geography versions explicitly note that the current blueprint has no predecessor/successor field for code changes or continuity. Unit versions preserve older versions but do not fully define predecessor links. Population and methodology versions have only generic immutability statements.

**Proposed resolution:** Decide whether version numbers plus immutable history are sufficient for each domain or whether explicit predecessor/successor relationships are required. Where relationships exist, enforce same-parent identity and acyclic lineage. Do not misuse geography parent-child hierarchy for version succession. Corrections must preserve old links and never cascade-delete history.

### CR-15 — Shared and tenant audit/event responsibilities must remain separate

**Severity: High**

The security review correctly assigns VDC source/observation workflow events to tenant-owned append-only events. Shared catalogue approvals, identity corrections and publication withdrawals are global catalogue events. The current blueprint has only the tenant event table and does not define the shared audit mechanism.

**Proposed resolution:** Keep two audit domains:
- tenant events for a VDC's own source/observation workflow and decisions;
- shared-catalogue audit for global publisher/release/indicator/unit/geography/population/methodology curation.

Cross-domain references may identify the shared entity/version, but must not expose another VDC's private notes or decisions. Governance must approve retention and access separately (GOV-12 applies to VDC comparison/audit records; shared catalogue audit needs an explicit owner and policy).

### CR-16 — Migration inventory and field mapping must be reconciled after contracts are stabilised

**Severity: Medium**

The preflight review counts the intended table inventory and identifies missing proposed objects. The contracts now add detail but no new tables. The blueprint and field mapping contain differing labels and incomplete target field mappings. Any later physical schema proposal must use one canonical inventory and relationship matrix so the preflight counts, SQL drafts, RPCs, RLS review and tests do not drift.

**Proposed resolution:** After CR-01 through CR-15 are reviewed, publish a reconciled schema dictionary with exact table names, columns, types, nullability, PKs, unique keys, FKs, checks, lifecycle transitions, ownership, RLS/grants, RPC entry points and test references. Re-run the migration preflight against that dictionary before writing SQL.

## 5. Canonical relationship rules to carry forward

The following are the minimum relationship invariants for the eventual physical schema. They are design requirements, not currently implemented database constraints.

1. Every shared identity has a stable, non-recycled code and a stable primary key.
2. Every version row belongs to exactly one stable parent identity.
3. Every version number is positive and unique within its parent identity.
4. Exact-version references must be immutable and must prove the intended parent identity through composite keys where necessary.
5. Every geography entity version belongs to one exact geography-system edition; parent geography references remain within that edition.
6. Every unit base-version reference must be dimension-safe and cycle-safe.
7. Every publication correction reference remains within the same publisher and publication family.
8. Every tenant-owned table carries non-null `vdc_id`; every tenant-to-tenant FK includes `vdc_id`.
9. A VDC observation's source-review link and shared publication-release link must be mutually consistent.
10. A canonical mapping is optional; null means unmapped or unverified, not permission to infer.
11. Source-reported fields and extraction-time snapshots are preserved even when canonical links change.
12. Approved catalogue definitions and historical observation references are not rewritten or cascade-deleted.
13. Comparison decisions pin exact observation revisions, exact canonical versions and the rule-set version.
14. Shared catalogue writes never derive authority from a VDC role or permission.
15. Actor identity is derived from trusted server authentication; client-supplied actor IDs are not trusted.

## 6. Governance dependencies — no decisions made

This review does not close or reinterpret any existing governance decision.

| Decision | Cross-contract dependency |
|---|---|
| GOV-01 | Shared catalogue owner, curator authority and global audit accountability |
| GOV-02 | Proposer, verifier, reviewer, approver separation and lifecycle transitions |
| GOV-03 | Shared catalogue read visibility by state and caller |
| GOV-04 | Publisher/release licence, attribution, extraction, display and redistribution rights |
| GOV-05 | Geography authority, system-family/edition semantics and crosswalk governance |
| GOV-06 | Canonical indicator identity, version approval and mapping evidence |
| GOV-07 | Estimate-type-specific metadata, uncertainty, suppression and precision applicability |
| GOV-08 | VDC permissions for private notes, drafts, comparisons and audit history |
| GOV-09 | Who may persist and approve use of comparison decisions |
| GOV-10 | Corrections, withdrawals and historical citations |
| GOV-11 | Independent shared-publication and VDC-review state machines |
| GOV-12 | VDC comparison/audit retention and access; shared catalogue audit policy remains separately specified |

All twelve remain unresolved unless and until a properly authorised decision record is added to the governance register. This review does not assign a curator, create a permission or approve a vocabulary.

## 7. Required future tests

Add these to the disposable PostgreSQL and local Supabase Auth/PostgREST test plan after the schema is reconciled:

### Identity and version keys
1. Duplicate stable codes are rejected under case/whitespace variants according to each approved code policy.
2. Duplicate version numbers under one parent are rejected, including concurrent creation.
3. The same version number under different parent identities is permitted.
4. Every exact-version FK rejects a version belonging to a different parent identity.
5. Composite self-FKs reject cross-family publication lineage and cross-edition geography parents.
6. Unit base references reject dimension mismatch, self-reference and concurrent cycles.

### Lifecycle and validity
7. Draft/pending/unapproved records are not exposed as approved catalogue definitions.
8. Approved semantic snapshots cannot be edited or deleted through direct table, view, RPC, Realtime, export or Storage paths.
9. Deprecation/withdrawal preserves historical references while new-link behaviour follows the approved policy.
10. Null and overlapping validity intervals follow the explicitly approved rules; ambiguous undated geography codes are rejected or held for review.
11. Actor, time, reason and prior-state provenance cannot be forged or omitted on consequential transitions.

### Observation provenance and tenant isolation
12. An observation's publication release must match its VDC source-review release.
13. Geography system and geography-version IDs must be both null or a valid exact pair.
14. A VDC A observation cannot reference VDC B's source review, observation or comparison item.
15. A canonical version correction does not rewrite source-reported fields, extraction snapshots or historical links.
16. Null canonical references remain unmapped; no fuzzy or default-latest matching occurs.
17. Shared catalogue reads cannot expose tenant-private notes, actor history or draft workflow details.

### Comparison integrity
18. A persisted comparison pins both observation revisions and all exact canonical versions used.
19. A rule-set version change does not rewrite an earlier decision snapshot.
20. Missing or incompatible indicator, unit, population, methodology, geography, period or estimate metadata blocks comparison with stable issue codes.
21. Exact-match comparison remains exact-match-only; no unit conversion, geography roll-up, period alignment or denominator substitution occurs.
22. A technical eligibility result cannot be presented as a formal VDC research approval without the separately approved decision workflow.

These are proposed future tests, not claims that they currently exist or pass.

## 8. Recommended resolution order

1. **Reconcile physical naming and key conventions** (CR-01 to CR-03).
2. **Resolve geography system-family/edition semantics** (CR-04 and CR-05), with GOV-05 authority.
3. **Complete population and methodology contracts** (CR-06).
4. **Align lifecycle, validity and audit models** (CR-07 to CR-09, CR-14 and CR-15).
5. **Publish the integrated observation provenance and comparison input contract** (CR-10 to CR-13).
6. **Reconcile inventory, field mapping and migration preflight** (CR-16).
7. Only after governance decisions, independent security review, local Auth/PostgREST tests, backup/restore rehearsal and explicit approval may a separate SQL migration proposal be considered.

This order is a technical dependency sequence, not a governance approval or authorisation to migrate.

## 9. Migration readiness and explicit non-actions

**Migration readiness: NOT READY.**

This review does not:
- amend or approve the blueprint or any domain contract;
- resolve any GOV decision;
- add or remove a table from the 17-table target inventory;
- author executable SQL or place files in `supabase/migrations/`;
- create or alter a database object, role, permission, grant, RLS policy, trigger or RPC;
- connect to or modify hosted Supabase;
- change real VDC, respondent or financial data;
- deploy, publish or enable new Research & Statistics functionality;
- merge PR #14 or change its draft/open state.

The existing strict comparison gate remains a conservative screening check only. Existing CI results do not establish that these proposed cross-contract constraints or tests have been implemented.

## 10. Change log

- 5 December 2026: expanded CR-07 lifecycle inventory to include population and methodology; separated identity standing, version workflow, release publication and publisher verification semantics.

- 5 December 2026: linked CR-11 to the proposed comparison-history relationship contract; clarified that documentation coverage improved but governance and final revision/rule-set decisions remain open.

- 5 December 2026: linked CR-03 to the integrated relationship-level audit; clarified version-only versus parent-plus-version references and the remaining unit, geography, population and methodology blockers.

- 5 December 2026: initial static cross-contract consistency review across the nine documents listed in section 2.
- Recorded 16 findings: 6 critical, 8 high and 2 medium.
- No existing contract, governance decision, database object or application behaviour was changed.

**Review result: ALIGNMENT INCOMPLETE — DESIGN RECONCILIATION REQUIRED BEFORE SQL AUTHORING.**


## 11. Consolidated migration gate register reference (5 December 2026)

The detailed operational closure checklist is now consolidated in section 13 of `docs/research-external-statistics-migration-preflight-review.md`. It maps governance decisions GOV-01–GOV-12, physical schema contracts CR-01–CR-16, security/RPC controls, test/environment readiness, evidence custody, recovery and implementation authorisation to explicit closure evidence and current statuses.

This cross-contract review remains the source for technical findings CR-01–CR-16; the migration preflight is the source for the combined gate-by-gate readiness decision. No cross-contract finding is closed merely by inclusion in the checklist. **Migration readiness remains NOT READY.**
