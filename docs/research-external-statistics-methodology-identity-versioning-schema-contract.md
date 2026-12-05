# External Statistics — Methodology Identity and Versioning Schema Contract

**Status:** Proposed schema contract; not an approved governance decision  
**Reviewed:** 5 December 2026  
**Scope:** Stable methodology concepts and immutable, versioned methodology definitions used by external-statistics indicators and observations  
**Blueprint alignment:** Retains the two proposed shared tables: `research_catalogue_methodologies` and `research_catalogue_methodology_versions`  
**Safety boundary:** Documentation only. No SQL, migration, database object, RLS policy, RPC, permission, hosted Supabase change, real-data ingestion, respondent collection, deployment or PR merge is authorised.

## 1. Purpose and decision

Methodology describes the procedures and statistical methods used to define, collect, process, adjust, weight, estimate or derive a reported result. A methodology is not the same thing as an indicator, population, unit, geography or estimate type.

This contract defines the proposed identity/version boundary for reusable methodology definitions. A stable methodology identity represents a durable methodological concept. Each materially different definition is a separate immutable version. Indicators and observations may reference exact methodology versions where supported by source evidence and review.

**Migration readiness: NOT READY.** The methodology dictionary depends on unresolved cross-contract decisions concerning shared-catalogue governance, exact-version references, lifecycle vocabulary, effective dates, provenance, audit storage and mandatory metadata by estimate type.

## 2. Non-equivalence rules

The following concepts must remain distinct:

- **Methodology:** how the statistic was produced, such as a sampling design, data-collection protocol, weighting procedure or estimation procedure.
- **Estimate type:** the nature of the reported result, such as census count, sample estimate, administrative count, modelled estimate, rate or index.
- **Indicator:** the measured concept or quantity, including its numerator, denominator and calculation definition.
- **Population:** the target or reference population to which the result relates.
- **Unit:** the measurement unit of the reported quantity.
- **Publisher/release:** who issued the source and which immutable publication release contains the reported information.

Examples:
- “Sample estimate” is an estimate type, not a complete methodology.
- “Household survey” may describe a collection mode or survey family, but does not by itself define the sampling frame, design, selection probabilities, weighting or estimator.
- “Administrative data” identifies a source/production context, but does not establish completeness, coverage, deduplication or adjustment method.
- “Modelled estimate” is an estimate type; the model specification, inputs, calibration and uncertainty procedure belong in methodology metadata where available.
- “Census” as an estimate type does not establish that coverage was complete or that non-response and undercount adjustments were absent.

No inference may fill in missing methodological detail.

## 3. Proposed table: stable methodology identity

**Table:** `research_catalogue_methodologies`

The identity row represents a durable methodology concept, not a specific procedure version or a broad label inferred from a source.

| Field | Proposed type | Null? | Rule / purpose |
|---|---|---:|---|
| `id` | uuid | No | Proposed PK; exact PK naming must be reconciled with cross-contract convention |
| `methodology_code` | text | No | Stable, unique, non-recycled catalogue code |
| `display_name` | text | No | Short human-readable identity label |
| `status` | text | No | Identity availability/dispute state; distinct from version approval |
| `created_at` | timestamptz | No | Server-generated creation time |
| `created_by` | uuid | Conditional | Trusted actor subject where approved workflow supports attribution |

### 3.1 Identity constraints

- Proposed primary key: `id`.
- Stable code unique across the shared methodology catalogue under an approved case/whitespace normalization policy.
- Code and display name must be non-empty after trimming.
- Codes must not be recycled after deprecation or withdrawal.
- Identity status does not imply that a particular version is approved, effective or suitable for a given observation.
- Identity rows with versions or historical references must not be hard-deleted.
- Deletion of referenced identity rows is RESTRICT/NO ACTION, never CASCADE.
- Renaming a display label does not rewrite historical version definitions or source-reported snapshots.
- No identity is created automatically from keywords, source methodology notes, publisher codes or fuzzy text similarity.

### 3.2 Candidate identity states

Candidate values only: `proposed`, `active`, `deprecated`, `withdrawn`, `disputed`. These are not approved enum values or an authorised state machine. Exact states and transitions depend on GOV-01, GOV-02, GOV-06 and GOV-10.

## 4. Proposed table: immutable methodology definition versions

**Table:** `research_catalogue_methodology_versions`

The blueprint currently proposes these core fields: `id`, `methodology_id`, `version_number`, `methodology_type`, `definition`, `sampling_frame`, `sampling_method`, `weighting_method`, `estimation_method`, `valid_from`, `valid_to`, `approval_status`, and `created_at`.

This contract retains those fields and adds the provenance and lifecycle fields below as a logical target requiring integrated schema review.

| Field | Proposed type | Null? | Rule / purpose |
|---|---|---:|---|
| `id` | uuid | No | Proposed version-row PK |
| `methodology_id` | uuid | No | FK to `research_catalogue_methodologies(id)` |
| `version_number` | integer | No | Positive, unique within parent identity |
| `methodology_type` | text | No | Broad classification of methodology concept; controlled vocabulary unresolved |
| `definition` | text | No | Complete human-readable definition and scope |
| `sampling_frame` | text | Yes | Population/list/frame from which units could be selected |
| `sampling_method` | text | Yes | Selection design and procedure, where applicable |
| `weighting_method` | text | Yes | Weight construction, adjustment and calibration, where applicable |
| `estimation_method` | text | Yes | Estimator or calculation procedure, where applicable |
| `collection_mode` | text | Yes | Collection mode/protocol, if material |
| `processing_method` | text | Yes | Editing, validation, deduplication, imputation or transformation procedures |
| `adjustment_method` | text | Yes | Coverage, non-response, seasonal, calibration or other adjustments |
| `uncertainty_method` | text | Yes | Variance, standard error, interval or uncertainty estimation procedure |
| `limitations` | text | Yes | Known methodological limitations |
| `valid_from` | date | Yes | Evidence-backed effective date |
| `valid_to` | date | Yes | Evidence-backed effective end date |
| `change_summary` | text | Conditional | Required for later versions |
| `source_basis` | text | Yes | Evidence basis, not replacement for source provenance |
| `approval_status` | text | No | Proposed lifecycle state |
| `created_at` | timestamptz | No | Server-generated |
| `created_by` | uuid | Conditional | Trusted proposer actor |
| `submitted_at` | timestamptz | Yes | Workflow timestamp |
| `submitted_by` | uuid | Yes | Trusted actor |
| `reviewed_at` | timestamptz | Yes | Workflow timestamp |
| `reviewed_by` | uuid | Yes | Trusted actor |
| `approved_at` | timestamptz | Yes | Workflow timestamp |
| `approved_by` | uuid | Yes | Trusted actor |

The extra fields are proposed logical metadata, not approved columns. They may later be grouped into structured sub-records or normalized reference data if the integrated contract demonstrates a clear need. Do not expand the blueprint table inventory without explicit review.

## 5. Methodology classification and structured meaning

### 5.1 Methodology type

The blueprint's `methodology_type` is required, but its controlled vocabulary is unresolved. Candidate broad categories for review include:
- census enumeration procedure;
- probability sample survey;
- non-probability sample procedure;
- administrative-record compilation;
- registry-based production;
- model-based estimation;
- experimental or quasi-experimental design;
- qualitative or mixed-method procedure;
- derived/calculated statistic;
- other, explicitly described.

These are candidate categories, not approved values. They must not be used to infer estimate type, statistical quality or comparability.

### 5.2 Sampling frame and sampling method

Where a sample design is used, preserve the frame description, coverage, selection stages, clustering, stratification, selection probabilities and replacement/non-response rules when known and material. “Random sample” alone is not a sufficient design description.

For census or non-sample production, sampling fields may be not applicable; do not invent a sampling method to satisfy a field. Distinguish a true census design from a purported census with incomplete coverage or non-response.

### 5.3 Weighting method

Where weights are used, document the weight basis and relevant construction steps, such as base/design weights, non-response adjustment, calibration/post-stratification, trimming or normalization, and the reference controls where known.

- A missing weighting description does not mean equal weights.
- A weight value is not itself the weighting methodology.
- Do not reconstruct weights from aggregate outputs without source evidence.
- Preserve whether the source says no weighting was applied, weighting was not applicable, or weighting information was not supplied.

### 5.4 Estimation method

Where applicable, describe the estimator or derivation, including aggregation, ratio/rate construction, model specification, calibration, seasonal adjustment, smoothing or other transformations. A formula alone may not describe assumptions, inputs, fitting period or estimation domain.

Do not assume that two estimates with the same displayed formula use the same estimator, inputs, treatment of missing data or variance procedure.

### 5.5 Collection and processing

Collection mode and processing method may include interview, paper, computer-assisted, administrative extraction, register linkage, editing, deduplication, imputation and validation. Record only what is supported by source documentation.

Imputation must not be inferred from a complete-looking output. A source statement that values were imputed should preserve the stated method and scope; the catalogue must not invent imputed respondent-level records.

### 5.6 Adjustment and uncertainty

Coverage, non-response, seasonal, calibration and other adjustments must be described separately when known. Uncertainty methodology should identify the procedure and assumptions where available. A standard error, confidence interval or margin of error is an observation-level reported statistic; it must not be fabricated from a methodology label.

### 5.7 Applicability and unknown values

For every optional methodology component, distinguish:
- applicable and documented;
- applicable but not supplied;
- unknown after review;
- explicitly not applicable;
- explicitly not used;
- withheld/not disclosed.

The physical schema must not silently conflate these states. Null semantics and any structured applicability metadata require a shared cross-contract decision.

## 6. Identity/version integrity

Proposed constraints:

- PK on version row `id`.
- FK `methodology_id REFERENCES research_catalogue_methodologies(id)`, with RESTRICT/NO ACTION deletion.
- Unique `(methodology_id, version_number)`.
- Check `version_number > 0`.
- Required `methodology_type` and `definition` must be non-empty after trimming.
- If both validity dates are present, `valid_to` must not precede `valid_from`, subject to the final interval convention.
- Approved rows require `approved_at` and `approved_by`.
- Version numbers may have gaps; used numbers cannot be reused.
- Concurrent version allocation must be transaction-safe and protected by uniqueness.
- Approved semantic fields are immutable.
- Child references target exact version rows, never “current” or “latest” parent identities.

### 6.1 Composite FK integrity

A simple FK to version-row UUID establishes existence. Where a child stores both the methodology identity and version ID, the database must also prove that the version belongs to that identity. The integrated design should expose a composite unique key such as `(id, methodology_id)` and use it in child composite FKs.

Avoid storing a redundant methodology identity in a child if it serves no integrity or query purpose. Exact PK naming and composite-key conventions remain subject to the cross-contract consistency review.

## 7. Version lifecycle, approval and correction

Candidate version lifecycle: `draft → pending_review → approved`, with possible return, rejection, deprecation and withdrawal states. This is a proposed engineering model, not an approved workflow.

- Draft/pending definitions may be edited only through an authorised future workflow.
- Approval freezes semantic fields.
- A material change to sampling frame, design, selection, weighting, estimator, collection, processing, adjustment, uncertainty or limitations creates a new version.
- Every later version requires a non-empty change summary.
- Approved versions are not edited in place or hard-deleted.
- Corrections and withdrawals preserve historical definitions and references.
- Transitions require trusted actor, timestamp and reason in an approved audit mechanism.
- The two-table methodology blueprint does not provide a shared audit-event table. Audit storage, retention, access and backup remain blockers.
- Approval of a methodology version does not mean that it is appropriate for every indicator, population, publisher or estimate type.

## 8. Effective dates and historical meaning

Version number is a catalogue sequence, not a source chronology. Effective dates must be supported by evidence.

Before implementation, decide:
- closed versus half-open date intervals;
- meaning of null start/end dates;
- whether concurrent approved versions are permitted;
- how overlaps are handled;
- how retroactive corrections are represented;
- distinction between effective date, approval date, publication date and observation reference period.

Do not infer validity from row creation time, choose the newest version automatically, or silently resolve overlapping validity ranges. Ambiguous applicability requires review.

## 9. Relationship to estimate type, indicator and population

### 9.1 Estimate type remains separate

The observation-level `estimate_type` in the blueprint remains separate from methodology. Candidate estimate types in the blueprint include census, sample estimate, administrative count, modelled estimate, rate, index and other. The allowed vocabulary and applicability rules are not approved here.

One estimate type may be produced using different methodologies, and one methodology may produce multiple estimate types. Neither field may be inferred from the other.

### 9.2 Indicator definition

An indicator version may reference an exact default methodology version where its definition establishes one. The reference must not be interpreted as proof that every source observation used that method.

- An indicator default is not an observation-level assertion.
- A material change to the indicator's methodology requirement may require a new indicator version.
- No method is assigned solely because it is common for the publisher or indicator family.
- The indicator's `calculation_method` and methodology version must have clearly separated semantics; the former describes the indicator formula/calculation, while the latter captures the wider statistical production procedure.
- If the same text appears in both fields, duplication must be justified and managed as independent snapshots.

### 9.3 Population and denominator

A methodology version does not define or replace the target population or denominator. Exact population version references remain governed by the population contract. A methodology change cannot silently substitute a population, denominator, eligibility rule or unit.

## 10. Relationship to VDC observations and source evidence

The observation blueprint includes optional `methodology_version_id`. It must reference an exact version only where the source evidence or a reviewed mapping supports it.

- Preserve source-reported methodology notes, text, codes and publication snapshots independently of the canonical link.
- Null canonical methodology means unmapped/unverified, not “use the indicator default”.
- Never copy an indicator's default methodology into an observation without evidence and explicit review.
- Never infer sampling, weighting, imputation, adjustment or uncertainty methods from the estimate type or publisher.
- Historical observation revisions retain the exact version and source text used at that time.
- A later catalogue correction does not rewrite prior observations or comparison snapshots.
- Remapping must be explicit, permission-checked, reasoned and auditable.
- Methodology match alone does not establish comparability; indicator, population, unit, geography, period, estimate type, uncertainty and suppression checks remain separate gates.

## 11. Comparison rules

The current comparison gate remains conservative and exact-match-only.

A future persisted comparison must pin the exact methodology version and observation revision for each item, alongside the exact indicator, population, unit, geography and comparison-rule versions.

- Different methodology versions are not presumed equivalent.
- Same methodology identity with different versions is not presumed equivalent.
- Same broad methodology type is not proof of methodological equivalence.
- A missing methodology reference is not interpreted as “same method”.
- No automatic compatibility crosswalk, conversion or harmonisation is introduced by this contract.
- Any future compatibility policy requires its own governed, versioned and auditable contract.

## 12. Shared catalogue and tenant security boundary

Methodology identities and versions are shared-catalogue records. VDC source reviews, observations, private notes, comparison decisions and audit records remain tenant-owned.

- Existing VDC roles do not gain shared catalogue write authority.
- Shared catalogue read visibility remains subject to GOV-03.
- Ownership and propose/verify/approve authority remain subject to GOV-01 and GOV-02.
- Authenticated actor provenance must be derived from trusted server context, not client-supplied actor IDs.
- Tenant-owned records must retain non-null `vdc_id`; tenant-to-tenant FKs include `vdc_id`.
- Shared methodology references must not expose another VDC's private records.
- No anonymous access or broad shared-catalogue policy is authorised here.

## 13. Licensing, attribution and evidence

Methodology descriptions may be derived from publisher manuals, technical reports or licensed documentation. Preserve source attribution and applicable rights evidence. Public availability does not automatically permit unrestricted reproduction or redistribution.

The methodology dictionary does not replace publisher/release provenance, licence snapshots or citation records. Rights and attribution remain governed by GOV-04 and the publisher/release contract.

## 14. Required future adversarial tests

These tests are proposed for disposable PostgreSQL and local Supabase Auth/PostgREST suites only after governance and integrated schema approval. They are not claimed to be implemented or passing.

### Identity and version integrity
1. Duplicate methodology codes are rejected under approved normalization rules.
2. A code cannot be recycled after withdrawal.
3. Duplicate version numbers within one identity are rejected, including concurrent creation.
4. The same version number under distinct identities is permitted.
5. A version cannot reference a nonexistent identity.
6. A child composite reference cannot pair a version ID with a different methodology identity.
7. Referenced identities and versions cannot be hard-deleted or cascade-deleted.

### Definition and semantic validation
8. Empty/whitespace methodology type or definition is rejected.
9. Sampling metadata is not required for explicitly non-sampling methods unless an approved rule says otherwise.
10. A sampling design with missing frame/selection detail is flagged for review where required.
11. Missing weighting information is not interpreted as equal weighting.
12. Explicitly unweighted, not applicable, unknown and not supplied remain distinguishable.
13. Estimate type cannot be substituted for methodology type.
14. Collection, processing, adjustment and uncertainty fields preserve their separate meanings.
15. Invalid or contradictory validity intervals are rejected under the approved date convention.

### Lifecycle and provenance
16. Approved methodology semantic fields cannot be changed through table, view, RPC, Realtime, export or Storage paths.
17. A material methodology change requires a new version and change summary.
18. Approval requires trusted actor, timestamp and reason.
19. Corrections and withdrawals preserve old definitions and historical links.
20. Client-supplied actor IDs cannot forge proposer, reviewer or approver identity.

### Observation and tenant isolation
21. An observation can reference only an exact valid methodology version or remain explicitly unmapped.
22. An observation's null methodology link is not silently populated from an indicator default.
23. Source-reported methodology text and extraction snapshots remain unchanged after canonical correction.
24. VDC A cannot read, link to or alter VDC B's private source review, observation, notes or comparison data through methodology references.
25. Shared catalogue visibility follows approved state-based policy without exposing tenant-private data.

### Comparison safety
26. Comparison snapshots pin exact methodology version IDs and observation revisions.
27. Different versions or identities are not automatically treated as equivalent.
28. Missing methodology evidence blocks any rule that requires it; it is not assumed to match.
29. A catalogue correction does not rewrite an earlier comparison decision.
30. A method match does not bypass population, unit, geography, period, estimate-type or uncertainty checks.

## 15. Open decisions and dependencies

This contract intentionally does not resolve:

- **GOV-01:** shared catalogue owner and accountability.
- **GOV-02:** proposer, verifier and approver authority.
- **GOV-03:** shared catalogue read visibility.
- **GOV-04:** copyright, licensing, attribution and redistribution rights.
- **GOV-06:** canonical indicator/methodology approval authority.
- **GOV-07:** mandatory metadata by estimate type.
- **GOV-08:** VDC permissions for private notes, drafts, comparisons and audit.
- **GOV-09:** comparison decision persistence and approval.
- **GOV-10:** correction, withdrawal and historical citation policy.
- **GOV-11:** separate VDC review and shared publication state.
- **GOV-12:** comparison/audit retention and the missing shared-catalogue audit policy.
- Cross-contract primary-key, composite-FK and exact-version naming conventions.
- Lifecycle vocabulary and transition authority.
- Effective-date interval, null-date and overlap semantics.
- Structured vocabulary and missingness semantics for methodology type and optional components.
- The boundary between indicator `calculation_method` and methodology version fields.
- Which methodology fields are mandatory for each estimate type, if any.

## 16. Explicit non-actions and migration readiness

**Migration readiness: NOT READY.**

This contract:
- retains the two methodology tables already present in the blueprint;
- does not add tables to the target inventory;
- does not resolve any governance decision;
- does not create a methodology curator role or permission;
- does not author executable SQL or add a file under `supabase/migrations/`;
- does not change a database, RLS policy, grant, trigger, RPC or hosted Supabase project;
- does not collect or import real respondent, household or personal data;
- does not enable automatic method inference, equivalence, conversion or harmonisation;
- does not deploy functionality or merge PR #14.

The existing strict comparison behaviour remains unchanged.

## 17. Change log

- 5 December 2026: initial methodology identity and versioning schema contract drafted against the current additive migration blueprint, indicator/population contracts and cross-contract consistency review.
- Two-table blueprint retained; additional logical metadata and unresolved design decisions explicitly recorded.
- No executable SQL or database/application changes made.

**Contract result: PROPOSED — REQUIRES CROSS-CONTRACT RECONCILIATION AND GOVERNANCE REVIEW BEFORE SQL AUTHORING.**
