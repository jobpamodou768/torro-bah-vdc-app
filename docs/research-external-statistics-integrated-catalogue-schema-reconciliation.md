# External Statistics — Integrated Catalogue Schema Reconciliation

**Status:** Draft reconciliation proposal; not an approved schema freeze  
**Reviewed:** 5 December 2026  
**Branch:** `feature/research-community-intelligence-foundation`  
**Scope:** Reconcile the external-statistics additive blueprint, field mapping, domain identity/version contracts, cross-contract consistency review, governance register and migration preflight  
**Safety boundary:** Documentation only. No executable SQL, migration, database object, RLS policy, RPC, grant, permission, hosted Supabase change, data backfill, respondent collection, deployment or PR merge is authorised.

## 1. Executive result

The reviewed design retains the blueprint's **17-table target inventory**:

- 12 proposed shared catalogue tables;
- 5 proposed VDC-tenant tables;
- 3 tenant tables already present in the reviewed SQL drafts;
- 14 target tables absent from those reviewed drafts.

This document consolidates the current design into a single proposed naming and relationship map. It does not claim that the physical schema is implemented or ready for migration.

**Migration readiness: NOT READY.** Governance, geography authority semantics, lifecycle/date rules, shared audit, source provenance, comparison snapshots, final key naming, RLS/grants, RPC contracts and adversarial tests remain unresolved or incomplete.

### 1.1 Reconciliation principles

1. Keep all 17 target table names unchanged.
2. Preserve existing tenant tables and all source-reported/legacy fields during any future additive transition.
3. Use one proposed primary-key convention in this document: every table row has `id uuid` as its primary key; descriptive FK names identify the target domain/version.
4. Every version row belongs to one stable parent identity and has a positive unique version number within that parent.
5. Exact-version links must prove parent identity through database-enforced composite keys where a child stores both.
6. Tenant-to-tenant relationships always include `vdc_id`.
7. Source-reported facts, extraction snapshots, canonical references and private VDC decisions remain separate.
8. Comparisons remain exact-match-only; no automatic conversion, crosswalk, imputation, denominator substitution or statistical harmonisation.
9. Shared catalogue authority is never inherited from VDC permissions.
10. All decisions in the governance register remain open unless formally approved outside this document.

## 2. Canonical 17-table inventory

### 2.1 Shared catalogue — 12 tables

| # | Table | Record type | Stable parent / version rule |
|---:|---|---|---|
| 1 | `research_catalogue_publishers` | Publisher identity | Stable publisher identity |
| 2 | `research_catalogue_publication_releases` | Publication release snapshot | Immutable numbered release within publisher + publication family |
| 3 | `research_catalogue_indicators` | Indicator identity | Stable indicator identity |
| 4 | `research_catalogue_indicator_versions` | Indicator definition | Immutable numbered version within indicator |
| 5 | `research_catalogue_units` | Unit identity | Stable unit identity |
| 6 | `research_catalogue_unit_versions` | Unit definition | Immutable numbered version within unit |
| 7 | `research_catalogue_geography_systems` | Geography authority/system edition — unresolved semantics | Must identify the exact edition or be split into family + edition only after GOV-05 |
| 8 | `research_catalogue_geography_versions` | Geography entity definition | Exact geography entity version within exact system edition |
| 9 | `research_catalogue_populations` | Population identity | Stable population identity |
| 10 | `research_catalogue_population_versions` | Population definition | Immutable numbered version within population |
| 11 | `research_catalogue_methodologies` | Methodology identity | Stable methodology identity |
| 12 | `research_catalogue_methodology_versions` | Methodology definition | Immutable numbered version within methodology |

### 2.2 VDC tenant-owned — 5 tables

| # | Table | Ownership | Mutability |
|---:|---|---|---|
| 13 | `research_external_sources` | One VDC | Local source-review state; provenance snapshots protected after use |
| 14 | `research_external_observations` | One VDC | Revisioned reported observation and review workflow |
| 15 | `research_external_statistics_events` | One VDC | Append-only source/observation workflow history |
| 16 | `research_external_comparisons` | One VDC | Append-only comparison decision snapshot |
| 17 | `research_external_comparison_items` | One VDC | Immutable membership of exact observation revisions in a comparison |

The inventory is unchanged. The shared catalogue audit mechanism is a known design gap and is **not** silently added as an eighteenth table here. It must be separately specified and approved before physical schema authoring.

## 3. Canonical primary-key and foreign-key naming proposal

### 3.1 Primary keys

For reconciliation purposes, use `id uuid PRIMARY KEY` on all 17 tables. This is a proposed documentation convention, not a live-column rename instruction.

Use descriptive foreign-key names:
- `publisher_id`
- `publication_release_id`
- `indicator_version_id`
- `unit_version_id`
- `population_version_id`
- `methodology_version_id`
- `geography_system_id`
- `geography_version_id`
- `source_id`
- `observation_id`
- `comparison_id`

A FK name describes the referenced entity even though the target PK column is `id`. In particular, `publication_release_id` is the tenant-side FK column and targets `research_catalogue_publication_releases(id)`; it is not a competing PK name.

Do not rename any existing live column as part of this documentation task. If a later implementation discovers a deployed naming difference, it requires a separate compatibility/migration plan.

### 3.1.1 Contract key-name inventory — unresolved candidates

This inventory records the names actually proposed by the detailed contracts, not an approved global convention. It prevents an all-`id` reconciliation from silently overwriting domain-specific contract keys.

| Domain/table | Detailed-contract PK | Parent FK on version/child table | Reconciliation all-`id` proposal | Status |
|---|---|---|---|---|
| Publisher identity | `publisher_id` | — | `id` | Open under CR-01 |
| Publication release | `release_id` | `publisher_id` | `id` | Open under CR-01; tenant FK remains `publication_release_id` |
| Indicator identity | `indicator_id` | — | `id` | Open under CR-01 |
| Indicator version | `indicator_version_id` | `indicator_id` | `id` | Open under CR-01 |
| Unit identity | `id` | — | `id` | Aligned |
| Unit version | `id` | `unit_id` | `id` | Aligned |
| Geography system edition | `id` | — | `id` | Key aligned; edition meaning awaits GOV-05 |
| Geography version | `id` | `system_id` | `id` | Key aligned; same-edition relationship remains conditional |
| Population identity | `id` | — | `id` | Aligned at PK-name level |
| Population version | `id` | `population_id` | `id` | Aligned at PK-name level |
| Methodology identity | `id` | — | `id` | Aligned at PK-name level |
| Methodology version | `id` | `methodology_id` | `id` | Aligned at PK-name level |

The table does not settle CR-01. The final convention must be chosen once for all 12 shared catalogue tables, then publisher/release and indicator contracts, field mapping, relationship inventory and every FK target must be reconciled together. Do not rename tenant-facing descriptive FK columns merely to match a PK convention. No existing live column is to be renamed in this documentation work.

### 3.2 Version-table common keys

Under the **proposed all-`id` convention in this reconciliation only** (not yet approved under CR-01), each stable-identity/version pair would use:

- Identity PK: `id`.
- Version PK: `id`.
- Version parent FK: domain-specific `<domain>_id`.
- Unique version sequence: `UNIQUE (<domain>_id, version_number)`.
- Composite parent proof: `UNIQUE (id, <domain>_id)` on the version table.
- Child exact-version relationship: FK to the composite pair when the child stores both the version ID and parent ID.
- Deletion: RESTRICT/NO ACTION for referenced identities and versions; no cascade deletion of historical research.

If the design owner rejects the all-`id` recommendation, this pattern must be translated to the chosen PK names before the dictionary is frozen.

The composite key is not redundant: a simple FK to version `id` proves existence but not that the child-supplied parent identity matches that version's actual parent.

### 3.3 Additional composite relationships

- Publication release: self-lineage must remain within the same publisher and publication family. The exact composite key and cycle policy must be specified before SQL.
- Unit base version: base-unit relationship must enforce compatible quantity dimension and prevent self-reference/cycles.
- Geography parent: parent geography must belong to the same exact geography-system edition.
- Observation geography: `geography_system_id` and `geography_version_id` must both be null or form a valid exact pair.
- Source/observation: observation's `source_id` and `vdc_id` must reference the same tenant source.
- Source/release consistency: if both source and observation store `publication_release_id`, they must resolve to the same exact release.
- Comparison membership: comparison and observation relationships must include `vdc_id`, and each item must pin an immutable observation revision.

No application-only UUID check substitutes for database-enforced relationship integrity.

## 4. Shared catalogue domain relationship map

| Domain | Identity table | Version/snapshot table | Canonical exact reference from observation | Key integrity requirement |
|---|---|---|---|---|
| Publisher/release | `research_catalogue_publishers` | `research_catalogue_publication_releases` | `publication_release_id` | Release belongs to exact publisher + publication family |
| Indicator | `research_catalogue_indicators` | `research_catalogue_indicator_versions` | `indicator_version_id` | Exact version belongs to indicator |
| Unit | `research_catalogue_units` | `research_catalogue_unit_versions` | `unit_version_id` | Exact version belongs to unit; base reference dimension-safe |
| Geography | `research_catalogue_geography_systems` | `research_catalogue_geography_versions` | `geography_system_id` + `geography_version_id` | Exact system-edition pair; parent remains in same edition |
| Population | `research_catalogue_populations` | `research_catalogue_population_versions` | `population_version_id` | Exact version belongs to population |
| Methodology | `research_catalogue_methodologies` | `research_catalogue_methodology_versions` | `methodology_version_id` | Exact version belongs to methodology |

Canonical references are optional during transition. Null means unmapped, unverified or not applicable according to an explicit status model; it never means “choose the latest” or “infer from text”.

### 4.1 Relationship-level audit — current contract evidence

The table below makes the intended FK paths explicit without pretending the final key names are settled. “Contract key” means the key currently named by the detailed domain contract; “reconciliation key” means the proposed all-`id` convention in section 3. A row marked **OPEN** must be resolved in the final key map before SQL.

| Relationship | Child FK column(s) | Parent target | Required database proof | Current result |
|---|---|---|---|---|
| Publisher → release | `publisher_id` | Publisher identity PK | Release belongs to one publisher; release family/version uniqueness and same-family correction lineage | **OPEN:** publisher/release detailed contract uses `publisher_id` / `release_id`; reconciliation proposes `id` |
| Release → superseded release | `supersedes_release_id` plus publisher/family discriminator | Earlier release in same publisher and publication family | Composite self-reference; reject self-reference and cycles; RESTRICT/NO ACTION | Family-aware rule required; exact composite key and cycle enforcement still to freeze |
| VDC source → release | `publication_release_id` | Publication release PK | Exact approved release; preserve immutable extraction snapshot | **OPEN:** target PK name differs between detailed contract and all-`id` proposal |
| VDC observation → source | `source_id, vdc_id` | Source `id, vdc_id` | Composite tenant FK; RESTRICT/NO ACTION | Required by existing tenant model and SQL drafts |
| VDC observation → release | `publication_release_id` (and source link) | Publication release PK | Must equal the release selected on the linked source row | Invariant identified; exact enforcement path (composite key or trigger/transactional RPC) still to freeze |
| Indicator identity → indicator version | `indicator_id` | Indicator identity PK | Positive version number; UNIQUE(parent identity, version number); RESTRICT/NO ACTION | **OPEN:** detailed contract uses `indicator_id` / `indicator_version_id`; reconciliation proposes `id` |
| Indicator version → population version | `reference_population_version_id` | Exact population-version PK | Exact immutable version; no “latest” lookup; RESTRICT/NO ACTION | Version-only reference is specified; population contract must decide whether parent identity is also stored for composite proof |
| Indicator version → unit version | `default_unit_version_id` | Exact unit-version PK | Exact immutable version; no “latest” lookup; RESTRICT/NO ACTION | Version-only reference is specified; unit contract must decide whether parent identity is also stored for composite proof |
| Unit identity → unit version | `unit_id` | Unit identity PK | UNIQUE(unit_id, version_number), positive version; RESTRICT/NO ACTION | Detailed contract uses `id` for unit-version PK and `unit_id` for parent |
| Unit version → base unit version | `base_unit_version_id, quantity_dimension` | Unit version `id, quantity_dimension` | Composite dimension-safe FK; reject self-reference and cycles; RESTRICT/NO ACTION | Composite target pair specified; identity/version PK naming still subject to CR-01 |
| Geography system edition → geography version | `system_id` | Exact system-edition PK | Geography version belongs to one exact edition | **OPEN:** geography contract uses `system_id`; observation field name is `geography_system_id`; family/edition semantics remain blocked by GOV-05 |
| Geography version → parent geography version | `parent_geography_version_id, system_id` | Geography version `id, system_id` | Composite same-edition FK; reject self-parent/cycles; RESTRICT/NO ACTION | Composite pair specified; cycle, temporal and hierarchy rules remain unresolved |
| VDC observation → geography | `geography_system_id, geography_version_id` | Geography system + geography version | Both null or both present; version must belong to exact system edition | Composite-pair requirement specified; physical FK waits on GOV-05 and final PK map |
| Population identity → population version | `population_id` | Population identity `id` | UNIQUE(population_id, version_number), positive version; candidate composite unique `(id, population_id)`; RESTRICT/NO ACTION | Contract exists and specifies the composite-key pattern; final PK convention, date/lifecycle/audit policy and child-link layout remain open |
| Methodology identity → methodology version | `methodology_id` | Methodology identity `id` | UNIQUE(methodology_id, version_number), positive version; candidate composite unique `(id, methodology_id)`; RESTRICT/NO ACTION | Contract exists and specifies the composite-key pattern; final PK convention, date/lifecycle/audit policy and child-link layout remain open |
| VDC event → source/observation | `source_id, vdc_id` and/or `observation_id, vdc_id` | Tenant source/observation composite keys | Exactly one event target as defined by lifecycle contract; tenant boundary enforced | Required by lifecycle draft; event nullability/target rule already specified, final FK map to freeze |
| Comparison item → comparison | `comparison_id, vdc_id` | Comparison `id, vdc_id` | Composite tenant FK; immutable membership; RESTRICT/NO ACTION | Required by comparison design; comparison table remains absent from SQL drafts |
| Comparison item → observation revision | `observation_id, vdc_id` plus revision discriminator | Observation `id, vdc_id` and exact immutable revision | Composite tenant FK and exact revision pin; RESTRICT/NO ACTION | **OPEN:** exact revision storage/key strategy and snapshot location need final comparison contract |

#### Relationship audit conclusions

1. The general version pattern is sound but not yet a complete FK specification. Each domain must name its actual PK, parent FK, unique parent/version key, composite target key (where needed), child columns and delete action.
2. A child that stores only an exact version UUID can prove that the version exists; it cannot independently assert a second parent identity that it does not store. Do not add redundant parent columns solely by habit. Where a child stores both parent and version IDs, enforce their pairing with a composite FK.
3. The indicator contract references exact population/unit versions from indicator-version rows. The population contract now explicitly proposes `(id, population_id)` for cases where a child stores both IDs; the methodology contract similarly proposes `(id, methodology_id)`. The indicator's current reference columns remain version-only, so do not add redundant parent IDs unless a concrete integrity/query need is approved.
4. The unit base relationship is stronger: its contract explicitly requires `(base_unit_version_id, quantity_dimension)` to reference `(id, quantity_dimension)`. This still needs cycle enforcement at write time, including concurrency.
5. The geography contract explicitly requires same-edition composite relationships. Its exact system-family/edition meaning remains blocked by GOV-05; do not substitute the observation's system UUID with a guessed family identifier.
6. Separate population and methodology contracts now exist. They define stable identities, positive per-parent versions, candidate composite keys, immutable approved semantics and exact-version references. They remain proposals: date/overlap rules, controlled missingness/applicability, lifecycle authority, shared audit and final PK/FK mapping are still open.
7. Tenant relationships remain a separate layer: every tenant-to-tenant FK includes `vdc_id`; shared catalogue IDs do not replace tenant composite keys.
8. Every historical relationship uses RESTRICT/NO ACTION rather than cascading deletion. Corrections create new versions or explicit history; they do not rewrite prior observations or comparison decisions.

## 5. Proposed table-level schema reconciliation

This section records the minimum structural shape already supported by the blueprint and detailed contracts. It is not a final exhaustive column dictionary. Exact type, nullability, length, check, index and lifecycle definitions remain subject to schema freeze.

### 5.1 Publisher identity

**Table:** `research_catalogue_publishers`

- PK: `id`.
- Stable code: `publisher_code`, unique under approved normalization.
- Core identity: `display_name`, `publisher_type`, `status`, `created_at`.
- Optional identity evidence: official domain/website and trusted actor provenance, subject to publisher contract.
- No global uniqueness on official domain unless governance approves one-publisher-per-domain semantics.
- Publisher verification state is not the publication release state.

### 5.2 Publication release

**Table:** `research_catalogue_publication_releases`

- PK: `id`.
- Parent: `publisher_id`.
- Publication family: `publication_code`.
- Sequence: `version_number`, unique on `(publisher_id, publication_code, version_number)`.
- Snapshot: title, release date, canonical URL, metadata URL, licence/terms and publisher-declared coverage/limitations as supported by the publisher contract.
- Correction lineage: `supersedes_release_id` must be constrained to the same publisher and publication family.
- Release snapshots are immutable after publication; correction/withdrawal preserves historical release records.
- Tenant source and observation FKs use `publication_release_id` and target this table's `id`.

### 5.3 Indicator identity and version

**Tables:** `research_catalogue_indicators`, `research_catalogue_indicator_versions`

- Identity: `id`, stable `indicator_code`, preferred name and identity status.
- Version: `id`, `indicator_id`, positive `version_number`, definition, numerator/denominator semantics, calculation method, reference population version, default unit version, validity, approval and change summary.
- Version references to population and unit must target exact approved versions where required.
- The distinction between indicator `calculation_method` and methodology-version meaning must be explicit: formula/indicator calculation versus broader statistical production procedure.
- Similar indicator labels or codes do not automatically establish equivalence.

### 5.4 Unit identity and version

**Tables:** `research_catalogue_units`, `research_catalogue_unit_versions`

- Identity: `id`, stable `unit_code`, name, quantity dimension, status and creation timestamp.
- Version: `id`, `unit_id`, positive `version_number`, explicit definition, optional exact base-unit version, conversion factor/offset only where formally defined, and approval/validity metadata.
- Base-unit links must prove dimension compatibility and prevent cycles.
- Presence of a conversion factor does not authorise conversion.
- Initial comparison remains exact-unit-version match only; currency exchange is not generic unit conversion.

### 5.5 Geography system and version

**Tables:** `research_catalogue_geography_systems`, `research_catalogue_geography_versions`

- System row includes issuing authority, country scope, code-system identifier/version, status and source evidence as in the geography contract.
- Geography version includes exact system reference, authority-issued geography code, level, official name, optional parent geography version and validity.
- Code uniqueness is scoped by the issuing authority/system and validity semantics, never global by code alone.
- Parent geography must be in the same exact system edition.
- **Blocking ambiguity:** whether a system row is a stable system family or one exact edition remains unresolved under GOV-05. Do not implement the observation relationship until chosen.

### 5.6 Population identity and version

**Tables:** `research_catalogue_populations`, `research_catalogue_population_versions`

- Identity: `id`, stable `population_code`, display name and status.
- Version: `id`, `population_id`, positive `version_number`, definition, eligibility rules, age bounds, sex scope, residency scope, validity and approval.
- Structured age-bound representation requires a stable shape and validation; JSON must not conceal undefined semantics.
- Unknown, not supplied, not applicable, withheld and explicitly excluded must not be conflated.
- Population version links must be exact and immutable.

### 5.7 Methodology identity and version

**Tables:** `research_catalogue_methodologies`, `research_catalogue_methodology_versions`

- Identity: `id`, stable `methodology_code`, display name and identity status.
- Version: `id`, `methodology_id`, positive `version_number`, `methodology_type`, definition, sampling frame/method, weighting method, estimation method, validity and approval.
- Additional collection, processing, adjustment, uncertainty and limitation metadata are proposed logical refinements and require integrated review before column adoption.
- Methodology is not estimate type, indicator, population or unit.
- Missing method detail must remain unknown/not supplied/not applicable as evidenced; no inference from labels.
- Exact methodology version links are not proof of comparability.

## 6. VDC tenant relationship reconciliation

### 6.1 `research_external_sources`

Retain the existing tenant-owned source review record and its legacy reported fields. Future additive target includes:
- non-null `vdc_id`;
- optional exact `publication_release_id` during transition, required for new records only after approved cutover;
- immutable `catalogue_release_snapshot` once linked/used;
- local access classification, access-check result, private notes, local status and actor/time fields;
- composite tenant key `UNIQUE (id, vdc_id)`.

Unmatched legacy publisher/title/URL data remains tenant-local and unlinked. No publisher/release is inferred from free text alone.

### 6.2 `research_external_observations`

Retain the existing reported-value and source-evidence fields. Future additive target includes:
- non-null `vdc_id`;
- `source_id` with composite tenant FK;
- exact `publication_release_id` consistent with the source's selected release;
- optional exact `indicator_version_id`, `unit_version_id`, `population_version_id`, `methodology_version_id`;
- optional `geography_system_id` + `geography_version_id` exact pair;
- estimate type, reference period, numerator/denominator and uncertainty/suppression metadata only under approved applicability rules;
- immutable observation revision and extraction-time provenance snapshots.

Source-reported value, unit, indicator wording, geography, period, methodology notes, source locator, caveats and original citation remain preserved independently of canonical links.

### 6.3 `research_external_statistics_events`

- Non-null `vdc_id`.
- Tenant-owned append-only source/observation lifecycle events.
- Composite tenant FKs for related source and observation.
- UPDATE/DELETE blocked through all access paths.
- Does not store global shared-catalogue approval or correction events.

### 6.4 Comparison history tables — proposed physical relationship contract

These are the two existing target tables in the 17-table inventory. This section refines their relationships without adding a rule-set catalogue table or authorising implementation.

**`research_external_comparisons` — one immutable pairwise decision**

| Field | Proposed purpose / constraint |
|---|---|
| `id` | UUID primary key |
| `vdc_id` | Mandatory tenant owner |
| `rule_set_code`, `rule_set_version` | Exact immutable comparison-rule identity; version positive; rule definition must be retrievable and immutable. Whether definitions are embedded/versioned in code or stored as a separate shared artefact remains an implementation decision; do not invent a third table in this scope |
| `decision_status` | Controlled outcome, separating allowed/blocked from execution error; exact vocabulary to be frozen |
| `issue_codes`, `explanation_snapshot` | Immutable ordered issue-code and human-readable explanation snapshot returned for this decision |
| `input_snapshot` | Schema-versioned, server-generated JSON snapshot of comparison-relevant values and rule inputs; must not replace explicit FK columns below |
| `actor_user_id`, `decided_at` | Actor derived from authenticated session; server timestamp |
| `created_at` | Server timestamp; no caller-supplied time |

Required constraints:
- Primary key `id`; composite tenant key `UNIQUE (id, vdc_id)`.
- All writes through a trusted RPC that derives actor and tenant authorisation; no direct client INSERT/UPDATE/DELETE.
- Immutable after creation. A changed input or re-evaluation creates a new decision record; it does not rewrite an earlier decision.
- Exactly two distinct comparison-item rows per completed pairwise decision. Enforce atomically in the trusted transaction and with a deferred database constraint/trigger; an ordinary row CHECK cannot count child rows safely.
- `decision_status` must distinguish a valid negative eligibility result from a technical failure. Failed RPC execution must not leave a partial comparison header or orphan item.

**`research_external_comparison_items` — exactly two immutable observation inputs**

| Field | Proposed purpose / constraint |
|---|---|
| `id` | UUID primary key |
| `comparison_id`, `vdc_id` | Composite FK to comparison `(id, vdc_id)` |
| `observation_id`, `observation_revision_number`, `vdc_id` | Exact immutable observation revision; candidate FK target `(id, revision_number, vdc_id)` |
| `source_id` | Exact tenant source-review record used by this observation revision; composite FK `(source_id, vdc_id)` |
| `publication_release_id` | Exact shared publication release used at extraction; target PK name remains subject to CR-01 |
| `indicator_version_id`, `unit_version_id`, `population_version_id`, `methodology_version_id` | Nullable exact approved catalogue versions actually used by the decision; never infer or substitute latest |
| `geography_system_id`, `geography_version_id` | Nullable exact same-edition pair; both null or both present |
| `item_snapshot` | Immutable schema-versioned snapshot of reported values, original labels, periods, estimate-quality metadata and canonical links actually evaluated |

Required constraints:
- Composite tenant FKs include `vdc_id`; no cross-VDC comparison is permitted.
- Add a unique observation revision target such as `UNIQUE (id, revision_number, vdc_id)` on the observation table if that is the final revision representation. The item FK must target that exact triple. If revisions instead receive their own immutable row ID, reference that ID and retain tenant scoping.
- Each comparison must contain two distinct observation revisions; duplicate observation/revision membership is forbidden.
- `publication_release_id` must agree with the source row and immutable extraction snapshot. The source and observation must be the same VDC.
- Exact catalogue references use RESTRICT/NO ACTION. If the child stores only a version UUID, a simple FK proves that exact row exists; where it stores both parent and version IDs, a composite FK proves they belong together.
- Geography system/version pair is both-null-or-both-present and must target the same exact edition.
- Items and snapshots are immutable after decision creation; no cascading deletion.
- Private VDC notes, internal reviewer comments and unrelated tenant events must not be copied into a comparison snapshot or exposed to another VDC.

**Decision reproducibility requirements**

A persisted decision must be reproducible from the two exact observation revisions, exact catalogue versions, exact publication-release evidence, rule-set code/version and immutable issue/explanation snapshot. It records eligibility only; it does not combine values, perform unit conversion, roll up geography, harmonise periods, infer population equivalence or establish substantive indicator equivalence.

**Still unresolved before SQL:** final key convention (CR-01); whether observation revision identity is a row ID or `(id, revision_number, vdc_id)`; exact rule-set definition storage and version authority; item-level versus header-level placement for shared metadata; nullability/applicability of each canonical reference; GOV-05 geography edition authority; GOV-08 visibility; and governance over who may persist a comparison. The design above is a proposal, not a frozen schema.


## 7. Observation provenance model

Each observation's information must be classified into four separate groups:

| Group | Examples | Mutation rule |
|---|---|---|
| Source-reported facts | Original indicator label/definition, value, unit, geography label/code, period, method text, numerator/denominator, caveats, locator | Preserve as reported; correction creates a new observation revision or explicit source correction history |
| Extraction-time source snapshot | Exact publisher/release citation, release URL/title/date/licence metadata captured at extraction | Immutable historical snapshot |
| Canonical references | Exact indicator/unit/population/methodology/geography version IDs | Optional, evidence-backed, explicitly remappable with audit; never auto-latest |
| VDC-private decisions | Access checks, relevance notes, quality review, approval/rejection, intended report use | Tenant-only, permission controlled and separately evented |

A later catalogue correction must not rewrite a source snapshot or historical observation. A new mapping must retain prior and new canonical references, actor, time, reason and evidence in an approved audit mechanism.

## 8. Estimate type, methodology and unit semantics

### 8.1 Estimate type versus methodology

- `estimate_type` is the nature of the reported result.
- `methodology_type` describes the methodological family/procedure.
- A sample estimate is not a sampling method.
- A modelled estimate is not a model specification.
- An administrative count does not establish register completeness or adjustment method.
- Neither field is inferred from the other.

Controlled vocabularies and field applicability remain governed by GOV-07.

### 8.2 Indicator calculation versus methodology

Indicator `calculation_method` describes how the indicator's numerator, denominator or formula defines the measure. A methodology version describes the wider production process, including collection, sampling, weighting, estimation, processing and uncertainty. Similar text in both fields must be intentional and separately sourced.

### 8.3 Unit dimension and measure

Unit version and quantity dimension must be coherent with the indicator and observation measure. The observation's actual unit must either match the indicator's default exact unit version or be allowed by a separately reviewed rule. A unit match alone is not proof of indicator comparability. Currency conversion remains outside generic unit conversion.

## 9. Lifecycle and effective-date reconciliation

Do not force all domains into one enum. Use separate conceptual state dimensions:

1. identity availability/dispute state;
2. version workflow/approval state;
3. publication state for release snapshots;
4. historical/deprecation/withdrawal state and its effect on new versus historical links.

Each domain requires an explicit allowed-state transition table before implementation. A verified publisher is not the same state as a published release; an active unit identity does not make every unit version approved.

Effective dates are distinct from creation, approval and publication timestamps. Before SQL, each domain must specify:
- inclusive, exclusive or half-open interval semantics;
- null start/end meaning;
- whether overlaps are allowed;
- treatment of retroactive corrections;
- whether multiple undated versions can coexist;
- evidence required for validity dates;
- whether deprecated/withdrawn versions remain resolvable for historical observations.

Do not use `created_at` as an effective date or add a guessed no-overlap constraint.

## 10. Actor provenance and audit separation

Two audit domains are required:

- **Tenant event history:** source/observation lifecycle and VDC-owned decisions, scoped by `vdc_id`.
- **Shared catalogue audit:** global publisher/release/indicator/unit/geography/population/methodology proposals, verification, approval, correction, deprecation and withdrawal.

Shared catalogue audit is absent from the current 17-table blueprint and is a blocking design gap. Before SQL authoring, specify whether it will be a new table or another explicitly governed immutable mechanism, with:
- entity and exact version identity;
- action and prior/new state;
- trusted actor subject and timestamp;
- reason and supporting evidence;
- correlation to approval/correction;
- read access, retention, backup and correction policy.

Do not use `updated_at`/`updated_by` as an audit trail. Do not store global catalogue events in a VDC's tenant event table. Actor identity must be derived from trusted server authentication, not client-supplied actor IDs.

## 11. Security and RLS design invariants

These are requirements for a future separately reviewed security design, not current policies:

- Shared catalogue tables are not writable by VDC roles or ordinary authenticated clients.
- Shared reads follow GOV-03 and published/approved state rules.
- Tenant tables have non-null `vdc_id`; tenant-to-tenant FKs include `vdc_id`.
- Tenant policies use the existing VDC permission engine only after each permission and role mapping is reviewed.
- Caller-supplied `vdc_id` is a target selector, never proof of membership.
- Cross-tenant IDs return non-enumerating denial/not-found behaviour.
- Private notes, draft decisions and actor histories are not exposed through shared references.
- Table RLS alone is insufficient; views, functions, grants, sequences, Storage, Realtime and export paths require independent tests.
- No new permission or role assignment is authorised by this document.

## 12. RPC and application contract boundaries

The blueprint's proposed future RPC list remains a planning inventory, not an implementation authorisation. Before SQL, each RPC requires a stable signature and a written contract for:
- authenticated actor and VDC scope;
- permission code and separation of duties;
- input validation and exact FK consistency;
- state transition and reason requirements;
- idempotency/concurrency behaviour;
- audit event creation in the correct ownership domain;
- non-enumerating error behaviour;
- return shape and backward compatibility;
- test coverage for direct API and bypass paths.

No client may directly mutate approved shared catalogue rows, tenant event history or persisted comparison snapshots.

## 13. Migration inventory and preflight reconciliation

| Item | Reviewed current SQL draft state | Reconciled target |
|---|---|---|
| Shared catalogue tables | 0 of 12 present in reviewed drafts | 12 proposed |
| Tenant source/observation/events | 3 present | Retain and extend additively |
| Comparison history | 0 of 2 present | 2 proposed |
| Total target tables | 3 present; 14 absent | 17 total |

Existing draft function inventory:
- 10 lifecycle functions;
- 2 comparison functions;
- 1 event immutability trigger function.

The future v2 RPCs in the blueprint are additional proposed work and must not be conflated with the existing 13-function/trigger-function inventory.

Migration sequence remains conditional:
1. Resolve governance and authority.
2. Freeze the integrated schema and relationship dictionary.
3. Specify shared audit.
4. Complete source/observation provenance and comparison contracts.
5. Write disposable SQL and adversarial tests.
6. Validate Auth/PostgREST/RLS/grants and bypass paths locally.
7. Re-run migration preflight, performance and backup/restore review.
8. Obtain explicit approval before any hosted deployment proposal.

## 14. Blocking decision register

The following remain unresolved; this reconciliation makes no policy decisions:

- GOV-01 shared catalogue owner, curator authority and global audit accountability.
- GOV-02 proposer, verifier, reviewer, approver separation and transitions.
- GOV-03 shared catalogue read visibility.
- GOV-04 licence, attribution, extraction, display and redistribution rights.
- GOV-05 geography authority, system-family/edition semantics and crosswalk governance.
- GOV-06 canonical indicator identity/version approval and mapping evidence.
- GOV-07 estimate-type-specific metadata, uncertainty, suppression and precision applicability.
- GOV-08 VDC permissions for private notes, drafts, comparisons and audit history.
- GOV-09 authority to persist and approve comparison decisions.
- GOV-10 corrections, withdrawals and historical citations.
- GOV-11 independent shared-publication and VDC-review state machines.
- GOV-12 VDC comparison/audit retention and access; shared-catalogue audit policy is separately unresolved.

Additional technical blockers:
- Final primary-key naming convention must be approved and applied consistently; this document proposes `id`.
- Geography family/edition model unresolved.
- Composite key definitions and exact FK column map not yet frozen.
- Lifecycle states/transitions not fully specified.
- Effective-date/null/overlap semantics unresolved.
- Shared audit storage and retention unresolved.
- Provenance snapshot field matrix not yet frozen.
- Comparison input snapshot location and schema not yet frozen.
- Unit dimension/indicator measure compatibility rules incomplete.
- Population structured-field/missingness semantics incomplete.
- Methodology controlled vocabulary and estimate-type applicability incomplete.
- RLS/grants and RPC contracts need independent security review and tests.

## 15. Future adversarial verification checklist

These tests are required before migration readiness can be reconsidered. They are not claimed to exist or pass.

### Catalogue identity and versioning
1. Duplicate stable codes are rejected under approved normalization rules.
2. Version numbers are positive, unique within parent, and safe under concurrent creation.
3. Same version number under different parent identities is allowed.
4. Composite FKs reject exact-version/parent mismatches.
5. Referenced identities and versions cannot be cascade-deleted.
6. Publication lineage cannot cross publisher or publication family.
7. Geography parent links cannot cross system editions.
8. Unit base links cannot cross dimensions, self-reference or form cycles.

### Lifecycle, dates and audit
9. Unapproved definitions are not exposed as approved catalogue data.
10. Approved semantic snapshots cannot be mutated through table, view, RPC, Realtime, export or Storage paths.
11. Deprecated/withdrawn definitions remain historically resolvable under approved policy.
12. Date boundaries, null endpoints and overlap behaviour follow the approved convention.
13. Consequential transitions require trusted actor, timestamp, reason and prior/new state.
14. Client-supplied actor IDs cannot forge audit provenance.
15. Shared catalogue events cannot be read or changed through tenant-only event permissions.

### Provenance and tenant isolation
16. Observation release must match the VDC source-review release.
17. Geography system and geography-version IDs are both null or a valid exact pair.
18. Observation source FK cannot cross VDC boundaries.
19. Source-reported fields and extraction snapshots survive canonical catalogue correction unchanged.
20. Null canonical references remain unmapped; no fuzzy/default-latest mapping occurs.
21. VDC A cannot read, link, compare or mutate VDC B's private source/observation/comparison records.
22. Shared catalogue references do not expose tenant-private notes or review decisions.

### Comparison safety
23. Comparison items pin exact observation revisions.
24. Comparison decisions pin all exact canonical version IDs used and the rule-set version.
25. Different canonical versions are not automatically treated as equivalent.
26. Missing or incompatible required metadata blocks comparison with stable issue codes.
27. A rule-set or catalogue correction does not rewrite historical decisions.
28. Technical eligibility cannot be presented as formal VDC approval without the approved decision workflow.

## 16. Readiness assessment

| Readiness gate | Result | Reason |
|---|---|---|
| Target table inventory | <b>Reconciled as proposal</b> | 17 tables retained |
| Table/PK naming | <b>Proposed, not frozen</b> | `id` convention proposed; contract alignment remains |
| Exact-version relationships | <b>Incomplete</b> | Composite FK details need final domain matrix |
| Geography authority model | <b>Blocked</b> | GOV-05 unresolved |
| Lifecycle and effective dates | <b>Incomplete</b> | State and interval policies unresolved |
| Provenance and audit | <b>Blocked</b> | Shared audit and complete snapshot contract absent |
| Comparison persistence | <b>Incomplete</b> | Exact input snapshot schema and approval unresolved |
| Governance and security | <b>Blocked</b> | GOV-01 through GOV-12 remain open |
| Local adversarial tests | <b>Not yet demonstrated for target schema</b> | Proposed future schema not implemented |
| Migration readiness | <b>NOT READY</b> | Multiple blocking gates remain |

## 17. Explicit non-actions

This document:
- does not modify the additive migration blueprint or individual domain contracts;
- does not resolve governance decisions;
- does not add or remove any target table;
- does not author executable SQL or create files under `supabase/migrations/`;
- does not alter a database, role, grant, RLS policy, trigger, RPC or permission;
- does not connect to or modify hosted Supabase;
- does not import or backfill real data;
- does not deploy Research & Statistics functionality;
- does not change PR #14's open/draft state or merge it.

**Reconciliation result: STRUCTURAL MAP CONSOLIDATED — GOVERNANCE, SECURITY AND IMPLEMENTATION GATES REMAIN OPEN.**

## 18. Change log

- 5 December 2026: initial integrated reconciliation proposal created from the current blueprint, field mapping, six domain contracts, cross-contract consistency review, governance register and migration preflight.
- 5 December 2026: relationship-level audit refined after confirming the population and methodology contracts; their composite parent/version patterns are now recorded as proposed rather than incorrectly marked absent.
- Retained the 17-table target inventory and proposed one `id` primary-key convention for future alignment.
- Recorded exact-version, tenant, provenance, comparison and audit invariants without authoring SQL.


## 19. Geography system identity versus edition decision proposal

A separate decision proposal now documents three alternatives for GOV-05:
- Option A: retain two geography tables and interpret each system row as one exact edition;
- Option B: model stable system family and exact edition as separate records (preferred engineering model, not approved);
- Option C: embed edition identity in geography entity rows (not recommended).

The proposal is at `docs/research-external-statistics-geography-system-identity-edition-decision-proposal.md`. No option is approved. The existing 17-table inventory remains unchanged until an authorised decision is recorded. If Option B is approved, the target inventory would become 18 tables (13 shared, 5 tenant-owned) and the geography, observation, comparison, field-mapping, RLS/RPC and preflight contracts must all be revised together.

GOV-05 remains open. The geography relationship is not ready to freeze, and migration readiness remains NOT READY.


## 20. Branch-verified shared audit and source-provenance review (5 December 2026)

This section records a direct inspection of the current PR #14 head branch files, including the three external-statistics SQL drafts, the separate study-management RPC draft, the governance register and the migration preflight. It is a static source review only; it is not database introspection or a runtime test.

### 20.1 Existing audit/event infrastructure and boundary

The reviewed external-statistics drafts create one tenant-owned append-only table, `research_external_statistics_events`. Its event targets are a VDC source or a VDC observation, exactly one target per event after the lifecycle patch. The event rows carry `vdc_id`, actor identity and event metadata; direct client writes are revoked and UPDATE/DELETE are rejected by an immutability trigger. This is suitable as a proposed tenant workflow ledger, subject to the existing local integration evidence and final schema review.

The branch also contains `research_study_events` in the separate study-management draft. That ledger is scoped to VDC study configuration and is not a shared-catalogue curation ledger.

**No shared-catalogue audit table, global catalogue event stream, or shared-catalogue curation RPC is present in the reviewed external-statistics drafts.** The branch's tenant event ledger must not be repurposed as a global ledger: shared publisher/release/indicator/unit/geography/population/methodology approvals, corrections, suspensions and withdrawals have platform-wide ownership and access semantics. The existing 17-table target inventory remains unchanged. A shared audit mechanism is a separately governed design requirement; do not silently add an eighteenth table or assume an existing tenant event table satisfies it.

Before schema freeze, the shared-audit design must define at minimum: event identity and entity/version target; trusted actor/service identity; action, prior/new state and reason; evidence/reference and timestamp; append-only enforcement; correction/withdrawal lineage; read access and redaction; retention/legal hold/backup expiry; transactional coupling to each consequential catalogue transition; and recovery/reconciliation behaviour. Whether this is a dedicated table, a governed event service, or another approved mechanism is an explicit architecture and governance decision, not settled here.

### 20.2 Source metadata mutation and historical attribution

The current tenant source draft stores publisher, title, URL, terms and coverage metadata directly on `research_external_sources`. The lifecycle draft exposes `research_external_update_source_metadata`, which updates those fields in place and records before/after values in the tenant event ledger. That is auditable change history, but it does **not** make the source row immutable and does not by itself pin the exact publication release used by an observation.

The integrated future model already proposes an exact shared `publication_release_id` plus server-generated immutable `catalogue_release_snapshot`. Direct branch inspection confirms those fields and the shared release catalogue are not yet implemented in the reviewed SQL drafts. Therefore the current source metadata update RPC must not be treated as sufficient historical provenance.

Required future invariant: once an observation is submitted against a source, the source's extraction-time release identity and snapshot used by that observation must remain immutable for that observation revision. A later source metadata correction must create a separately auditable source metadata revision or new source-review selection; it must not rewrite the old observation's citation, release identity, source-reported facts or snapshot. If source-level current selection changes, prior observation revisions continue to reference the exact prior release and immutable snapshot. A corrected/withdrawn shared release triggers a governed notice/re-review workflow; it does not silently rewrite or auto-approve any VDC observation.

Before SQL, choose and specify one enforceable strategy: immutable source metadata versions; immutable observation-level snapshots plus a controlled current-source pointer; or a combination. Define exact version keys, transactional consistency between source selection and observation submission, RPC-only mutation, and tests for concurrent changes, correction, withdrawal and historical display. The current before/after JSON event is useful evidence but is not a substitute for an immutable extraction snapshot.

### 20.3 Branch-verified readiness conclusion

- Tenant source/observation workflow event ledger: present in draft, tenant-scoped and append-only by proposed trigger.
- Study-management event ledger: present in a separate VDC study workflow draft; not shared-catalogue audit.
- Shared-catalogue audit: absent from reviewed SQL drafts; design and governance blocker.
- Shared publisher/release and canonical catalogue tables: absent from reviewed external-statistics SQL drafts.
- Immutable source release linkage/snapshot: proposed in documentation, absent from reviewed SQL drafts.
- Source metadata mutation: implemented as an auditable in-place update in the draft; insufficient alone for immutable historical attribution.
- No evidence from this review authorises new table inventory, SQL migration, role/permission assignment, hosted database change or deployment.

**Result: branch inspection complete; shared audit and immutable provenance remain blocking design gates. Migration readiness remains NOT READY.**
