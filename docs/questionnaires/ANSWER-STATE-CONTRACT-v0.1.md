# Research Questionnaire Answer-State Contract — v0.1

**Status:** Proposed technical contract — not VDC-approved and not implemented  
**Scope:** Q01–Q20 questionnaire response semantics, interview lifecycle and evidence status  
**Purpose:** Prevent unknown, refusal, not-applicable, not-asked, missing and numeric zero from being merged during collection, storage, statistics, exports or publication.

## 1. Core rule

A questionnaire answer, an interview/consent lifecycle state, an evidence-verification state and a system data-quality state are different things. They must not be stored in one overloaded status field.

The canonical codes below are a proposed common vocabulary. Instrument-specific options remain subject to VDC approval and must map to these semantics without changing the meaning of a question.

## 2. Canonical question answer states

| Canonical code | Display label | Meaning | Statistics treatment |
|---|---|---|---|
| `answered` | Answer provided | A valid substantive response was provided | Include according to the question's defined type and eligibility |
| `not_known` | Do not know / Not sure | Respondent or authorised source cannot provide a reliable answer | Exclude from substantive numerator; report separately where relevant |
| `prefer_not_to_answer` | Prefer not to answer | Respondent deliberately declines this question | Exclude from substantive numerator; report separately where safe |
| `not_applicable` | Not applicable | The question does not apply to this respondent, record or circumstance under the approved definition | Exclude from the eligible denominator; preserve the reason/rule |
| `not_observed` | Not observed | An authorised observer did not observe the relevant condition/event, or observation was not possible | Do not treat as “no”; report separately where relevant |
| `not_available_from_source` | Source information unavailable | An authorised record/source does not contain the requested information or cannot be accessed | Do not treat as zero or as respondent refusal; report source limitation separately |

### Numeric and other substantive values

- Numeric zero is a valid substantive value stored as `answered` with value `0`; it is never an answer-state code.
- “No” is a substantive categorical answer when the question asks a yes/no question. It is not the same as `not_known`, `prefer_not_to_answer` or `not_applicable`.
- Empty text, null, blank numeric fields or absent rows must never be silently converted to zero, “No” or `not_known`.
- Multi-select questions with no selected options require an explicit approved response rule; an empty array must not ambiguously mean “none”, refusal or not asked.

## 3. Interview and consent lifecycle states

These states belong to the interview/consent record, not to individual question answers:

| Canonical code | Meaning | Required handling |
|---|---|---|
| `not_started` | Interview has not begun | No substantive answer payload |
| `consent_pending` | Approved information/consent process not yet completed | No substantive answer payload |
| `consented` | Required consent was freely given for the pinned purpose and wording | Collection may proceed only within the approved scope |
| `consent_declined` | Consent was declined | Stop; do not save substantive answer payload |
| `in_progress` | Consented interview is underway | Enforce approved skip, requiredness and access rules |
| `paused` | Interview temporarily paused | Protect draft data; resume only under approved process |
| `withdrawal_requested` | A withdrawal request has been received | Restrict processing and invoke the approved privacy lifecycle |
| `withdrawn` | Withdrawal workflow has reached its recorded terminal state | Remove/sever respondent-linked material as required; retain only lawful minimal audit evidence |
| `submitted` | Interview submitted for review | Freeze submitted version; corrections create controlled revisions |
| `returned_for_correction` | Reviewer returned the record with a reason | Preserve prior version and require authorised correction/resubmission |
| `under_review` | Review is underway | Enforce independent reviewer/approver rules |
| `verified` | Required verification completed | Does not by itself authorise public release |
| `approved` | Competent authority approved the record/finding for its stated use | Scope and authority must be recorded |
| `rejected` | Record/finding rejected with reason | Preserve minimum audit event; do not publish |
| `closed` | Workflow closed under an authorised rule | Retention/deletion schedule still applies |

This is a proposed semantic model, not a direction to add every state to every instrument. Some pathways (administrative extracts, direct observations, asset/project records) may require distinct source-authority states rather than respondent consent. Their legal basis and disclosure authority must be documented separately.

## 4. Conditional presentation and system states

These are derived workflow/eligibility states, not respondent answers:

- `not_asked_by_design`: field is not part of the approved instrument version or selected pathway.
- `not_shown_by_logic`: approved skip logic made the field ineligible for display.
- `not_reached`: interview ended or paused before the field was presented.
- `not_recorded`: field should have been captured but no value was saved; this is a data-quality condition requiring investigation.
- `invalid_value`: supplied value failed the approved type/range/option validation.
- `stale_instrument_version`: response was captured against an outdated or altered instrument version.

Do not store `not_shown_by_logic` as a respondent-selected answer. The system must retain the rule/version that caused the field not to be shown.

## 5. Evidence and verification states

Evidence quality is separate from answer state. Proposed values:

- `respondent_reported`
- `administrative_record_supported`
- `financial_record_supported`
- `directly_observed`
- `technically_assessed`
- `independently_evaluated`
- `unverified`
- `conflicting_evidence`
- `not_assessed`

An answer may be substantively provided while its evidence remains unverified. Do not change an answer to `answered` merely because a document exists; and do not upgrade evidence status without recording the authorised source, reviewer, date, method and scope.

## 6. Proposed mapping of common draft wording

| Existing wording encountered in drafts | Proposed canonical interpretation | Caution |
|---|---|---|
| “unknown”, “not known”, “not sure” | `not_known` | Use only where the source/respondent lacks a reliable answer; preserve any useful reason separately |
| “prefer not to answer”, item-level “refused” | `prefer_not_to_answer` | Distinguish item refusal from refusal of interview consent |
| “declined” at consent stage | `consent_declined` | Stops collection; never map to item-level refusal |
| “not applicable” | `not_applicable` | Must be supported by a definition or eligibility/skip rule |
| “not asked”, “not shown”, “skipped by logic” | `not_asked_by_design` or `not_shown_by_logic` | System-derived; never respondent-selectable |
| “not assessed” | Evidence/measurement state `not_assessed` | Not a respondent answer state |
| “unverified” | Evidence state `unverified` | Not equivalent to unknown or missing |
| “missing” / blank / null | Data-quality condition `not_recorded` when a value was expected | Never silently map to zero or not known |
| “zero” / numeric 0 | `answered` with numeric value 0 | Valid substantive value only where the question permits zero |

## 7. Denominator and reporting rules

For every statistic, define the eligible population and the calculation explicitly.

- **Eligible denominator:** records/respondents for whom the approved question applies and was in scope.
- **Substantive response denominator:** eligible records with a valid substantive answer, if the statistic uses valid responses only.
- **Missingness:** report `not_known`, `prefer_not_to_answer`, `not_observed` and `not_available_from_source` separately where useful and safe.
- **Not applicable:** exclude from the eligible denominator where the approved definition says the question does not apply.
- **Not asked by design / not shown by logic:** exclude from the denominator and retain the rule/reason.
- **Not recorded / invalid:** treat as data-quality exceptions, not as a substantive answer.
- **Zero:** include in numerical calculations as zero when valid and in-scope.
- **Percentages:** state numerator, denominator, population, period, unit and treatment of missing/declined records.
- **Multi-select:** respondent percentages may sum above 100%; do not present option shares as mutually exclusive unless the question and method support that interpretation.
- **Sensitive categories:** suppress or withhold outputs where disclosure risk exists; do not infer a hidden value from suppressed, missing or omitted cells.

## 8. Implementation requirements

Before app implementation:
1. Map every Q01–Q20 field ID to one response type and an explicit answer-state policy.
2. Separate answer value, answer state, interview lifecycle, eligibility/visibility state, evidence state and data-quality state in the data model.
3. Use server-side validation for requiredness, allowed options, ranges, skip logic and version pinning.
4. Derive denominator eligibility from the exact instrument/question version and captured question-eligibility record.
5. Preserve state transitions and corrections in append-only audit history.
6. Ensure printable and digital forms display the same response choices and explanatory text.
7. Ensure exports and aggregate calculations preserve the distinctions in this contract.
8. Keep offline capture disabled until the separate encryption/device/sync gates pass.
9. Test direct API/RPC paths, stale versions, altered payloads, missing values, zero values, skip paths, consent refusal, withdrawal and disclosure controls.
10. Obtain VDC approval for the final answer-state vocabulary, translations, retention and reporting rules.

## 9. Acceptance tests required

- A numeric zero remains a valid answer and is counted as zero, not missing.
- “No” remains distinct from unknown, refusal and not applicable.
- An item-level refusal is not treated as consent withdrawal.
- Consent refusal prevents all substantive answer storage.
- Withdrawal invokes the privacy lifecycle and does not expose withdrawn answer content in audit events.
- A question hidden by logic cannot be answered through the UI or direct RPC.
- A not-applicable field is excluded from the eligible denominator for the documented reason.
- A not-recorded required answer is flagged as a data-quality exception.
- An unverified answer is not silently promoted to verified evidence.
- Printable and digital response states map to the same canonical values.
- Aggregates and exports do not collapse unknown/refusal/not-applicable/missing/zero.
- Publication controls suppress unsafe small cells and combinations under the approved disclosure policy.

## 10. Current status

This is a proposed technical contract to support catalogue harmonisation. It is not VDC-approved, not yet mapped field-by-field to all 20 questionnaires, not implemented in the database or app, and not permission to collect real data.
