# Research Indicator Metadata Validation — Acceptance Matrix v0.1

## Purpose

This stage verifies that the database validator emits the stable metadata rule codes shown by the quality dashboard, that invalid metadata cannot pass the submission gate, and that validation evidence remains scoped to its VDC and exact indicator version.

All tests use synthetic records in a disposable PostgreSQL 17 CI database. This stage does not create respondent-response storage, collect personal data, authorize fieldwork, publish statistics, or apply migrations to the hosted Supabase project.

## Rule-by-rule acceptance matrix

| Stable rule code | Defect exercised by the runtime test | Expected result |
| --- | --- | --- |
| `formula_operation_unsupported` | Unsupported formula operation | Blocking finding |
| `ratio_denominator_missing` | Ratio formula with no denominator definition | Blocking finding |
| `missing_states_not_distinct` | Missing, refused and not-applicable states are not all defined | Blocking finding |
| `quality_rules_missing` | Empty quality-rule object | Blocking finding |
| `small_cell_suppression_missing` | Small-cell suppression disabled | Blocking finding |
| `disaggregation_identifier_invalid` | Malformed disaggregation identifier | Blocking finding |
| `disaggregation_identifier_duplicated` | Duplicate disaggregation identifier | Blocking finding |
| `numerator_source_missing` | Numerator source binding removed | Blocking finding |
| `denominator_source_missing` | Denominator source binding removed | Blocking finding |
| `source_binding_missing` | All source bindings removed | Blocking finding |
| `source_lineage_invalid` | Bound question ID no longer resolves in the exact approved instrument version | Blocking finding |

The runtime test also restores valid metadata and bindings, confirms that the valid draft passes, and verifies that submission links to the exact successful validation run.

## Additional safeguards covered by the existing runtime suite

- VDC-scoped reads and cross-VDC isolation of validation history.
- No direct authenticated inserts or mutations of append-only validation history.
- Immutable rule-set records and pinned rule-set version/digest.
- Validation run linked to lifecycle event history.
- Candidate digest retained and checked at submission.
- Creator cannot approve their own submission even when capabilities overlap.
- Independent review, revision lineage, retirement behaviour and absence of respondent-response tables/endpoints.

## CI acceptance

The grouped branch runs the disposable PostgreSQL 17 runtime workflow and the existing Playwright browser/UI suite. Both must pass before this stage is considered accepted.

## Important interpretation limits

- A metadata validation pass is not an approval, fieldwork authorization, consent, data-quality assessment of collected responses, statistical result, or publication endorsement.
- The rule-set catalogue is a versioned record of the declared rule taxonomy. The database validator remains the executable authority; tests must detect drift between its emitted codes and the catalogue.
- No production role grants are added by this stage.
- Hosted database migration, deployment, real-data collection and publication remain separate approval gates.
