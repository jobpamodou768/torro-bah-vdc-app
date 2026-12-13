# Research statistics and publication release design

**Status:** Engineering design and release-gate record only. This document does not authorize fieldwork, publication, hosted deployment or changes to VDC data.
**Date:** 12 December 2026

## 1. Current implementation boundary

The Preview currently has:
- a metadata-only Quality & Readiness dashboard;
- a VDC-scoped indicator catalogue with versioning, independent review, validation history and immutable metadata-rule versions;
- a Statistics & Reports page that remains an explanatory placeholder; and
- a Research Governance Decision Register with proposal, submission, Chairperson endorsement/rejection and audit history.

These capabilities are not a statistical production engine. No validated respondent-answer dataset is available for the reports page, and the existing governance decision endorsement is not, by itself, authorization to publish a statistical output.

The current indicator metadata validator's `metadata-rules-v2` requires a whole-number `minimum_cell_size` of at least 5. That is a necessary threshold rule, not a complete disclosure-control assessment.

## 2. Proposed reporting pipeline

Implement reporting in separately testable stages. Each stage must preserve VDC scope and produce an auditable result.

1. **Approved source selection**
   - Select only an approved study, approved instrument version and explicitly authorized data source.
   - Record source identifiers, instrument digest/version, VDC, reporting period and extraction time.
   - Reject draft, rejected, superseded, withdrawn or otherwise ineligible sources.
2. **Data-quality assessment**
   - Validate completeness, duplicate handling, date ranges, allowed values, denominator definitions and missingness.
   - Report coverage and limitations beside every statistic.
   - Do not silently impute, repair or exclude records; each transformation must be documented and reproducible.
3. **Indicator calculation**
   - Use versioned indicator definitions with explicit numerator, denominator, unit, disaggregation, reference period and calculation method.
   - Retain the definition version and calculation provenance with each result.
   - Keep counts and rates distinct; never infer a population denominator that was not supplied and approved.
4. **Disclosure review**
   - Apply the approved minimum-cell rule (currently at least 5) to every relevant disaggregation.
   - Add complementary suppression where totals or overlapping tables could reveal a suppressed cell by subtraction.
   - Check differencing across releases, rare categories, small geographic groups and combinations of attributes.
   - Suppress rather than round or relabel unsafe values. Record the rule version and review outcome.
5. **Technical report review**
   - A reviewer checks source eligibility, calculation reproducibility, data quality, disclosure controls, interpretation and limitations.
   - Any correction creates a new version; previously reviewed versions remain immutable.
6. **Governance endorsement**
   - The Chairperson reviews and endorses the exact report version and its disclosure-review receipt. Delegation is not part of this release design; any change to the Chairperson's final endorsement authority requires a separate formal VDC governance decision.
   - The endorser must not be the report creator. Record the decision, written note, actor, time and exact content digest.
   - Project approval or a general governance decision endorsement must not be treated as publication endorsement.
7. **Controlled release**
   - Only an explicitly authorized release action may make an endorsed version available to its approved audience.
   - Preserve the released version, audience, destination, timestamp, content digest and revocation/correction history.
   - A correction or withdrawal must not erase the previous release history.
8. **Master Development Record integration**
   - Integrate only a released, endorsed report version.
   - Carry the report's source, period, quality limitations and disclosure status into the development record.
   - Do not copy respondent-level or other identifiable records into the Master Development Record.

## 3. Permission and separation-of-duties design

Existing permission codes such as `view_research_reports` and `audit_research_history` may support read-only access to records within their existing scope. They do not grant publication authority.

Do not introduce or assign a publication permission by assumption. Before implementation, the VDC must approve:
- who may prepare a report;
- who performs independent technical/disclosure review;
- who may endorse the exact final report version;
- who may execute a controlled release;
- who may audit and request correction/withdrawal; and
- whether any delegation is allowed, including scope, expiry, revocation and prohibited combinations.

A future permission such as `approve_research_publications` is only a naming proposal for discussion, not an existing permission and not an authorization. The eventual bundle must be least-privilege, VDC-scoped and enforced by backend RPC/RLS checks, not merely by hidden UI controls.

## 4. Minimum acceptance tests before a report engine is enabled

### Source and calculation
- Reject unapproved study/instrument versions and cross-VDC source references.
- Reproduce the same result from the same immutable source and indicator versions.
- Verify numerator, denominator, unit, time period, missing values and boundary cases.
- Preserve data-quality warnings and transformation provenance.

### Disclosure
- Reject a missing, fractional, text-valued or below-five minimum cell threshold.
- Suppress cells below the threshold.
- Verify complementary suppression prevents deriving a hidden cell from totals.
- Test differencing across two or more releases and combinations of breakdowns.
- Ensure exports, charts, downloads, APIs and printed reports apply identical disclosure controls.

### Governance and release
- Report creator cannot independently endorse their own report.
- A general project approval or administrative decision cannot substitute for report endorsement.
- An endorsed version cannot be silently edited; any change creates a new reviewable version.
- No release is possible before technical review and Chairperson endorsement of the exact version.
- Revoked authority, wrong VDC, expired delegation and missing permission all fail closed.
- Audit history records preparation, review, endorsement, release, correction and withdrawal.

### Privacy and operational security
- Test using synthetic data in disposable environments first.
- Verify least-privilege access through actual Auth/JWT/PostgREST and backend RPC paths.
- Check logs, exports, cached files and error messages for respondent-level data leakage.
- Define retention, access, backup, incident response and public correction procedures before live use.

## 5. Current release state

| Capability | Current state |
|---|---|
| Metadata quality dashboard | Implemented; metadata checks only |
| Indicator catalogue and metadata validation | Repository/CI foundation under review; not deployed to hosted Preview |
| Respondent-data statistics engine | Not implemented |
| Small-cell metadata rule | Versioned rule-set v2 requires minimum cell size of 5; not a complete disclosure review |
| Technical report review workflow | Not implemented |
| Final publication endorsement | Not implemented as a report-specific workflow |
| Controlled public release and publication history | Not implemented |
| Master Development Record integration | Disabled |

The Preview Statistics & Reports page must remain a locked explanatory page until the stages above are implemented and accepted. It must not show invented figures or imply that zero visible records means zero activity.

## 6. Explicit non-authorizations

This design does not authorize:
- hosted Supabase migrations or schema changes;
- respondent-answer collection or import;
- real-data fieldwork or offline synchronization;
- live AI processing of respondent data;
- statistical publication or public API access; or
- integration of draft/unendorsed outputs into the Master Development Record.

The canonical hosted schema baseline, independent security review, real Auth/JWT/PostgREST acceptance, formal VDC governance approvals and a separate release decision remain prerequisites.
