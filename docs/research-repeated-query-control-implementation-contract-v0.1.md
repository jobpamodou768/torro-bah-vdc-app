# Repeated-query control — implementation contract and unresolved decisions

**Status:** Engineering contract for review; no SQL migration or production implementation.  
**Applies to:** The Research aggregate snapshot draft, calculator and publication workflow.  
**Evidence date:** 5 December 2026.  
**Data:** Synthetic design examples only.

## 1. Verified source model constraints

Repository inspection establishes these facts:

- `research_interviews` has `respondent_private_id`, `respondent_key`, `respondent_type`, study and questionnaire version, lifecycle status, submitted timestamp and revision number.
- The private respondent table has a random `respondent_key` unique within VDC/study, an explicit respondent type, consent state, and an anonymisation operation.
- The anonymisation RPC deletes response rows and sensitive response rows for the respondent's interviews, changes those interviews to `withdrawn`, removes the interview-to-private-respondent link, and rotates the private respondent key.
- The automatic calculator currently selects verified interviews and accepts caller-selected optional date boundaries. Its source fingerprint is an MD5 over interview IDs and revision numbers, not a protected cohort membership ledger.
- The aggregate snapshot row stores the date range, denominator, JSON aggregate, source revision watermark/fingerprint, and lifecycle actors/timestamps. It does not store an authoritative cohort membership set.
- Snapshot lifecycle events are append-only in the schema draft. That event log is per snapshot and does not encode the population exposed by a release.
- Direct authenticated table access to snapshots is read-only in the schema draft, but the authenticated workflow RPCs are SECURITY DEFINER and accept direct aggregate JSON through the snapshot-creation function. The RLS policy also grants broad row visibility to several research workflow permissions.

These constraints mean that the cohort ledger must be written when the trusted calculator derives the eligible source cohort. It cannot be reconstructed reliably from the current snapshot JSON or from the current interview table after withdrawal/anonymisation.

## 2. Protected unit decision is mandatory

The current model supports household, individual, institution, business and community-group respondent types. It does not establish that every interview represents exactly one person or one household.

Before coding the membership algorithm, the VDC and independent privacy/statistical reviewer must decide:

1. What is the protected disclosure unit for each approved reporting profile: person, household, institution, business, community group, or another explicit unit?
2. How are multiple interviews, repeat visits and multiple respondents from one household deduplicated?
3. Can a reporting profile combine respondent types? If yes, how is overlap measured across types?
4. Is cross-study overlap comparison required? The conservative default is yes within the VDC where the same natural person/household may appear in more than one study, but this needs a lawful and proportionate linkage design.
5. What happens when a respondent key is corrected, merged, withdrawn or anonymised after a release?
6. Which aggregate profiles may ever include institution/business/community-group units, and which indicators require a higher threshold or complete prohibition?

No generic `respondent_key` token should be assumed to represent a person or household without this decision.

## 3. Required server-side contracts

The future implementation should have four internal contracts. Names below are descriptive placeholders, not deployed function names.

### A. Build canonical release candidate

Inputs: VDC, study, instrument version, approved reporting profile, source revision watermark and the approved period.

The function must derive—not accept from the caller—the source cohort, respondent unit, eligible indicators, filters, canonical descriptor and source revision. It returns an internal candidate identifier only. It must reject arbitrary filters and periods unless a VDC-approved profile explicitly allows them.

### B. Persist protected cohort evidence

The function must persist a privacy-reviewed representation of the cohort used for the candidate. Requirements:

- No raw respondent IDs, interview IDs, names, contact details or answer values in a client-readable table.
- No unsalted hash of any identifier.
- If keyed membership tokens are approved, generate them only in a restricted server-side boundary, with VDC-scoped domain separation, a documented secret/key lifecycle and strict non-exportable grants.
- The design must state how tokens are retained for historical comparison when respondent identity is anonymised or respondent keys rotate.
- Do not retain an unnecessary identity map merely to make differencing checks easier. The reviewer must approve purpose limitation, retention and deletion rules.
- If a safe token/key service is unavailable, candidate evaluation fails closed.

### C. Evaluate against immutable release history

The evaluator compares the candidate to every prior release in the applicable disclosure scope, including withdrawn/revoked/corrected releases. It returns a structured decision with policy version and reason codes. It must not disclose overlap sizes or token values to the caller.

A simple overlap count alone is not sufficient. The approved policy must consider whether subtraction, intersections, complementary dimensions, period shifts or cross-study combinations could isolate an individual or a small protected unit. If the review cannot rule out a disclosure, deny the candidate.

### D. Commit decision and publication atomically

The candidate evaluation, immutable decision record, approved snapshot reference and publication event must be serialized under a transaction-scoped lock. The final transition to `published` must be impossible without the matching allow decision and policy version. A direct status update, alternate RPC, export path or concurrent request must not bypass this check.

## 4. Candidate data separation

Do not put protected cohort tokens in `research_aggregate_snapshots.aggregate_data`, `research_snapshot_events`, ordinary API-readable tables or downloadable artifacts.

The proposed logical separation is:

- **Release candidate metadata:** canonical descriptor hash, policy version, source/calculation versions, internal candidate state.
- **Restricted cohort evidence:** protected tokens or approved equivalent, accessible only to the trusted evaluator.
- **Immutable decision ledger:** candidate reference, prior-history comparison reference, allow/deny reason codes, actor/time/policy version, reviewer evidence.
- **Immutable publication ledger:** exact snapshot/version, artifact hash, channel/destination class, actor/time and approval evidence.

The final physical schema, ownership and grants must be reviewed against the Supabase/PostgreSQL deployment model before a migration is authored.

## 5. Existing route changes required

The following existing paths must converge on the same control:

1. `research_calculate_aggregate_snapshot`: derive the cohort and candidate; do not create a publishable draft without protected cohort evidence.
2. `research_create_aggregate_snapshot`: direct caller-supplied aggregate JSON cannot become publishable. Either remove this route from the production role grants or restrict it to a non-publishable manual-review artifact with no release authority.
3. `research_update_aggregate_snapshot`: every change invalidates candidate/decision binding and requires a new canonical candidate evaluation.
4. `research_review_snapshot_disclosure`: review must review the candidate and its disclosure decision, not only the cell validator.
5. `research_approve_aggregate_snapshot`: approval must bind to immutable candidate and exact aggregate content hash.
6. `research_publish_aggregate_snapshot`: must atomically re-check the candidate decision, formal publication evidence and content hash before publishing.
7. Snapshot table triggers: direct status mutation must be rejected unless the matching internal release decision exists and the caller is using the approved publication path.
8. Dashboard, APIs, PDF, CSV, spreadsheet, print, proposal generator, scheduled reports, caches and shared links: only an immutable approved release reference may be rendered.

The existing formal disclosure-evidence trigger remains an independent additional gate. It is not replaced by this control.

## 6. Required synthetic test oracle

A pure policy test harness may be written before the database implementation, but it must be labelled as a model test and must not be presented as proof that the live database is protected.

Minimum test vectors:

- Same protected cohort with a different snapshot code is the same disclosure identity.
- Same cohort with reordered JSON filters canonicalises identically.
- A cohort differing by one known protected unit is blocked unless an independently approved method protects it.
- Shifted date boundaries with substantial overlap are compared with prior releases.
- A second study with linkable protected units is checked against the first study.
- Withdrawal and anonymisation do not erase prior publication history.
- A corrected source revision does not reset prior history.
- A forged client-supplied cohort/hash is ignored.
- A manual aggregate payload has no path to publication without a server-derived candidate.
- Two concurrent release attempts cannot both pass based on stale history.
- A publication artifact with a changed content hash cannot reuse an earlier approval.
- Dashboard, PDF, CSV, API and shared-link renderers require the same immutable release ID.
- Missing policy, key service, cohort evidence, lock or history read causes denial.
- A safe disjoint synthetic cohort can pass only when the approved policy permits it.

## 7. Explicit blockers — no implementation shortcuts

The following are still unresolved and must not be guessed:

- Protected unit by reporting profile.
- Whether/how cross-study identity linkage is lawful and proportionate.
- Key custody, domain separation, rotation, compromise response and backup.
- Retention and deletion of protected membership evidence.
- Approved reporting catalogue, period windows, dimensions and frequency.
- Handling of respondent withdrawal after an already distributed release.
- Independent privacy/statistical review and VDC policy approval.

Until these decisions are recorded, do not create a production-like HMAC membership token table or claim the release algorithm is implemented. Keep publication disabled and continue synthetic-only tests.

## 8. Non-authorisations

This document does not authorise real-data fieldwork, use of the 20 draft questionnaires, public or donor-facing aggregate statistics, production migration, publication enablement, deployment, merge, or collection of respondent identifiers for testing.
