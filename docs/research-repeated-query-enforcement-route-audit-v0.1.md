# Repeated-query disclosure enforcement — route audit v0.1

**Status:** Verified source-code audit and engineering requirements; not an implementation or approval.
**Evidence date:** 5 December 2026.
**Branch:** `feature/research-community-intelligence-foundation`.
**Data:** No respondent data used.

## Purpose

Identify every existing aggregate-snapshot route that can alter, review, approve or publish a statistical release, and state the control each route must enforce. This audit is intended to prevent a partial fix that protects the automatic calculator but leaves manual or lifecycle RPCs available.

## Verified current routes

Source inspected: `docs/sql-drafts/research-community-intelligence-rpc-draft.sql`, `docs/sql-drafts/research-community-intelligence-automatic-calculator.sql`, `docs/sql-drafts/research-statistics-review-rpc-draft.sql`, and `docs/sql-drafts/research-disclosure-publication-gate.sql`.

| Route / surface | Current draft behavior | Required future enforcement |
|---|---|---|
| `research_calculate_aggregate_snapshot` | Derives an aggregate from verified interviews and accepts optional date boundaries; creates a draft snapshot. | Derive canonical approved profile and protected cohort server-side; persist restricted cohort evidence and bind snapshot to a release candidate before any approval path. |
| `research_create_aggregate_snapshot` | Accepts caller-supplied snapshot code, dates, denominator and aggregate JSON. | Remove publish-capable grant, or confine to a clearly labelled manual-review artifact. It must never mint trusted cohort evidence or a publishable release candidate from client JSON. |
| `research_validate_aggregate_snapshot` | Validates one snapshot's shape, denominator/cell thresholds, direct identifier fields, suppression and numeric values. | Retain as a content validator, but require the shared history-aware evaluator as an additional gate. Single-snapshot validation is not a differencing control. |
| `research_update_aggregate_snapshot` | Allows draft/returned edits and clears disclosure review/approval/publication metadata. | Invalidate candidate and prior decision binding on every content or period change; require a fresh server-derived candidate and history evaluation. |
| `research_review_snapshot_disclosure` | Runs single-snapshot validation and updates disclosure-review state. | Review exact immutable candidate, history decision, policy version and content hash. No approval based solely on cell validation. |
| `research_approve_aggregate_snapshot` | Separates approval role but currently relies on the snapshot lifecycle and individual validation. | Bind approval to the exact immutable candidate ID, aggregate content hash, release decision and policy version. |
| `research_publish_aggregate_snapshot` | Checks individual snapshot validation and changes status to published, then writes a lifecycle event. | In one transaction, lock the disclosure scope, re-check immutable release-history decision and formal evidence, verify exact content hash, write immutable release record and publish. |
| `research_snapshot_publication_policy_gate` trigger | Blocks published status unless a formal disclosure publication policy row/evidence exists. | Keep as a separate fail-closed governance-evidence gate. Add a separate requirement for a matching allowed repeated-query decision; neither gate substitutes for the other. |
| Snapshot table access / other writers | Authenticated direct table access is intended to be read-only; SECURITY DEFINER RPCs are the main mutation boundary. | Re-audit all grants, triggers, owners, SECURITY DEFINER search paths and any service-role/admin write path. Reject direct status mutation and all bypass writers. |
| Read/list and renderer paths | Snapshot list/event RPCs are permission-checked, but are not themselves a shared publication/export boundary. | Dashboards, API responses, PDF, CSV, spreadsheet, print, proposal, scheduled reports, caches and shared links must resolve only an immutable approved release ID and re-check its publication state. |

## Cross-route invariants

1. **One decision engine:** calculator, manual entry, edit, review, approval and publication must converge on the same trusted candidate evaluator.
2. **Server-derived identity:** client-supplied hashes, tokens, denominators, period labels and snapshot codes never define cohort identity or disclosure scope.
3. **Atomicity:** history comparison, decision persistence and publication transition must share a transaction and scope lock. No check-then-publish gap.
4. **Immutable history:** withdrawal, correction, supersession or later anonymisation must not erase the fact that a prior release was distributed. Record lifecycle events separately from the immutable exposure record.
5. **Artifact binding:** approval is for exact content and exact release candidate. Any edit, recalculation, reformat that changes substantive content, or changed source revision invalidates the binding.
6. **Fail closed:** missing policy, cohort evidence, history, key service, lock, reviewer evidence or artifact hash means no publication.
7. **No alternate channel:** no renderer, cache, endpoint, service-role job or manually generated file may bypass the immutable release reference.
8. **Separate governance:** formal VDC approval and independent privacy/statistical review remain mandatory and separate from technical enforcement.

## Test coverage status

The disposable PostgreSQL model currently verifies synthetic one-unit overlap blocking despite changed period/snapshot label, disjoint cohort acceptance, VDC isolation, cross-reporting-profile overlap blocking, immutable release-history rows, lifecycle-history retention behavior, and rejection of duplicate/empty cohort evidence. Its transaction advisory lock serialises same-scope model decisions.

The model does **not yet** prove production integration with the Research RPCs, manual aggregate route, snapshot update/review/approve/publish transaction, renderer/export paths, or a genuine two-session concurrent race. Those remain required acceptance tests before any production migration.

The latest Research workflow run `47544595631` completed with all three jobs successful: static security/contract tests, PostgreSQL runtime checks, and isolated Supabase Auth/RLS integration. This confirms the current draft SQL and synthetic test harness execute in CI; it does not prove that production repeated-query enforcement exists.

## Required next implementation sequence

1. Resolve and approve protected-unit semantics, cross-study linkage scope, retention, key custody and approved reporting profiles.
2. Design restricted cohort-evidence and immutable release-decision tables with least-privilege grants.
3. Implement a server-only candidate builder/evaluator and atomic publication function in a new additive migration, after schema-owner and privacy review.
4. Remove or restrict the manual aggregate publication route.
5. Route every lifecycle transition and every renderer/export through the immutable release reference.
6. Add two-session concurrency tests, direct-RPC bypass tests, forged-payload tests, changed-content-hash tests and renderer parity tests in disposable PostgreSQL and local Supabase.
7. Keep publication disabled until VDC and independent reviewers approve the policy and evidence.

## Non-authorisations

This audit does not authorise production migrations, production deployment, merge, real-data collection, fieldwork, public/donor-facing statistics or enabling publication. The 20 questionnaire schemas remain draft-only and disabled; no real data is used.
