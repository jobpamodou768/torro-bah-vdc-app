# Questionnaire Catalogue Quality Review Log — v0.1

**Review scope:** Q01–Q20 content drafts in `docs/questionnaires/`  
**Review status:** In progress — not a VDC approval or fieldwork authorisation  
**Branch:** `feature/research-community-intelligence-foundation`  
**Review date:** 5 December 2026

## 1. Purpose

This log records the catalogue-wide quality review that follows completion of the 20 questionnaire content drafts. The review checks structural consistency, question identifiers, respondent pathways, consent and withdrawal, answer-state handling, validation, evidence, statistics, privacy, offline restrictions and readiness boundaries.

A structural presence check is not a substantive validation of every question, skip condition, denominator, translation, legal basis, security control or field procedure. No questionnaire is approved for fieldwork by this review.

## 2. Confirmed catalogue facts

- All 20 questionnaire files were retrieved from the feature branch for review.
- Each file contains purpose/scope, respondent or contributor guidance, a question/instrument section, data-quality or validation guidance, privacy safeguards, statistics/reporting guidance or boundaries, approval requirements, and offline/security restrictions.
- Q01–Q05 use structured question tables with stable field IDs. A preliminary heading-only scan did not detect those IDs; direct table inspection confirmed the IDs are present. That scan result is not a defect.
- Q01–Q05 contain 162 distinct table field IDs in the retrieved drafts, with no repeated ID detected within those five instruments by the table-ID scan.
- Q06–Q20 use a different, largely heading-based question presentation. The two formats must be mapped consistently during app implementation; the difference alone is not evidence of a defect.
- The catalogue tracker records 20/20 content drafts, 0/20 approved questionnaires and 0 real-data fieldwork authorisations.

## 3. Changes made during this review

### Q19 — Village Assets / Resources

The AST-02 contributor consent and information-sharing rule was strengthened to explain:
- a contributor may pause or withdraw before submission without penalty;
- post-submission requests follow the VDC-approved privacy lifecycle and applicable law;
- respondent-linked personal information and raw interview material are handled separately from independently verified, non-personal asset facts that may have a distinct lawful stewardship purpose;
- any retained factual record should be detached from the contributor where possible, access-restricted as needed and remain open to correction or dispute; and
- the form must not promise deletion beyond the approved process or legal requirements.

This distinction prevents an interview withdrawal from being misrepresented as an automatic deletion of the authoritative, non-personal asset register.

### Q20 — Development Project Impact

The PRJ-02 consent and permitted-use rule was strengthened to explain:
- a contributor may pause or withdraw before submission without penalty;
- post-submission requests follow the VDC-approved privacy lifecycle and applicable law;
- respondent-linked personal information/raw interview material is distinguished from authoritative financial, contractual and audit records;
- the questionnaire cannot promise deletion of authoritative records maintained under separate lawful accountability requirements; and
- only minimum withdrawal/audit evidence should be retained, without copying withdrawn answer content.

These are draft wording improvements only. They do not implement the privacy lifecycle or establish the VDC's retention/legal decisions.


### Question identifier reconciliation

A source-aware identifier extraction was completed across all 20 draft instruments:

- Q01–Q05: 162 table-field identifiers.
- Q06–Q20: 264 question-section identifiers.
- Total: 426 identifiers, with no duplicate identifiers detected across the two source formats.
- The combined total is an identifier count, not a count of equivalent question units: Q01–Q05 identify table fields, while Q06–Q20 identify question sections.
- A machine-readable draft registry now records each instrument, source document, stable identifier and source label. Response schemas remain pending normalisation; the registry does not enable collection.
- A Node test checks registry coverage against the source documents, identifier uniqueness, source labels and draft-only status.

## 4. Review findings and remaining work

| Review area | Current finding | Required next action |
|---|---|---|
| Instrument identity and question IDs | Q01–Q05 have table IDs; Q06–Q20 use a different presentation style | Build one canonical instrument/question registry and map every field to stable IDs before app forms are implemented |
| Consent and contributor authority | Present across the catalogue, but pathways differ (self-report, proxy/household summary, key-informant, observation, administrative record) | Verify each pathway has the correct consent/authority basis; consent by a respondent must not be treated as authority to disclose third-party records |
| Withdrawal and correction | Explicitness varies by instrument and by pre-/post-submission stage | Complete a per-instrument lifecycle matrix; distinguish withdrawal of respondent-linked research data from correction/retention of independently authoritative non-personal records |
| Missing/declined states | Multiple instruments distinguish unknown, refusal, not applicable and zero; wording and enum labels vary | Standardise canonical answer-state codes and prove they are preserved in printable forms, digital forms, storage, calculations and exports |
| Conditional logic | Instruments define skip/branch rules with different levels of detail | Extract all conditional rules into a machine-readable registry; test no hidden question is answered, requiredness follows eligibility, and denominators exclude ineligible/not-shown records |
| Sensitive-data controls | Q03/Q04 and other sensitive instruments contain strong restrictions and disabled-by-default provisions | Verify hard server-side gates, role access, consent version pinning, no offline capture, retention/deletion and disclosure controls; documentation alone is insufficient |
| Evidence and verification | Evidence classes and verification requirements differ according to the subject | Standardise source/evidence metadata while preserving sector-specific competence limits and never upgrading a self-report to verified without evidence |
| Statistics and denominators | Denominator/period/coverage rules exist but are not uniform in detail | Create indicator definitions with units, numerator/denominator, population, reference period, missing-data rules and disaggregation; test calculations against fixtures |
| Disclosure and publication | Small-cell and privacy language is present in several instruments; thresholds and release rules are not uniformly settled | Apply the approved publication policy and adversarial disclosure review across every publication surface; do not assume a generic minimum threshold is sufficient |
| Printable/digital parity | Required in the drafts | Generate both from the same versioned question registry and compare exact IDs, wording, options, requiredness and skip logic |
| Offline collection | Offline restrictions and encryption prerequisites are documented | Keep disabled until device-held encryption, key lifecycle, recovery, revocation, sync integrity, deletion/backup limitations and independent review pass |
| Governance and fieldwork | No questionnaire is approved; no real-data collection is authorised | Obtain formal VDC decisions, documented version approval, role/access assignments, controlled pilot approval and independent checks before fieldwork |

## 5. Required canonical data contract

Before implementing forms, define and version a shared contract with at least:

1. `instrument_id`, instrument version, status and effective date;
2. stable `question_id`, wording, language/version and response type;
3. respondent/contributor pathway and eligibility rules;
4. purpose, consent text/version, consent outcome and withdrawal state;
5. allowed option codes and answer-state codes;
6. requiredness, visibility conditions, skip target and validation rules;
7. reference period, unit, numerator/denominator and applicable population;
8. sensitivity classification, access class and field-level permission;
9. evidence class, source reference, verification state and reviewer role;
10. retention class, correction/withdrawal procedure and audit event requirements;
11. printable/digital rendering metadata and offline eligibility (default false); and
12. publication/disclosure classification and approval state.

Do not make questionnaire content, consent wording, categories or skip rules editable by ordinary app users without versioning, approval and audit history.

## 6. Proposed next review sequence

1. Complete the consent/authority/withdrawal matrix for all 20 instruments.
2. Standardise answer-state codes and field validation semantics.
3. Extract and review all conditional/skip rules and denominator consequences.
4. Build the canonical instrument/question registry and map all 20 drafts.
5. Review sensitive-question gates and field-level permissions.
6. Review indicator definitions, statistics and disclosure risks.
7. Produce printable/digital parity fixtures from the same registry.
8. Conduct independent subject-matter, privacy and security review.
9. Obtain formal VDC approval before any controlled pilot or real-data fieldwork.

## 7. Explicit limitations

This review log does not claim that:
- every question has been substantively approved or validated;
- all skip logic or denominators are correct;
- any questionnaire has been implemented as a live app form;
- the app's production consent, withdrawal, retention or encryption controls are complete;
- offline collection is safe or enabled;
- any data has been collected from Torro Bah residents;
- any VDC resolution, legal/ethics approval or fieldwork permission exists; or
- the Research, Statistics & Community Intelligence module is complete.

**Current catalogue status remains: 20/20 content drafts; 0/20 approved; 0 real-data fieldwork authorisations.**


## 8. Cross-instrument digital-schema review — 5 December 2026

The first cross-instrument pass confirmed that 20 normalised schema files exist and that each instrument remains explicitly draft-only and unauthorised. It also identified consistency issues that individual instrument tests had not caught:

- Ten schemas were missing the shared `source_registry_version` field. The field has now been aligned to registry version `0.1` in BUS-ENT-15, COM-ORG-17, ENV-NAT-16, HH-FAM-02, NEE-PRI-18, POP-DEM-01, PRJ-IMP-20, VIL-AST-19, WOM-14 and YTH-13.
- PRJ-IMP-20 had the `do_not_infer_zero` marker applied to every child prompt due to an over-broad generation assignment. It is now limited to PRJ-10.a, the baseline/target item where the safeguard is relevant.
- A new cross-instrument regression test checks all 20 schema paths, registry version, instrument/version/source-document identity, draft-only status, exact source-ID coverage and exact source labels. It also checks the PRJ-10.a zero-protection rule.

### Open conformance work

The first pass also found that some schema envelopes use different names or representations for concepts that the shared contract expects to be explicit (for example, `collection_unit` versus `collection_units` / `unit_of_collection`, and instrument-specific representations of respondent pathways, consent/authority and answer-state policy). These are not automatically data-loss defects, but they prevent a claim of complete shared-contract conformance.

Required before this review can close:

1. Compare all 20 schemas against every required top-level contract field and document or correct each exception.
2. Confirm that consent, respondent authority, answer states, logic, validation, privacy and reporting controls are represented in a consistent machine-readable form without inventing missing policy decisions.
3. Confirm nested child-field mappings and all conditional references.
4. Run the new cross-instrument regression test and the complete workflow successfully.
5. Keep all unapproved categories non-renderable and every schema collection-authorisation flag false.

**Status after this pass:** 20/20 individual schema CI checks have passed. Cross-instrument conformance review remains in progress. No questionnaire approval, production implementation, real-data collection or fieldwork authorisation is created by these technical changes.


A further regression-test pass exposed mixed catalogue version labels: Q01–Q05 used `0.1-draft`, while Q06–Q20 used `Draft v0.1`, although the corresponding digital schemas use `0.1-draft`. The registry has been standardised to `0.1-draft` for all 20 instruments, and the cross-instrument test now asserts this canonical value. A missing registry-version marker in HH-FAM-02 was also corrected. The workflow is being rerun against these corrections; the earlier failures were test-detected metadata mismatches, not PostgreSQL or Supabase runtime failures.


### Canonical collection-unit and item-provenance alignment

The shared contract now defines `collection_units` as the canonical non-empty string array. Legacy singular or differently named fields are retained where useful for traceability. The schemas that previously used scalar or object representations were normalised to arrays. POP-DEM-01 now records the registry source ID, exact source label, source format and source section on every item.

A new field-level scan of all 426 top-level items found that core identifiers, labels, section mappings, response types, required flags, options properties and source provenance are present throughout. It also exposed remaining item-contract gaps: answer-state allowances are missing on 321 items; sensitivity on 73; purpose limitation on 339; access class on 339; statistics eligibility on 75; enumerator guidance on all 426; and normalisation status on 36. These fields must be mapped deliberately; they must not be filled with invented classifications merely to satisfy a structural test.

The scan also confirmed that canonical `respondent_pathways`, `consent_and_authority` and `answer_state_policy` top-level fields remain to be harmonised across all 20 instruments. POP-DEM-01 additionally needs its legacy logic, validation, privacy, reporting and release-control structures mapped into the shared envelope.

A detailed remediation and coverage record is maintained in `docs/questionnaires/normalised/SCHEMA-CONFORMANCE-MATRIX-v0.1.md`. The cross-instrument technical review remains open until those gaps are resolved and the complete workflow passes.


The canonical collection-unit and provenance regression tests have now passed with the full workflow. Push run `47528744612` completed successfully for all three jobs: static security/contract tests, PostgreSQL runtime checks and isolated Supabase Auth/RLS integration. The matching pull-request run `47528748263` also completed successfully in all three jobs. These results verify the tested code and draft SQL in the disposable test environment; they do not validate field procedures or authorise production use.


## 9. Recursive shared-contract harmonisation — 5 December 2026

The first recursive normalisation pass has now mapped all 20 schemas to the shared pathway, consent/authority and answer-state policy envelopes. POP-DEM-01's legacy cross-field, validation, privacy, reporting and critical-rule fields were retained and given canonical mapping fields rather than discarded.

The recursive item scan covers **714 records**: 426 registry-level source items and 288 child prompts. Every record now has explicit answer-state allowances, sensitivity, purpose limitation, access class, statistics eligibility, statistics-eligibility status, enumerator guidance, normalisation status, answer-state provenance and source provenance. Child prompts are linked to their parent source item and are not falsely marked as exact registry labels.

Important fail-closed decisions:
- 29 metadata/control records use `response_type: "none"` and have an empty `answer_states_allowed` array.
- 685 answerable records have a non-empty answer-state allowance.
- All 714 records currently have `statistics_eligibility: false`; no statistic is authorised for production reporting.
- All 714 enumerator-guidance objects remain `not_approved` and explicitly prohibit administration until exact-version VDC approval and fieldwork authorisation.
- 73 sensitivity values remain `pending_classification_non_renderable`.
- 627 purpose limitations remain pending VDC purpose approval with no secondary use.
- 627 access classes remain restricted pending role-access review.

Canonical state policy now exposes five separate dimensions: question answer, interview lifecycle, logic/eligibility, evidence and data quality. Where an instrument did not define a state dimension, the shared contract default is explicitly marked as such and remains pending instrument review. Consent/authority references identified by text matching are labelled candidates only; they are not executable authorisation gates.

A new regression test checks these mappings recursively, including the empty-state rule for metadata-only items, non-empty answer states for answerable items, and continued exclusion of statistics and field administration. An initial test run correctly caught four instruments whose metadata-only rows still had answer states; those rows were corrected. The corrected full workflow is now running. The earlier run's static failure was this test-detected metadata mismatch; its PostgreSQL and Supabase jobs passed.


## 10. Question-group and choice-list integrity — 5 December 2026

The choice-list audit found that many registry-level section headings were incorrectly represented as answerable choice items despite having no parent-level options; their actual question prompts and response options were held in child items. **209** such parent records have been converted to non-answer grouping containers while preserving source IDs and labels. The previous requiredness is retained as `group_required`; the parent itself is not required and cannot persist as an answer. The child prompts retain their own response type and requiredness.

The updated recursive scan reports 714 total records: 241 metadata/control or group-container records and 473 answerable records. Every non-answer record has `persisted_as_answer: false` and an empty answer-state allowance.

All 115 choice prompts with empty option arrays now have an explicit option source and `unconfigured_state: "non_renderable"`. All 65 prompts containing proposed or placeholder option lists are also non-renderable. No duplicate option codes were found. No proposed category list was activated.

A regression test now checks group-container semantics, empty choice-list fail-closed behaviour, placeholder option non-renderability, and prevention of answer persistence for metadata-only rows. The full workflow for the latest test change is in progress; results must be confirmed before this audit batch is marked fully verified.


## 11. Conditional logic representation audit — 5 December 2026

A cross-instrument scan identified **146** draft logic rules across the 20 schemas:
- Q01: 3 legacy cross-field validation objects;
- Q02–Q12: 92 structured condition objects;
- Q13–Q20: 51 rules with prose `when` conditions.

The source-item reference scan found no unresolved item identifiers in the reviewed rules. However, prose conditions and legacy rule formats are not considered executable logic. Every schema now includes `logic_rules_status` with `execution_enabled: false`, a pending canonical-normalisation status, rule count and reference-audit status. The shared contract and regression test enforce this disabled state.

Before any future activation, rules must be normalised to the canonical operators, checked for type compatibility, hidden-answer dependencies and circular references, and enforced server-side. No current draft rule may execute in a live questionnaire. This remains a release blocker, even where the source-item references resolve.


## 12. Response-type and structured-value review — 5 December 2026

The cross-instrument response-type scan found two legacy `short_text` values (POP-F03 and HH-F04); both are now canonical `text` with their existing maximum-length validation retained.

PRJ-IMP-20 contains three child prompts requiring structured object values: baseline/target, outputs delivered and aggregate reach/inclusion information. A draft-only `structured_value` extension now records fixed object properties for these prompts. Property types and requiredness remain unresolved, so the three prompts are explicitly non-renderable pending content review. The extension is documented in the shared contract and covered by a regression test; it is not an enabled data-entry type.

Twelve items across REL-INS-04, EDU-LIT-05, AGR-LIV-07 and DIS-INC-09 retain unresolved response types. They are now explicitly marked `requires_content_review` and non-renderable. No unsupported type was silently guessed or activated.

The recursive inventory remains 714 records: 426 registry items and 288 child prompts. The current response-type structure comprises 241 non-answer rows and 473 answerable records, of which 12 unresolved items and 3 structured-value extensions are blocked from rendering/collection.


## 13. Answer-state and authority-state separation — 5 December 2026

The original instrument-level answer-state lists mixed question answers with lifecycle, evidence, data-quality and sharing-authority values. The schemas now expose only the six canonical question-answer states in top-level `answer_states` and item-level `answer_states_allowed`. The original instrument lists are preserved in `source_answer_states_legacy`.

The source values have been separated into their appropriate dimensions: `not_assessed` to evidence, `not_authorised_to_share` to sharing authority, `missing_collection_error` and `not_recorded` to data quality, and `withdrawn` to interview lifecycle. Item-level reclassification metadata records the destination, and the shared policy keeps all dimensions distinct. A regression test now checks every item-level reclassification destination.

The audit counted 140 `not_assessed`, 83 `not_authorised_to_share`, 158 `missing_collection_error`, 11 `not_recorded` and 61 `withdrawn` item-level occurrences. These are schema-state occurrences, not respondent counts or fieldwork records.


## 14. Automated logic/validation reference integrity — 5 December 2026

The cross-instrument regression suite now extracts item identifiers from both structured rule properties and prose rule conditions in every instrument's `logic_rules` and `validation_rules`. Each extracted identifier must resolve to a registered source item or a documented child prompt. The current source scan found no unresolved item references. This is a reference-integrity check only; the draft rules remain non-executable pending canonical operator and dependency review.


## 15. Explicit rendering and fieldwork lock — 5 December 2026

Every instrument schema now explicitly sets `rendering_enabled: false`, `fieldwork_authorised: false` and `collection_authorised: false`. All 714 top-level and child-prompt records carry the same non-renderable status pending formal VDC approval and fieldwork authorisation. This prevents a draft item from being treated as ready for display merely because its response type or options are structurally valid.

The shared contract and cross-instrument regression tests now enforce the schema-level and item-level rendering blocks. These flags must only be changed after a documented VDC decision for the exact instrument version and completion of the applicable security, privacy, role, fieldwork and disclosure gates.


## 16. Validation execution lock — 5 December 2026

All 20 schemas now expose `validation_rules_status` with both `execution_enabled: false` and `server_side_enforcement_enabled: false`. The current set contains 260 validation statements or legacy validation mappings. They remain draft requirements, not executable validators.

Before any use, these requirements must be converted into canonical field-level type/range/option/conditional rules, stable non-sensitive error codes, version checks and authoritative server-side validation. The shared contract and regression test enforce that no draft validator can be treated as active.


### Verification result for the harmonised schema and regression suite

Pull-request workflow run `47533960198` passed all three jobs: static security/contract tests, PostgreSQL runtime checks and Supabase Auth/RLS integration. The static job reported 142 tests passed and zero failures. The most recent commit after that successful run changes only this review documentation; its corresponding workflow is being checked separately. No production database or fieldwork activation was performed.
