# Research, Statistics & Community Intelligence — Questionnaire Blueprint

## Operating rules
- One study belongs to one VDC and one approved research category.
- A questionnaire is a numbered, immutable version once published. Corrections create a new version.
- Every respondent receives a plain-language purpose statement and consent choice before questions begin.
- Declined consent is not saved as a respondent submission. Do not record names or contact details unless a documented operational need and approved access rule exist.
- Unknown, not applicable, refused and zero are distinct answers.
- Every question has a stable machine key, human-readable label, response type, validation and optional display condition.
- Skip logic must be deterministic and must never silently convert skipped answers to zero.
- Only verified submissions contribute to official aggregate statistics.
- Suppress small cells in reports where a person or household could be identified. Default suppression threshold: fewer than 5 responses; raise it where risk is higher.
- Sensitive attributes are optional and collected only where there is a clear, approved purpose. Never infer ethnicity, religion, disability or health status.
- Do not collect exact GPS coordinates, identity numbers, medical diagnoses or financial account details in general village surveys.

## Common respondent and collection fields
Study code; questionnaire version; respondent type; anonymous respondent reference; enumerator member; collection date; collection method; consent status; location at the least identifying useful level; review status; correction/exclusion reason; offline client submission ID.

## Twenty category modules

| Code | Category | Main respondent types | Core indicators |
|---|---|---|---|
| population_demographics | Population and Demographics | Household representative; community leader | Household size bands; age bands; sex where voluntarily supplied; resident/non-resident counts; population change |
| households_families | Households and Families | Household representative | Household composition; dependants; household headship; migration; family support needs |
| ethnic_cultural_composition | Ethnic and Cultural Composition | Voluntary individual; cultural group representative | Self-described cultural affiliation; languages used; cultural participation; preservation priorities |
| religion_institutions | Religion and Religious Institutions | Voluntary individual; institution representative | Voluntary self-identification; institutions and services; interfaith/community activities; facility needs |
| education_literacy | Education and Literacy | Household representative; school/institution representative; adult learner | Enrolment bands; attendance barriers; highest level completed; literacy support; school access |
| employment_occupations | Employment and Occupations | Adult individual; household representative | Employment status; occupation group; seasonality; skills; job-search barriers; training demand |
| agriculture_livestock | Agriculture and Livestock | Farmer; livestock keeper; producer group | Crops; cultivated area bands; livestock categories; inputs; market access; seasonal constraints |
| health_welfare | Health and Community Welfare | Adult individual; caregiver; facility representative | Access to services; travel-time bands; service availability; priority needs; referral barriers; no diagnosis collection |
| disability_inclusion | Disability and Social Inclusion | Voluntary individual; caregiver; inclusion organisation | Functional difficulty using respectful optional questions; accessibility; participation barriers; requested support |
| housing_living_conditions | Housing and Living Conditions | Household representative | Housing materials; occupancy; lighting; cooking fuel; crowding bands; housing priorities |
| water_sanitation | Water and Sanitation | Household representative; water committee; facility operator | Main water source; reliability; collection time; seasonal availability; sanitation type; maintenance and cost |
| infrastructure_facilities | Infrastructure and Public Facilities | Community leader; facility operator; household representative | Roads; transport; electricity; communications; public buildings; condition; access and maintenance |
| youth_development | Youth Development | Youth respondent; youth group | Education/training; livelihoods; participation; recreation; safety concerns; youth priorities |
| women_development | Women's Development | Voluntary adult respondent; women's group | Economic participation; skills; leadership; access to services; barriers; group priorities |
| business_entrepreneurship | Business and Entrepreneurship | Business owner; trader; artisan | Business type; operating status; employment bands; market access; finance barriers; training and infrastructure needs |
| environment_natural_resources | Environment and Natural Resources | Household; farmer; forestry/environment committee | Waste; drainage; erosion; tree cover; resource use; seasonal hazards; conservation priorities |
| community_organisations | Community Organisations | Organisation/committee representative | Organisation type; membership bands; activities; resources; partnerships; governance and capacity needs |
| community_needs_priorities | Community Needs and Priorities | Individual; focus group; community leader | Priority ranking; affected groups; urgency; community contribution; preferred solutions; evidence and validation |
| village_assets_resources | Village Assets and Resources | Asset custodian; committee; community leader | Asset type; ownership/custodian; condition; use; maintenance; income potential; verification reference |
| project_impact | Development Project Impact | Beneficiary; non-beneficiary; project officer; service operator | Baseline and follow-up indicators; reach; outputs; outcome changes; unintended effects; sustainability and feedback |

## Questionnaire design by respondent type
- Household questionnaire: household-level composition and access indicators. One response per household per survey round, with a clear respondent role.
- Individual questionnaire: only the individual's own voluntary answers. Avoid collecting information about other adults without their consent.
- Farmer questionnaire: crop/livestock, inputs, production and market constraints.
- Business questionnaire: business operations and support needs; do not ask for bank credentials or exact profits unless a separately approved confidential study requires it.
- Institution/committee questionnaire: facilities, services, governance, assets and capacity.
- Youth and women's group questionnaires: group-level priorities and activities; do not treat group responses as representative of every young person or woman.
- Focus-group questionnaire: record group-level themes and participant count bands, not named quotations.

## Question and answer types
short_text; long_text; integer; decimal; date; single_choice; multiple_choice; yes_no; rating_1_to_5; ranked_choice; count_band; location_band; consent. Every question must also allow an explicit unknown/not_known, not_applicable or prefer_not_to_answer value where appropriate.

## Skip logic format
Each conditional question declares `show_if` using stable question keys and explicit operators (equals, not_equals, includes, greater_than). Validate dependencies when a questionnaire is published. Reject cycles, missing keys and conditions that reference later questions where the flow would become ambiguous.

## Review and publication
1. Draft study and questionnaire.
2. Secretary General checks purpose, respondent protection and operational readiness.
3. Chairperson authorises the study before activation.
4. Publish a numbered questionnaire version.
5. Enumerators collect consented responses.
6. Secretary General or designated reviewer verifies completeness and flags corrections.
7. Auditor can inspect access and verification history.
8. Statistics include verified records only and disclose sample size, collection period, coverage and limitations.

## Required report labels
Every statistical output must show: VDC; study and category; questionnaire version; date range; number approached if known; number consenting/submitted; number verified; missing/refused counts; coverage limitations; suppression notes; generated date; preparer and reviewer. Clearly label estimates versus complete counts.
