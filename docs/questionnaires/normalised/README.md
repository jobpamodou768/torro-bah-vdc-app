# Digital Questionnaire Definition Contract — v0.1

**Status:** Technical draft only; not VDC-approved; not authorised for fieldwork.
**Scope:** Q01–Q20; source registry contains 426 identifiers (162 Q01–Q05 table fields and 264 Q06–Q20 question-section identifiers).
**Branch:** feature/research-community-intelligence-foundation

## 1. Purpose and source-of-truth rules

This contract governs conversion of the existing questionnaire drafts into digital definitions. It does not rewrite approved content (no instruments are approved) and does not infer approval from technical completeness.

The source Markdown files remain authoritative for wording and intent. The catalogue registry remains authoritative for stable source identifiers and source labels. A normalised schema must preserve each source ID and label exactly; any wording change requires a separately reviewed source revision.

The 426 identifier count is not a count of equivalent question units. Q01–Q05 identifiers refer to table fields; Q06–Q20 identifiers refer to question sections. A source section may contain multiple prompts, subquestions or schedule rows. Do not silently split, merge or renumber those identifiers. Where a section contains multiple independently answered prompts, model child fields with stable derived IDs and retain the parent source ID in `source_item_id`; document the mapping.

## 2. Required schema envelope

Each instrument definition must contain:

- `schema_version`, `instrument_id`, `instrument_version`, `source_document`, `source_registry_version`;
- `status: "draft_schema_for_technical_review"`, `vdc_approval_status: "not_approved"`, `collection_authorised: false`, `fieldwork_authorised: false`, and `rendering_enabled: false`;
- canonical `collection_units` (a non-empty array), `respondent_pathways`, `consent_and_authority`, `answer_state_policy`, `sections`, `items`, `logic_rules`, `logic_rules_status`, `validation_rules`, `validation_rules_status`, `privacy_controls`, `reporting_controls`, and `release_gates`;
- legacy `collection_unit` / `unit_of_collection` fields may be retained for traceability, but `collection_units` is the shared field used by cross-instrument tooling.
- explicit schema provenance for each item: source ID, source label, source format, source section, and any child-field mapping.

No schema may set collection authorisation, fieldwork authorisation or rendering to true in this draft stage. Every item and child prompt must carry `render_status: "non_renderable_pending_formal_vdc_approval_and_fieldwork_authorisation"`. No default may enable sensitive or separately gated items.

## 3. Canonical response types

Use only these response types unless a reviewed extension is recorded:

| Type | Stored value | Validation |
|---|---|---|
| `none` | No respondent value; metadata/control item only | Must declare `persisted_as_answer: false` |
| `text` | String | Length limit; sanitise; free text disabled unless explicitly justified |
| `integer` | Integer | Whole-number/range constraints; zero remains valid |
| `decimal` | Finite decimal | Explicit precision, unit and bounds |
| `boolean` | true/false | Use only when two-state meaning is unambiguous |
| `single_choice` | One option code | Must match a versioned allowed option |
| `multiple_choice` | Unique array of option codes | Each code allowed; enforce exclusivity rules |
| `date` | ISO 8601 calendar date | Valid date and approved reference bounds |
| `time` | ISO 8601 time | Only when exact time is necessary |
| `date_range` | Start/end dates | Start must not exceed end |
| `integer_range` | Approved lower/upper bands or bounded integer | No overlap or gap unless explicitly intended |
| `decimal_range` | Approved numeric band | Units and boundaries explicit |
| `location_category` | Controlled broad geography code | No precise GPS or free-text address by default |
| `observation` | Structured observation result | Must carry observer role, method and evidence state |
| `record_reference` | Opaque reference to separately governed record | Never copy the underlying sensitive record into answers |

A response type must never be guessed from an identifier alone. If wording does not support a safe determination, set `response_type: "unresolved"`, add `normalisation_status: "requires_content_review"`, explain the ambiguity and keep the item non-renderable. Do not invent options, category lists, reference periods or numeric bounds.

`short_text` is not a separate canonical type; use `text` with an explicit maximum length and retain a `text_length_class` only as descriptive metadata. `structured_value` is a draft-only extension for a fixed object whose exact item-specific field schema is declared. Each property must have an explicit type, requiredness, validation and access treatment, and additional properties must be rejected. If any property type or requiredness is unresolved, mark the structured schema `pending_content_review_non_renderable` and do not render or collect it. In PRJ-IMP-20 v0.1, three child prompts use this extension with unresolved property types and therefore remain non-renderable.

## 4. Item contract

Every answerable item must define:

- `id` (stable source ID or documented child ID), `source_item_id`, `label` (verbatim source wording), `section`, `response_type`;
- `required` (boolean) and, when conditional, `required_when`;
- `options` for choice types, including stable `value` and user-facing `label`; options must be sourced from the draft or explicitly marked `pending_vdc_category_approval`;
- `visible_when` / `enabled_when` rules where applicable;
- `validation` with explicit type, minimum/maximum, length, precision, allowed values, cross-field checks and error codes as appropriate;
- `answer_states_allowed`, `answer_states_source`, `sensitivity`, `purpose_limitation`, `access_class`, `statistics_eligibility`, and `statistics_eligibility_status`;
- `enumerator_guidance`, `source_provenance`, and `normalisation_status`.

For non-answer metadata/control rows, use `response_type: "none"`, set `persisted_as_answer: false`, state which system fields are populated, and do not store them as respondent answers. A parent section with child prompts but no parent-level answer options is a grouping container: set `grouping_only: true`, `record_kind: "question_group_container"`, `persisted_as_answer: false`, `required: false`, and preserve the original parent requiredness in `group_required`. The child prompts carry the actual response types and answer values.

## 5. Canonical answer and workflow state separation

Never combine these into one field:

1. Substantive answer value.
2. Question answer state: `answered`, `not_known`, `prefer_not_to_answer`, `not_applicable`, `not_observed`, `not_available_from_source`.
3. Interview/consent lifecycle: `not_started`, `consent_pending`, `consent_declined`, `in_progress`, `paused`, `withdrawal_requested`, `withdrawn`, `submitted`, `returned_for_correction`, `under_review`, `verified`, `approved`, `rejected`, `closed`.
4. Logic/eligibility state: `not_asked_by_design`, `not_shown_by_logic`, `not_reached`.
5. Evidence state: `respondent_reported`, `administrative_record_supported`, `financial_record_supported`, `directly_observed`, `technically_assessed`, `independently_evaluated`, `unverified`, `conflicting_evidence`, `not_assessed`.
6. Data-quality state: `not_recorded`, `invalid_value`, `stale_instrument_version`.

The canonical `answer_state_policy` carries these five state dimensions in separate arrays: `question_answer_states`, `interview_lifecycle_states`, `logic_eligibility_states`, `evidence_states`, and `data_quality_states`. Its `state_sources` object identifies whether a list is instrument-defined or a shared-contract default pending instrument review. An absent source-defined list must not be silently represented as if the instrument had originally specified it.

Numeric zero is a substantive answer (`answered` with value 0), never a missing-state code. “No”, “unknown”, refusal, not applicable and blank remain distinct.

## 6. Conditional logic contract

Logic must be declarative, deterministic and versioned. Each rule must have a unique rule ID, source item IDs, operator, comparison value, outcome, and human-readable rationale. Initial supported operators:

- `equals`, `not_equals`, `in`, `not_in`;
- `all`, `any`, `not` for nested boolean expressions;
- `is_answered`, `is_state`, `is_empty` (the latter only for validation, never to infer respondent meaning).

Rules may control visibility, requiredness, eligibility, section gates or stop conditions. Reject unknown operators, circular dependencies, references to unknown IDs, type-incompatible comparisons and conditions that depend on hidden answers. A hidden or ineligible item must be rejected by server-side validation even if a client submits a forged value. Preserve the rule ID and evaluated outcome for denominator derivation and audit.

Consent refusal is an interview-level stop condition: no substantive answer payload may be persisted. Item-level refusal is not consent withdrawal.

## 7. Validation contract

Validation must run on the server at submission and on the client for usability. Client validation is never a security boundary. Draft validation notes must carry `validation_rules_status.execution_enabled: false` and `server_side_enforcement_enabled: false` until their field-level constraints, option versions, stable error codes and server implementation have been reviewed and tested. Prose validation requirements are not executable validators. Include:

- requiredness only when the item is eligible and visible;
- option membership and option-list version;
- numeric type, finite value, integer constraint, range and cross-field bounds;
- mutually exclusive multi-select choices (for example, “none” cannot coexist with a substantive selection);
- date validity and reference-period bounds;
- conditional visibility and requiredness;
- instrument-version pinning and stale-version rejection;
- cross-field reconciliation only where the source draft defines a valid relationship;
- rejection of unknown item IDs and unexpected payload properties.

A validation failure must return a stable error code and field ID without echoing sensitive answer content into logs.

## 8. Consent, sensitive pathways and privacy

Respondent consent does not grant authority to disclose another person's records. Distinguish adult self-report, authorised household proxy summary, key-informant contribution, direct observation and administrative/financial record pathways. Each pathway requires its own lawful authority and scope. `not_authorised_to_share` is an authority/sharing state, not a question answer state; it is stored in `consent_and_authority.sharing_authority_states`.

High-sensitivity instruments and sections must remain disabled by default pending necessity, privacy/ethics review and formal VDC decision. Do not enable direct minor interviews. Do not collect prohibited identifiers or exact coordinates merely because a field can technically accept them. Free text is off by default.

No plaintext research answers in localStorage, browser logs, analytics, crash reports or unprotected exports. Offline capture remains disabled until device enrolment, encryption, key lifecycle, revocation, sync integrity, conflict handling, backup and recovery controls pass independent testing.

## 9. Statistics and disclosure

Each item must define eligible population, numerator/denominator contribution, treatment of each answer state and whether multiple selections are allowed. A not-applicable or logic-hidden item is not in the eligible denominator. Unknown, refusal, not observed and source unavailable must not be silently merged. Missing and invalid are data-quality exceptions. Multi-select percentages may exceed 100%.

Publication must use disclosure review, minimum-cell and complementary suppression, and protection against repeated-query/differencing attacks. Do not publish raw records or small identifiable groups.

## 10. Printable/digital parity and versioning

Printable and digital forms must use the same item IDs, wording, options, reference periods, requiredness, conditional logic and validation. Every page carries instrument ID and version. Any content change creates a new version; submitted records remain pinned to their original version. Corrections create an auditable revision, never an overwrite of the submitted history.

## 11. Acceptance gates

A schema is technically reviewable only when:

- every registry identifier is accounted for exactly once as a source item or explicitly mapped parent;
- no source wording or identifier is silently altered;
- every answerable item has a supported response type and state policy;
- all choice options are explicit and versioned, or marked unresolved/non-renderable;
- all requiredness, visibility, gates and validation are declarative;
- all logic references resolve and the dependency graph is acyclic;
- sensitive items are disabled unless a separate documented approval gate is satisfied;
- answer, consent, eligibility, evidence and data-quality states remain separate;
- server-side validation rejects forged hidden fields, stale versions and invalid options;
- no production or fieldwork route is enabled by draft schema status.

## 12. Current release boundary

This contract is a technical design aid. It is not a VDC resolution, ethics/legal determination, fieldwork approval, production migration or permission to collect real data. Current programme status remains 20/20 content drafts, 0/20 formal approvals and 0 real-data fieldwork authorisations.


## 13. Canonical cross-instrument pathway, consent and item metadata mapping

Every schema exposes these canonical fields:

- `respondent_pathways`: an object containing a status, an array of pathways copied from an existing `pathways` or `submission_pathways` field where present, and a pointer to the existing respondent-eligibility field. If no separate pathway was defined, the array remains empty and the status explicitly says review is pending. Do not invent a respondent pathway.
- `consent_and_authority`: carries forward the existing respondent-eligibility requirements, the explicit consent requirement where one is actually declared, and candidate source-item references for human review. Text-matched candidate references are not executable authorisation rules. Consent and authority remain separate; respondent consent does not authorise disclosure of third-party records.
- `answer_state_policy`: maps existing question-answer, interview-lifecycle and evidence states into separate arrays. Missing source dimensions are listed as missing; they are not fabricated or conflated.

Every item and nested sub-item has explicit metadata properties for answer-state allowances, sensitivity, purpose limitation, access class, statistics eligibility, enumerator guidance, and normalisation status. Where the source does not establish a decision, the value is fail-closed and visibly pending: classification is pending, secondary use is prohibited pending purpose approval, access is restricted pending role review, statistics eligibility is false pending review, and enumerator guidance prohibits administration until formal approval and fieldwork authorisation. These are technical safeguards, not approved operating instructions.

For `response_type: "none"` metadata/control items, `answer_states_allowed` is an empty array because no respondent answer is stored. Child prompts carry provenance back to the parent registry item; their own wording is not falsely marked as an exact registry label.

The canonical state policy includes all five state dimensions. Where an instrument has no source-defined state list, the shared contract list is copied with an explicit `shared_contract_default_pending_instrument_review` provenance marker; this is not silently represented as source-approved instrument policy. Item-level `answer_states_source` records whether its list came from the instrument or a shared-contract default. `statistics_eligibility_status` records that items are excluded until indicator, denominator and disclosure review.

The cross-instrument test validates these fields recursively for parent items and child prompts. Passing this structural test does not replace substantive review of each classification, answer-state choice, pathway, consent gate, access matrix, statistic or enumerator instruction.
