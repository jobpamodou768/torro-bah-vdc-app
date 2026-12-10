# Research Statistics, Data Quality and Reporting — design baseline

Updated: 10 December 2026  
Status: the first aggregate-only draft-report backend and mobile-first report workspace are implemented on the feature branch. Synthetic PostgreSQL reporting checks passed in workflow `48491698161`; Playwright preparation/review/endorsement, failure and account-context checks passed in workflow `48493315831`. Public endpoints, external publication and PDF export remain disabled.

## 1. Purpose and non-negotiable boundary

This component converts approved respondent answers into controlled, reproducible, VDC-scoped statistical outputs. It must never become a route for officers, AI tools, partners or the public to browse raw respondent records.

The report pipeline is:

1. Approved study + exact approved instrument version.
2. Valid response submissions and the latest approved answer revisions.
3. Data-quality assessment.
4. Approved indicator definitions and aggregation.
5. Disclosure-control checks and suppression.
6. Secretary General / authorised research analyst prepares a draft.
7. Auditor independently reviews methodology, quality and disclosure.
8. Chairperson provides the final VDC publication endorsement.
9. Only a separately approved release action may publish a final report.

No step automatically authorises public release. No raw answer table or free-text answer is exposed to report consumers.

## 2. Scope

### First reporting release

- VDC- and study-scoped report catalogue.
- Versioned indicator definitions with clear numerator, denominator, unit, population, time period, inclusion/exclusion rules and source-question mapping.
- Reproducible aggregate calculations over effective answers (original answer or latest approved correction revision).
- Data-quality dashboard: submission totals, completion rate, missingness, validation failures, duplicate/idempotency counts, consent/withdrawal counts and correction history counts.
- Aggregate tables and charts for approved indicators.
- Small-cell suppression and complementary suppression where needed to prevent deriving hidden values.
- Report draft, Auditor review, Chairperson final endorsement, immutable report versions and release audit.
- Branded PDF/export only after publication endorsement and explicit release approval.
- VDC-level access isolation and a documented data-owner/export boundary.

### Not included in the first reporting release

- Arbitrary ad-hoc SQL or unrestricted filter builder.
- Public API or public dashboard.
- Individual-level data exports, respondent lists, map pins, GPS, or row-level drill-down.
- Automated anonymisation or deletion.
- AI-authored statistical conclusions or unsupervised publication.
- Cross-VDC pooled statistics. Any future pooled report needs explicit participating-VDC approval and a separate aggregation/privacy review.
- Predictive scoring or sensitive profiling of individuals/households.

## 3. Roles and separation of duties

- **Research analyst / authorised preparer:** defines draft indicators and prepares a report within assigned VDC/study scope; no final publication authority by default.
- **Secretary General:** may coordinate or submit report drafts only where an explicit permission is granted; does not receive raw respondent-answer access by virtue of office.
- **Auditor:** independently reviews source counts, indicator formulas, data-quality exceptions, suppression and audit trail; review is advisory/assurance, not publication.
- **Chairperson:** final VDC publication endorsement, separate from preparation and Auditor review.
- **Data controller / authorised release officer:** controls any external release and data-subject/retention decisions under a separately approved policy.
- **Partner / NGO / Area Council / DCD / public:** receives only an approved, purpose-limited published output or a formally authorised data-sharing extract; no standing access to source response tables.

Permission checks must use the existing VDC permission engine and verify both actor and VDC on every RPC. Roles are not inferred from labels in the UI.

## 4. Statistical and disclosure safeguards

- Use only valid submissions for the selected approved study and exact instrument snapshot.
- Resolve corrections through `research_response_effective_answers`; never count both original and corrected revisions.
- Exclude withdrawn participants from future collection; existing data use must follow the recorded withdrawal disposition and the separately approved legal/ethics retention policy.
- Do not publish any cell below the study's approved minimum count. A provisional engineering floor of 5 may be used for synthetic tests only; the production threshold must be selected through legal/ethics and disclosure-risk review, not assumed to be a Gambian legal standard.
- Apply complementary suppression when totals or neighbouring cells could reveal a suppressed value.
- Prevent differencing attacks: report runs are versioned, filters are limited to approved dimensions, repeated overlapping queries are restricted, and all drafts/releases are auditable.
- Remove direct identifiers and free-text fields from all aggregate outputs. No respondent-level drill-down.
- Do not release detailed geographic or demographic breakdowns where combinations could identify households or small groups.
- Show denominators, missingness and limitations; do not silently treat missing answers as zero.
- Record calculation version, source submission set/version, instrument digest, indicator definition version, suppression rules and generated timestamp.

## 5. Data-quality dashboard

First-release metrics should be aggregate and explainable:
- eligible assigned enumerators and active fieldwork windows;
- response count and completion rate;
- required-answer missingness by question;
- out-of-range/type/schema rejection counts;
- duplicate submission retries and duplicate correction requests;
- withdrawal and re-consent counts by status, without participant-level display;
- correction request/review/decision counts and time-to-resolution;
- records excluded from an indicator, with reason categories;
- instrument version and digest consistency.

The dashboard must not expose participant references, raw answers or free text. Any small group count is subject to the same suppression policy.

## 6. Proposed immutable records

The initial implementation uses append-only records for report runs, Auditor reviews, Chairperson endorsements and report events. Source submission count is not directly selectable; report access is via scoped RPCs. The report run stores a SHA-256 digest of the exact submission/effective-answer snapshot used. The implementation currently produces question-level aggregate summaries; a full indicator-definition/version catalogue remains future work.

The implementation should use append-only/versioned records such as:
- `research_indicator_definitions` and `research_indicator_definition_versions`;
- `research_report_definitions` / report scope and approved dimensions;
- `research_report_runs` (draft run metadata, calculation version, source snapshot, actor, status);
- `research_report_aggregate_cells` (aggregate values only, with suppression state and no respondent identifiers);
- `research_report_quality_metrics`;
- `research_report_reviews` (Auditor);
- `research_report_publication_decisions` (Chairperson);
- `research_report_release_events` (data-controller / release authority);
- immutable report events.

No table in this design stores raw answer values or a list of respondent IDs. Report runs must reference a VDC, approved study, instrument version/digest and a reproducible source boundary. RLS and grants must default deny. Clients may call only permission-checked RPCs; no direct writes.

The final schema and retention strategy must be reviewed before migrations are created.

## 7. Acceptance tests required before implementation is called complete

1. VDC A cannot read, define, calculate, review or publish VDC B reports.
2. Anonymous, unassigned and unauthorised users cannot access report drafts, aggregates or release history.
3. Report calculations use only valid submissions and the latest approved answer revision.
4. A correction rejected by the Secretary General does not change a report result; an approved correction changes only a subsequent reproducible draft run.
5. Withdrawn-consent records follow the approved disposition/retention policy; no automatic inclusion or deletion is assumed.
6. Missing answers are distinct from numeric zero.
7. Invalid, incomplete and out-of-scope responses are excluded with a recorded reason.
8. Small-cell and complementary suppression prevent direct and indirect disclosure, including totals and overlapping report queries.
9. Suppression rules and indicator definitions are versioned and cannot be silently changed after report generation.
10. The preparer cannot Auditor-review or Chairperson-endorse their own report; the Auditor cannot publish; the Chairperson cannot alter the calculation.
11. A report cannot be released before independent review and final Chairperson endorsement.
12. A report release is immutable and records the approved output version, recipients/purpose and release actor.
13. No raw answer, participant reference, name, contact, GPS or free text appears in report output.
14. Browser tests cover empty, loading, error, permission changes, report preview, suppression notices and final publication receipt.
15. PDF/export output is reproducible, branded, accessible and contains methods, date, data limitations and suppression notes.

## 8. Dependencies and policy gates

Before production report release:
- confirm the VDC's data-controller and report-publication authority;
- obtain independent legal/ethics review of consent scope, secondary use, retention and disclosure risk;
- approve indicator definitions and the minimum-cell threshold for each study;
- approve partner data-sharing rules and purpose limitation;
- test backup/restore, monitoring, incident response and operational ownership;
- keep raw response collection and report publication disabled in production until separately authorised.

## 9. Implementation sequence

1. Confirm existing permission codes and add only narrowly scoped report permissions.
2. Create immutable indicator definition/version schema and validation.
3. Create aggregate-only report run engine over effective answers.
4. Add quality metrics and suppression engine.
5. Add independent Auditor review and Chairperson publication endorsement.
6. Add release authority and immutable export history.
7. Build mobile-first report catalogue, quality dashboard, preview and approval screens.
8. Add PostgreSQL adversarial tests and Playwright browser tests at each stage.
9. Keep publication/export disabled until all policy and acceptance gates pass.
