# Cross-Instrument Schema Conformance Matrix — v0.1

**Review date:** 5 December 2026  
**Branch:** `feature/research-community-intelligence-foundation`  
**Status:** In progress — this matrix is a technical audit, not VDC approval or fieldwork authorisation.

## 1. Verified baseline

The catalogue contains 20 draft instruments and 426 registered source identifiers. Individual instrument tests have verified the source identifiers and exact source labels. The cross-instrument regression test now checks all 20 schema files against the registry, canonical draft status, collection authorisation, source-registry version, exact source-item coverage, exact labels, source provenance and canonical collection-unit arrays.

Recent corrections:
- Standardised all registry instrument version labels to `0.1-draft`.
- Added the shared `source_registry_version: "0.1"` field to the ten schemas where it was missing.
- Standardised `collection_units` as a non-empty array across all 20 schemas, retaining legacy fields for traceability.
- Added complete source provenance metadata to POP-DEM-01 items.
- Restricted PRJ-IMP-20's `do_not_infer_zero` marker to PRJ-10.a only.

The new cross-instrument static test has passed in the latest push run. PostgreSQL and Supabase integration checks are still being completed for that run.

## 2. Field-level conformance scan

The following counts were obtained by scanning the 426 top-level schema items against the shared item contract. “Missing” means the named property is absent from the item itself; it does not imply the underlying subject is entirely undocumented elsewhere in the schema.

| Contract field | Present | Missing | Finding |
|---|---:|---:|---|
| Stable item ID | 426 | 0 | Aligned |
| Source item ID mapping | 426 | 0 | Aligned |
| Exact source label | 426 | 0 | Aligned |
| Section mapping | 426 | 0 | Aligned |
| Response type | 426 | 0 | Aligned |
| Required flag | 426 | 0 | Aligned |
| Options property | 426 | 0 | Aligned |
| Source provenance | 426 | 0 | Aligned after POP-DEM-01 correction |
| Answer-state allowance | 105 | 321 | Incomplete |
| Sensitivity classification | 353 | 73 | Incomplete |
| Purpose limitation | 87 | 339 | Incomplete |
| Access class | 87 | 339 | Incomplete |
| Statistics eligibility | 351 | 75 | Incomplete |
| Enumerator guidance | 0 | 426 | Not yet normalised at item level |
| Normalisation status | 390 | 36 | Incomplete |

The counts are structural presence checks, not a judgement that the populated values are substantively correct. Conditional rules, response-type-specific validation, options, skip dependencies, denominator semantics and child-field mappings still require separate review.

## 3. Top-level shared contract gaps

| Canonical field | Current position | Required action |
|---|---|---|
| `collection_units` | 20/20 now use a non-empty string array | Retain and test |
| `respondent_pathways` | No schema yet uses the canonical field name; related information exists in instrument-specific forms | Map existing pathways and eligibility without inventing respondent classes |
| `consent_and_authority` | No schema yet uses the canonical field name; consent/authority content is distributed across items and eligibility rules | Build item references and distinguish consent from authority to share third-party/administrative records |
| `answer_state_policy` | No schema yet uses the canonical field name; answer-state lists and lifecycle definitions vary | Standardise answer states separately from consent, eligibility, evidence and data-quality states |
| `logic_rules` | Present in 19/20; POP-DEM-01 uses legacy `cross_field_validations` and `critical_rules` | Map POP rules without losing existing logic |
| `validation_rules` | Present in 19/20; POP-DEM-01 uses item and cross-field validation structures | Map POP validation rules |
| `privacy_controls` | Present in 19/20; POP-DEM-01 uses `implementation_constraints` and `limitations` | Map POP privacy controls |
| `reporting_controls` | Present in 19/20; POP-DEM-01 uses `limitations` and item-level restrictions | Map POP reporting controls |
| `release_gates` | Present in 19/20; POP-DEM-01 uses `critical_rules` and `implementation_constraints` | Add explicit fail-closed release gates for POP |

## 4. Required remediation sequence

1. Define the canonical `respondent_pathways`, `consent_and_authority` and `answer_state_policy` structures, with draft/pending states where VDC decisions are still required.
2. Map each instrument's actual consent, respondent-authority and administrative/observation pathways to those structures. A respondent's consent must not be treated as authority to disclose another person's or institution's records.
3. Complete item-level answer-state allowances, sensitivity, purpose limitation, access class, statistics eligibility, enumerator guidance and normalisation status. Do not infer classifications merely to fill blanks; use an explicit pending/non-renderable status where a decision is not yet supported.
4. Map the legacy POP-DEM-01 fields into the canonical logic, validation, privacy, reporting and release-gate fields.
5. Extend regression tests to validate types, allowed state vocabularies, fail-closed placeholders, item-level classifications and nested child mappings.
6. Re-run the full PostgreSQL, Supabase Auth/RLS and static test suite after each controlled batch of changes.
7. Only then close the cross-instrument technical review and prepare the requested explanatory PDF.

## 5. Governance boundary

All 20 instruments remain draft-only. Formal VDC approvals: **0/20**. Real-data fieldwork: **not authorised**. No production database change, live questionnaire activation or field collection is permitted by this matrix or by passing technical tests.
