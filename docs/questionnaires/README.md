# Research questionnaire catalogue — content development tracker

**Status:** Draft instrument register; not a VDC approval register.  
**Rule:** No questionnaire is approved for fieldwork until its wording, purpose, respondent eligibility, consent, validation, privacy, retention and reporting rules have been reviewed and approved.

| No. | Instrument ID | Questionnaire area | Content status | Fieldwork status |
|---:|---|---|---|---|
| 01 | `POP-DEM-01` | Population / Demographics | Draft v0.1: [open questionnaire](01-population-demographics-v0.1.md) | Locked — not approved |
| 02 | `HH-FAM-02` | Households / Families | Draft v0.1: [open questionnaire](02-households-families-v0.1.md) | Locked — not approved |
| 03 | `ETH-CULT-03` | Ethnic / Cultural Composition | High-sensitivity draft v0.1: [open questionnaire](03-ethnic-cultural-composition-v0.1.md) | Locked — disabled pending formal necessity, privacy and VDC approval |
| 04 | `REL-INS-04` | Religion / Institutions | Sensitive draft v0.1: institution directory separated from disabled-by-default individual belief data | Locked — Part A pending VDC approval; Part B disabled pending exceptional necessity, privacy, ethics and formal approval |
| 05 | `EDU-LIT-05` | Education / Literacy | Draft v0.1: household learning summary, optional adult self-report and access barriers | Locked — not approved; no direct minor interviews |
| 06 | `EMP-OCC-06` | Employment / Occupations | Draft v0.1: [open questionnaire](06-employment-occupations-v0.1.md); income questions disabled by default | Locked — not approved; no direct minor interviews |
| 07 | `AGR-LIV-07` | Agriculture / Livestock | Draft v0.1: [open questionnaire](07-agriculture-livestock-v0.1.md); land-access and production details are limited and carefully qualified | Locked — not approved; no real-data collection |
| 08 | `HLT-WEL-08` | Health / Welfare | High-sensitivity draft v0.1: [open questionnaire](08-health-welfare-v0.1.md); service-access focus, personal medical and welfare case data excluded | Locked — disabled pending necessity, legal/ethics, privacy and formal VDC approval |
| 09 | `DIS-INC-09` | Disability / Inclusion | High-sensitivity draft v0.1: [open questionnaire](09-disability-inclusion-v0.1.md); environmental access focus, optional adult self-report section disabled by default | Locked — pending accessible consultation, necessity, legal/ethics, privacy and formal VDC approval |
| 10 | `HOU-LIV-10` | Housing / Living Conditions | Draft v0.1: [open questionnaire](10-housing-living-conditions-v0.1.md); broad household-level conditions and respondent-described occupancy, no legal title or ownership verification | Locked — not approved; no real-data collection |
| 11 | `WAT-SAN-11` | Water / Sanitation | Draft v0.1: [open questionnaire](11-water-sanitation-v0.1.md); household water access, reliability, sanitation and separately gated public water-point observations | Locked — not approved; no real-data collection |
| 12 | `INF-FAC-12` | Infrastructure / Facilities | Draft v0.1: [open questionnaire](12-infrastructure-facilities-v0.1.md); public/shared infrastructure, evidence-qualified condition and service/access needs; linked to the village asset register | Locked — not approved; no real-data collection |
| 13 | `YTH-13` | Youth | Adult-only draft v0.1: [open questionnaire](13-youth-v0.1.md); adult youth self-report and separate programme-level summary pathway | Locked — no direct minor interviews; no real-data collection; child/adolescent research requires a separate approved protocol |
| 14 | `WOM-14` | Women | Adult-only draft v0.1: [open questionnaire](14-women-participation-opportunities-v0.1.md); voluntary self-report, safe participation, opportunities and representation; separate authorised programme-summary pathway | Locked — not approved; no proxy reports or real-data collection |
| 15 | `BUS-ENT-15` | Business / Entrepreneurship | Draft v0.1: [open questionnaire](15-business-entrepreneurship-v0.1.md); adult enterprise self-report and separate authorised programme-summary pathway; broad market, operating and support barriers | Locked — not approved; no named business census or confidential commercial data |
| 16 | `ENV-NAT-16` | Environment / Natural Resources | Draft v0.1: [open questionnaire](16-environment-natural-resources-v0.1.md); broad environmental conditions, natural-resource concerns, community observations and priorities with separate respondent/programme pathways | Locked — not approved; no real-data collection; sensitive locations and allegations excluded |
| 17 | `COM-ORG-17` | Community Organisations | Draft v0.1: [open questionnaire](17-community-organisations-v0.1.md); organisation directory, VDC structures, coordination, authorised programme summaries and disclosure controls | Locked — not approved; no real-data collection; no individual membership register or implied legal certification |
| 18 | `NEE-PRI-18` | Needs / Priorities | Draft v0.1: [open questionnaire](18-needs-priorities-v0.1.md); community-level need records, evidence pathways, duplicate handling, transparent prioritisation safeguards and project-authorisation boundaries | Locked — not approved; no real-data collection |
| 19 | `VIL-AST-19` | Village Assets / Resources | Draft v0.1: [open questionnaire](19-village-assets-resources-v0.1.md); asset identity, ownership/control evidence, custody, use, condition, maintenance, income-generating use and disclosure safeguards | Locked — not approved; no real-data collection |
| 20 | `PRJ-IMP-20` | Development Project Impact | Draft v0.1: [open questionnaire](20-development-project-impact-v0.1.md); project inputs, activities, outputs, outcomes, sustainability, evaluation design and attribution safeguards | Locked — not approved; no real-data collection |

## Minimum content required for each instrument

Each questionnaire must define:

1. Purpose, unit of collection and boundary with the other 19 instruments.
2. Eligible respondent types, consent and refusal/withdrawal behaviour.
3. Question IDs, plain-language wording, response types, allowed options and validation.
4. Conditional display, skip logic and not-applicable / unknown / prefer-not-to-answer handling.
5. Required, optional and sensitive classifications, with reasons and access rules.
6. Data-quality checks and enumerator guidance.
7. Printable and digital layouts using identical wording and question IDs.
8. Offline behaviour and encryption prerequisites; no plaintext research answers in localStorage.
9. Derived statistics, denominators, limitations and disclosure safeguards.
10. VDC decisions needed before field testing, approval and publication.

## Status discipline

- **Drafted** means the question content exists in version control; it does not mean it is approved or available in the app.
- **Approved** requires a documented VDC decision and an approved questionnaire version.
- **Implemented** requires the digital and printable form to use the approved version and enforce the same validation and skip rules.
- **Field-tested** requires a controlled test with synthetic or separately authorised pilot data.
- **Production-ready** requires encryption, offline sync, access controls, retention, audit, disclosure and independent security gates to pass.

Current content count: **20 of 20 drafted**.  
Current approval count: **0 of 20**.  
Current real-data fieldwork authorisations: **0**.

## Catalogue quality review

- [Questionnaire Catalogue Quality Review Log v0.1](QUALITY-REVIEW-LOG-v0.1.md) — review in progress; records the cross-instrument checks, Q19/Q20 consent-withdrawal wording clarifications, canonical data-contract requirements and outstanding validation work.
- The review log is not an approval or fieldwork authorisation. Current status remains **20/20 drafted, 0/20 approved, 0 real-data fieldwork authorisations**.

- [Research Questionnaire Answer-State Contract v0.1](ANSWER-STATE-CONTRACT-v0.1.md) — proposed canonical separation of substantive answers, consent/interview lifecycle, logic-derived states, evidence status and data-quality exceptions; not yet VDC-approved or implemented.

- [Machine-readable Questionnaire Catalogue Registry v0.1](questionnaire-catalogue-registry-v0.1.json) — 426 stable source identifiers across the 20 draft instruments; response schemas remain unnormalised and fieldwork remains disabled.
