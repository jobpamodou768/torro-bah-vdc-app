# Shared Canonical Indicator Identity and Versioning — Schema Contract

**Status:** Proposed technical contract; not approved and not executable  
**Branch:** `feature/research-community-intelligence-foundation`  
**Scope:** Stable canonical indicator identities and versioned operational definitions  
**Related records:** External-statistics additive migration blueprint; field-by-field mapping; governance decision register (especially GOV-02, GOV-06 and GOV-07); publisher/release schema contract  
**Safety boundary:** Documentation only. No SQL migration, database object, catalogue entry, role, grant, RLS policy, RPC, hosted Supabase change, respondent collection, deployment or PR merge is authorised.

## 1. Purpose

This contract specifies how the shared catalogue identifies a statistical indicator and preserves changes to its meaning over time.

It deliberately separates:

1. **Stable indicator identity** — the enduring concept/code used to refer to an indicator family.
2. **Versioned indicator definition** — the exact operational meaning, population, numerator, denominator, calculation and unit assumptions applicable to a particular definition period.

An indicator name or label is not enough to establish equivalence. Two sources may use the same words for different concepts, or different words for the same concept. Neither textual similarity nor a shared source code establishes a canonical match. Canonical linkage requires documented evidence and an authorised review process.

This contract does not create a source-to-canonical mapping/crosswalk table. The current blueprint inventories only the stable indicator and indicator-version tables. Any future many-to-many source mapping, aliases, equivalence claims or mapping history would require a separate reviewed design and inventory change.

## 2. Proposed table inventory

| Table | Scope | Lifecycle |
|---|---|---|
| `research_catalogue_indicators` | Shared | Stable identity; controlled lifecycle state |
| `research_catalogue_indicator_versions` | Shared | Numbered operational definitions; editable only before approval; immutable after approval |

These are two of the 12 shared catalogue tables already listed in the hybrid-catalogue blueprint. This contract adds no new table to that inventory.

## 3. Proposed schema: stable indicator identity

Table: `research_catalogue_indicators`

| Column | Proposed PostgreSQL type | Nullability | Contract |
|---|---|---|---|
| `indicator_id` | `uuid` | NOT NULL | Primary key; database-generated stable identity |
| `indicator_code` | `text` | NOT NULL | Unique, curator-assigned, permanent machine code |
| `preferred_name` | `text` | NOT NULL | Current preferred concise display name; not an identity key |
| `domain_code` | `text` | NOT NULL | Controlled broad subject domain; vocabulary requires governance approval |
| `description` | `text` | NULL | Short catalogue description, not a substitute for a version definition |
| `identity_status` | `text` | NOT NULL | Proposed values: `proposed`, `active`, `deprecated`, `withdrawn`, `disputed` |
| `created_at` | `timestamptz` | NOT NULL | Server-generated |
| `created_by` | `uuid` | NULL | Trusted actor subject; nullable only for a controlled, documented bootstrap/import |
| `updated_at` | `timestamptz` | NOT NULL | Server-maintained metadata timestamp |
| `updated_by` | `uuid` | NULL | Trusted actor subject, never accepted as an unverified caller identity |

### 3.1 Identity constraints and indexes

- Primary key: `indicator_id`.
- Unique stable code: `UNIQUE (indicator_code)`.
- Code must be trimmed, non-empty and use a documented canonical format (proposed lowercase ASCII letters, digits and underscores). Enforce canonical form; do not silently transform an incoming code.
- `preferred_name` must be non-empty after trimming.
- `domain_code` and `identity_status` must use controlled vocabularies approved before executable schema authoring.
- Do not enforce uniqueness on `preferred_name`, description, translated label or source-reported indicator name.
- Do not derive the stable code from a mutable name.
- An indicator code must never be reassigned to a different statistical concept.
- Index `identity_status` and `domain_code` only where curation/search query plans justify them; the unique code constraint already supplies a code index.

### 3.2 Identity lifecycle

- `proposed` means the identity has not been approved for canonical use.
- `active` means an authorised process has accepted the stable concept identity; it does not mean every version is approved or every source is mapped to it.
- `deprecated` means the identity should not be selected for new mappings without an explicit exception; historical references remain valid.
- `withdrawn` means the identity is no longer offered for new use, while historical references remain resolvable.
- `disputed` blocks new canonical use pending review; it must not erase old links or imply that past observations were invalid.
- Status transitions, authority, notice requirements and reactivation rules are unresolved governance matters. No client or VDC role may change shared identity status under the interim controls.

A preferred-name correction, translation, spelling change or domain reclassification does not by itself create a new indicator identity. A materially different statistical concept must receive a different stable identity, with any relationship between the two documented through an approved future mechanism rather than an implicit alias.

## 4. Proposed schema: versioned operational definition

Table: `research_catalogue_indicator_versions`

| Column | Proposed PostgreSQL type | Nullability | Contract |
|---|---|---|---|
| `indicator_version_id` | `uuid` | NOT NULL | Primary key; database-generated |
| `indicator_id` | `uuid` | NOT NULL | FK to stable indicator identity |
| `version_number` | `integer` | NOT NULL | Positive, monotonically assigned within the indicator |
| `canonical_name` | `text` | NOT NULL | Name used by this exact definition version |
| `definition` | `text` | NOT NULL | Full operational definition, including what is counted/measured |
| `numerator_definition` | `text` | NULL | Exact numerator concept, inclusion/exclusion rules and unit basis where applicable |
| `denominator_definition` | `text` | NULL | Exact denominator/eligible population concept where applicable |
| `calculation_method` | `text` | NULL | Formula, aggregation or estimation method; NULL if not applicable or not specified |
| `reference_population_version_id` | `uuid` | NULL | Exact versioned population FK where the definition requires one |
| `default_unit_version_id` | `uuid` | NULL | Exact versioned unit FK where the definition specifies a default |
| `valid_from` | `date` | NULL | Definition effective date when established by evidence |
| `valid_to` | `date` | NULL | Inclusive/exclusive convention to be fixed before implementation; NULL means no recorded end |
| `change_summary` | `text` | NOT NULL | Human-readable reason this version exists |
| `approval_status` | `text` | NOT NULL | Proposed values: `draft`, `pending_review`, `approved`, `deprecated`, `rejected`, `withdrawn` |
| `source_basis` | `text` | NULL | Short statement of the evidence basis for the definition; not a replacement for source provenance |
| `created_at` | `timestamptz` | NOT NULL | Server-generated |
| `created_by` | `uuid` | NULL | Trusted proposer/curator actor subject |
| `submitted_at` | `timestamptz` | NULL | Trusted workflow timestamp |
| `submitted_by` | `uuid` | NULL | Trusted actor subject |
| `reviewed_at` | `timestamptz` | NULL | Trusted workflow timestamp |
| `reviewed_by` | `uuid` | NULL | Trusted reviewer subject |
| `approved_at` | `timestamptz` | NULL | Trusted workflow timestamp |
| `approved_by` | `uuid` | NULL | Trusted approver subject |

All timestamps use `timestamptz`. The exact FK target column names must be reconciled with the final unit and population contracts before SQL authoring. This contract does not imply those referenced tables or their version rows are already implemented.

## 5. Version constraints and referential integrity

- Primary key: `indicator_version_id`.
- FK: `indicator_id REFERENCES research_catalogue_indicators(indicator_id)`; deletion must be RESTRICT/NO ACTION, never CASCADE.
- Unique version: `UNIQUE (indicator_id, version_number)`.
- Check: `version_number > 0`.
- `canonical_name`, `definition` and `change_summary` must be non-empty after trimming.
- If both validity dates are present, enforce the agreed date-bound convention and reject an end before the start.
- The date-bound convention (closed or half-open interval) must be explicit before implementation. Do not mix conventions across catalogue entities.
- If `approval_status = 'approved'`, `approved_at` and `approved_by` must be present. Pending/draft rows must not be represented as approved.
- `reference_population_version_id` and `default_unit_version_id` must reference exact immutable version rows, not a mutable parent identity.
- The population and unit contracts must expose stable composite keys that allow the database to validate that a referenced version belongs to the intended parent identity.
- No cascading deletion of an indicator or definition version is permitted.
- Version numbers need not be consecutive; gaps are acceptable, reuse is not.
- Concurrent version creation must be protected by the unique constraint and transaction-safe assignment; clients must not choose a duplicate version number unchecked.

## 6. Definition semantics and required metadata

### 6.1 Definition content

A version definition should describe the measured concept precisely enough that an independent reviewer can determine what a reported value represents. Where applicable, it should specify:

- Unit of analysis (person, household, dwelling, establishment, event, area, or other entity).
- Numerator meaning and inclusion/exclusion rules.
- Denominator meaning and eligibility rules.
- Reference population, including relevant age, residency, sex, eligibility or other boundaries where they define the concept.
- Time basis and reference-period interpretation.
- Geographic scope if it is intrinsic to the indicator definition.
- Formula, aggregation or estimation method.
- Whether the result is a count, proportion, percentage, rate, ratio, index, mean, median or another measure.
- Important known limitations and interpretation warnings.

Not every item applies to every indicator. NULL must mean not supplied/not applicable only when the contract explicitly distinguishes those states; do not use empty strings, invented defaults or guessed definitions to fill gaps. A later implementation may need explicit applicability flags or structured metadata, but that requires a separate reviewed schema change.

### 6.2 Numerator and denominator

- Numerator and denominator definitions are separate from the observed numeric numerator/denominator values stored on a VDC observation.
- Do not assume every indicator is a ratio or percentage.
- If a definition requires a denominator, its meaning and eligibility rules must be explicit before the version can be approved.
- If a source does not publish a numerator or denominator, preserve that fact as unknown; do not derive one from a percentage or other aggregate without a separately approved calculation method.
- Two indicators with the same numerator label but different inclusion criteria are not automatically equivalent.
- A denominator substitution or population approximation is not allowed by this contract.

### 6.3 Population and unit references

- The population and unit references are optional only where the indicator's definition genuinely does not require a canonical population/unit or where the definition explicitly records that the information is unavailable.
- A referenced population/unit must point to an exact approved version, not merely the current parent identity.
- Changing a population definition or unit meaning does not silently alter an already approved indicator version.
- A changed population or unit assumption may require a new indicator version, but the exact compatibility policy must be agreed with the separate population/unit contracts.
- A default unit is descriptive metadata, not permission to convert incoming observations.
- No unit conversion, denominator adjustment, inflation adjustment, period alignment, geography roll-up/down or other harmonisation is authorised by this contract.

## 7. Version lifecycle and immutability

### 7.1 Proposed lifecycle

`draft → pending_review → approved`

A submitted definition may be returned to draft for correction or rejected with a reason through a future authorised workflow. An approved version may later be marked `deprecated` or `withdrawn` under an approved policy, but its definition content remains historically immutable.

### 7.2 Mutation rules

- Draft and pending-review rows may be edited only by an authorised future catalogue workflow.
- Approval freezes all semantic fields: indicator identity, version number, canonical name, definition, numerator/denominator semantics, calculation method, population/unit version references, validity dates and source basis.
- A substantive definition change creates a new version with a higher version number and a non-empty change summary.
- An approved version is never updated in place to correct its meaning and is never hard-deleted.
- Lifecycle status changes must preserve actor, timestamp, reason and previous state in an approved audit mechanism.
- The blueprint currently has no shared catalogue audit-event table. This contract does not add one. The audit store, retention, read permissions and backup requirements remain blockers to executable schema approval.
- A correction to a version must not rewrite any VDC observation's source-reported label, source definition snapshot, reported value or historical canonical reference.
- If a prior version is discovered to be materially wrong, mark it through a controlled status path and publish a corrected successor; do not silently repoint historical observations.

### 7.3 Validity and overlap

Version numbers express catalogue sequence, not necessarily a source's publication chronology or effective dates. Effective dates must be supported by evidence. If dates are unknown, leave them NULL.

Rules for overlapping effective-date ranges, retroactive definition corrections, and whether a newly approved version may be effective before its approval date remain open. Do not enforce a guessed no-overlap rule until governance and domain requirements settle the policy.

## 8. Canonical matching and source provenance

A VDC observation must preserve source-reported facts independently from any canonical interpretation, including:

- Exact source indicator code/series identifier.
- Exact source indicator name and definition text.
- Exact publication/release reference and extraction-time citation snapshot.
- Source-reported unit, geography label/code, period label and numerator/denominator where supplied.
- Source locator, caveats, methodology notes and accessed timestamp.

A canonical reference supplements these facts; it never replaces them.

Canonical mapping rules:

1. No automatic mapping by name similarity, keyword overlap, translation, source code pattern or publisher identity.
2. A proposed mapping must cite evidence showing conceptual fit, including numerator/denominator, population, time basis, unit and method where applicable.
3. The mapping must identify the exact `indicator_version_id`, not only `indicator_id`.
4. A reviewer must be able to conclude “not equivalent” or “insufficient evidence”; an unmapped observation is a valid state.
5. A source indicator's definition changing does not silently update the canonical mapping. Reassessment must be explicit and auditable.
6. Similar indicator labels from different publishers are not evidence of equivalence.
7. Canonical indicator identity does not imply that two values are comparable; unit, geography, period, population, methodology and estimate-quality checks remain separate gates.
8. The current blueprint has not defined a dedicated mapping/crosswalk table or mapping approval lifecycle. Until such a contract is approved, canonical linkage must be treated as an optional exact reference with provenance, not a reusable global equivalence assertion.

## 9. Read/write and tenant-security target

This is a conservative technical target, not an approved policy or executable RLS definition.

- Anonymous access: denied.
- Authenticated read: approved indicator identities and approved definition versions only, subject to GOV-03 and final catalogue visibility policy.
- Authenticated direct INSERT/UPDATE/DELETE: denied.
- VDC permissions, including VDC system administration, do not grant shared catalogue write authority.
- No global curator role, SECURITY DEFINER write RPC, feed ingestion or shared write grant until GOV-01/GOV-02/GOV-06 are resolved.
- Draft, pending, rejected and disputed content must not leak through direct tables, views, RPCs, Realtime, exports or caches.
- Tenant observation links must be VDC-scoped on the tenant side; shared indicator IDs do not weaken composite tenant foreign keys or private source-review boundaries.
- Actor identity is derived from authenticated server context, never trusted from request payloads.
- The final RLS/grant design must be tested with real local Auth-issued JWTs and PostgREST, including anonymous, unauthorised, inactive, pending and cross-VDC users.

## 10. Required security, integrity and domain tests

Before executable SQL is authored, add disposable PostgreSQL and local Supabase Auth/PostgREST tests for:

1. Duplicate indicator codes rejected, including case/whitespace variants.
2. Different indicators may share the same preferred name; names are not unique identity keys.
3. A stable indicator code cannot be reassigned to a different concept.
4. Duplicate `(indicator_id, version_number)` rejected under concurrent creation.
5. A version cannot reference a missing indicator, population version or unit version.
6. Population/unit references must resolve to the exact parent/version combination.
7. Invalid validity date ranges rejected; agreed boundary semantics tested.
8. Draft and pending versions are not exposed as approved catalogue definitions.
9. Approval requires trusted actor/time provenance and approved authority.
10. Approved semantic fields cannot be edited or deleted through SQL roles, direct API, RPC, views or service paths available to ordinary clients.
11. A substantive correction creates a new version and preserves the previous definition.
12. Deprecated/withdrawn identities and versions remain resolvable for historical records but are blocked for new mappings according to approved policy.
13. A source observation retains its original source name/code/definition even when a canonical reference is attached.
14. No name-similarity or source-code heuristic creates a canonical mapping.
15. Two near-identical labels with different numerator/denominator definitions are not automatically accepted as equivalent.
16. Missing numerator, denominator, population, unit or method remains unknown and blocks any comparison that requires it.
17. No unit conversion, denominator substitution, time alignment or geographic roll-up occurs implicitly.
18. A user authorised in VDC A cannot read or alter VDC B's source reviews/observations while using shared catalogue references.
19. VDC managers and system administrators cannot write shared catalogue rows.
20. Forged `created_by`, `reviewed_by` or `approved_by` values are rejected/ignored; trusted actors are derived from Auth.
21. Views, RPCs, Realtime, exports and caches enforce the same publication-state and tenant boundaries.
22. Audit history captures status changes and semantic approvals with sufficient provenance for independent review.

These tests must be added to the disposable test suite; passing existing publisher/release or external-statistics tests does not prove this indicator schema is implemented.

## 11. Governance decisions and unresolved design questions

The following remain explicit blockers; this contract selects no option:

- **GOV-01:** Who owns the shared catalogue and is accountable for indicator identity disputes and corrections?
- **GOV-02:** Who may propose, verify, review and approve indicator identities and definition versions? Must proposer, reviewer and approver be separate?
- **GOV-06:** Which body/domain experts approve canonical indicator definitions and source-to-canonical mapping evidence?
- **GOV-07:** Which statistical estimate types require standard error, confidence interval, margin of error, weighting, sample design, precision and suppression metadata?
- Domain vocabulary: which broad indicator domains and controlled subdomains are authorised?
- Definition template: which fields are mandatory for counts, proportions, rates, ratios, indices and other indicator classes?
- Effective-date policy: date interval convention, overlapping versions, retroactive corrections and approval/effective-date relationship.
- Identity lifecycle: deprecation, withdrawal, dispute, replacement and reactivation rules.
- Mapping governance: whether a future source-indicator mapping table is required, and who can approve and revise mappings.
- Audit: event storage, access, retention, backup and immutable actor provenance.
- Cross-contract compatibility: exact version FK contracts for units and populations.

## 12. Acceptance criteria for future SQL authoring

This contract is ready to be translated into executable SQL only when:

- Relevant governance decisions are formally recorded with approving authority, date, rationale, scope and conditions.
- Indicator identity, domain vocabulary and stable-code policy are approved.
- Definition templates and applicability rules for numerator, denominator, population, unit and method are settled.
- Version validity dates, correction and lifecycle policies are specified.
- Unit and population version contracts provide compatible, enforceable foreign-key targets.
- Audit-event storage, actor provenance and retention are resolved.
- Canonical matching/mapping governance is decided; no implicit equivalence is introduced.
- RLS, grants and any curator workflow are independently reviewed.
- Disposable PostgreSQL and local Auth/PostgREST tests are written and pass.
- A migration plan, backup/restore rehearsal and separate explicit deployment approval are completed.

## 13. Explicit non-actions and current status

- This is a proposed design contract only.
- No executable SQL has been created or placed in `supabase/migrations/`.
- No catalogue records, database objects, roles, permissions, grants, policies or RPCs have been created or changed.
- No canonical indicator mapping has been made.
- No real respondent or VDC financial data has been accessed or changed.
- No hosted Supabase project has been modified.
- PR #14 remains open and draft; it must not be merged without explicit approval.

**Contract status: PROPOSED — NOT READY FOR SQL MIGRATION.**
