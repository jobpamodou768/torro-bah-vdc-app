# Research Statistical Indicator Catalogue — Design Contract v0.1

**Status:** design-only; not a deployment migration or publication approval  
**Workstream:** VDC NEXUS Research & Statistics

## 1. Purpose and boundary

Establish a governed, versioned catalogue of statistical indicators before building calculations, dashboards, or public reports. Each definition states what an indicator means, how it is calculated, which population and period it covers, which instrument fields it may use, and who approved each version.

This work does not create respondent-response tables, collect real respondent data, activate fieldwork, or publish statistics. It does not alter hosted Supabase projects.

## 2. Core design principles

1. **Immutable versions:** a material change to a formula, denominator, population, disaggregation, unit, source mapping or disclosure rule creates a new version. Never rewrite a version already used by an approved study or released report.
2. **VDC ownership and isolation:** every VDC-specific definition and approval is scoped to exactly one VDC. National or cross-VDC indicators require a separate, explicitly governed scope and documented authority; never silently combine tenant data.
3. **Traceable lineage:** record source concept, methodology, numerator, denominator, inclusion/exclusion rules, time basis, geography, instrument code/version/digest and source-field mapping.
4. **No unsupported precision:** store units, rounding rules, valid ranges, missing-data treatment and denominator eligibility. Missing or refused values are never zero.
5. **Separation of duties:** authors draft and submit; an independent authorised reviewer approves or rejects with a reason. Publication endorsement remains a separate Chairperson/governance control.
6. **Disclosure by design:** each version carries minimum-cell and disclosure-control requirements. Apply small-cell suppression and complementary suppression where needed before external release.
7. **Auditable lifecycle:** draft, submitted, approved, retired and rejected transitions are recorded as events. Approval and retirement cannot be erased by editing a row.
8. **Offline-aware, server-authoritative:** offline clients may cache approved read-only definitions. They cannot authoritatively approve, alter, calculate official values or publish.

## 3. Indicator definition contract

| Area | Required definition |
|---|---|
| Identity | Stable indicator code, version, title, short label and description |
| Classification | Domain, theme, and verified SDG/national/VDC framework reference |
| Measurement | Numerator, denominator, formula, unit and direction of improvement |
| Population | Target population, eligibility, inclusion and exclusion criteria |
| Time | Reference period, frequency, event/date basis and period-boundary rules |
| Geography | Geographic level and permitted aggregation levels |
| Disaggregation | Approved dimensions and categories; prohibit unapproved combinations |
| Data lineage | Study, approved instrument version/digest, question/field identifiers and source type |
| Quality | Valid range, completeness threshold, missing/refused treatment and outlier policy |
| Statistical method | Weighting, deduplication, estimation, rounding and confidence-interval policy where applicable |
| Disclosure | Minimum cell size, suppression method and sensitive-dimension restrictions |
| Governance | Owner VDC or authorised cross-VDC scope, author, reviewer, decision, timestamps and rationale |
| Provenance | Methodology reference, evidence citation, definition hash and supersession link |

Formula definitions must not accept arbitrary user-supplied SQL or executable expressions. Use a constrained expression vocabulary or reviewed calculation implementation mapped to a stable formula identifier.

## 4. Versioning and lifecycle

- A stable indicator code identifies the concept; version identifies an immutable definition.
- Draft versions may be edited by authorised authors.
- Submission freezes the candidate definition for review.
- Approval requires an independent reviewer and records the exact definition digest.
- Approved versions are immutable. Corrections create a new version with a supersedes reference and reason.
- Retirement prevents new use but does not invalidate historical reports or erase the approved version.
- Rejected versions remain in audit history; resubmission requires a new draft.
- Report runs pin the exact indicator version and methodology digest used.

## 5. Governance and permissions

Proposed permission boundaries, to be mapped to the repository's actual VDC permission engine before implementation:

- manage_research_indicators: create and edit draft definitions within the actor's VDC.
- submit_research_indicators: submit a completed draft for independent review.
- approve_research_indicators: approve/reject submitted versions; author self-approval is prohibited.
- view_research_indicators: read definitions permitted for the actor's VDC and role.
- retire_research_indicators: retire an approved version with a reason, subject to governance policy.
- endorse_research_publication: separate publication endorsement; it grants no indicator-edit permissions.

These are proposed identifiers, not a claim that they already exist. Do not grant them in a hosted project as part of this design task.

## 6. Calculation and reporting contract

A future calculation run must pin: VDC or explicitly authorised aggregate scope; indicator code/version/digest; study and exact approved instrument version/digest; immutable source snapshot; reference period and geographic scope; calculation implementation version; quality results and exclusions; disclosure-control result; actor/service identity and timestamp.

The engine must reject mismatched VDC, study, instrument, version or digest. Withdrawn/revoked consent and revoked fieldwork authority must be respected by the source-eligibility layer. Aggregate outputs must not expose underlying respondent records or bypass row-level controls.

## 7. Cross-VDC and national indicators

Cross-VDC or national indicators require explicit legal/administrative authority and purpose; participating VDCs and data-sharing basis; common definitions and harmonisation rules; data minimisation and permitted fields; aggregation-only access unless a separately approved lawful basis allows more; disclosure review and publication endorsement.

Do not assume a DCD, Area Council, NGO or national body automatically has access to VDC-owned records. Institutional collaboration requires documented authority, agreements and role-specific access.

## 8. Acceptance criteria for implementation

1. VDC A cannot read, create, approve, retire or calculate against VDC B's private definitions.
2. A user cannot approve their own submitted version, including through direct RPC calls.
3. Approved definitions and their digest cannot be changed or deleted.
4. A material edit requires a new version and preserves the old version.
5. Duplicate code/version pairs are rejected within the correct ownership scope.
6. Invalid formula identifiers, units, dimensions, periods and categories are rejected.
7. Source mappings point to the exact approved instrument version and digest; stale or mismatched mappings fail closed.
8. Missing, refused, not-applicable and zero remain distinct states.
9. Small-cell and disclosure rules are enforced before export/publication.
10. Report runs preserve the exact indicator version, source snapshot and calculation implementation.
11. Cross-VDC aggregation requires an explicit authorised scope and cannot expose respondent-level records.
12. All decisions and lifecycle changes have immutable actor/time/reason history.
13. Playwright covers mobile-first authoring, review, version comparison, read-only viewing and clear success/error receipts.
14. PostgreSQL tests cover RLS, grants, RPC allowlists, trigger protections, concurrency, tenant isolation and adversarial calls.

## 9. Implementation sequence

1. Inspect the current Research schema, permission catalogue, governance decision register, instrument registry and report model on the target branch.
2. Reconcile this contract with existing objects; avoid duplicate tables, permission names or competing lifecycle logic.
3. Produce a schema/API proposal and threat model for review.
4. Implement an additive migration only on a clean feature branch after checking the proposal against the actual schema.
5. Add PostgreSQL runtime and static security tests before UI integration.
6. Add Playwright coverage for the mobile-first catalogue and review workflow.
7. Keep all work isolated from hosted Preview/production until explicit review and deployment approval.

## 10. Explicit non-goals and safety gates

- No respondent-response or answer tables.
- No live collection, fieldwork activation or participant contact.
- No hosted Supabase migrations, role grants or Edge Function deployment.
- No publication or external data sharing.
- No assumption that draft indicators are official national statistics.
- No automated AI approval of indicator definitions or publication.

**Release note:** passing CI establishes technical test evidence only. It is not governance approval, legal authority, fieldwork permission or deployment authorisation.