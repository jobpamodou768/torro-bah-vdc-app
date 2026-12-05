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

The latest push run (47528744612) has passed all three jobs: static security/contract tests, PostgreSQL runtime checks and Supabase Auth/RLS integration.

## 2. Field-level conformance scan — first harmonisation pass

A recursive scan covered **714 item records**: 426 registry-level items plus 288 child prompts. This scan measures explicit property presence, not substantive approval or the correctness of each classification.

| Item-level field | Present | Missing | Current interpretation |
|---|---:|---:|---|
| Stable item/child ID | 714 | 0 | Present |
| Source item mapping | 714 | 0 | Present |
| Source label / child label | 714 | 0 | Present |
| Section mapping | 714 | 0 | Present |
| Response type | 714 | 0 | Present |
| Required flag | 714 | 0 | Present |
| Options property | 714 | 0 | Present |
| Source provenance | 714 | 0 | Present; child prompts map to parent source ID |
| Answer-state allowance | 714 | 0 | Present; metadata-only rows use an empty array |
| Sensitivity | 714 | 0 | 73 items explicitly marked pending classification |
| Purpose limitation | 714 | 0 | 627 items carry the pending no-secondary-use marker |
| Access class | 714 | 0 | 627 items carry restricted/pending role-review marker |
| Statistics eligibility | 714 | 0 | All 714 currently excluded (false) pending indicator, denominator and disclosure review |
| Statistics eligibility status | 714 | 0 | Explicitly pending review |
| Enumerator guidance | 714 | 0 | All 714 explicitly not approved for administration |
| Normalisation status | 714 | 0 | Present |
| Answer-state source | 714 | 0 | Instrument source or shared-contract default explicitly identified |

There are 29 metadata/control rows with `response_type: "none"`; these have no respondent answer states. There are 685 answerable item or child-prompt records. No item is currently enabled for statistical reporting. A complete metadata structure does not mean the item is ready for use: pending purpose, access, sensitivity, statistics and enumerator fields remain release blockers.

## 3. Top-level shared contract gaps — first harmonisation pass

All 20 schemas now expose each canonical top-level field. The values remain deliberately explicit about what was mapped from source and what still requires review.

| Canonical field | Current position | Remaining substantive review |
|---|---|---|
| `collection_units` | 20/20 non-empty string arrays | Confirm the intended collection units and denominators |
| `respondent_pathways` | 20/20 canonical objects; 6 instruments preserve explicit source pathway arrays; 14 have an empty array with a pending status | Define and approve any additional pathways; none inferred |
| `consent_and_authority` | 20/20 canonical objects | Confirm source item gates, lawful authority, respondent consent and third-party sharing authority separately |
| `answer_state_policy` | 20/20 canonical objects with five distinct state dimensions and provenance | Review shared defaults against each instrument and any specialised states |
| `logic_rules` / `logic_rules_status` | 20/20; all 146 draft rules explicitly non-executable | Canonicalise operators, dependencies, conditions and server-side enforcement before any activation |
| `validation_rules` / `validation_rules_status` | 20/20; 260 draft validation statements; 0 executable validators | Canonicalise field-level constraints, option versions, stable error codes and server-side enforcement |
| `privacy_controls` | 20/20; POP legacy privacy source fields preserved | Complete role matrix, retention, withdrawal and incident handling |
| `reporting_controls` | 20/20; POP legacy limitations preserved | Confirm denominators, suppression and publication authority |
| `release_gates` | 20/20; POP legacy critical rules preserved and collection remains false | Verify every gate is executable and fail-closed before any release |

Consent/authority source-item IDs are currently text-match candidates for human review, not executable gate references. Instruments without a separately defined pathway remain visibly pending. Instruments missing source-defined lifecycle or evidence states use shared-contract defaults with explicit provenance markers; these are not misrepresented as original instrument policy.

## 4. Remaining substantive verification sequence

1. Review every pathway and eligibility mapping against its source questionnaire; confirm that empty pathway arrays remain pending rather than implying no eligible respondent exists.
2. Review the candidate consent and authority source-item references manually. Replace text-match candidates with exact, reviewed rule references only where the source supports them. Keep respondent consent separate from third-party record-sharing authority.
3. Review shared-contract state defaults for Q04–Q20 and confirm which interview lifecycle, evidence, logic/eligibility and data-quality states are appropriate to each instrument. Add specialised states only with documented rationale.
4. Review the 73 pending sensitivity classifications, 627 pending purpose limitations and 627 pending access classes. Do not downgrade sensitivity or broaden access merely to remove a pending marker.
5. Review all 714 statistics exclusions. Define eligible populations, numerators, denominators, missing-state treatment and disclosure rules before any item is marked statistics-eligible.
6. Author and review actual enumerator guidance only after the exact questionnaire wording, translations, safeguarding/referral procedures and field protocols are approved. Current guidance intentionally prohibits administration.
7. Review option lists, unconfigured categories, child-field mappings, conditional references, type-specific validation, server enforcement, versioning, correction/withdrawal and reporting controls.
8. Re-run the full PostgreSQL, Supabase Auth/RLS and static test suite after controlled changes. A successful run verifies the tested technical implementation only.
9. Close the cross-instrument technical review only after all substantive findings are resolved and independently checked; then prepare the requested explanatory PDF.

## 5. Governance boundary

All 20 instruments remain draft-only. Formal VDC approvals: **0/20**. Real-data fieldwork: **not authorised**. No production database change, live questionnaire activation or field collection is permitted by this matrix or by passing technical tests.


### Question-group and choice-list integrity scan

A further scan distinguished source-section containers from actual answerable prompts:

- **209** parent records are now explicit non-answer grouping containers. Their original source ID and label remain intact; the original requiredness is preserved in `group_required`; the parent has `response_type: "none"`, `required: false` and `persisted_as_answer: false`.
- The actual child prompts retain the answerable response type and their own requiredness/options.
- **241** records are now metadata/control or grouping-only rows; all have empty answer-state allowances and `persisted_as_answer: false`.
- **473** records remain answerable prompts or fields.
- **115** choice prompts have empty option arrays; all 115 have an explicit option source and `unconfigured_state: "non_renderable"`.
- **65** choice prompts contain proposed/placeholder option lists; all 65 are marked non-renderable.
- No duplicate option codes were found in the scanned option arrays.
- No metadata-only record is marked as a persisted respondent answer.

This avoids presenting a parent heading with no options as a real choice field, while retaining the exact registry structure and child prompt mapping. No proposed option list has been enabled.


### Conditional logic and rule-reference audit

All 20 instruments now declare `logic_rules_status.execution_enabled: false`. The 146 draft rules break down as follows:

- Q01: 3 legacy cross-field validation rule objects.
- Q02–Q12: 92 structured condition objects.
- Q13–Q20: 51 rules whose `when` conditions remain prose.

The source-item reference scan found no unresolved item identifiers in the reviewed rules. For Q13–Q20, the references are text-based and the conditions are still prose; the scan does not turn them into executable logic. The structured rules in Q02–Q12 also remain disabled until every operator, dependency, visibility/requiredness interaction and server-side validation behaviour is reviewed against the canonical logic contract.

No rule in any draft schema is authorised to execute in a live questionnaire. Canonical rule normalisation and dependency-graph validation remain open release gates.


### Response-type conformance and unresolved structures

The shared-type scan found and corrected two legacy `short_text` fields (POP-F03 and HH-F04) to the canonical `text` type while retaining their maximum-length validation and descriptive short-text class.

Q20 contains three child prompts that require structured objects: baseline/target (PRJ-10.a), outputs delivered (PRJ-13.a), and aggregate reach/inclusion information (PRJ-15.a). These now use the explicitly documented draft-only `structured_value` extension with item-specific fixed-key object shapes. The property types and requiredness remain unresolved, so all three are non-renderable and cannot be collected.

Twelve other items have unresolved response types across REL-INS-04, EDU-LIT-05, AGR-LIV-07 and DIS-INC-09. All twelve are now marked `requires_content_review` and `unconfigured_state: "non_renderable"`. No response type has been guessed to remove an unresolved status.

The response-type scan currently covers 714 records: 241 non-answer rows, 473 answerable records, including 3 non-renderable structured-value extensions. All 12 unresolved items and all 3 structured-value items remain blocked from rendering/collection.


### Answer-state separation audit

The top-level `answer_states` list and every item's `answer_states_allowed` now contain only the six canonical question-answer states. The original instrument-level list is preserved in `source_answer_states_legacy` for traceability.

Non-answer values found in the source lists were moved to their proper dimensions:
- `not_assessed` → evidence state (140 item-level occurrences);
- `not_authorised_to_share` → sharing-authority state (83 item-level occurrences);
- `missing_collection_error` → data-quality state (158 item-level occurrences);
- `not_recorded` → data-quality state (11 item-level occurrences);
- `withdrawn` → interview lifecycle (61 item-level occurrences).

These counts describe item-level state occurrences, not unique respondents or completed answers. Each schema's `answer_state_policy.reclassified_source_states` and affected item's `reclassified_source_states` preserve the source-to-dimension mapping. The cross-instrument test checks that each reclassified value exists in its destination dimension.


The answer-state reference scan is now also enforced by a regression test: every item reference found in logic or validation rules must resolve to a source item or child-prompt ID. The test covers structured rules and item references embedded in prose rules; it does not claim that prose rules are executable.


### Global rendering and fieldwork lock

All 20 schemas now explicitly set `rendering_enabled: false`, `fieldwork_authorised: false` and `collection_authorised: false`. Every one of the 714 item/child-prompt records has `render_status: "non_renderable_pending_formal_vdc_approval_and_fieldwork_authorisation"`. This is an explicit technical block in addition to the draft status, non-approved VDC status, disabled sensitive fields and non-renderable option placeholders.


### Validation execution status

All 20 schemas now explicitly set `validation_rules_status.execution_enabled: false` and `server_side_enforcement_enabled: false`. The current registry contains 260 draft validation statements or legacy mapping references. These statements are useful review requirements but are not yet executable validators. They must be translated into canonical field-level validation definitions and tested server-side before any questionnaire can be activated.


### Latest automated verification checkpoint

Pull-request workflow run `47533960198` completed successfully across all three jobs: static security/contract tests, PostgreSQL runtime checks and Supabase Auth/RLS integration. The static job reported **142 tests passed and 0 failed**. The later documentation-only review-log update has its own workflow run in progress; no questionnaire schema or test code changed after the passing run.
