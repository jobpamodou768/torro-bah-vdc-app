# Statistical Indicator Catalogue — Schema and API Proposal v0.1

**Status:** proposal only; no migration or hosted database change
**Parent design:** `docs/research/STATISTICAL-INDICATOR-CATALOGUE-DESIGN-v0.1.md`
**Branch:** `feature/research-indicator-catalogue-design-2026-12-10`

## 1. Existing repository contracts inspected

- `research_studies` is VDC-scoped and uses the composite key `(id, vdc_id)`; study lifecycle approval is separate from fieldwork authorisation.
- `research_instruments` is scoped to VDC and study, with a unique `(vdc_id, study_id, instrument_code, instrument_version)` and a relational instrument digest.
- `research_instrument_events`, study events, fieldwork authorization events, consent events and governance events use append-only event patterns.
- Existing permissions are stored in `public.permissions` and assigned through `public.role_permissions`; access is checked using `public.has_vdc_permission`.
- Research report/statistics UI is currently a locked placeholder. There is no report-calculation or indicator-catalogue schema in the inspected migrations.
- The governance design requires VDC-specific authority, distinct administrative/collective decisions and independent reviews. An indicator approval must not be mistaken for publication endorsement.

## 2. Proposed logical model

### A. `research_indicator_definitions`

One stable indicator concept within one owner scope.

Fields: `id`, `vdc_id`, `indicator_code`, `title`, `short_label`, `description`, `domain`, `theme`, `owner_scope` (`vdc` or `authorised_aggregate`), `created_by`, `created_at`, `updated_at`.

Constraints: VDC-specific definitions require a non-null VDC; aggregate definitions require a separately registered and authorised aggregate-scope identifier. Unique code per VDC/scope. Composite `(id, vdc_id)` key for tenant-safe references. Do not encode a national/aggregate indicator as a VDC-owned indicator with a wildcard VDC.

### B. `research_indicator_versions`

An immutable candidate/reviewed definition for one concept.

Fields: `id`, `vdc_id`, `definition_id`, `version_no`, `status`, `numerator_spec`, `denominator_spec`, `formula_key`, `unit_code`, `direction`, `population_spec`, `eligibility_spec`, `exclusion_spec`, `reference_period_spec`, `frequency_code`, `geographic_level`, `disaggregation_spec`, `missing_value_policy`, `quality_rules`, `rounding_rule`, `disclosure_policy`, `methodology_ref`, `definition_digest`, `created_by`, `submitted_at`, `approved_by`, `approved_at`, `decision_note`, `supersedes_version_id`, timestamps.

Constraints: unique `(definition_id, version_no)` and composite tenant-safe foreign keys; valid lifecycle values; approved versions require an independent approver and timestamp; digest is a fixed-format SHA-256; approved content and digest are immutable; a changed definition is a new version.

### C. `research_indicator_source_bindings`

Links a version to exact approved source concepts, without permitting a loose mapping to a questionnaire label.

Fields: `id`, `vdc_id`, `indicator_version_id`, `study_id`, `instrument_id`, `instrument_version`, `instrument_digest`, `question_id`, `source_role` (`numerator`, `denominator`, `eligibility`, `disaggregation`, `quality`), timestamps.

Constraints: composite foreign keys bind the source to the same VDC, study, instrument ID, version and digest. `question_id` must exist in the exact instrument schema; this requires a reviewed validation function. Source binding changes after submission create a new indicator version.

### D. `research_indicator_events`

Append-only lifecycle and review evidence.

Fields: `id`, `vdc_id`, `indicator_version_id`, `actor_user_id`, `event_type`, `event_data`, `occurred_at`.

Events include `created`, `updated`, `submitted`, `approved`, `rejected`, `retired`, `superseded`, and `review_attached`. A trigger rejects update/delete. Store a minimal decision snapshot/digest, not participant data.

### E. Future `research_indicator_calculation_runs` (deferred)

Do not create in this implementation slice. When designed later, each run must pin indicator version/digest, input snapshot, source instrument digests, calculation implementation version, time/geography scope, quality results, disclosure outcome, and execution identity. It must not contain raw respondent answers.

## 3. Approval and lifecycle API proposal

- `research_indicator_create_draft(...)`: creates a draft definition/version within an authorised VDC.
- `research_indicator_update_draft(...)`: only the draft author or specifically authorised editor may edit; recomputes digest; no direct table writes.
- `research_indicator_submit(...)`: validates the full definition and exact source bindings, freezes the submitted candidate and writes an event.
- `research_indicator_decide(...)`: independent reviewer approves or rejects; self-approval prohibited; rejection requires a reason; approved digest is stored and immutable.
- `research_indicator_retire(...)`: authorised retirement with reason; historical reports remain reproducible.
- `research_indicator_list(...)`: permission-gated list returning only the actor's permitted VDC scope.

These are proposed function names, not implemented or granted permissions. Exact naming must be reconciled with the current permission catalogue before migration.

## 4. Security and integrity controls

1. Reuse the existing `has_vdc_permission` engine; do not create a parallel role system.
2. Keep direct client writes revoked. Expose narrowly scoped SECURITY DEFINER RPCs with fixed `search_path`, explicit actor checks and strict input validation.
3. Enable RLS on all tenant-owned tables and event tables; policies must be VDC-specific and permission-gated.
4. Add composite foreign keys for every cross-table reference that includes `vdc_id`; do not rely only on UUID equality in client code.
5. Enforce separation of duties in database functions, not only hidden UI controls.
6. Make submitted/approved versions immutable through database triggers; append event history and prevent event mutation.
7. Never accept arbitrary SQL, JavaScript or executable formulas from users. Resolve a constrained `formula_key` to reviewed server-side calculation code.
8. Treat null, refused, not-applicable, invalid and numeric zero as distinct states.
9. Bind all source mappings to exact instrument version and digest. A retired, changed or mismatched instrument must fail closed.
10. Cross-VDC/national scope requires a separate authorised aggregate-scope record and documented data-sharing basis; no default access to member VDC data.
11. Disclosure control must be applied to aggregates before export; no raw response table or record-level endpoint is introduced by this catalogue.
12. Avoid collecting names, contact details or participant identifiers in indicator metadata or event payloads.

## 5. Governance alignment

- Secretary General / authorised research administrator: draft and submit within documented VDC authority.
- Independent reviewer: review and approve/reject a submitted indicator version; the author cannot approve their own submission.
- Auditor: read-only history access.
- Chairperson publication endorsement: separate future release gate, not automatically granted by approving an indicator definition.
- Any external institution or aggregate scope: requires documented authority, purpose, participating VDCs, agreements and permitted aggregation rules.

Role assignment must be verified against the repository's actual VDC governance profile and permission engine. This proposal intentionally does not assign permissions or assume that one office has universal statistical or legal authority.

## 6. Acceptance tests required before implementation is considered complete

- Tenant isolation for every table, RPC and event history.
- Unauthenticated/anon denial and no direct table writes.
- Cross-VDC composite-FK substitution attempts fail.
- Author self-approval fails through both UI and direct RPC.
- Draft edits recompute digest; submitted/approved content mutation fails.
- Duplicate code/version and invalid lifecycle transitions fail.
- A source binding to the wrong study, instrument version, digest or question ID fails.
- A changed/retired source instrument cannot be used by a new submission.
- Invalid formula keys, unsupported units, periods, categories and disaggregation combinations fail.
- Missing/refused/not-applicable/invalid/zero remain distinct.
- Event update/delete fails, including privileged application roles.
- Aggregate scope without explicit authorisation fails; VDC A cannot see VDC B's definitions.
- Playwright verifies mobile layout, author/reviewer role paths, version comparison, validation errors and success receipts.
- No respondent-response table, response submission RPC, fieldwork activation, publication or hosted migration is introduced.

## 7. Blocking decisions before SQL implementation

1. Confirm the authoritative indicator frameworks to support initially (VDC-defined only, or verified national/SDG mappings as metadata).
2. Confirm the first indicator domains and their approved units/disaggregation categories.
3. Confirm which VDC role is the independent technical/statistical reviewer under the VDC's documented governance profile; do not infer it solely from job title.
4. Confirm the governance basis and permitted data-sharing model for any cross-VDC or national aggregate scope.
5. Confirm whether instrument source bindings are mandatory for every indicator or whether a documented administrative-register/secondary-data source type is also required.

Until those decisions and the schema reconciliation review are complete, this proposal must remain design-only. No respondent-response tables, live fieldwork, publication endpoints, hosted database changes or new permissions are authorised.