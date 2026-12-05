# External Statistics — Population Identity and Versioning Schema Contract

**Status:** Proposed schema contract; not an approved governance decision  
**Reviewed:** 5 December 2026  
**Scope:** Stable population concepts and immutable, versioned population definitions used by external-statistics indicators and observations  
**Blueprint alignment:** Retains the two proposed tables: `research_catalogue_populations` and `research_catalogue_population_versions`  
**Safety boundary:** Documentation only. No SQL, migration, database object, RLS policy, RPC, permission, hosted Supabase change, real-data ingestion, respondent collection, deployment or PR merge is authorised.

## 1. Purpose and decision

A population definition determines which statistical units are included in a reported count, rate, proportion, estimate or other statistic. Similar labels do not prove that two populations are equivalent. A population concept must therefore have a stable identity, while each materially different definition is stored as a separate immutable version.

This contract defines the proposed identity/version boundary and minimum integrity rules for the population dictionary referenced by indicator definitions and VDC observations.

**Migration readiness: NOT READY.** This contract is dependent on unresolved cross-contract decisions, especially key naming, shared-catalogue authority, lifecycle, effective-date semantics, audit storage, metadata applicability and exact-version FK conventions.

## 2. Design principles

1. Stable population identity is distinct from a specific population definition.
2. Every definition version belongs to exactly one stable population identity.
3. Version numbers are positive and unique within their parent identity; gaps are permitted and reuse is not.
4. An approved version is semantically immutable. A changed definition creates a new version.
5. References from indicators and observations point to an exact population version, never to a mutable identity or an implicit latest version.
6. Source-reported population labels, descriptions and eligibility wording are preserved exactly as reported, independently from canonical population links.
7. Unknown, not supplied, not applicable and not disclosed are different meanings. They must not be collapsed into fabricated defaults or empty strings.
8. A population definition is not an individual-level register, household list or respondent dataset. This catalogue stores aggregate statistical metadata only.
9. A population definition does not authorise access to, collection of, or disclosure of personal data.
10. Population equivalence, nesting, substitution and harmonisation are never inferred from similar names or overlapping age/sex/residency descriptions.
11. Shared catalogue governance and VDC-owned review decisions remain separate.
12. No new table is added by this contract.

## 3. Proposed table: stable population identity

**Table:** `research_catalogue_populations`

The identity row represents a durable statistical population concept, not a particular set of eligibility rules.

| Field | Proposed type | Null? | Rule / purpose |
|---|---|---:|---|
| `id` | uuid | No | Proposed PK; exact PK naming must be reconciled with the cross-contract key convention |
| `population_code` | text | No | Stable, unique, non-recycled catalogue code |
| `display_name` | text | No | Short human-readable identity label; not sufficient evidence for equivalence |
| `status` | text | No | Identity availability/dispute state; distinct from version approval |
| `created_at` | timestamptz | No | Server-generated creation time |
| `created_by` | uuid | Conditional | Trusted actor subject where the approved shared-catalogue workflow supports attribution |

### 3.1 Identity constraints

- Primary key: proposed `id`.
- Unique stable code: `UNIQUE (population_code)`, subject to a documented case/whitespace normalization policy.
- `population_code` must be non-empty after trimming and must not be recycled after withdrawal.
- `display_name` must be non-empty after trimming.
- Identity status must not imply that every version is approved or currently effective.
- Identity rows are not hard-deleted after they have versions or historical references.
- Deletion behaviour for referenced identities is RESTRICT/NO ACTION, never CASCADE.
- Stable code changes, if ever permitted, require an explicit governed correction/alias policy; the historical identity key must remain stable.
- No automatic identity creation from a source label, publisher code or fuzzy text match.

### 3.2 Identity status

The following are candidate identity states only and are not approved enum values:

- `proposed`: identity suggested but not verified.
- `active`: identity may be considered for new reviewed mappings, subject to the selected version's approval/effective status.
- `deprecated`: identity should not normally be selected for new mappings; historical links remain valid.
- `withdrawn`: identity is withdrawn under an authorised process; historical references remain resolvable.
- `disputed`: identity or its meaning is under review; new mappings are held.

The exact state set, transition permissions and whether a disputed state is needed depend on GOV-01, GOV-02, GOV-06 and GOV-10. These values must not be implemented as an assumed policy.

## 4. Proposed table: immutable population definition versions

**Table:** `research_catalogue_population_versions`

Each row is a complete, independently interpretable definition of the population concept for a specific version.

| Field | Proposed type | Null? | Rule / purpose |
|---|---|---:|---|
| `id` | uuid | No | Proposed version-row PK; exact PK naming must be reconciled |
| `population_id` | uuid | No | FK to `research_catalogue_populations(id)` |
| `version_number` | integer | No | Positive integer, unique within `population_id` |
| `definition` | text | No | Full definition of the statistical population |
| `unit_of_analysis` | text | No | Entity counted or sampled, e.g. person, household, dwelling, establishment or event |
| `eligibility_rules` | text | Conditional | Inclusion and exclusion criteria; required where not fully expressed in structured fields |
| `age_bounds` | jsonb or structured columns | Conditional | Optional age scope; exact representation requires a decision in section 5 |
| `sex_scope` | text | Conditional | Source/definition scope; controlled vocabulary and unknown/not-applicable semantics unresolved |
| `residency_scope` | text | Conditional | Residency or usual-residence rule; controlled vocabulary unresolved |
| `geographic_scope_description` | text | Yes | Textual scope explanation; not a substitute for exact geography version links on observations |
| `reference_period_rule` | text | Yes | Population reference-time rule, where material to inclusion |
| `valid_from` | date | Yes | Authority/evidence-backed effective start, not catalogue creation date |
| `valid_to` | date | Yes | Authority/evidence-backed effective end |
| `approval_status` | text | No | Version workflow state, distinct from identity status |
| `change_summary` | text | Conditional | Required for versions after the first; explains material definition change |
| `source_basis` | text | Yes | Short evidence basis; not a replacement for source attribution or licence metadata |
| `created_at` | timestamptz | No | Server-generated |
| `created_by` | uuid | Conditional | Trusted proposer/curator actor subject |
| `submitted_at` | timestamptz | Yes | Trusted workflow timestamp |
| `submitted_by` | uuid | Yes | Trusted actor subject |
| `reviewed_at` | timestamptz | Yes | Trusted workflow timestamp |
| `reviewed_by` | uuid | Yes | Trusted reviewer subject |
| `approved_at` | timestamptz | Yes | Trusted workflow timestamp |
| `approved_by` | uuid | Yes | Trusted approver subject |

The table above is a logical contract, not a final migration-ready column list. In particular, age bounds and controlled scope values require a decision before choosing JSON versus typed columns or enumerated reference data.

## 5. Population definition semantics

### 5.1 Unit of analysis

Every version must identify what is being counted, sampled or estimated. Examples include person, household, dwelling, establishment, farm, school, event or another explicitly defined unit.

- A household is not interchangeable with a person or dwelling.
- A household count must not be converted to a person count using an assumed household size.
- A household population definition must state how collective/institutional households, temporary residents, visitors, absent members and split households are treated when those distinctions affect the source definition.
- A person population must distinguish usual residence, current presence, citizenship, registration and other concepts where relevant.
- The catalogue must not assume that a source's use of “population” means resident persons.

### 5.2 Age scope

Age boundaries must state the unit (completed years, months or another explicit basis), boundary inclusion, reference date and treatment of unknown age when those affect eligibility.

Examples of distinct meanings include:
- persons aged 0 through 17 completed years;
- persons aged 18 and over on a specified reference date;
- children under five years at the survey reference date.

These are examples only, not recommended default populations.

**Open design choice:** The blueprint currently proposes `age_bounds jsonb`. JSON is acceptable only if the exact schema is validated and versioned. A possible logical shape would need explicit lower/upper bounds, inclusive/exclusive flags, age unit, reference-date rule and unknown-age handling. Do not implement an unvalidated arbitrary JSON object. Typed columns may be preferable if the approved requirements are narrow and stable.

### 5.3 Sex and gender scope

The field `sex_scope` must preserve the exact concept used by the source or definition. Do not silently conflate sex, gender, administrative sex marker or another classification. A value of “all” must not be used as a default when the source does not state scope. Controlled categories, missingness and not-applicable handling require domain and governance review.

### 5.4 Residency and membership scope

Residency scope must state the operative rule where material: usual residence, de facto presence, registered residence, household membership, nationality/citizenship or another source-defined criterion. These concepts are not interchangeable.

For household definitions, the rules for usual household members, visitors, temporary absentees, domestic workers, boarders, institutional residents and multiple-residence cases must be recorded where they affect the source's target population. Do not assume a national census rule applies to every survey or administrative dataset.

### 5.5 Geographic and temporal scope

A textual geographic description may explain the population, but it must not replace the observation's exact geography-system edition and geography-version references where structured geography is available.

The definition must identify its reference-time rule when the population is time-sensitive (for example, usual residents on a census night versus average population during a year). A validity interval for the catalogue version is not automatically the same as the statistical reference period of an observation.

### 5.6 Inclusion, exclusion and special populations

The definition must describe material inclusion and exclusion rules. Examples include institutional populations, displaced persons, nomadic populations, armed forces, people in collective living quarters, seasonal workers or other groups. Do not infer that a group is included or excluded because it is not mentioned.

### 5.7 Missing and inapplicable metadata

The contract must distinguish at least:
- known and explicitly stated;
- not supplied by the source;
- unknown after review;
- not applicable to this population;
- withheld/not disclosed by the source.

If these states are needed in structured fields, model them explicitly in the approved schema. Do not encode them as fabricated values, zero, “all”, empty strings or interchangeable NULLs.

## 6. Version constraints and exact-version references

Proposed integrity rules:

- Primary key: version-row `id`.
- FK: `population_id REFERENCES research_catalogue_populations(id)`; delete behaviour RESTRICT/NO ACTION.
- Unique version number: `UNIQUE (population_id, version_number)`.
- Check: `version_number > 0`.
- Required text fields must be non-empty after trimming.
- If both validity dates are present, the end must not precede the start, subject to the final interval convention.
- If `approval_status = 'approved'`, `approved_at` and `approved_by` must be present.
- Draft/pending/rejected versions must not be represented as approved catalogue definitions.
- Version numbers may contain gaps; a used number may never be reused within the same identity.
- Concurrent version creation must be protected by a unique constraint and transaction-safe assignment; clients must not choose unchecked version numbers.
- Approved semantic fields are immutable.
- A referenced population version must be an exact version row and must belong to the intended stable population identity.

### 6.1 Composite-key requirement

A simple FK to the version-row UUID proves that the version exists, but it may not prove that it belongs to an expected parent identity when a child stores both identifiers.

The eventual physical design should expose a composite unique key such as `(id, population_id)` on the version table and use it wherever a child must prove both the exact version and its parent. The exact primary-key naming convention remains subject to CR-01 through CR-03 in the cross-contract review.

For an indicator's `reference_population_version_id`, the implementation must at minimum prove that the referenced row is a valid exact population version. If the indicator also stores a population identity ID, enforce the matching pair by composite FK. Do not add a redundant parent ID without a defined integrity purpose.

## 7. Lifecycle, approval and immutability

Candidate version workflow:

`draft → pending_review → approved`

A future authorised workflow may return a pending version to draft or reject it with a reason. Deprecated or withdrawn states may apply after approval under a governed policy. This is a candidate workflow only; it is not an approved shared-catalogue state machine.

Rules:
- Draft/pending rows may be edited only through an authorised future catalogue workflow.
- Approval freezes semantic fields, including unit of analysis, eligibility rules, age/sex/residency scope, geographic/time scope, validity dates and source basis.
- A material change creates a new version with a higher version number and non-empty change summary.
- An approved version is never edited in place to correct its meaning and is never hard-deleted.
- A correction or withdrawal preserves the prior version and historical links.
- State transitions must record trusted actor, timestamp, reason and prior/new state in an approved audit mechanism.
- No shared catalogue audit-event table is currently approved or included in the two-table population blueprint. Audit storage, retention, access and backup remain blockers.
- A later population definition must not silently alter an already approved indicator version or rewrite a VDC observation's source-reported population wording or exact historical canonical link.

## 8. Validity and temporal semantics

Version number is catalogue sequence, not proof of source chronology or effective date.

Before implementation, the shared catalogue must define:
- whether `valid_from`/`valid_to` use closed or half-open intervals;
- whether null start means unknown, unbounded past or not supplied;
- whether null end means unknown or open-ended;
- whether overlapping versions are allowed;
- how retroactive corrections are represented;
- whether approval date may differ from effective date;
- how duplicate undated definitions are distinguished;
- which evidence supports the effective dates.

Do not impose a no-overlap rule, infer dates from `created_at`, or choose the newest version as a default. If effective scope is ambiguous, the mapping remains unresolved and requires review.

## 9. Relationship to indicators and observations

### 9.1 Indicator definition

An indicator version may reference an exact population version as its reference population. That reference describes the indicator's intended population; it does not automatically prove that every observation uses the same population.

- The FK must target an exact approved version under the approved policy.
- The population version must remain historically resolvable after deprecation or withdrawal.
- A material change in the reference population may require a new indicator version.
- The compatibility rule must be explicit; no population substitution or approximate mapping is allowed.
- If an indicator genuinely does not have a population concept, the field may be nullable only under an explicitly documented applicability rule.

### 9.2 VDC observation

An observation may reference an exact population version only where the source or a reviewed mapping supports it. The observation must separately preserve source-reported population text, codes and definition wording.

- A null canonical population reference means unmapped/unverified, not “same as indicator default”.
- Do not automatically copy the indicator's default population into an observation.
- Do not replace the source's target population with a VDC-selected population without an explicit, authorised mapping record.
- Do not change historical observation links when a catalogue version is corrected.
- Any remapping must be explicit, permission-checked, reasoned and historically auditable.
- The population link alone does not establish statistical comparability; indicator, unit, methodology, geography, time basis and estimate metadata still matter.

### 9.3 Comparisons

The existing comparison gate remains exact-match-only. A future persisted comparison must pin the exact population version used for each observation and the rule-set version that evaluated it. If the exact population versions differ, the comparison must not assume equivalence, nesting or safe aggregation. A future policy may define an explicitly governed compatibility relation, but this contract creates none.

## 10. Shared catalogue and tenant security boundary

Population identities and versions are shared-catalogue records, not VDC-owned rows.

- VDC roles and permissions must not grant global catalogue write authority.
- No anonymous access is enabled by this contract.
- Shared-catalogue read visibility remains subject to GOV-03.
- Proposal, verification, approval and withdrawal authority remain subject to GOV-01 and GOV-02.
- Actor identity must be derived from trusted server authentication, never accepted as an arbitrary client-supplied actor UUID.
- VDC source reviews, observations, private notes and comparison decisions remain tenant-owned and carry non-null `vdc_id`.
- Every tenant-to-tenant FK must include `vdc_id` in the relationship.
- Shared population version references may be global immutable IDs, but must not create a path to another VDC's private records.
- No broad read policy is inferred from the existence of a shared catalogue.

## 11. Licensing, attribution and source evidence

A population definition may reproduce publisher terminology or be based on a licensed source. The population dictionary must not become a mechanism for bypassing publication rights.

- Preserve source basis and attribution evidence where applicable.
- Do not assume that public accessibility permits unrestricted reuse.
- The population contract does not decide whether source definitions may be republished or redistributed.
- Rights and attribution requirements remain governed by GOV-04 and the publisher/release contract.
- A short `source_basis` note is not a substitute for the authoritative publisher/release record, terms snapshot or citation.

## 12. Required future tests

These tests must be added to disposable PostgreSQL and local Supabase Auth/PostgREST suites only after the integrated schema and governance decisions are approved.

### Identity and version integrity
1. Duplicate population codes are rejected under the approved normalization rules.
2. A population code cannot be recycled after withdrawal.
3. Duplicate version numbers for one population identity are rejected, including concurrent creation.
4. The same version number under two different population identities is permitted.
5. A version row cannot reference a nonexistent population identity.
6. A child exact-version reference cannot pair a version ID with a different population identity.
7. Deleting an identity/version with historical references is rejected; no cascade removes history.

### Definition validation
8. Empty or whitespace-only required definitions and unit-of-analysis values are rejected.
9. Age-bound metadata rejects malformed JSON or invalid typed bounds according to the approved schema.
10. Lower/upper age bounds and inclusivity follow the approved age unit and reference-date semantics.
11. Unknown, not supplied, not applicable and withheld values remain distinguishable where structured scope fields are used.
12. Invalid or contradictory eligibility definitions are held for review rather than silently normalised.
13. Validity intervals follow the explicitly approved boundary and overlap rules; ambiguous undated versions do not resolve automatically.

### Lifecycle and provenance
14. An approved population version cannot be semantically edited or deleted through table, view, RPC, Realtime, export or Storage paths.
15. A material definition change requires a new version and a non-empty change summary.
16. Approval transitions require trusted actor, timestamp and reason under the approved workflow.
17. A correction or withdrawal preserves the old definition and historical references.
18. Client-supplied actor IDs cannot forge proposer, reviewer or approver provenance.

### Observation and tenant isolation
19. A VDC observation can reference only a valid exact population version or remain explicitly unmapped.
20. A null population link is never silently populated from an indicator default.
21. Source-reported population text and extraction snapshots remain unchanged when a canonical version is corrected.
22. A VDC A user cannot read or alter VDC B's source review, observation, private notes or comparison data through population references.
23. Shared-catalogue read access follows approved publication-state policy and does not expose tenant-private data.

### Comparison safety
24. A comparison decision pins exact population version IDs and observation revisions.
25. Different population versions are not treated as equivalent, nested or substitutable without an explicit approved rule.
26. Population mismatch or missing population evidence produces a stable review issue and blocks automatic equivalence.
27. A catalogue correction does not rewrite an earlier comparison decision snapshot.

These are proposed tests. This contract does not claim they are implemented or passing.

## 13. Open decisions and dependencies

This contract intentionally leaves the following unresolved:

- **GOV-01:** shared catalogue ownership and accountability.
- **GOV-02:** proposer, verifier and approver authority.
- **GOV-03:** catalogue read visibility by caller and state.
- **GOV-04:** copyright, licence, attribution and redistribution rights.
- **GOV-06:** canonical indicator and population mapping authority.
- **GOV-07:** mandatory metadata by estimate type.
- **GOV-08:** VDC access to private notes, drafts, comparisons and audit history.
- **GOV-09:** who may persist and approve use of comparison decisions.
- **GOV-10:** correction, withdrawal and historical citation policy.
- **GOV-11:** separation of shared publication state and VDC review state.
- **GOV-12:** VDC comparison/audit retention; shared-catalogue audit policy also needs explicit ownership.
- Cross-contract CR-01 to CR-03: primary-key and composite FK naming/conventions.
- Cross-contract CR-07 to CR-09 and CR-14 to CR-15: lifecycle, effective dates and shared audit.
- Cross-contract CR-10 to CR-13: observation provenance, comparison snapshots and indicator/population semantics.

The exact age-bounds representation, sex/residency vocabularies, unknown/not-applicable encoding, and whether a population may have multiple concurrent approved versions are domain design questions requiring review. This document does not select a policy.

## 14. Explicit non-actions and migration readiness

**Migration readiness: NOT READY.**

This contract:
- does not add tables beyond the two already listed in the blueprint;
- does not change the target inventory of 17 tables;
- does not resolve any governance decision;
- does not create a population curator role or permission;
- does not author executable SQL or add a file under `supabase/migrations/`;
- does not change a database, RLS policy, grant, trigger, RPC or hosted Supabase project;
- does not collect or import real respondent, household or personal data;
- does not enable automatic population matching, conversion, aggregation or substitution;
- does not deploy functionality or merge PR #14.

The existing strict comparison behaviour remains unchanged.

## 15. Change log

- 5 December 2026: initial population identity and versioning schema contract drafted against the current additive migration blueprint, indicator contract and cross-contract consistency review.
- Two-table blueprint retained; unresolved schema and governance decisions explicitly recorded.
- No executable SQL or database/application changes made.

**Contract result: PROPOSED — REQUIRES CROSS-CONTRACT RECONCILIATION AND GOVERNANCE REVIEW BEFORE SQL AUTHORING.**
