# Repeated-query and overlapping-cohort disclosure controls — design draft v0.1

**Status:** Engineering design proposal only; not implemented, not approved, and not enabled.  
**Branch:** `feature/research-community-intelligence-foundation`  
**Date:** 5 December 2026  
**Data:** Synthetic threat examples only. No respondent or community data used.

## 1. Decision and release position

The existing minimum-cell and complementary-suppression validator evaluates one aggregate snapshot at a time. The fail-closed publication gate requires formal policy evidence, but it is not a cross-publication differencing defence.

**Release remains blocked.** Until the controls in this document are implemented, independently reviewed, adversarially tested and approved by the VDC, aggregate publication must remain disabled across dashboards, APIs, PDFs, CSVs, exports and external publication routes.

A minimum cell threshold (including a threshold of five) is not an anonymity guarantee. A reviewer approval, different snapshot code, new export format, withdrawal or correction must not reset prior disclosure history.

## 2. Threat model

An attacker may:
- compare two individually safe releases whose source cohorts differ by one known person or household;
- shift a date boundary, geography, filter or questionnaire version to isolate a small difference;
- request the same cohort using a new snapshot code, report, dashboard, PDF or CSV;
- submit manually constructed aggregate JSON instead of using the trusted calculator;
- race two publication requests so each checks an incomplete history;
- compare a new release with older releases, including releases later withdrawn or corrected;
- combine releases across studies or instruments where the same respondent population is linkable.

The protected assets are respondent answers, sensitive attributes, household membership, participation status and any fact that can be inferred by subtraction or intersection. The attacker may know some respondents, their participation, or a subset of the population.

## 3. Canonical disclosure-query identity

A proposed release must be represented by a server-derived canonical query descriptor. It must include, at minimum:

- VDC and study identifiers;
- questionnaire and instrument version identifiers;
- the exact reporting profile and approved indicator set;
- canonical population/cohort definition and respondent unit;
- period boundaries and timezone convention;
- all filters, geography levels and output dimensions;
- source revision watermark and source-data fingerprint;
- calculation, harmonisation and disclosure-control versions;
- output format and destination class.

Canonicalisation must occur on the server. Client-supplied hashes, snapshot codes, labels or aggregate JSON are not trusted identities. Equivalent filters and reordered JSON keys must canonicalise to the same descriptor. A new snapshot code or export format must never create a new disclosure identity by itself.

A query with a changed population, period, filter, question, dimension, source revision or method is a new candidate release and must be compared against the full disclosure history.

## 4. Cohort identity and overlap analysis

A release-control implementation must derive its cohort from authoritative, eligible source records inside the trusted server-side calculation path. It must not accept a client-supplied list of interview IDs or respondent IDs.

The design must define:
- whether the protected unit is a person, household or another approved unit;
- how multiple interviews by one respondent are deduplicated;
- how household members and repeat visits are treated;
- how withdrawals, corrections, returned interviews and status changes affect the current source cohort;
- how cohort membership is linked across instruments without exposing a cross-instrument identity graph.

### Candidate privacy-preserving membership representation

For technical evaluation only, consider opaque keyed membership tokens generated server-side from stable internal subject keys using a secret held outside ordinary application tables. Tokens would be usable only inside a restricted `research_private` enforcement boundary for set intersection and overlap classification.

This is **not an approved implementation choice**. Before adoption, independently review:
- key generation, storage, rotation, backup and compromise response;
- whether deterministic tokens enable unwanted cross-study linkability;
- token retention, access, deletion and audit requirements;
- the impact of subject-key corrections or merges;
- whether an external trusted service is safer than database-side token generation.

Never use an ordinary unsalted hash of a respondent identifier. Never expose tokens, membership sets or overlap counts to API clients. If safe cohort identity cannot be established, the release must be denied.

## 5. Conservative initial release policy candidate

The safest initial policy to evaluate is a narrow, VDC-approved reporting catalogue rather than arbitrary user-defined queries:

1. Only pre-approved reporting profiles may be proposed.
2. Each profile fixes the target population, respondent unit, reporting period, geography level, indicators, dimensions and calculation version.
3. Arbitrary date ranges, arbitrary filters and ad hoc cross-tabulations are disabled.
4. Reporting windows must be defined so they do not overlap unless an independently reviewed disclosure method explicitly permits the overlap.
5. The system rejects a release when its cohort overlaps a prior release in a way that could isolate a small group or record.
6. A changed snapshot code, report title, output format or approver does not bypass the same policy.
7. A new source revision does not erase prior exposures; it is evaluated against all historical releases.
8. No privacy budget or differential-privacy parameter is assumed. Any such method requires a separate approved threat model, utility study, parameter governance and independent review.

This is a candidate engineering baseline, not a VDC decision. The VDC must approve acceptable reporting utility, population definitions, frequency, period boundaries and exceptions.

## 6. Immutable release-history ledger

The future implementation should maintain a restricted, append-only history with records equivalent to:

### Release candidate / decision record
- internal identifier and VDC/study scope;
- canonical query descriptor and cryptographic descriptor hash;
- source revision and calculation/disclosure versions;
- cohort identity reference or protected membership representation;
- prior-release comparison result and reason codes;
- disclosure decision (allow, deny, needs independent review);
- decision actor, timestamp and policy version;
- independent reviewer and evidence reference where required.

### Publication event
- release candidate reference;
- exact immutable snapshot/version reference;
- publication actor, timestamp, channel and destination class;
- content hash of the exact released artifact;
- approval and disclosure-review evidence references.

The ledger must not store raw respondent identifiers, answers or unnecessary personal data. Its protected cohort material must be isolated from normal API roles. API roles must not have direct insert, update or delete rights. Database owners/service roles must use narrowly scoped, audited functions. History must be append-only: correction, withdrawal, revocation and republication create new events and never erase the fact that a disclosure already occurred.

Retention and key-destruction rules require a privacy and legal review; immutability must not become a reason to retain unnecessary personal data indefinitely.

## 7. Transaction and race safety

The policy check and release decision must be atomic with respect to other candidate releases in the same disclosure scope.

The implementation must:
- acquire a transaction-scoped lock for the VDC/study/reporting scope before reading disclosure history;
- re-read and compare the latest history after acquiring the lock;
- create the decision and, if allowed, publication event in the same transaction;
- enforce unique idempotency for a canonical release identity;
- prevent two concurrent requests from both passing against stale history;
- deny on timeout, missing policy, missing cohort evidence, unavailable key service or internal comparison error.

The exact lock granularity and isolation level must be verified against the deployed PostgreSQL version and workload. Do not rely on client-side checks or a preflight API response.

## 8. One enforcement boundary for every output

All publication paths must call the same server-side release enforcement contract. This includes:
- public aggregate API and authenticated aggregate readers;
- dashboard and chart data;
- PDF, CSV, spreadsheet and print exports;
- generated proposals and reports that embed statistics;
- scheduled reports, caches and shared links;
- external statistics or donor-facing publication endpoints.

A report renderer must consume an already approved immutable release reference; it must not recalculate or accept caller-supplied aggregate JSON. Caches must be keyed to the approved release identity and invalidated/revoked through controlled events. A hidden UI button is not an access control.

## 8A. Verified current SQL enforcement surface (repository inspection)

The following entry points were inspected in the current Research branch on 5 December 2026. This is a code-path inventory, not a claim that every application/export route has been located or tested.

| Current entry point | Verified behaviour | Disclosure-control gap |
|---|---|---|
| `research_calculate_aggregate_snapshot(..., p_period_start, p_period_end)` in `research-community-intelligence-automatic-calculator.sql` | Server-side calculator accepts optional date boundaries, filters source interviews by those dates, then creates a draft snapshot. | Arbitrary/overlapping periods are possible; no prior-release cohort comparison is performed. |
| `research_create_aggregate_snapshot(..., p_period_start, p_period_end, ..., p_aggregate_data)` in `research-community-intelligence-rpc-draft.sql` | A manager-authorised caller can submit a snapshot code, period, denominator and aggregate JSON directly. | Manual aggregate JSON is accepted; it does not pass a cross-release history check at creation. |
| `research_update_aggregate_snapshot(..., p_aggregate_data)` | Locks the individual snapshot row; permits draft/returned edits; clears its disclosure review and approval/publication metadata. | Correctly resets that snapshot's approvals, but it does not compare the edited cohort with previously released cohorts. |
| `research_validate_aggregate_snapshot(p_snapshot_id)` | Validates one snapshot: cells array, denominator threshold, allowed JSON shape, direct identifiers, cell suppression and numeric ranges. | No query history, cohort identity, overlap, differencing, or concurrent-release check. |
| `research_review_snapshot_disclosure`, `research_approve_aggregate_snapshot`, `research_publish_aggregate_snapshot` | Enforce separate review/approval/publisher roles and validate the individual snapshot again before publication. | Workflow separation is not a repeated-query defence. The publication path needs a mandatory shared release decision in the same transaction. |
| `research_snapshot_events` | Records lifecycle events for an individual snapshot. | Event history is not itself a protected cohort ledger or canonical cross-snapshot release history. |
| `research_list_aggregate_snapshots`, `research_list_snapshot_events` | Authenticated, permission-checked snapshot listing and event access. | The listing functions are not a publication/export enforcement boundary. Other output paths still require inventory. |
| `research-disclosure-publication-gate.sql` trigger | Blocks status transition to published unless a matching formal disclosure policy record and independent evidence exist. | Formal evidence gate only; it does not compute overlap or stop differencing. |

### Consequence for implementation

The first safe implementation boundary must sit below all snapshot creation and publication entry points, not in a dashboard or export UI. At minimum, both the automatic calculator and direct/manual snapshot RPC must converge on one server-derived release-candidate function. Publication must then re-check and record the candidate decision atomically before the status can become published. The existing formal evidence trigger remains an additional independent gate; it must not be replaced by the new mechanism.

Before writing SQL, inspect every direct table grant, trigger, status mutation, export/report renderer, cache, public endpoint and external publication route. Any path that can return aggregate values without an approved immutable release reference remains a release blocker. The current repository inspection does not establish that all those paths have been enumerated.

## 9. Corrections, withdrawals and previously distributed releases

- A withdrawn release remains in disclosure history because recipients may already have seen or copied it.
- A corrected snapshot creates a new source revision and new candidate; it is checked against all previous releases.
- A revoked public URL does not reverse disclosure to anyone who previously accessed or downloaded the artifact.
- A withdrawn or corrected source interview does not delete historical release events.
- Re-publication must not reset the cohort history or privacy budget, if one is later adopted.
- The system must record which artifacts and channels were affected and any follow-up action.

## 10. Required adversarial acceptance tests

All tests use synthetic subjects and synthetic answer values only.

| Test ID | Attack | Required outcome |
|---|---|---|
| RQD-01 | Two cohorts differ by one known subject while all cells meet the minimum | Second release denied or protected by a separately approved privacy method |
| RQD-02 | Date boundary shifts by one day | Canonicalised and compared with prior release; unsafe overlap denied |
| RQD-03 | Same cohort under a new snapshot code/title | Denied as a duplicate or evaluated against the same history |
| RQD-04 | Equivalent filters with different JSON key order | Same canonical identity |
| RQD-05 | Caller supplies a forged descriptor hash or cohort membership | Ignored/rejected; server derives both |
| RQD-06 | Caller submits manual aggregate JSON | Same disclosure policy applies; no bypass |
| RQD-07 | Two concurrent overlapping publication requests | Transactional serialization prevents both from bypassing policy |
| RQD-08 | A previously published release is withdrawn | History remains effective |
| RQD-09 | Corrected source revision is republished | New candidate compared with all prior releases |
| RQD-10 | Dashboard, API, PDF, CSV and external report request same cohort | Every path enforces the same release decision |
| RQD-11 | Token service/key unavailable or token collision detected | Fail closed; no release |
| RQD-12 | Cross-instrument releases can be linked to same subjects | Cross-study exposure considered or release denied pending policy |
| RQD-13 | An actor has aggregate-view permission but not release authority | Cannot create or publish a release |
| RQD-14 | A cache or shared link references revoked release | No new access; historical disclosure remains recorded |

Tests must include positive safe cases, negative cases, tenant isolation, least-privilege grants, immutable-ledger checks and actual local Supabase Auth/RLS integration. Static checks alone are insufficient.

## 11. Implementation sequence

1. Obtain independent privacy/statistical review of the threat model and cohort unit.
2. Obtain VDC decisions on reporting profiles, frequency, period boundaries, allowed dimensions and correction/withdrawal policy.
3. Select and review the protected cohort-membership strategy and secret/key lifecycle.
4. Design the restricted schema, canonicalisation function, append-only ledger and transactional enforcement RPC.
5. Add database triggers or equivalent mandatory enforcement so direct snapshot status changes cannot bypass the release contract.
6. Connect all publication/export paths to approved immutable release references.
7. Add the adversarial tests above, including concurrent transactions and real local Auth/RLS.
8. Run an independent code and statistical disclosure review.
9. Keep the publication gate disabled until all evidence and approvals exist.

## 12. Current status and non-authorisations

- Existing per-snapshot minimum-cell and complementary suppression: implemented for selected cases and covered by tests.
- Existing fail-closed publication evidence gate: draft and tested in isolated environments.
- Cross-publication query ledger: not implemented.
- Canonical query identity and overlap analysis: not implemented.
- Concurrency-safe release enforcement: not implemented.
- All-output-path enforcement: not verified.
- Independent statistical/privacy review: pending.
- VDC formal policy approval: pending.
- Publication enablement: prohibited.
- Real-data fieldwork: not authorised.

**Conclusion:** This document defines a reviewable design target. It does not claim that repeated-query differencing is solved. Aggregate publication remains blocked until the complete control chain is implemented, independently reviewed, tested and formally approved.
