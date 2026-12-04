# Automatic Statistical Calculation Engine — design and implementation contract

**Status:** Additive SQL drafts plus reference tests. As of 4 December 2026, the automatic calculator passed PostgreSQL 17 disposable runtime regression checks and the separate local Supabase Auth/RLS CI workflow. It is not deployed, and no live VDC database has been changed. The eligibility ledger is integrated into the draft interview-submission RPC, and the automatic calculator remains a separate draft SQL file.  
**Branch:** `feature/research-community-intelligence-foundation`  
**Date:** 4 December 2026  
**Scope:** Calculate reproducible, questionnaire-version-aware statistics from verified VDC research interviews and create draft aggregate snapshots for the existing review, disclosure, approval and publication workflow.

## 1. Existing foundation and the gap this closes

The research foundation already defines:
- VDC-scoped studies and questionnaire versions;
- typed questions, options and conditional rules;
- interview responses, including explicit dispositions such as not applicable, don't know and prefer not to answer;
- a terminal `verified` interview state;
- aggregate snapshot records and lifecycle RPCs for disclosure review, approval and publication.

The current aggregate snapshot RPC accepts caller-supplied JSON values. That is useful for manually prepared summaries, but it is not an automatic calculation engine. The missing capability is a trusted server-side process that calculates values from eligible, verified responses, preserves denominators and provenance, and creates an unapproved draft snapshot.

**No existing snapshot or manually entered number should be treated as automatically calculated.** This specification does not change the live app, Preview app or either Supabase database.

## 2. Non-negotiable calculation rules

1. Include only interviews with `status = 'verified'`, in the selected VDC and study, and pinned to the selected published questionnaire version.
2. Never calculate from draft, submitted, under-review, returned, withdrawn or otherwise unverified interviews.
3. Never read from or aggregate `research_sensitive_responses`. Sensitive answers are excluded from this engine, even if a user has restricted access to them.
4. Use the question version attached to each interview. Never reinterpret old responses using a newer question, option list or rule set.
5. Keep person-level and household-level denominators separate. Do not infer household population from household counts.
6. Every statistic records its numerator, eligible denominator, missing/unknown counts, unit, period, geography, questionnaire version and calculation version.
7. Treat unanswered eligible questions as missing, not as zero, “No”, or “Not applicable”.
8. Do not count a hidden or inapplicable branch question in its denominator.
9. Multiple-choice percentages may exceed 100% in total; label them as multiple-response statistics.
10. No public output may expose a respondent key, interview ID, exact household location, identity, free-text answer or a small/reconstructable cell.

## 3. Required eligibility/exposure record

### Why it is necessary

The current response table alone cannot reliably distinguish:
- a question hidden by conditional logic;
- a question never reached because the interview stopped;
- a question shown but left unanswered;
- a question explicitly marked “don't know”, “prefer not to answer” or “not applicable”.

Counting only rows in `research_responses` would therefore create biased denominators and could make missing data disappear.

### Proposed additive table

Add `research_question_exposures` (name subject to schema review) with one row per interview/question evaluation:

- `id`, `vdc_id`, `interview_id`, `questionnaire_version_id`, `question_id`;
- `eligibility_status`: `eligible` or `hidden_by_rule`;
- `interview_revision_number`, `evaluated_at`, `route_evaluator`;
- unique key on `(interview_id, question_id, evaluated_revision)` or a current-state key plus immutable evaluation history, to be decided during migration design.

The current draft captures one eligibility row for every non-sensitive question at interview submission, using the server-side conditional-rule evaluator. The capture and submission revision update occur in the same transaction. Resubmission creates a new revision-specific ledger rather than overwriting prior evidence. The calculator joins only the exposure row matching the verified interview's current revision.

**Important limitation:** this ledger proves that the conditional rules allowed a question at submission; it does not prove that an enumerator physically displayed or read an optional question. It deliberately does not invent `not_reached` or `not_applicable_by_rule` states. If the product later needs those distinctions, the collection UI must record actual question-display and skip events through a trusted server-side workflow.

## 4. Calculation catalogue

| Question type | Calculations | Denominator and interpretation |
|---|---|---|
| `single_choice` | Count and percentage for every active option; explicit nonresponse dispositions | Eligible interviews for that question; option percentages use valid selected answers unless the report explicitly says “of all eligible interviews”. |
| `multiple_choice` | Selection count and percentage per option; number of respondents selecting at least one option | Eligible interviews; percentages can sum above 100%. Validate selected option IDs against the pinned version. |
| `boolean` | Yes, no, and allowed disposition counts; yes percentage | Eligible interviews with valid yes/no responses; also show all-eligible denominator and missing count. |
| `integer`, `decimal` | Valid n, mean, median, min, max, quartiles, range, missing and disposition counts | Valid numeric responses for numeric summaries; eligible count shown separately. No automatic imputation. |
| `date` | Valid n and date range; optional approved time-band counts | Valid date responses; date-band definitions must be explicit and versioned. |
| `short_text`, `long_text` | Missing/disposition counts only by default; coded-theme statistics only after a separately approved coding scheme | Do not automatically publish free text or run unreviewed keyword counts as official findings. |
| `location` | Coarse approved geographic categories only | Never publish exact household coordinates or point locations. |
| `none` | No respondent statistic | Used for informational/instructional items. |

### Core formulae

- `eligible_n` = verified interviews with exposure status `eligible` for this question.
- `valid_n` = eligible interviews with a valid, type-correct answer.
- `missing_n` = eligible_n minus valid_n minus explicitly classified dispositions.
- `option_pct_of_valid` = option_count / valid_n × 100.
- `option_pct_of_eligible` = option_count / eligible_n × 100.
- `mean` = sum(valid numeric values) / valid_n.
- `median` and quartiles use a documented percentile convention; the engine version must record that convention.
- `coverage_pct` = completed verified interviews / planned target, only where a documented target exists. Do not invent a target.

All percentages should be stored at sufficient precision and rounded only for display. A zero denominator produces null/not-calculable, never 0%.

## 5. Statistical result envelope

Each calculated question result should carry fields equivalent to:

```json
{
  "question_code": "WATER_SOURCE",
  "questionnaire_version": 1,
  "response_type": "single_choice",
  "unit": "verified_interviews",
  "eligible_n": 72,
  "valid_n": 69,
  "missing_n": 1,
  "dont_know_n": 1,
  "prefer_not_to_answer_n": 1,
  "not_applicable_n": 0,
  "results": [
    {
      "option_code": "BOREHOLE",
      "count": 52,
      "pct_of_valid": 75.36,
      "pct_of_eligible": 72.22,
      "suppressed": false
    }
  ],
  "period": {
    "start": "2026-01-01",
    "end": "2026-12-31"
  },
  "geography": "Torro Bah",
  "source_status": "verified_interviews",
  "calculation_version": "1.0"
}
```

The values above are a format example only, not Torro Bah research results. The system must not seed them as real data.

## 6. Snapshot generation contract

Use the draft server-side operation `research_calculate_aggregate_snapshot`, which:
- derives the actor from `auth.uid()`;
- requires `manage_research` for the target VDC;
- validates that the study and questionnaire version belong to that VDC and are published/attached to the study;
- accepts a date range, study, questionnaire version and approved non-sensitive filters;
- reads only verified interviews and their final exposure records;
- calculates all supported question types with a documented calculation version;
- records the source interview count and source revision watermark;
- writes a new `draft` snapshot with methodology, denominator, calculation metadata and aggregate JSON;
- appends an immutable snapshot event identifying that it was system-calculated;
- is idempotent for a supplied client calculation key, or rejects a duplicate key with different inputs;
- never approves, disclosure-clears or publishes the snapshot.

Do not expose a generic RPC that accepts arbitrary SQL expressions, column names or a caller-provided list of interview IDs.

### Reproducibility metadata

The snapshot must preserve:
- study and questionnaire version;
- period and filter definition;
- geography and unit;
- source verified-interview count;
- source revision watermark / source-data fingerprint;
- calculation algorithm version;
- calculation timestamp and initiating actor;
- methodology and known limitations.

If a source interview is later corrected through a formal review process, create a new snapshot. Do not silently rewrite a previously calculated or published snapshot.

## 6A. Verification record — 4 December 2026

The disposable PostgreSQL runtime suite now exercises two distinct calculator paths:

- **Small-sample privacy case:** one verified synthetic interview. Small question counts and numeric summaries are suppressed before snapshot storage; the disclosure validator blocks the snapshot from review/publication.
- **Typed-statistics case:** six verified synthetic interviews. Five additional records are created through the interview, response-batch, submission, independent review and verification RPCs. Tests check numeric mean/median, single-choice counts, multiple-choice respondent counts and percentages, the fact that multiple-response percentages can total 200%, boolean counts, date minimum/maximum, conditional hidden-question denominators, and sensitive-question omission.
- The statistics tests execute only in disposable CI databases. The PR's separate local Supabase Auth/RLS workflow also passed for the current tested head; it uses synthetic users and VDCs.

These results validate the draft calculation path and selected safeguards. They do not validate production data quality, all adversarial disclosure scenarios, real device encryption, or deployment readiness. The calculator is not yet wired into the live Preview interface or hosted Supabase project.

## 7. Disclosure control

Disclosure control is performed after calculation and before approval/publication.

- Default minimum cell threshold is 5 as a starting configuration, not a guarantee of anonymity.
- Suppress counts below the study's approved threshold.
- Apply complementary suppression where totals, subtotals or other cells could reveal a suppressed value by subtraction.
- Review cross-tabulations for differencing and repeated-query attacks.
- Do not allow users to select arbitrary combinations of dimensions that reveal small groups.
- Do not publish exact ages, precise locations or rare combinations when they could identify people.
- The public aggregate endpoint returns only disclosure-reviewed, approved/published aggregate content, never the raw internal calculation payload.
- A disclosure failure blocks approval and publication; it must not be overridden by a UI flag.

For small villages, the verifier may need to suppress an entire breakdown or publish only a broader category. A threshold of five alone is not sufficient.

## 8. Filters and comparison rules

Permitted initial filters:
- study and questionnaire version;
- date period;
- respondent type;
- approved broad geographic unit, if collected and safe;
- non-sensitive, pre-approved response dimensions.

Do not initially support cross-tabulation by ethnicity, religion, health condition, disability or other sensitive characteristics. Those topics require separate purpose review, consent, permission design, minimum population assessment and explicit disclosure approval.

Historical comparison requires:
- same indicator definition, unit and question meaning;
- comparable questionnaire versions or a documented harmonisation method;
- comparable target population, sampling/coverage and reference periods;
- clear warning where coverage or wording changed.

Do not chart two percentages as a trend merely because their labels look similar.

## 9. Test plan and acceptance criteria

Use synthetic fixtures in an isolated PostgreSQL/Supabase test branch. Never test with real respondent identities.

### Calculation correctness

1. Draft and submitted interviews do not enter the calculation.
2. Only verified interviews in the requested VDC, study and questionnaire version are counted.
3. A VDC-A user cannot cause VDC-B data to be included.
4. Hidden and not-reached questions are excluded from eligible denominators.
5. Eligible unanswered questions increase missing count.
6. “Don't know”, “prefer not to answer” and “not applicable” remain distinct.
7. Invalid option codes and wrong response types are rejected or excluded with a recorded data-quality error.
8. Multiple-response percentages can exceed 100% and are labelled correctly.
9. Numeric summaries use valid numeric responses only; missing values are not imputed.
10. Zero denominators return null/not-calculable.
11. Sensitive-response tables are never queried by the calculation function.
12. Repeated identical calculation requests do not create duplicate snapshots; changed inputs do not reuse an old result.

### Governance and disclosure

13. A user without `manage_research` cannot calculate a snapshot.
14. Calculation creates only a draft snapshot.
15. Calculator cannot self-complete disclosure review or approval through the calculation RPC.
16. Disclosure reviewer, approver and publisher separation rules remain enforced by existing lifecycle RPCs.
17. Small cells and reconstructable complements are suppressed.
18. Public output cannot drill down to interview-level records.
19. A new source revision creates a new snapshot and does not mutate a prior approved/published snapshot.
20. Audit history records calculation actor, time, inputs, source watermark and algorithm version.

### Current draft implementation files

- `docs/sql-drafts/research-question-eligibility-ledger-patch.sql` — additive ledger table and restricted capture helper.
- `docs/sql-drafts/research-community-intelligence-rpc-draft.sql` — submission RPC captures eligibility before committing the new interview revision.
- `docs/sql-drafts/research-community-intelligence-automatic-calculator.sql` — verified-only calculator that creates a draft aggregate snapshot.
- `tests/research-statistics-reference.test.mjs` and `tests/research-postgres-assertions.sql` — synthetic reference and database assertions.

### Acceptance gate

The engine is not ready for real field data until the eligibility/exposure mechanism, calculation SQL, isolated database tests, cross-VDC tests, permission tests, disclosure tests and Android end-to-end integration have all passed. A static preview or successful file commit is not evidence that database calculations are operational.

## 10. Implementation sequence

1. Review the existing response-batch and conditional-rule RPCs; design final question-exposure persistence.
2. Add the exposure schema and server-side final-revision completeness checks.
3. Implement calculation functions for categorical, multiple-choice, boolean and numeric responses.
4. Add date and coded-theme support only after their definitions and validation are agreed.
5. Connect calculation output to draft aggregate snapshots and immutable events.
6. Add synthetic PostgreSQL fixtures and correctness/security tests.
7. Add an internal statistics preview that clearly labels draft/unapproved values.
8. Run disclosure, role, tenant-isolation, Android and offline-sync tests.
9. Submit the completed additive migration and UI through the existing draft PR for review; do not merge or deploy automatically.

## 11. Current status

- Design specification: documented.
- Free external source register: documented separately.
- Existing manual aggregate snapshot lifecycle: present as SQL draft only.
- Automatic calculations: not implemented.
- Question eligibility persistence: design requirement identified; not yet implemented.
- Supabase execution/deployment: not performed.
- Real Torro Bah statistics: none supplied or inferred by this document.
