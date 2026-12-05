# External statistics field-by-field database mapping

**Status:** Reviewable design/mapping document only. No migration or database write is authorised by this document.
**Branch:** `feature/research-community-intelligence-foundation`
**Scope:** Reconcile the existing VDC-scoped external-statistics draft with the approved hybrid model: shared public-source catalogue plus private VDC curation, observations, decisions and audit history.

## 1. Mapping principles

1. Keep local respondent studies, interviews, responses, findings and aggregate snapshots separate from external published statistics.
2. Shared catalogue records contain only reusable publisher, publication, indicator-definition and verified reference-geography metadata.
3. VDC-specific source checks, private notes, selected observations, quality decisions, approvals and report-use decisions remain tenant-scoped.
4. Preserve the source's original value, unit, geography label, period, methodology, locator, caveats and revision history. Never silently normalize away the source evidence.
5. Do not infer village values from country, region, district, LGA, ward or rural/urban data.
6. A shared catalogue record must not contain VDC-private notes or VDC approval state.
7. All tenant-owned records retain `vdc_id`; all tenant-to-tenant relationships use composite keys containing `vdc_id`.
8. This mapping does not authorise role assignments, live SQL, real data ingestion, or deployment.

## 2. Existing table: `research_external_sources`

The current table combines publisher identity, publication metadata and a VDC's source-curation state. Split these concerns as follows.

| Existing field | Target ownership / field | Mapping rule |
|---|---|---|
| `id` | VDC source-review record ID | Retain as the tenant workspace identity; do not reuse as a global publisher/publication ID. |
| `vdc_id` | VDC source-review `vdc_id` | Retain; required for tenant isolation. No `vdc_id` on shared catalogue records. |
| `source_code` | VDC source-review `local_source_code` | Retain as a stable code unique within a VDC. Add separate global publisher/publication identifiers. |
| `publisher` | Shared publisher `display_name`; preserve the cited publisher wording in release `publisher_name_snapshot` | Move to shared publisher authority record; preserve spelling as published. |
| `title` | Shared release `title_snapshot` | Move to a publication/release record. One publisher may have many publications. |
| `source_type` | Shared publisher `publisher_type` | Retain controlled classification; do not conflate publisher type with evidence type. |
| `access_classification` | VDC source-review `local_access_result`; rights and release lifecycle remain separate | Map to publication-level access state; retain exact access conditions and re-check date. |
| `source_url` | Shared release `landing_page_url` | Preserve exact URL; publication-level rather than publisher-level. |
| `metadata_url` | Shared release metadata evidence; no standalone column is assumed in the canonical contract | Preserve where it points to catalogue/metadata for this publication. |
| `terms_summary` | Release-specific rights evidence; map only to explicit licence/rights fields when evidenced | Preserve source terms summary; do not infer permission from a public URL. |
| `terms_url` | Shared release `licence_url` only when it is the actual licence/terms URL | Preserve exact terms/licence URL. |
| `update_frequency` | Publication-series metadata is not currently a canonical release field; retain as VDC-local legacy evidence or design a separate series contract | Publication/series metadata; keep null if unknown. |
| `coverage_notes` | Split: shared publication `coverage_notes`; VDC review `local_relevance_notes` | Separate publisher-described coverage from VDC-specific interpretation. Do not copy private notes into the catalogue. |
| `limitations` | Split: shared publication `source_limitations`; VDC review `local_quality_notes` | Preserve source caveats separately from the VDC reviewer's own limitations. |
| `status` | Shared publication access/availability status AND VDC review status | Do not use one status for both. Proposed separate values: publication access state and VDC curation state. |
| `last_checked_at` | VDC source-review `last_checked_at` | Tenant-specific verification timestamp. A central catalogue check may have its own independent timestamp. |
| `last_checked_by` | VDC source-review `last_checked_by` | Tenant-specific actor; must reference an authorised user in the same VDC context. |
| `created_by` | VDC source-review `created_by` | Retain tenant actor provenance. Shared catalogue ingestion needs a distinct system/catalogue curator identity model. |
| `created_at`, `updated_at` | VDC source-review timestamps; shared records have their own timestamps | Never use a VDC update timestamp as the global publication's update timestamp. |

**Required split:** publisher/source authority, individual publication/release, and VDC source review are three different records. A publisher can issue multiple publications; a publication can be corrected or withdrawn; multiple VDCs can independently curate the same shared publication.

## 3. Existing table: `research_external_observations`

The observation remains VDC-owned because selection, extraction, quality review, local relevance and approval are VDC decisions. Link it to shared catalogue records without moving private decisions into global records.

| Existing field | Target ownership / field | Mapping rule |
|---|---|---|
| `id` | Tenant observation `id` | Retain immutable observation identity. |
| `vdc_id` | Tenant observation `vdc_id` | Retain and include in every tenant-owned foreign key. |
| `source_id` | Tenant observation `vdc_source_review_id` plus shared `publication_release_id` | Replace the ambiguous single link with explicit VDC selection/review and canonical publication references. Both links must be validated; the VDC link must belong to the same tenant. |
| `indicator_code` | Shared indicator dictionary `indicator_code` plus source-reported code | Keep the publisher's series/indicator code as source provenance; link to a versioned canonical indicator only after a documented match. |
| `indicator_name` | Shared indicator-version `canonical_name`; retain source label | Preserve exact source label separately from the canonical label. |
| `indicator_definition` | Shared indicator-version `definition`; retain source definition snapshot | Do not overwrite the source's definition with a canonical definition. Record both and their version identifiers. |
| `original_value` | Tenant observation `source_value_text` | Preserve exact textual representation, including source formatting. |
| `numeric_value` | Tenant observation `source_value_numeric` | Preserve source precision. Null remains null; do not derive or impute. |
| `unit` | Tenant observation `source_unit_label` | Preserve the unit exactly as reported. Canonical unit mapping is separate metadata. |
| `numerator` | Tenant observation `source_numerator` | Preserve only if supplied by source or explicitly documented as source-derived. |
| `denominator` | Tenant observation `source_denominator` | Preserve only if supplied by source or explicitly documented as source-derived. Do not manufacture a denominator. |
| `geography_level` | Tenant observation `source_geography_level` | Preserve controlled source geography classification. |
| `source_geography_label` | Tenant observation `source_geography_label` | Exact source label; immutable provenance. |
| `normalized_geography_name` | Tenant observation `normalized_geography_name` | Store a reviewed normalization, not a replacement for the source label. |
| `geography_code` | Tenant observation `source_geography_code` | Preserve source code. Add code-system/authority field before treating codes from different publishers as equivalent. |
| `reference_period_start`, `reference_period_end` | Tenant observation period bounds | Preserve exact dates; null bounds remain null. |
| `reference_period_label` | Tenant observation `source_period_label` | Preserve exact period label; label alone does not establish comparability. |
| `release_date` | Shared release `published_on`; observation provenance snapshot | Link to publication metadata and retain the value used when the observation was extracted. |
| `accessed_at` | Tenant observation `accessed_at` | Retain extraction/access timestamp; distinct from publication release date and catalogue verification date. |
| `evidence_type` | Tenant observation `evidence_type` | Retain as evidence-basis classification; do not treat it as a methodology code. |
| `methodology_notes` | Tenant observation `source_methodology_notes` | Preserve source wording and details. |
| `sample_design_notes` | Tenant observation `sample_design_notes` | Preserve sampling design; null if not reported. |
| `weighting_notes` | Tenant observation `weighting_notes` | Preserve weighting details; do not infer weights. |
| `source_locator` | Tenant observation `source_locator` | Preserve table/page/series/URL fragment or other exact locator. |
| `caveats` | Tenant observation `source_caveats` | Preserve source caveats. |
| `quality_notes` | Tenant observation `vdc_quality_notes` | Keep as VDC-private review notes, not shared catalogue content. |
| `local_relevance` | Tenant observation `local_relevance_decision` | Keep tenant-specific. Village-specific status requires independently verified settlement-level evidence. |
| `workflow_status` | Tenant observation workflow state | Retain as VDC workflow only. Do not conflate with publication access or evidence status. |
| `revision_number` | Tenant observation revision | Retain monotonic revision lineage. |
| `supersedes_observation_id` | Tenant observation self-reference | Retain composite `(supersedes_observation_id, vdc_id)` foreign key. |
| `submitted_by`, `submitted_at` | Tenant observation submission provenance | Retain actor and timestamp. |
| `reviewed_by`, `reviewed_at` | Tenant observation review provenance | Retain independently from submitter and approver. |
| `approved_by`, `approved_at` | Tenant observation approval provenance | Retain independently from submitter/reviewer; enforce actor separation. |
| `created_by`, `created_at` | Tenant observation creation provenance | Retain. |

### Comparison metadata already drafted

| Existing comparison field | Mapping | Required interpretation |
|---|---|---|
| `canonical_unit_code` | Versioned canonical unit reference | A controlled unit identifier, not a free-text label. |
| `unit_scale` | Canonical conversion scale | Must be positive; exact equality is required in the initial release. No conversion is performed. |
| `reference_period_type` | Controlled period type | Point-in-time, interval, annual, survey round or other; exact match required. |
| `target_population` | Legacy source-reported/comparison text only; future exact reference is `population_version_id` | Keep the text for transition and display, but do not treat it as a stable identity or FK. Exact population-version match is required when the comparison rule requires population evidence; no default from the indicator is permitted. |
| `methodology_code` | Legacy comparison code/text; future exact reference is `methodology_version_id` | It must identify methodology only, not estimate type. Estimate type is a separate observation-level concept. Exact methodology-version matching is required when applicable; no inference from `evidence_type` or free text. |

### Comparison metadata gaps to resolve before expanding tests

The current comparison gate does not yet have explicit fields for:
- canonical indicator ID and indicator-definition version;
- observation unit (person, household, facility, enterprise, etc.);
- numerator definition and denominator definition, not merely observed numerator/denominator values;
- geography code system/authority and geography-reference version;
- estimate type and uncertainty/precision metadata where relevant;
- documented harmonisation decision/version (future capability only; not enabled now).

Until those are designed, missing or incompatible concepts must block comparison rather than be guessed from labels.

## 4. Existing table: `research_external_statistics_events`

| Existing field | Target ownership / field | Mapping rule |
|---|---|---|
| `id` | Tenant event ID | Retain immutable event identity. |
| `vdc_id` | Tenant event `vdc_id` | Retain; mandatory for all tenant events. |
| `observation_id` | Tenant observation target | Composite FK `(observation_id, vdc_id)`; null only for source-target events. |
| `source_id` | VDC source-review target | Composite FK `(source_id, vdc_id)`; null only for observation-target events. |
| `event_type` | Tenant lifecycle event type | Keep constrained enumeration; source and observation event types remain distinguishable. |
| `from_status`, `to_status` | Tenant lifecycle transition | Preserve before/after state for each event. |
| `reason` | Tenant event reason | Required for returns, rejection, archive and other consequential transitions. |
| `event_data` | Tenant event metadata snapshot | Keep private; never expose private VDC notes through the shared catalogue. Avoid putting respondent identity or secrets in JSON. |
| `actor_user_id` | Tenant actor | Derive from authenticated session in RPC; never accept caller-supplied actor identity. |
| `created_at` | Tenant event timestamp | Server timestamp; append-only. |

The existing nullable-target plus target-check pattern is appropriate only if exactly one target is present. Preserve that invariant and composite tenant foreign keys.

## 5. Proposed shared catalogue and tenant workspace

| Logical record | Ownership | Core fields / responsibility |
|---|---|---|
| Shared publisher authority | Global, curated | Publisher ID, stable publisher code, name, publisher type, official domain, authority status, provenance and curator timestamps. |
| Shared publication/release | Global, curated | Publication ID, publisher ID, title, publication type/year, release date, document version/status, canonical URL, metadata/methodology/terms URLs, access status, source-level coverage and limitations, supersedes/corrects relationship. |
| Shared indicator dictionary | Global, versioned | Indicator ID/code, version, canonical name/definition, domain, observation unit, unit definition, numerator/denominator definitions, eligibility, calculation method, sensitivity class and status. |
| VDC source review | Tenant | VDC ID, publication ID, local source code, local access check, last checked actor/time, private relevance/quality notes, VDC curation status. |
| VDC external observation | Tenant | VDC ID, publication ID, optional canonical indicator-version ID, source-reported code/label/definition/value/unit/geography/period/methodology/locator/caveats, local relevance, workflow and revision provenance. |
| VDC statistics event | Tenant | VDC ID, source-review or observation target, transition, reason, actor, timestamp and private event metadata. |
| Authoritative geography reference | Global, curated only after verification | Geography ID, country, administrative level, official code and code system, official name, parent, validity period, source and verification state. No inferred VDC/settlement mapping. |

Global catalogue visibility must not grant access to tenant source-review notes, tenant observations, unpublished decisions or event history. If the platform later supports a globally curated catalogue editor, that permission is separate from every VDC research permission.

## 6. Tenant-isolation test mapping

Run only in disposable PostgreSQL/local Supabase with synthetic users and two synthetic VDCs.

1. Anonymous and unauthenticated users cannot read shared catalogue records unless a separately approved public read policy is introduced; they can never read tenant workspace records.
2. Authenticated VDC A can read approved shared catalogue records under the catalogue policy, but cannot read VDC B's source-review notes, observations or events.
3. VDC A cannot insert, update, archive, approve or attach a VDC B source/publication/observation by supplying B's UUID.
4. Composite foreign keys reject cross-VDC source-review, observation, event and supersedes links.
5. A VDC A actor cannot call an RPC with VDC B's ID, even if the target UUID is known.
6. VDC A cannot infer VDC B's private notes, workflow status, event history or approval actors through list, detail, comparison or error responses.
7. A shared publication correction creates a new publication version/release and does not rewrite a VDC's historical observation or its provenance snapshot.
8. Deactivating a global publication does not erase VDC observations or bypass tenant review; the VDC must receive a visible, auditable status signal.
9. A public catalogue reader cannot write shared publisher/publication/indicator records or access internal curation events.
10. Audit events remain append-only and their actor is derived from `auth.uid()`.

## 7. Strict comparison-rule test mapping

Initial scope remains **same-period pairwise comparison only**. Both observations must be approved. The gate must return explicit issue codes and must not combine values.

Positive control: two approved observations with identical indicator code/definition, canonical unit and scale, geography identity/level, period type and exact dates, target population, evidence type, methodology code and local-relevance classification are allowed.

Negative cases, each tested independently:
1. Either observation is draft, submitted, under review, returned, rejected or archived.
2. Same indicator code but missing or different definition.
3. Missing or different canonical unit code.
4. Missing or different unit scale.
5. Different geography level.
6. Different geography codes, or missing code with absent/different normalized geography identity.
7. Missing/different period type, missing period boundary, or different start/end date.
8. Missing/different target population.
9. Different evidence type.
10. Missing/different methodology code.
11. Different local-relevance classification.
12. Same observation supplied as both sides.
13. One or both observation IDs belong to another VDC.
14. Actor lacks every permitted external-statistics view/review/manage/approve permission.
15. Comparison metadata mutation attempted after review has started.
16. A non-submitter attempts to set comparison metadata.
17. A correction/revision is compared against an older revision without explicit selection; the system must not silently substitute the latest revision.
18. Unit conversion, time-series, geography roll-up/down or harmonisation is requested; the initial gate must refuse rather than infer.

The test must assert both `comparison_allowed=false` and the expected issue code(s), not merely that a function call raises an error, except where authorization or missing tenant targets must fail closed.

## 8. Open decisions before a migration design

1. Approve the hybrid ownership boundary and who may curate the shared catalogue.
2. Decide whether shared catalogue publication/indicator records are centrally maintained by platform administrators or a governed multi-party review.
3. Define stable publisher, publication and indicator identifiers and versioning rules.
4. Define source-access state separately from evidence verification, VDC approval and public-release approval.
5. Define authoritative geography code systems and verification sources before adding geography mappings.
6. Define the exact indicator/denominator semantics required for comparability.
7. Review every permission and RLS policy against the actual VDC permission engine in local Supabase.
8. Complete independent security review before any migration or respondent collection.

## 9. Current implementation boundary

This document maps existing draft fields to a proposed hybrid logical model. It does not create tables, alter SQL, grant permissions, activate respondent collection, write to either hosted Supabase project, change Preview, merge a pull request or authorise public release. The existing SQL remains under `docs/sql-drafts/`.


## 10. Physical-schema reconciliation against the current SQL drafts

This section records the field-by-field check against:
- `research-external-statistics-register-draft.sql`;
- `research-external-statistics-lifecycle-rpc-draft.sql`;
- `research-external-statistics-comparison-rpc-draft.sql`.

It distinguishes fields that physically exist today in the draft from logical target fields that are not yet implemented.

### 10.1 Source table reconciliation

| Physical draft field | Current meaning | Hybrid target / action |
|---|---|---|
| `id`, `vdc_id`, `source_code` | Tenant source identity, tenant and local code | Retain as VDC source-review identity. Add a separate nullable/required shared `publication_release_id` only in the future hybrid migration; do not reinterpret the current UUID. |
| `publisher`, `title`, `source_type` | Publisher and publication data stored in one tenant row | Future split to shared publisher and publication/release records. Current columns remain VDC-local until a reviewed migration exists. |
| `access_classification`, `source_url`, `metadata_url`, `terms_summary`, `terms_url`, `update_frequency` | Publication access, locator and terms | Future shared publication metadata. Preserve exact licence/terms evidence and a separately dated access check. |
| `coverage_notes`, `limitations` | Unsplit notes | Split publisher-declared coverage/limitations from private VDC relevance/quality notes. |
| `status` | VDC source lifecycle: `draft`, `active`, `archived` | Keep as tenant curation status. Do not reuse it as shared publication publication/access/withdrawal status. |
| `last_checked_at`, `last_checked_by` | Tenant source-check stamp | Retain tenant-specific. A shared catalogue verification stamp must be separate. |
| `created_by`, `created_at`, `updated_at` | Tenant provenance | Retain; global catalogue provenance requires a distinct curator/system identity model. |

**Important:** the current SQL does not yet contain `publisher_id` or `publication_release_id`. The shared catalogue linkage described elsewhere in this document is a target design, not a current schema fact. The canonical shared release key is `release_id`; tenant references use the column name `publication_release_id`.

### 10.2 Observation table reconciliation

| Physical draft field | Current meaning | Hybrid target / action |
|---|---|---|
| `id`, `vdc_id`, `source_id` | Tenant observation and composite tenant source link | Retain observation identity and tenant link. Future design adds an explicit shared `publication_release_id`; validate that it agrees with the selected VDC source-review record. |
| `indicator_code`, `indicator_name`, `indicator_definition` | Publisher/source indicator code, label and source definition | Preserve as source-reported snapshot. Add optional canonical `indicator_version_id` only after governed matching; do not replace source fields with canonical values. |
| `original_value`, `numeric_value`, `unit`, `numerator`, `denominator` | Source-reported value and optional numeric components | Retain source precision and raw text. Add versioned definitions of numerator/denominator and observation unit; current numeric fields alone do not define them. |
| `geography_level`, `source_geography_label`, `normalized_geography_name`, `geography_code` | Source geography plus local normalization | Retain. Add geography authority/code-system and reference-version identifiers before cross-publisher code equality can be trusted. |
| `reference_period_start`, `reference_period_end`, `reference_period_label` | Source period | Retain; comparison requires explicit type and exact bounds. |
| `release_date`, `accessed_at` | Source release date and tenant extraction time | Retain. Future `publication_release_id` FK to `research_catalogue_publication_releases.release_id` and immutable provenance snapshot should preserve publisher name, title snapshot, publication code/version, landing-page URL and published-on date as seen at extraction, even if a source record is later corrected. |
| `evidence_type`, `methodology_notes`, `sample_design_notes`, `weighting_notes` | Evidence classification and source methodology notes | Retain. The current evidence classification is not a substitute for an explicit estimate type or a versioned methodology definition. |
| `source_locator`, `caveats`, `quality_notes` | Exact source locator, publisher caveats and VDC review notes | Retain but keep source caveats distinct from VDC-private quality notes. |
| `local_relevance`, `workflow_status`, `revision_number`, `supersedes_observation_id` | Tenant relevance, workflow and revision lineage | Retain as tenant state. The lifecycle patch adds `pending_approval`; it is not part of the base table's original status check. |
| `submitted_by/at`, `reviewed_by/at`, `approved_by/at`, `created_by/at` | Independent actor and time provenance | Retain and enforce separation of creator/submitter, reviewer and approver through RPCs. |

### 10.3 Comparison-only fields added by the comparison RPC draft

The comparison RPC draft adds the following columns to the tenant observation table; they are not present in the initial register table definition:

| Added physical field | Current gate behaviour | Mapping limitation |
|---|---|---|
| `canonical_unit_code` | Required and exact-match compared | Must eventually reference a governed, versioned unit definition. |
| `unit_scale` | Required, positive and exact-match compared | Its semantics must be fixed (source-to-canonical factor versus display scale). The current gate does not apply a conversion. |
| `reference_period_type` | Required and exact-match compared | Must use a controlled/versioned period vocabulary. |
| `target_population` | Required and normalized exact-match compared | Free text is not a stable population identity; replace or supplement with a governed versioned population definition. |
| `methodology_code` | Required and exact-match compared | Must reference a versioned methodology/estimate classification, not merely repeat free-text notes. |

The fields above are transitional comparison inputs, not the final canonical relationship model. The following exact-version references are **target-only** and are not present in the current tenant SQL drafts:

| Proposed target field | Exact target | Relationship rule |
|---|---|---|
| `publication_release_id` | Shared publication release PK (detailed contract currently names `release_id`) | Must match the release selected by the same VDC source-review record; preserve immutable extraction snapshot |
| `indicator_version_id` | Exact approved indicator-version row | Preserve source indicator code/name/definition separately; no fuzzy or latest-version mapping |
| `unit_version_id` | Exact approved unit-version row | Preserve reported unit and scale; no conversion is implied by the link |
| `population_version_id` | Exact approved population-version row | Preserve reported target-population wording; do not copy the indicator's reference population automatically |
| `methodology_version_id` | Exact approved methodology-version row | Preserve source methodology notes; methodology is distinct from estimate type |
| `geography_system_id` + `geography_version_id` | Exact geography-system edition and geography-version pair | Both null or both present and database-validated as belonging to the same edition; GOV-05 remains open |

For each version-only child reference, a simple FK may be sufficient when the child stores no separate parent identity. If both parent and version IDs are stored, use a composite FK to prove they match. The comparison decision/item snapshot must pin the exact canonical version IDs actually used, not just the legacy text/code fields. Final comparison-item storage and observation-revision linkage remain open.

The metadata-setting RPC currently permits setting these comparison fields only while the observation is submitted and before review begins; review-start immutability is intentional. This is a draft contract and must remain covered by mutation and actor tests.

### 10.4 Event table reconciliation

The register draft initially defines `observation_id` as non-null and only an observation-target foreign key. The lifecycle draft then:
1. makes `observation_id` nullable;
2. adds `source_id` with a composite `(source_id, vdc_id)` foreign key;
3. adds a check requiring exactly one of `observation_id` or `source_id`;
4. extends event types for source registration, activation, archival and metadata changes.

Therefore the field mapping in section 4 describes the **combined register-plus-lifecycle draft**, not the initial register SQL in isolation. Any future migration must preserve this order-independent final invariant and test both target paths. Event rows remain append-only.

### 10.5 Blocking gaps and required design decisions

These are schema gaps, not permission to infer or auto-fill data:

1. **Immutable source provenance:** source metadata can currently be updated on the VDC source row. Although a before/after event is written, an observation's `source_id` still points to a mutable row. The hybrid design must link to an immutable/versioned publication release and preserve an extraction-time snapshot sufficient to reproduce the citation.
2. **Canonical indicator identity:** no canonical indicator ID/version or controlled observation-unit definition is physically linked to an observation.
3. **Numerator/denominator semantics:** observed numeric values may exist, but their definitions, eligibility rules and calculation basis are not represented.
4. **Geography authority:** `geography_code` has no code-system, issuing authority or reference-version field. Equal strings from different systems cannot safely be assumed to identify the same place.
5. **Estimate quality:** estimate type, standard error/confidence interval, margin of error, suppression status and precision rules are not modelled. These should be nullable and applicability-driven, not fabricated for census or administrative values.
6. **Comparison rule version:** comparison decisions are returned by an RPC but are not yet persisted as a tenant-owned comparison record with a rule-set version, selected observation revisions, actor, timestamp and issue-code snapshot.
7. **Source status semantics:** the tenant source status currently describes VDC curation only. Shared publication access, verification, correction and withdrawal need separate versioned states.
8. **Catalogue governance:** no shared-catalogue curator identity or approval process is authorised. No global write role or client RPC should be introduced until governance is approved.

Until these gaps are resolved, the current strict comparison gate remains a conservative eligibility check only. It must not be represented as statistical harmonisation or as proof that two indicators are substantively equivalent.
