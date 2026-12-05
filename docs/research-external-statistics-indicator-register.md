# External Statistics and Indicator Register

**Status:** Design specification for review; no live data ingestion or Supabase integration is enabled.  
**Workstream:** Research, Statistics & Community Intelligence.  
**Initial tenant:** Torro Bah VDC; design remains VDC-scoped and multi-tenant compatible.

## 1. Purpose and boundary

The register stores published statistics and indicator observations from external publishers as evidence references for VDC planning. It is separate from locally collected research interviews, responses and respondent identities.

It must preserve exactly what the source reports: publisher, indicator, value, unit, geography, reference period, release date, methodology and access conditions. It must never convert a national, regional, district or rural/urban estimate into a Torro Bah village figure.

External observations may be cited as context in proposals and reports only after source-quality review and approval. A source catalogue entry alone does not establish that a particular statistic is accurate, current, locally representative, or freely reusable.

## 2. Supported source and evidence classifications

### Source type
- Official statistical agency
- Government department or administrative system
- International organisation
- Academic or research institution
- Humanitarian/development organisation
- Other documented publisher

### Access classification
- Public report/table
- Public dashboard/API
- Registration required
- Request or licence required
- Restricted/non-public
- Unknown — must be resolved before official use

### Evidence type
- Official census
- Probability sample survey
- Administrative statistic
- Modelled or harmonised estimate
- Research publication
- Other documented external evidence

### Geographic resolution
Use a controlled hierarchy: country, region, district, local government area, ward, settlement/village, rural/urban domain, or other explicitly described geography. Store the geographic name and source's own geographic label. Do not infer a settlement match from a broad geographic label.

An observation may be marked **village-specific** only when the source explicitly identifies Torro Bah (or a documented settlement code that has been verified as Torro Bah) as the observation's geography. Otherwise it remains external context.

## 3. Data record requirements

### Source record
- VDC ownership and stable source code
- Publisher/issuing organisation
- Dataset, report or dashboard title
- Source type and access classification
- Canonical source URL and optional metadata/methodology URL
- Licence/terms summary and terms URL, if known
- Publication/update frequency, if known
- Last checked date and checked-by user
- Source status (draft, active, archived)
- Notes on coverage and known limitations

### Indicator observation
- VDC and source reference
- Stable indicator code/name and definition
- Original value and numeric value where safely parseable
- Unit and scale (for example percent, persons, households, GMD)
- Numerator and denominator where the source supplies them
- Geography level, exact source geography label and normalized geography name
- Reference period start/end or explicit period label
- Publication/release date and access date
- Evidence type and methodology/sample/weighting notes
- Source table, page, series code or other locator
- Caveats, uncertainty and quality notes
- Local relevance classification: context only, local geography verified, or not applicable
- Workflow status and immutable provenance snapshot

Never calculate a denominator, derive a local value, or fill a missing period from assumptions. Preserve source precision and units. If a value is unavailable or non-numeric, store the original textual value and leave numeric value null.

## 4. Review and publication controls

Proposed independent permissions (not assigned to roles by this design):
- `manage_external_statistics`: register and maintain source metadata; submit observations
- `review_external_statistics`: check provenance, methodology, geography and quality
- `approve_external_statistics`: approve observations for official VDC use
- `view_external_statistics`: view approved observations and permitted catalogue metadata
- `audit_research_history`: inspect the audit trail

The creator must not review or approve their own observation. Reviewer and approver must be distinct. Approval must not imply publication; report inclusion remains controlled by the relevant report/proposal workflow.

Suggested lifecycle:
`draft → submitted → under_review → pending_approval → approved`
with `returned`, `rejected`, and `archived` side/final states as appropriate. The reviewer records a review note and hands the item to a different approver; the creator/submitter cannot review or approve, and the reviewer cannot approve their own review. Every transition records actor, timestamp, reason and prior/new state in an append-only event ledger. Corrections create a new observation revision linked to the earlier record; returned observations may also be superseded by a new revision. They do not silently overwrite an earlier value.

## 5. Official-report rules

1. Display source publisher, title, geography, period, release date and evidence type beside every external statistic.
2. Label every non-village observation **External context — not a Torro Bah measurement**.
3. Only explicitly verified settlement-level evidence can be labelled village-specific.
4. Do not infer district or ward values from maps, population ratios, nearby settlements or national totals.
5. Do not combine local survey results and external estimates into one unlabelled series.
6. Preserve historical observations and source revisions; newer releases do not overwrite older periods.
7. Display missing data and caveats. Do not hide uncertainty, sample limitations or modelled status.
8. Enforce source licence and access conditions before copying data or redistributing tables/microdata.
9. External respondent-level microdata must not be imported into the VDC research response tables.
10. Draft, returned, rejected or unreviewed observations must not feed official VDC outputs.

## 6. Quality-review checklist

- Is the publisher authoritative for this subject?
- Is the original source document/table accessible and correctly identified?
- Is the indicator definition understood and consistent with its unit?
- Are the numerator, denominator, weighting and sampling design recorded where relevant?
- Does the reference period match the date being discussed?
- Is the geography exactly the one stated by the source?
- Is the estimate a direct observation, survey estimate, administrative count or modelled value?
- Are uncertainty, revisions and known limitations recorded?
- Are licence/access conditions compatible with the intended use?
- Is the observation clearly separated from local Torro Bah research?

A failed or unresolved item should result in a return for clarification or a context-only restriction, not an invented correction.

## 7. Statistical comparison safeguards

Comparisons are a separate, controlled operation; matching indicator names alone is never enough.

### Direct (same-period) comparisons

An observation may be compared with another observation only when both are approved and all of the following match:
- Stable indicator code and materially identical indicator definition. If definitions differ, a documented harmonisation decision is required before comparison.
- Exact canonical unit and scale. Textual near-matches (for example, persons versus households, or percent versus proportion) are not interchangeable.
- Geographic level and geographic identity. Compare a verified geographic code where available; otherwise require an exact normalized geography identity. A country total must never be compared as if it were a district or village value.
- Reference-period type and exact start/end dates. A period label by itself is not enough.
- Compatible evidence basis and target population. Census counts, administrative counts, probability-sample estimates and modelled estimates must not be silently treated as equivalent.

If any field is missing or ambiguous, the comparison is blocked and the missing/incompatible field is recorded as the exclusion reason. The interface must not silently drop a record.

### Time-series comparisons

A trend is permitted only for a consistent indicator definition, canonical unit, geographic identity/level and target population. Each point retains its own reference-period start/end and evidence basis. Periods must be ordered and clearly shown; gaps, overlaps, changed methods, revised series and breaks in comparability must be flagged. A point-in-time stock, annual flow and multi-year survey estimate are not interchangeable merely because their dates overlap.

### Local relevance and approval

- Only approved observations may enter an official comparison.
- `context_only` observations remain context and must never be relabelled as Torro Bah measurements.
- `village_geography_verified` requires verified settlement-level identity; it does not make a different unit, period or method comparable.
- Every excluded candidate receives a machine-readable reason and a human-readable explanation.
- Comparison output preserves source references, revision identifiers, caveats and methodology notes.
- A comparison is an analytical draft until separately reviewed and approved for the intended VDC report or proposal.

### Conservative initial rule

The first implementation should support strict same-period pairwise comparison only. Trend analysis, unit conversion, geographic roll-up/down and indicator harmonisation should remain disabled until separately specified, versioned and tested. Exact unit equality is safer than guessed conversions. No comparison may create a village-level estimate by allocating a district, regional or national total.

## 8. Initial source candidates

The free public data-source catalogue in `research-free-public-data-source-register-gambia.md` is the initial discovery list. Candidate sources include GBoS census and statistical releases, the GBoS Microdata Catalog, GDHS/MICS reports, UN SDG country profile, WHO country data and UNFPA publication pages. Each individual observation still requires its own exact source locator, release date, geography, methodology and access check.

## 8. Technical implementation sequence

1. Add VDC-scoped source, observation and append-only event tables as documentation-only SQL drafts.
2. Add composite tenant foreign keys, RLS, explicit grants and no direct client write access to lifecycle-controlled records.
3. Add permission-gated RPCs for source registration, metadata maintenance/verification stamps, activation/archive, observation submission, independent review, return, approval/rejection and archival.
4. Add independent actor checks and immutable revision/provenance snapshots.
5. Add synthetic PostgreSQL 17 tests for tenant isolation, grants, RLS, workflow transitions, actor separation, geography labelling and historical preservation.
6. Add a non-collecting preview interface with no real values or Supabase calls.
7. Verify against a disposable Supabase branch and actual permission helper before any deployment is considered.

## 9. Explicit non-goals

- No automatic web scraping or API ingestion.
- No fabricated indicator values, sample sizes, periods, geography or source citations.
- No inference of Torro Bah statistics from national or regional data.
- No ingestion of licensed microdata without permission.
- No live Supabase changes, live collection, public release, PR merge or deployment as part of this design step.

### Implemented comparison gate (draft SQL; runtime verification pending)

The isolated comparison SQL draft adds four required metadata fields to each observation before review: canonical unit code, positive unit scale, reference-period type, target population and a stable methodology code. The submitter may set these only while the observation is still in the submitted state; the action is recorded in the append-only event ledger. Review start locks the metadata.

The pairwise eligibility RPC returns an explicit allow/block result and issue codes. It requires both observations to be approved and checks indicator code/definition, exact canonical unit and scale, geographic level and matching geography identity, exact reference-period type and dates, target population, evidence type, methodology code and local-relevance classification. It does not combine or publish values. Missing or mismatched information blocks the comparison.

The initial release intentionally does not perform unit conversion, time-series analysis, geographic roll-up/down, harmonisation, or village-level estimation. Those require separately designed and tested workflows.
