# Research and Statistics — governed source and indicator register design

**Status:** Architecture proposal for review; documentation only. No database migration, application UI, production data import or permission change is made by this document.
**Prepared:** 5 December 2026
**Workstream:** Research, Statistics & Community Intelligence

## 1. Design objective

Provide a controlled register for external statistical publications and datasets, reusable indicator definitions, and observations extracted from those sources. Keep these separate from locally collected VDC study responses.

The register must preserve geography, reference period, denominator, methodology, publisher, version and access terms. It must never convert national or LGA values into village measurements.

## 2. Proposed logical records

### A. research_sources
One record per publisher, institution or data-producing authority.
Suggested fields: id, vdc_id where a VDC curates a private working copy, publisher_name, publisher_type, publisher_url, public institutional reference, created_at, created_by and updated_at. Shared public catalogues require an explicitly governed global scope.
Examples: Gambia Bureau of Statistics, WHO and UN Statistics Division.

### B. research_publications
One record per report, dataset, survey round, census release or statistical table collection.
Suggested fields: id, source_id, title, publication_type, publication_year, release_date, reference_period_start/end, document_version, document_status, access_status, licence_or_terms_url, source_url, methodology_url, questionnaire_url, access_checked_at, checked_by, verification_notes and supersedes_publication_id.
Document status: draft, preliminary, final, corrected, withdrawn or unknown. Access status: catalogued, public_report, registered_access, request_required, licensed, unavailable or unknown.
Publication year and observation year are distinct. A 2024 abstract can contain 2020 poverty figures and 2022–2023 labour figures.

### C. research_indicators
One canonical definition per indicator concept, with version history.
Suggested fields: id, indicator_code, name, definition, domain, observation_unit, unit_of_measure, numerator_definition, denominator_definition, eligibility_rule, disaggregation_dimensions, calculation_method, standard_or_framework_reference, sensitivity_classification, small_cell_rule, active_version and status.
Observation unit examples: person, household, facility, enterprise, settlement, group, project or service. Changing a definition that affects comparability creates a new version; do not silently rewrite historical definitions.

### D. research_indicator_observations
One record per indicator value for a defined geography and reference period.
Suggested fields: id, indicator_id, indicator_version, publication_id, value_numeric and/or value_text, unit, numerator, denominator, missing_count, unknown_count, not_applicable_count, response_count, geography_type, geography_code, geography_name_as_published, reference_period_start/end, table_number, page_number, series_code, estimate_type, weighting_or_method_note, uncertainty_or_standard_error, confidence_interval, evidence_status, reviewed_by, reviewed_at, approval_reference, created_at, created_by and supersedes_observation_id.
For percentages, store numerator and denominator when published or derivable from the source. Do not manufacture a denominator when it is not supplied.

### E. research_geographies
A versioned geography reference, separate from VDC membership.
Suggested fields: id, country_code, admin_level, parent_geography_id, official_code, official_name, alternate_names, geometry_reference or separately governed spatial dataset reference, valid_from, valid_to, source_publication_id and verification_status.
Settlement reference data is not proof of VDC registration or activity. VDCs and settlements must be related through a many-to-many relationship with effective dates and evidence.

### F. research_observation_reviews
Append-only review and approval history.
Suggested fields: id, observation_id, review_action, reviewer_id, reviewed_at, reason_or_comment, evidence_reference, previous_status, new_status and approval_resolution_id where formal VDC approval is required.
A reviewer must not approve their own submitted observation where separation of duties is required.

## 3. Evidence and workflow states

Use distinct state machines for publication access, evidence review and VDC approval.
- Publication access: catalogued → report accessible / data accessible / request required / licensed / unavailable. Recheck access periodically.
- Observation evidence: draft → submitted → source checked → methodology checked → verified / rejected / withdrawn.
- VDC publication approval: not requested → pending authorised approval → approved / rejected / withdrawn.

An observation can be methodologically verified but not approved for public display. An official publication can be accessible but unsuitable for a village estimate.

## 4. Geography and comparison guardrails

- Store source geography exactly as published; do not silently map an LGA value to a settlement.
- Require explicit geography type and source code before linking an observation to a geography record.
- Disallow automatic downscaling, interpolation or application of national percentages to village populations.
- Compare only after matching definition version, observation unit, denominator, geography, reference period and estimation method.
- Preserve survey weights and uncertainty. Flag estimates outside stated estimation domains.
- Treat census preliminary tables, draft analytical reports and final publications differently.
- Never equate a settlement record, VDC registration, operational activity and software subscription.

## 5. Tenant, role and privacy controls

This proposal does not authorise new permissions. Before implementation, map every action to the existing VDC permission engine and verify RLS with separate synthetic tenants.
Suggested capability boundaries for later approval: view approved public-source catalogue; curate VDC working source records; submit external observations for technical review; verify source/methodology and comparability; approve VDC use/publication; publish only disclosure-reviewed aggregates.
Public external statistics may be shared under source terms. VDC-specific notes, working copies, private analysis and unpublished observations remain tenant-restricted. Technical administrators must not gain routine access to confidential respondent data.
Do not store respondent-level microdata in these external-source tables. Respondent records belong to a separate study data model with its own consent, encryption, retention and access controls.

## 6. UI proposal

A future Research & Statistics workspace can expose five views:
1. Sources — publisher, publication, release status, access terms and last verification.
2. Indicator dictionary — code, definition, unit, denominator, observation unit and version.
3. External observations — value, geography, reference period, source table/page and evidence status.
4. Local VDC studies — separate workflow for VDC-approved study designs and locally collected results.
5. Comparison and reports — only compatible observations; show source, year, geography, denominator and limitations alongside every chart/table.

For a village dashboard, label broader figures clearly as “LGA context” or “national context”. Never display them under a heading that implies they were measured in Torro Bah.

## 7. Acceptance tests before implementation

1. A 2024 Statistical Abstract publication can contain observations with different source/reference years without year confusion.
2. A 2020 poverty observation cannot be relabelled as a 2024 poverty value.
3. A national or LGA observation cannot be saved as a Torro Bah local measurement without a documented, authorised local source.
4. A GLFS report marked Draft Analytical Report remains visibly draft until publisher confirmation.
5. A 2024 census settlement directory cannot be treated as released until the actual document and its status are verified.
6. An observation with missing denominator or unknown geography is flagged and cannot be approved as a comparable percentage.
7. A correction creates a new version/history record; prior approved evidence remains auditable.
8. Synthetic Tenant A cannot read or alter Tenant B private source notes or observations.
9. Public catalogue records do not expose VDC-only notes or respondent data.
10. A user without the required permission cannot verify, approve or publish an observation.

## 8. Implementation boundary and next gate

This is a logical design, not executable SQL and not an approved schema. Before coding, reconcile names and relationships with the existing research schema and permission model; decide whether the source catalogue is globally curated, VDC-curated or hybrid; define source licensing and attribution; approve role/action mapping and RLS tests; review the schema and threat model independently; then prepare a migration on a disposable development database.

No production migration, respondent-data collection, public statistical publication or new permission is authorised by this proposal.