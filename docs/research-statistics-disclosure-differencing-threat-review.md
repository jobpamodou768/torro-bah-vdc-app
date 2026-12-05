# Research statistics — repeated-query differencing threat review

**Status:** Confirmed design-level disclosure gap; remediation and release policy remain open.  
**Branch:** `feature/research-community-intelligence-foundation`  
**Scope:** Automatic aggregate snapshots and their disclosure-review/publication path.  
**Data:** Synthetic arithmetic only; no community or respondent data used.

## 1. Finding

The current minimum-cell and complementary-suppression checks evaluate one aggregate snapshot at a time. They do not compare a proposed snapshot with previously published snapshots from the same study or cohort.

The automatic calculator accepts caller-selected `p_period_start` and `p_period_end` dates. The publication validator checks the individual snapshot, but there is no persistent disclosure-query ledger, overlapping-cohort detector, privacy budget, or approved fixed-period policy that evaluates a sequence of publications together.

Consequently, two individually disclosure-safe snapshots can reveal a respondent's answer when their source populations differ by only one known interview.

**This is a release-blocking privacy gap.** A minimum cell size of five is not protection against repeated-query differencing.

## 2. Reproducible synthetic attack

Assume a synthetic study has 20 verified interviews. A single-choice question has two categories:

| Published query | Category A | Category B | Total |
|---|---:|---:|---:|
| Period 1: all 20 interviews | 10 | 10 | 20 |
| Period 2: same period, except one known interview | 9 | 10 | 19 |

Every displayed category count is at least five, so a per-snapshot minimum-cell rule of five does not suppress either distribution. Comparing the two results shows that the excluded interview contributed one Category A response. If the excluded respondent is known, the response is disclosed.

This is a differencing attack even though neither individual snapshot contains a small cell. The current per-snapshot validator has no cross-snapshot context with which to detect it.

## 3. Evidence in the current design

The reviewed code has these relevant properties:

- `research_calculate_aggregate_snapshot` accepts optional start and end dates and calculates from verified interviews in that interval.
- `research_create_aggregate_snapshot` creates a separate draft snapshot for each supplied snapshot code and period.
- `research_validate_aggregate_snapshot` validates a single snapshot; it does not inspect the history of other snapshots or their source-population overlap.
- The suppression helper hides small cells and complementary option distributions within one snapshot. It does not prevent a sequence of individually safe queries from being compared.
- Publication is separately reviewed and approved, but actor separation does not itself prevent statistical differencing.

The existing synthetic tests for small-cell, complementary, typed-denominator and malformed aggregate values remain useful and passed in CI. They do not cover this attack class.

## 4. Required remediation design

Before any aggregate publication is enabled, the implementation must have a VDC-approved disclosure-query policy and enforce it server-side. The policy must cover all aggregate publication surfaces, not only the current calculator.

At minimum, the technical design must:

1. Define the protected population/cohort identity for each published result, including how repeated interviews by the same respondent are handled.
2. Persist an immutable record of each disclosure-reviewed and published query: study, instrument/version, population definition, period, filters, source revision/fingerprint, output dimensions, disclosure decision, and publication event.
3. Compare each proposed publication with prior publications and test for overlapping or near-identical populations, including date-boundary changes and one-record differences.
4. Prevent a client or privileged workflow RPC from bypassing the policy by supplying manually constructed aggregate JSON.
5. Define how returned, withdrawn, corrected, republished, exported and previously distributed snapshots affect the disclosure history.
6. Include all reports, dashboards, exports and external publication endpoints in the same policy.
7. Add automated adversarial tests using synthetic cohorts and real local Supabase Auth/RLS, including concurrent publication attempts.

Candidate controls for governance and security review include fixed pre-approved reporting cohorts, a strict restriction on repeated/overlapping publication queries, controlled query budgets, or a formally designed privacy-preserving statistical method. No one of these has been adopted by the VDC. Differential privacy, if considered, requires a separate threat model, utility assessment, parameter governance and independent review; it must not be added as an unexplained noise setting.

## 5. Acceptance tests required

| ID | Adversarial case | Required safe outcome |
|---|---|---|
| DISC-DIFF-01 | Two snapshots differ by one known interview while every cell remains at least five | Second publication is blocked or a reviewed privacy mechanism prevents inference |
| DISC-DIFF-02 | Same study queried with slightly shifted start/end dates | Cross-snapshot overlap is detected and publication is blocked or safely transformed |
| DISC-DIFF-03 | Same source population is re-queried under a changed snapshot code | New code does not bypass the disclosure-query policy |
| DISC-DIFF-04 | A manually supplied aggregate payload attempts to bypass the calculator | Server-side policy still applies |
| DISC-DIFF-05 | Two publication requests race concurrently for overlapping populations | Only a policy-compliant outcome commits; no race bypass |
| DISC-DIFF-06 | A published snapshot is later withdrawn or corrected | Its prior disclosure history remains effective; withdrawal does not erase prior exposure |
| DISC-DIFF-07 | Dashboard, PDF/CSV export and public aggregate endpoint expose the same cohort | All output paths enforce the same publication policy |

Tests must use synthetic records only. A passing single-snapshot suppression test cannot be used as evidence that these tests have passed.

## 6. Interim release position

Until the VDC-approved query policy is implemented and the adversarial tests pass:

- Keep aggregate publication and public aggregate access disabled.
- Do not treat the provisional minimum-cell floor of five as an anonymity guarantee.
- Do not use the prototype to publish statistics about ethnicity, religion, health, disability, income, rare occupations, small groups or precise locations.
- Do not generate official village statistics or use prototype aggregates in proposals.
- Keep the existing per-snapshot suppression tests, but label them accurately as partial controls.

## 7. Decision ownership

The VDC must approve the acceptable reporting utility, population definitions, reporting periods, publication frequency, handling of corrections/withdrawals, and any privacy-preserving method. The engineering team may recommend a conservative default but must not present an unapproved policy as a VDC resolution.

**Conclusion:** Single-snapshot suppression is implemented and tested for selected cases. Repeated-query differencing protection is not implemented or verified. Aggregate publication remains blocked pending policy, implementation, adversarial testing and independent review.


## 8. Fail-closed publication release gate added (5 December 2026)

A separate draft patch, `docs/sql-drafts/research-disclosure-publication-gate.sql`, now adds a fail-closed database gate:

- The policy record lives in the non-Data-API `research_private` schema; `anon` and `authenticated` have no schema or table access.
- No VDC policy row is inserted by the patch. Absence of an enabled row means publication is denied.
- Enabling publication requires a policy version, resolution reference, approval-document SHA-256, approval actor/time, enforcement version, independent enforcement-review reference and a different enforcement verifier.
- A database trigger checks the gate on every insert/update that leaves a snapshot in `published` status.
- PostgreSQL runtime tests confirm the no-policy path is blocked and a synthetic, complete policy record permits the test publication path.
- Local Supabase integration uses real GoTrue JWTs and PostgREST to confirm the publication RPC is blocked before synthetic policy evidence and succeeds only after that evidence is inserted by the test database owner.

The latest verified CI run for commit `cf8ba59e312b1df60bf4b381e45c4d67562a21b1` passed all three jobs: 67 static tests, PostgreSQL 17 runtime/catalog/grant checks, and 47 local Supabase Auth/RLS tests.

**Important boundary:** this is a fail-closed release gate, not a repeated-query differencing algorithm. It does not detect overlapping cohorts, one-record differences or query sequences. No VDC policy record has been created or enabled; no live database or deployment has been changed. The original release blocker remains open until the disclosure-query policy is approved, implemented, independently reviewed and tested across all publication surfaces.
