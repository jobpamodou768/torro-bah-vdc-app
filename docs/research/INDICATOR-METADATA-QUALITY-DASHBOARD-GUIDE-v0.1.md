# Research Indicator Metadata Quality Dashboard — User and Governance Guide v0.1

**Status:** implementation guide for the metadata-only dashboard  
**Workstream:** VDC NEXUS Research & Statistics  
**Applies to:** the versioned `metadata-rules-v1` indicator metadata checks

## 1. Purpose

The dashboard helps authorised VDC officers identify recurring problems in statistical indicator definitions before those definitions are submitted for independent review. It is a diagnostic aid, not an approval, audit opinion, statistical result or publication-readiness score.

The dashboard reports validation attempts and finding occurrences from the latest accessible history window (up to 100 runs). It does not claim to represent every indicator ever created.

## 2. Quality dimensions

| Dimension | What it checks | Example stable rule codes |
|---|---|---|
| Methodology | Whether the proposed method and formula are sufficiently defined | `formula_operation_unsupported`, `ratio_denominator_missing` |
| Missingness | Whether missing, refused and not-applicable states are distinguishable from zero | `missing_states_not_distinct` |
| Validity | Whether quality rules are defined for the indicator | `quality_rules_missing` |
| Disclosure | Whether small-cell disclosure safeguards are specified | `small_cell_suppression_missing` |
| Disaggregation | Whether disaggregation identifiers are valid and non-duplicated | `disaggregation_identifier_invalid`, `disaggregation_identifier_duplicated` |
| Source lineage | Whether numerator, denominator and source bindings have valid traceability | `numerator_source_missing`, `denominator_source_missing`, `source_binding_missing`, `source_lineage_invalid` |

The immutable rule-set version and SHA-256 digest shown in each validation receipt identify the exact rule catalogue used for that attempt. New rule-set versions may add or retire codes; do not reinterpret an old validation as though a newer catalogue had been used.

Unknown rule codes appear as **unclassified**. This is a deliberate safety behavior: a new or unexpected finding must remain visible until its dimension is formally mapped.

## 3. How to read the counts

- **Validation attempts** count recorded validation runs, not distinct indicators.
- **Finding occurrences** count each finding recorded in those runs. Repeated validation of the same unchanged definition can create repeated occurrences.
- **Blocking** findings prevent submission under the current metadata gate.
- **Warnings** are recorded findings that do not currently block submission.
- **Dimension totals** group the same finding occurrences by their rule-set dimension. They are not unique cases, unique people, or estimates of prevalence.
- The dashboard is limited to the latest 100 accessible runs. It is a recent operational view, not a complete historical research-quality assessment.

A high count may reflect repeated attempts, more active drafting, or a recurring design problem. Officers should inspect the underlying validation history and exact finding messages before deciding what corrective action is appropriate.

## 4. Recommended officer workflow

1. The authorised indicator author reviews the validation receipt, including candidate digest, rule-set version and digest.
2. Correct blocking findings before submission. Review warnings and document why any unresolved warning is acceptable under the VDC's approved methodology.
3. Use the stable rule code to identify the requirement; use the finding message and indicator version to understand the actual issue.
4. Where a definition changes materially, create a new version rather than rewriting an already submitted or approved version.
5. An independent authorised reviewer examines the submitted definition and its evidence. The author must not approve their own submission.
6. The Chairperson/governance publication endorsement remains a separate future control; passing metadata validation does not publish or endorse statistics.

## 5. Governance and limitations

- The dashboard is scoped to validation history the signed-in user is authorised to access. It must not be used to compare or expose another VDC's private records.
- It contains metadata validation findings only. It does not inspect respondent answers or determine consent validity, fieldwork authority, sample representativeness, statistical bias, data accuracy or legal compliance.
- A passed metadata check means only that the current metadata rules passed for the exact candidate digest and pinned rule-set version.
- Passing checks do not authorise data collection, respondent-response storage, calculations, cross-VDC aggregation, external sharing or publication.
- Officers must follow the VDC's approved research governance and escalation process when a finding raises a substantive methodological, privacy or disclosure concern.

## 6. Safe release conditions

Before enabling later research stages, separately verify: permission assignments; VDC isolation; approved instrument and consent lineage; lawful fieldwork authority; data minimisation; respondent-data access controls; statistical calculation provenance; disclosure review; and independent publication endorsement.

This guide and passing automated tests do not constitute governance approval or deployment authorisation. Hosted Supabase migrations and real-data fieldwork remain disabled until separately reviewed and expressly authorised.
