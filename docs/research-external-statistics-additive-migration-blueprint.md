# External statistics hybrid catalogue — additive migration blueprint

**Status:** Proposed design only — not an executable migration and not approved for deployment.  
**Branch:** `feature/research-community-intelligence-foundation`  
**Date:** 5 December 2026  
**Prerequisites:** Field mapping, hybrid ownership/RLS review, and passing synthetic PostgreSQL + local Supabase Auth/PostgREST tests.  
**Hard boundary:** No hosted Supabase changes, no respondent collection, no public release, no PR merge.

## 1. Purpose and design constraints

This blueprint converts the current VDC-owned external statistics register into a hybrid model:

- A shared, versioned reference catalogue stores reusable publisher, publication-release, indicator, unit, geography, population, and methodology definitions.
- Each VDC retains ownership of its source selections, access checks, private notes, observations, review decisions, comparisons, and audit trail.
- Existing VDC permissions remain tenant-scoped. None grants authority to edit shared catalogue records.
- Observed values and source-reported labels are preserved as reported. Canonical references supplement rather than overwrite source facts.
- Missing metadata blocks a comparison when required; no conversion, imputation, geography roll-up, denominator substitution, or statistical harmonisation is inferred.

The existing register/lifecycle/comparison SQL remains the tested baseline. This blueprint is a future additive target and does not claim that these proposed tables or fields currently exist.

## 2. Target table inventory and ownership

| Proposed table | Scope | Mutability / version rule |
|---|---|---|
| `research_catalogue_publishers` | Shared | Stable publisher identity; changes to verified identity details are audited |
| `research_catalogue_publication_releases` | Shared | Immutable release snapshots; corrections create a new release/version |
| `research_catalogue_indicators` | Shared | Stable indicator identity |
| `research_catalogue_indicator_versions` | Shared | Immutable, numbered definition versions |
| `research_catalogue_units` | Shared | Stable unit identity |
| `research_catalogue_unit_versions` | Shared | Immutable unit definition versions |
| `research_catalogue_geography_systems` | Shared | Stable authority/code-system identity |
| `research_catalogue_geography_versions` | Shared | Versioned geography entities and validity dates |
| `research_catalogue_populations` | Shared | Stable population concept identity |
| `research_catalogue_population_versions` | Shared | Immutable population definition versions |
| `research_catalogue_methodologies` | Shared | Stable methodology identity |
| `research_catalogue_methodology_versions` | Shared | Immutable methodology definition versions |
| `research_external_sources` | VDC tenant | VDC source review/selection; local status and private notes |
| `research_external_observations` | VDC tenant | VDC-owned reported observation and workflow |
| `research_external_statistics_events` | VDC tenant | Append-only source/observation lifecycle events |
| `research_external_comparisons` | VDC tenant | Append-only comparison decision snapshot |
| `research_external_comparison_items` | VDC tenant | Immutable observation-revision membership in a comparison |

Every tenant table must contain non-null `vdc_id`. Tenant-to-tenant foreign keys must include `vdc_id`. Shared catalogue foreign keys may use global IDs, but every RPC must validate that the selected publication, indicator, and definitions are the intended versions.

## 3. Proposed field-level schema

The SQL types below use PostgreSQL/Supabase conventions. Length limits, controlled vocabularies, and check constraints are mandatory unless a later reviewed specification explicitly changes them.

### 3.1 Shared publisher identity

**`research_catalogue_publishers`**

| Field | Type | Null? | Rule / purpose |
|---|---|---:|---|
| `id` | uuid | No | PK, generated |
| `publisher_code` | text | No | Unique stable code, trimmed, max 100 |
| `display_name` | text | No | Verified publisher name, max 250 |
| `publisher_type` | text | No | Controlled vocabulary; statistical agency, government body, intergovernmental organisation, academic institution, research organisation, other |
| `official_domain` | text | Yes | Normalised host/domain only; verified before approved state |
| `country_code` | text | Yes | ISO 3166-1 alpha-2 where applicable; not inferred |
| `verification_status` | text | No | `pending`, `verified`, `rejected`, `withdrawn` |
| `created_at` | timestamptz | No | Server timestamp |
| `created_by` | uuid | Yes | Platform-controlled actor reference; nullable only for controlled initial import |
| `updated_at` | timestamptz | No | Server-maintained |

Unique: `publisher_code`; optional unique normalised `official_domain` only if governance confirms one publisher per domain is safe. Do not enforce that assumption by default.

### 3.2 Shared publication release snapshots

**`research_catalogue_publication_releases`**

| Field | Type | Null? | Rule / purpose |
|---|---|---:|---|
| `id` | uuid | No | PK |
| `publisher_id` | uuid | No | FK to publisher |
| `publication_code` | text | No | Stable publication family code |
| `version_number` | integer | No | Positive, unique per publisher/publication family |
| `title` | text | No | Exact release title, max 500 |
| `publication_type` | text | No | Controlled report/dataset/API/dashboard/census/survey/bulletin/other |
| `release_date` | date | Yes | Publisher-stated date; unknown remains null |
| `canonical_url` | text | No | HTTPS/HTTP URL captured for this release |
| `metadata_url` | text | Yes | Release metadata URL |
| `terms_summary` | text | Yes | Short factual terms summary |
| `terms_url` | text | Yes | Exact terms/licence URL |
| `licence_identifier` | text | Yes | SPDX or other recognised identifier only when verified |
| `access_classification` | text | No | Public, registration-required, licensed, restricted, unknown |
| `publisher_coverage` | text | Yes | Publisher-declared coverage only |
| `publisher_limitations` | text | Yes | Publisher-declared limitations only |
| `publication_status` | text | No | `pending_review`, `published`, `corrected`, `withdrawn` |
| `supersedes_release_id` | uuid | Yes | FK to prior release in same publication family |
| `verified_at` | timestamptz | Yes | Verification timestamp |
| `created_at` | timestamptz | No | Server timestamp |
| `created_by` | uuid | Yes | Platform-curated provenance |

Unique: `(publisher_id, publication_code, version_number)`. Releases are immutable after publication. A correction, changed URL, changed terms, or withdrawal creates a new version/status record; it never rewrites the metadata snapshot used by an existing observation.

### 3.3 Canonical indicator and version

**`research_catalogue_indicators`**

| Field | Type | Null? | Rule / purpose |
|---|---|---:|---|
| `id` | uuid | No | Stable indicator identity |
| `indicator_code` | text | No | Unique stable code |
| `preferred_name` | text | No | Short canonical label |
| `domain` | text | No | Controlled broad subject domain |
| `status` | text | No | Active, deprecated, withdrawn |
| `created_at` | timestamptz | No | Server timestamp |

**`research_catalogue_indicator_versions`**

| Field | Type | Null? | Rule / purpose |
|---|---|---:|---|
| `id` | uuid | No | PK |
| `indicator_id` | uuid | No | FK to stable indicator |
| `version_number` | integer | No | Positive, unique per indicator |
| `definition` | text | No | Full operational definition |
| `numerator_definition` | text | Yes | Exact numerator concept and inclusion rules |
| `denominator_definition` | text | Yes | Exact denominator concept and eligibility rules |
| `calculation_method` | text | Yes | Formula / aggregation rule |
| `reference_population_version_id` | uuid | Yes | FK to versioned population if applicable |
| `default_unit_version_id` | uuid | Yes | FK to unit version; no implicit unit assumption |
| `valid_from` | date | Yes | Definition effective date |
| `valid_to` | date | Yes | End date; must be >= valid_from |
| `change_summary` | text | No | Why this version differs |
| `approval_status` | text | No | Pending, approved, deprecated |
| `created_at` | timestamptz | No | Server timestamp |

Unique: `(indicator_id, version_number)`. Indicator versions are immutable after approval. A revised definition creates a new version; older observations remain linked to the exact version originally used. Similar labels do not establish equivalence.

### 3.4 Unit catalogue and unit versions

**`research_catalogue_units`**: `id uuid PK`, `unit_code text UNIQUE NOT NULL`, `unit_name text NOT NULL`, `quantity_dimension text NOT NULL`, `status text NOT NULL`, `created_at timestamptz NOT NULL`.

**`research_catalogue_unit_versions`**:

| Field | Type | Null? | Rule / purpose |
|---|---|---:|---|
| `id` | uuid | No | PK |
| `unit_id` | uuid | No | FK to stable unit |
| `version_number` | integer | No | Positive, unique per unit |
| `symbol` | text | No | Display symbol |
| `definition` | text | No | Explicit unit meaning |
| `quantity_dimension` | text | No | Count, mass, volume, time, currency, rate, index, etc. |
| `base_unit_version_id` | uuid | Yes | Optional exact base unit version |
| `conversion_factor_to_base` | numeric(30,12) | Yes | Positive; only for formally defined conversions |
| `conversion_offset_to_base` | numeric(30,12) | Yes | Only where the unit definition requires an offset |
| `approval_status` | text | No | Pending, approved, deprecated |
| `created_at` | timestamptz | No | Server timestamp |

No conversion is performed merely because a factor exists. Conversion support requires a separate approved calculation contract, compatible dimensions, and precision/rounding tests. The initial comparison RPC continues exact-match-only behaviour.

### 3.5 Geography authority and versioned geography entities

**`research_catalogue_geography_systems`**: `id uuid PK`, `system_code text UNIQUE NOT NULL`, `authority_name text NOT NULL`, `country_code text NULL`, `system_version text NOT NULL`, `source_url text NULL`, `status text NOT NULL`, `created_at timestamptz NOT NULL`.

**`research_catalogue_geography_versions`**:

| Field | Type | Null? | Rule / purpose |
|---|---|---:|---|
| `id` | uuid | No | PK |
| `system_id` | uuid | No | FK to code system |
| `geography_code` | text | No | Exact authority-issued code |
| `geography_level` | text | No | Controlled level |
| `official_name` | text | No | Authority-published name |
| `parent_geography_version_id` | uuid | Yes | Parent within same system/version |
| `valid_from` | date | Yes | Authority effective date |
| `valid_to` | date | Yes | Must be >= valid_from |
| `geometry_reference` | text | Yes | Optional external geometry identifier, not raw geometry in v1 |
| `approval_status` | text | No | Pending, approved, deprecated |
| `created_at` | timestamptz | No | Server timestamp |

Unique: `(system_id, geography_code, valid_from)` with a carefully designed null-date uniqueness rule. Do not assume codes are globally unique across authorities. Settlement/village links require explicit verification; never infer a village match from a similar name.

### 3.6 Population and methodology dictionaries

**`research_catalogue_populations`** stable identity: `id uuid PK`, `population_code text UNIQUE NOT NULL`, `display_name text NOT NULL`, `status text NOT NULL`.

**`research_catalogue_population_versions`**: `id uuid PK`, `population_id uuid NOT NULL FK`, `version_number integer NOT NULL CHECK > 0`, `definition text NOT NULL`, `eligibility_rules text NULL`, `age_bounds jsonb NULL`, `sex_scope text NULL`, `residency_scope text NULL`, `valid_from date NULL`, `valid_to date NULL`, `approval_status text NOT NULL`, `created_at timestamptz NOT NULL`. Validate the JSON shape if age bounds are adopted; do not use JSON to avoid defining a stable population schema.

**`research_catalogue_methodologies`** stable identity: `id uuid PK`, `methodology_code text UNIQUE NOT NULL`, `display_name text NOT NULL`, `status text NOT NULL`.

**`research_catalogue_methodology_versions`**: `id uuid PK`, `methodology_id uuid NOT NULL FK`, `version_number integer NOT NULL CHECK > 0`, `methodology_type text NOT NULL`, `definition text NOT NULL`, `sampling_frame text NULL`, `sampling_method text NULL`, `weighting_method text NULL`, `estimation_method text NULL`, `valid_from date NULL`, `valid_to date NULL`, `approval_status text NOT NULL`, `created_at timestamptz NOT NULL`.

Each version table has unique `(stable_id, version_number)`, immutable approved rows, and a validity-period check.

### 3.7 VDC source review extension

Retain `research_external_sources` as the VDC-owned source-review record. Additive target fields:

| Field | Type | Null? | Rule / purpose |
|---|---|---:|---|
| `publication_release_id` | uuid | Yes during transition; No after backfill/validation | FK to exact shared release |
| `local_access_result` | text | No after migration | Accessible, registration_required, licence_required, inaccessible, unknown |
| `local_access_checked_at` | timestamptz | Yes | Per-VDC check time |
| `local_access_checked_by` | uuid | Yes | Auth actor |
| `local_relevance_notes` | text | Yes | Private VDC assessment |
| `local_quality_notes` | text | Yes | Private VDC assessment |
| `catalogue_release_snapshot` | jsonb | No after backfill | Immutable minimal release citation snapshot for provenance |

Existing fields `publisher`, `title`, `source_type`, `access_classification`, `source_url`, `metadata_url`, `terms_summary`, `terms_url`, `update_frequency`, `coverage_notes`, `limitations`, `status`, and local check/actor timestamps must not be dropped in the same migration. First reconcile each legacy value with the exact shared release. Unmatched values remain VDC-local and unlinked; do not fabricate a shared catalogue match.

Composite tenant key remains `(id,vdc_id)`. Add an index on `(vdc_id,publication_release_id)`. Enforce immutability of the release snapshot after the first observation links to the source. Local access check changes remain tenant-scoped and evented.

### 3.8 VDC observation extension

Retain all source-reported fields and workflow/revision fields. Add:

| Field | Type | Null? | Rule / purpose |
|---|---|---:|---|
| `publication_release_id` | uuid | Yes during transition; No for newly submitted records after cutover | Exact shared release FK |
| `indicator_version_id` | uuid | Yes | Canonical indicator version; null means unmapped, never guessed |
| `unit_version_id` | uuid | Yes | Exact unit definition version |
| `numerator_definition_snapshot` | text | Yes | Definition used for this observation, if applicable |
| `denominator_definition_snapshot` | text | Yes | Definition used, if applicable |
| `population_version_id` | uuid | Yes | Exact population definition |
| `methodology_version_id` | uuid | Yes | Exact methodology version |
| `geography_system_id` | uuid | Yes | Authority/code system |
| `geography_version_id` | uuid | Yes | Exact geography entity version |
| `estimate_type` | text | Yes | Census, sample estimate, administrative count, modelled estimate, rate, index, other |
| `standard_error` | numeric(30,12) | Yes | Non-negative; only where supplied/derivable under an approved method |
| `confidence_level` | numeric(7,4) | Yes | Strictly between 0 and 100 |
| `confidence_interval_lower` | numeric(30,12) | Yes | Must be <= upper when both supplied |
| `confidence_interval_upper` | numeric(30,12) | Yes | Must be >= lower when both supplied |
| `margin_of_error` | numeric(30,12) | Yes | Non-negative |
| `suppression_status` | text | No after migration | Not_suppressed, suppressed, not_reported, unknown |
| `source_precision` | integer | Yes | Non-negative decimal places only if source precision is explicit |
| `source_value_text_snapshot` | text | Yes | Exact display value as published |
| `comparison_metadata_version` | integer | No | Version of comparison contract used to qualify metadata |

The original `indicator_code`, `indicator_name`, `indicator_definition`, `original_value`, `numeric_value`, `unit`, `numerator`, `denominator`, geography labels/codes, period fields, evidence/methodology notes, source locator, caveats, quality notes, and source link remain as reported snapshots. Never replace them with catalogue names or values.

The current comparison metadata fields `canonical_unit_code`, `unit_scale`, `reference_period_type`, `target_population`, and `methodology_code` remain during transition. A later version may reference the corresponding version IDs, but must not drop the old fields until all dependent code, historical records, and tests have been migrated.

### 3.9 Persisted comparison decisions

**`research_external_comparisons`** (tenant-owned, append-only):

| Field | Type | Null? | Rule / purpose |
|---|---|---:|---|
| `id` | uuid | No | PK |
| `vdc_id` | uuid | No | Tenant FK |
| `rule_set_code` | text | No | Stable comparison contract identifier |
| `rule_set_version` | integer | No | Positive version; immutable |
| `comparison_allowed` | boolean | No | Result only, not proof of causal/statistical equivalence |
| `issue_codes` | text[] | No | Stable machine-readable issues; empty only when gate passes |
| `explanation_snapshot` | text | No | Human-readable result explanation |
| `created_by` | uuid | No | Derived from auth.uid() |
| `created_at` | timestamptz | No | Server timestamp |
| `supersedes_comparison_id` | uuid | Yes | Same-VDC FK for rerun/reassessment |

**`research_external_comparison_items`**:

- `id uuid PK`
- `vdc_id uuid NOT NULL`
- `comparison_id uuid NOT NULL`
- `observation_id uuid NOT NULL`
- `observation_revision_number integer NOT NULL CHECK > 0`
- `observation_snapshot jsonb NOT NULL` — minimal, immutable comparison-relevant field snapshot, no private notes beyond permitted reviewers
- Unique `(comparison_id,observation_id,observation_revision_number)`
- Composite FK `(comparison_id,vdc_id)` and `(observation_id,vdc_id)`

Comparison records are append-only. A changed observation revision or rule-set version creates a new comparison record; old results remain reproducible. The initial RPC remains a pairwise exact-match gate. Multi-observation comparison must be a separately specified feature.

## 4. Constraints, keys, and indexes

### Required keys and integrity

1. UUID primary keys for all records.
2. Unique stable codes on shared identity tables.
3. Unique `(identity_id,version_number)` for all version tables.
4. Composite tenant keys `UNIQUE(id,vdc_id)` on tenant entities referenced by other tenant entities.
5. Composite tenant foreign keys for source, observation, event, comparison, and comparison-item relations.
6. `ON DELETE RESTRICT` for provenance, catalogue version, observation, comparison, and audit relationships. No cascading deletion of historical research.
7. Date validity checks: `valid_to IS NULL OR valid_from IS NULL OR valid_to >= valid_from`.
8. Numeric quality checks: standard error and margin of error >= 0; confidence level > 0 and < 100; interval lower <= upper.
9. Controlled status values and explicit transition RPCs; no arbitrary client-supplied status.
10. Do not impose a global uniqueness constraint on geography code without including its issuing system/version.

### Candidate indexes

- Shared publication: `(publisher_id,publication_code,version_number DESC)`, `(publication_status,release_date DESC)`.
- Shared indicator versions: `(indicator_id,version_number DESC)`.
- Shared geography: `(system_id,geography_code,valid_from)`, `(geography_level,official_name)`.
- Tenant source: `(vdc_id,status,source_code)`, `(vdc_id,publication_release_id)`.
- Tenant observation: `(vdc_id,workflow_status,reference_period_end DESC)`, `(vdc_id,source_id,indicator_code,revision_number)`, `(vdc_id,indicator_version_id,reference_period_start,reference_period_end)`.
- Events: `(vdc_id,observation_id,created_at)`, `(vdc_id,source_id,created_at)`.
- Comparisons: `(vdc_id,created_at DESC)`, `(vdc_id,rule_set_code,rule_set_version)`.
- Comparison items: unique comparison/observation/revision key plus `(vdc_id,observation_id)`.

Add indexes only after checking query plans and table size; do not add redundant indexes automatically.

## 5. RLS and grant target

### Shared catalogue

- Initial anonymous access: denied.
- Authenticated read: published and not withdrawn rows only, subject to approved catalogue governance.
- Authenticated insert/update/delete: denied.
- Existing VDC permissions never authorize shared catalogue mutation.
- No global curator role or client-facing catalogue write RPC until governance is approved.
- Any controlled catalogue release operation must have a separately approved identity, audit, review and rollback process.

### Tenant tables

- RLS enabled and forced where operationally compatible; policies use the existing `has_vdc_permission(permission_code,vdc_id)` engine.
- Direct authenticated writes remain revoked. RPCs only.
- Source review reads: manager/reviewer/approver/auditor as permitted by field sensitivity.
- Observation reads: approved records for `view_external_statistics`; non-approved records only for relevant workflow capabilities.
- Event reads: workflow/audit capability only.
- Comparison reads: tenant members with view/review/approve/manage capability, limited to their own VDC.
- Every RPC checks `auth.uid()`, active account, approved membership, active/date-valid role assignment, target VDC, and exact permission.
- SECURITY DEFINER functions use `SET search_path = ''`, schema-qualified references, execute revoked from PUBLIC/anon, and narrowly granted to authenticated only where required.
- Event and comparison tables reject UPDATE/DELETE via triggers and have no direct insert grant.
- Test views, materialized views, functions, sequences, Storage and Realtime independently; table RLS alone is not sufficient.

## 6. RPC interface proposal

These are interface proposals, not implemented functions or approved grants.

| RPC | Purpose | Required authorisation |
|---|---|---|
| `research_catalogue_get_published_snapshot(p_release_id)` | Read one published release and citation metadata | Authenticated read only; published/non-withdrawn |
| `research_external_link_publication(p_vdc_id,p_source_id,p_release_id)` | Link a VDC source review to exact release | `manage_external_statistics`; validates source belongs to VDC |
| `research_external_set_source_access_check(p_vdc_id,p_source_id,p_result,p_reason)` | Record local access result and check event | `manage_external_statistics` |
| `research_external_submit_observation_v2(...)` | Submit reported observation with optional version IDs and source snapshots | `manage_external_statistics`; active source; validates all references |
| `research_external_review_observation(p_vdc_id,p_observation_id,p_decision,p_reason)` | Independent review/return | `review_external_statistics`; actor cannot be submitter |
| `research_external_approve_observation(p_vdc_id,p_observation_id,p_decision,p_reason)` | Final approval/rejection | `approve_external_statistics`; actor cannot be submitter or reviewer |
| `research_external_check_pairwise_comparability_v2(p_vdc_id,p_left_id,p_right_id,p_rule_set_version)` | Strict comparison check | View/review/approve/manage permission; both observations in same VDC |
| `research_external_record_comparison_v2(...)` | Persist immutable comparison result and exact revisions | Review/approve capability as governance decides |
| `research_external_get_comparison(p_vdc_id,p_comparison_id)` | Read stored decision | Tenant view/review/approve/manage permission |

For every RPC:
- Actor identity is derived from `auth.uid()`, never accepted as an argument.
- Caller-supplied `vdc_id` is only a target selector.
- Cross-tenant IDs return a non-enumerating denial/not-found response.
- Row transitions use `SELECT ... FOR UPDATE` and validate the current state.
- The state change and event insert are one transaction.
- Catalogue references are validated as approved, versioned, and appropriate for the observation date.
- No function silently maps a source indicator to a canonical indicator or converts units.

## 7. Migration sequence — only after separate approval

1. **Governance gate:** obtain decisions in section 10; no schema changes before this gate.
2. **Preflight:** record current schema/grants/RLS/function definitions; confirm a recoverable backup and migration window; verify current tests on exact base commit.
3. **Shared reference tables:** create new catalogue identity/version tables with no client write grants.
4. **Tenant additive columns:** add nullable foreign-key and snapshot fields to existing source/observation tables. Do not drop or rename old columns.
5. **Backfill only verified matches:** map a legacy source to a shared release only when the exact publication/release can be evidenced. Unmatched rows remain unlinked and are reported for manual review.
6. **Dual-read verification:** compare legacy and linked snapshot output; ensure existing UI/report behaviour remains unchanged.
7. **RPC v2:** deploy narrowly scoped functions only after local Auth/PostgREST tests pass.
8. **Comparison v2:** persist rule-set version and observation revisions; retain old comparison function until consumers have migrated.
9. **RLS/grants:** enable policies in a separately reviewed transaction; test every role and tenant.
10. **Cutover:** only after data reconciliation, security sign-off, backups, and explicit user approval.
11. **Legacy retirement:** a later migration, never the initial additive migration, may deprecate redundant fields after proven zero use and historical preservation.

No step is authorised by this document. No migration is to be run as part of this PR.

## 8. Verification and acceptance matrix

| Area | Required test before live migration |
|---|---|
| Schema | All PK, unique, check and composite FK constraints validated on disposable Supabase |
| Version immutability | Published catalogue versions cannot be edited/deleted through SQL roles or API paths |
| Provenance | An observation resolves to the exact release/version and preserves the extraction-time citation snapshot |
| Backfill | Every legacy row classified linked / intentionally unlinked / manual review; no guessed match |
| Tenant isolation | VDC A cannot read, link, compare, or mutate VDC B records |
| Shared catalogue | VDC manager cannot insert/update/delete global publisher, release, indicator or geography rows |
| RPC actors | Forged actor IDs ignored/rejected; actor always equals authenticated subject |
| Separation of duties | Submitter, reviewer, approver independence enforced |
| Events | Events append-only and atomic with state changes |
| Comparison | Missing/mismatched indicator, unit, numerator/denominator, geography system/version, period, population, methodology, estimate type or suppression state blocks comparison as required |
| Uncertainty | No missing confidence interval or standard error is fabricated; applicable estimate types require appropriate uncertainty metadata |
| API surfaces | PostgREST, views, RPC, Realtime, Storage and export paths checked |
| Rollback | Additive schema can be disabled without deleting legacy data or historical audit |
| Performance | Query plans and representative tenant-sized fixtures checked |
| Operational | Backup restore rehearsal, monitoring, migration log, and responsible operator recorded |

The current local CI suite already validates the current register/lifecycle/comparison drafts and synthetic tenant isolation. It does **not** yet validate every proposed table or v2 RPC in this blueprint. New disposable tests must be written before any migration is considered ready.

## 9. Rollback and recovery plan

For a future approved deployment:

- Take and verify a restorable backup before migration.
- Keep the migration additive and transactional where possible.
- Record exact migration version and checksums.
- If a new RPC or policy fails, revoke its execute/grants and route application callers back to the previous tested RPC while retaining additive columns/tables.
- Do not drop or rewrite legacy data as a rollback shortcut.
- Do not delete shared catalogue versions or audit events.
- If backfill is wrong, mark the link invalid and re-run a reviewed correction; retain the original source record and an auditable correction event.
- A down migration may remove only unused additive objects after dependency checks. It must never cascade-delete observations, source records, comparison history, or event history.
- Restore from backup only under an approved incident procedure with documented impact and reconciliation.

## 10. Decisions blocking final schema approval

The following cannot be resolved by engineering assumption:

1. Who is accountable for shared catalogue ownership and publication approval?
2. Who may propose, verify, approve, correct, or withdraw publishers and publication releases?
3. Should catalogue reads remain authenticated-only in the first release?
4. What licence/attribution evidence is mandatory before extracted values or metadata are redistributed?
5. Which authoritative geography systems and versioned sources will be supported for The Gambia and other countries?
6. Who approves canonical indicator definitions and the mapping from source indicators to canonical versions?
7. Which estimate types require standard errors, confidence intervals, margins of error, or suppression flags?
8. What exact VDC roles may see private quality notes, draft observations, comparison records and audit history?
9. May a VDC reviewer persist a comparison decision, or must approval be reserved for a separate role?
10. What is the approved process for source corrections, withdrawal, and historical citation retention?

Until these are answered, shared-catalogue writes remain disabled and the current strict comparison gate remains a conservative screening check only.

## 11. Current state and explicit non-actions

- Latest CI run `47470703486`: static checks, PostgreSQL runtime checks, and local Supabase Auth/PostgREST integration all passed.
- Tests use synthetic local data and a disposable local Supabase stack.
- The field-mapping and hybrid RLS documents are design artifacts.
- This blueprint adds no database objects, permissions, roles, policies, RPCs, catalogue entries, or production data.
- No hosted Supabase project was modified.
- No real respondent collection was enabled.
- PR #14 remains open and draft; it must not be merged without explicit approval.
