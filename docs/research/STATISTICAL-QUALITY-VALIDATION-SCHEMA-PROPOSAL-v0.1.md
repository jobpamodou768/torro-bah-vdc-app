# Research Statistical Quality & Validation — Schema/API Proposal v0.1

**Status:** proposal only; no SQL migration or hosted database change.  
**Parent:** docs/research/STATISTICAL-QUALITY-VALIDATION-DESIGN-v0.1.md  
**Prerequisite:** indicator catalogue schema and workflow (PRs #49–#51), pending review and merge.

## 1. Existing implementation boundary

The current catalogue stores VDC-scoped indicator definitions, immutable indicator versions, exact approved-question source bindings and append-only lifecycle events. The workflow uses:
- research_indicator_definitions
- research_indicator_versions
- research_indicator_source_bindings
- research_indicator_events
- research_indicator_definition_digest(...)

Existing permissions used by the catalogue are manage_research_indicators, review_research_indicators and audit_research_history. The UI uses RPCs for writes and RLS-protected reads. This proposal must be rebased against the actual merged schema; do not assume the draft PRs are already deployed.

There is currently no quality-rule-set, assessment, findings or calculation-run schema in the repository search performed for this proposal.

## 2. Proposed tables

### A. research_quality_rule_sets

One immutable version of a named quality policy.

Suggested columns:
- id uuid primary key
- vdc_id uuid not null for VDC-specific overrides; globally maintained baseline rule sets require a separate controlled ownership model, not a nullable-VDC shortcut.
- rule_set_code text not null
- version_no integer not null
- status text not null (draft, approved, retired)
- definition_digest text not null (SHA-256)
- created_by, approved_by, created_at, approved_at, supersedes_rule_set_id

Constraints:
- Unique (vdc_id, rule_set_code, version_no).
- Composite (id, vdc_id) key.
- Approved versions immutable.
- No user-provided executable logic.

### B. research_quality_rules

Rules belonging to one rule-set version.

Suggested columns:
- id uuid primary key
- vdc_id uuid not null
- rule_set_id uuid not null
- rule_code text not null
- dimension text not null
- severity text not null
- rule_key text not null (must match a server-side allowlist)
- parameters jsonb not null (validated by a fixed rule-key-specific schema)
- description text not null
- documentation_ref text
- created_at

Constraints:
- Composite foreign key (rule_set_id, vdc_id).
- Unique (rule_set_id, rule_code).
- Allowed dimension/severity values.
- Rule key allowlist enforced in the database or trusted server layer; no dynamic execution.

### C. research_quality_assessments

One immutable assessment attempt against exact pinned metadata or a future approved input snapshot.

Suggested columns:
- id uuid primary key
- vdc_id uuid not null
- indicator_id uuid not null
- indicator_version_id uuid not null
- indicator_digest text not null
- rule_set_id uuid not null
- rule_set_digest text not null
- validator_version text not null
- target_type text not null (indicator_metadata, authorised_input_snapshot)
- input_snapshot_ref uuid null (future approved snapshot only; do not create that snapshot in this phase)
- status text not null (requested, running, completed, failed, superseded, expired)
- requested_by uuid not null
- requested_at, started_at, completed_at
- summary jsonb not null containing only dimension-level aggregate counts/outcomes

Constraints:
- Composite foreign keys bind indicator/version and rule set to the same VDC.
- indicator_digest and rule_set_digest are fixed SHA-256 strings.
- target_type=indicator_metadata requires input_snapshot_ref is null.
- target_type=authorised_input_snapshot is rejected until a separately approved snapshot table and policy exist.
- Completed assessment metadata is immutable.

### D. research_quality_findings

One result for one rule in one assessment.

Suggested columns:
- id uuid primary key
- vdc_id uuid not null
- assessment_id uuid not null
- rule_id uuid not null
- dimension text not null
- severity text not null
- outcome text not null
- observed_value jsonb restricted to safe aggregate metrics (counts/rates only)
- expected_value jsonb constrained by the rule schema
- explanation text not null
- remediation_code text
- created_at

Constraints:
- Composite FK (assessment_id, vdc_id).
- Composite FK (rule_id, vdc_id).
- Findings are immutable after assessment completion.
- No participant IDs, raw answer values, free text, source rows or row-level extracts.

### E. research_quality_events

Append-only audit trail.

Suggested columns:
- id uuid primary key
- vdc_id uuid not null
- assessment_id uuid not null
- actor_user_id uuid not null
- event_type text not null (requested, started, completed, failed, warning_accepted, rejected, superseded, expired)
- event_data jsonb not null limited to safe metadata and written decision reasons
- occurred_at timestamptz not null

Composite tenant-safe foreign keys and an update/delete rejection trigger are required.

## 3. API proposal

- research_quality_request_metadata_assessment(vdc_id, indicator_version_id, rule_set_id): permission-gated request; resolves and pins indicator and rule-set digests.
- research_quality_run_metadata_assessment(vdc_id, assessment_id): trusted deterministic server-side execution of allowlisted metadata checks.
- research_quality_get_assessment(vdc_id, assessment_id): RLS-protected read of summary and findings.
- research_quality_review_assessment(vdc_id, assessment_id, decision, reason): separate authorised reviewer records acceptance/rejection of warnings; no editing of findings.
- research_quality_supersede_assessment(vdc_id, assessment_id, reason): new assessment supersedes old; old evidence remains unchanged.

No Layer B API is defined. Do not add any API that reads respondent answers or accepts participant data until the separate data architecture is approved.

## 4. Rule-key allowlist (initial candidates)

Metadata-only:
- indicator_required_fields
- indicator_code_format
- indicator_unit_registered
- indicator_formula_key_allowed
- indicator_formula_metadata_safe
- indicator_population_defined
- indicator_period_defined
- indicator_geography_allowed
- indicator_disaggregation_allowed
- indicator_missing_states_distinct
- source_binding_required_roles
- source_binding_same_vdc
- source_binding_approved_instrument
- source_binding_exact_digest
- source_binding_question_exists
- disclosure_policy_small_cell_present

Future data-snapshot rules (not executable in this phase):
- data_completeness_rate
- data_valid_value_rate
- data_cross_field_consistency
- data_duplicate_key_rate
- data_coverage_by_geography
- data_collection_within_authorised_window
- data_denominator_minimum
- data_disclosure_small_cell_risk

A rule key is a fixed identifier resolved to reviewed code. It is never a dynamic SQL function name.

## 5. Permission design to reconcile before migration

Potential capabilities, all unassigned proposals:
- manage_research_quality_rules
- request_research_quality_assessments
- review_research_quality_assessments
- audit_research_quality_history

Do not infer these capabilities from Chairperson, Secretary General, Treasurer, Auditor or Research Coordinator titles. Map them through the VDC governance register and explicit authorisation. Existing audit_research_history may be reused if its scope is intentionally expanded and documented; do not create a duplicate audit capability without reason.

## 6. Security controls

1. RLS on all tenant-owned tables.
2. Composite VDC foreign keys on every relationship.
3. Revoke direct writes from anon and authenticated; mutations use narrow SECURITY DEFINER RPCs with fixed search_path.
4. Rule-set digest covers canonical rule definitions and parameters.
5. Assessment digest pins exact indicator version, source bindings, rule-set version and validator version.
6. Completed findings and event history are append-only.
7. A changed indicator/source/rule set/input snapshot marks old assessment stale; never rewrite it.
8. Safe aggregate evidence only; no respondent-level records or identifiers.
9. Explicit separation of duties for rule-set approval and warning disposition.
10. Concurrency and replay controls prevent duplicate or contradictory completion events.
11. No external institution or another VDC can access data without a separately authorised scope and documented basis.

## 7. Test matrix

- VDC isolation for every table and RPC.
- Cross-VDC indicator/rule-set/assessment foreign-key substitution fails.
- Invalid rule key, severity, dimension, parameter type and unsafe payload fail.
- Rule-set version and digest cannot change after approval.
- Assessment cannot be completed against a stale indicator or rule-set digest.
- Duplicate assessment requests and concurrent completion are handled deterministically.
- Findings and event history cannot be mutated or deleted.
- Warning acceptance requires permission and written reason.
- Self-review/role conflict is denied where author and reviewer must be distinct.
- Findings reject participant identifiers, raw values and free-text excerpts.
- authorised_input_snapshot target remains blocked until a separate approved snapshot model exists.
- No respondent-response tables, collection RPCs, calculations, publication routes or hosted migrations are added.

## 8. Blocking decisions

1. Who owns the baseline rule catalogue: platform operator, a VDC-authorised technical body, or a separately governed standards committee?
2. Which units, domains and disaggregation vocabularies are accepted initially?
3. What minimum completeness, validity, coverage and denominator thresholds are appropriate for each indicator family? Thresholds must be domain-specific, not arbitrary universal defaults.
4. Who can accept warnings, and which warning types can never be waived?
5. What input snapshot design, retention policy, lawful basis and consent/withdrawal eligibility rules will govern Layer B?
6. Which independent statistical reviewer is authorised for each VDC and any future aggregate scope?

Until those decisions are resolved, keep this proposal design-only. Passing CI on the catalogue does not authorise quality calculations, fieldwork, publication or deployment.
