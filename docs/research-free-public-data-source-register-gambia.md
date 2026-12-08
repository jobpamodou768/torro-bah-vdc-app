# Free and public data-source register — The Gambia

**Status:** Research register for the Research, Statistics & Community Intelligence workstream.  
**Prepared:** 4 December 2026.  
**Purpose:** Identify credible no-cost public statistical sources that can inform VDC planning, provide national/district context, and help design local questionnaires. This register does not assert that any source contains Torro Bah-specific records.

## Access and evidence labels

- **Public report:** A report or statistical table can be viewed/downloaded without paying.
- **Request/licence:** Microdata may require registration, a research request, approval, or licence conditions.
- **Context only:** National or broad-area figures are not a substitute for a village census or household survey.
- **Local verification required:** A VDC must collect and verify its own village-level baseline before presenting it as a Torro Bah statistic.

## Recommended sources

| Source | Topics useful to VDCs | Access | Correct use and limitations |
|---|---|---|---|
| Gambia Bureau of Statistics (GBoS), 2024 Population and Housing Census | Population, age/sex structure, households, housing and social/economic characteristics | Public preliminary report/download | The strongest recent national census reference. Check the detailed tables and geographic disaggregation in the actual release before using any district, ward or settlement figure. Do not infer Torro Bah counts from national totals. |
| GBoS Statistical Downloads | Census, DHS, MICS, labour force, integrated household surveys, food security, SDG surveys, disability, environment, statistical abstracts and sector reports | Many public reports; individual microdata access varies | The central official source directory. Record the publication year and whether a file is a report, table, questionnaire, or microdata file. |
| GBoS Microdata Catalog | Survey metadata, questionnaires, sampling, coverage and access conditions | Catalogue is public; some data files are licensed/request-only | Use metadata to assess whether a dataset covers a topic and whether its sample supports the intended analysis. A national sample survey usually cannot produce reliable village-level estimates. |
| 2019/20 Gambia Demographic and Health Survey (GDHS) | Household composition, water, sanitation, electricity, education, maternal/child health, nutrition and other health indicators | Public reports; microdata requires registration and project access approval | Excellent national/rural/urban context and questionnaire-design reference. It is a sample survey, not a census of Torro Bah. Cite the survey year and denominator. |
| Gambia Multiple Indicator Cluster Survey (MICS) | Child and maternal wellbeing, education, water, sanitation, protection and household conditions | GBoS lists reports and MICS6 microdata; check file-specific access terms | Use the actual survey round and metadata. Do not treat older MICS rounds as current village conditions. |
| GBoS Labour Force Survey / Labour Force Survey 2025 and 2026 listings | Employment, occupation, labour-force participation and related indicators | Public reports/catalogue; file-level access may vary | Useful for national labour context and designing employment questions. Do not assign national rates to individual households or villages. |
| GBoS Integrated Household Survey (IHS), including 2020 | Household expenditure, poverty, livelihoods and living conditions | Reports/catalogue; microdata terms vary | Useful for poverty and household-economy methodology. Check survey design, year, price basis and geographic representativeness. |
| United Nations SDG Country Profile — The Gambia | SDG indicators across poverty, water, sanitation, health, education, food security and other themes | Public dashboard | Useful for national trend context and mapping VDC priorities to SDGs. Indicators may use modelled or internationally harmonised estimates; preserve source and year. |
| WHO data — The Gambia country profile | Water, sanitation, hygiene, health services, immunisation and health indicators | Public dashboard/data downloads | Use for national health/WASH context and indicator definitions. Always display the reference year; do not interpret national estimates as local measurements. |
| UNFPA page for the 2024 Census preliminary report | Census background and preliminary findings | Public publication page | Useful supplementary access point for the GBoS preliminary report; GBoS remains the primary statistical producer. |

## Initial source links

1. GBoS 2024 Population and Housing Census: https://www.gbosdata.org/downloads/157-2024-population-and-housing-census
2. GBoS statistical downloads: https://www.gbosdata.org/downloads
3. GBoS integrated household survey and survey downloads: https://www.gbosdata.org/downloads/integrated-household-surv
4. GBoS Microdata Catalog: https://microdata.gbosdata.org/index.php/catalog
5. World Bank Microdata Library — 2019/20 GDHS record: https://microdata.worldbank.org/index.php/catalog/3980
6. GBoS 2019/20 GDHS reports and fact sheets: https://www.gbosdata.org/downloads/76-reports-fact-sheets
7. UN Statistics Division SDG Country Profile — The Gambia: https://unstats.un.org/sdgs/dataportal/countryprofiles/gmb
8. WHO country data — The Gambia: https://data.who.int/countries/270
9. UNFPA publication page — 2024 Census preliminary report: https://gambia.unfpa.org/en/publications/preliminary-report-2024-census-gambia

## How the app should use external statistics

1. Store each imported or manually cited external indicator as a **source record**, not as a local household/respondent record.
2. Capture publisher, indicator name/code, value, unit, geography, reference period, publication date, source URL, access date, methodology/metadata URL, licence/access terms, and any caveat.
3. Mark geography explicitly: national, rural/urban, region, district, local government area, ward, or village. Never silently downscale a broader statistic.
4. Mark evidence type: official census, sample survey, administrative statistic, modelled estimate, VDC-verified field result, or unverified community claim.
5. Keep historical observations; do not overwrite an old value when a newer release appears.
6. Show external context separately from Torro Bah's own verified baseline. Reports must identify which values were collected locally and which came from external sources.
7. Do not ingest respondent-level microdata into the VDC app unless the data owner permits it, the intended purpose is lawful, and privacy/licence conditions are satisfied.
8. For a national sample survey, inspect the sampling frame, strata, clusters, weights, sample size and geographic domains before calculating or displaying estimates. If the sample was not designed for Torro Bah, display it as context only.

## Immediate local baseline priorities

External sources cannot replace a current, village-level baseline. The first Torro Bah baseline should establish a complete household listing and clearly defined reference date, then collect only necessary information for the approved study purpose. At minimum, the system should record coverage and non-response so that percentages are not presented without a denominator.

Suggested initial local indicators include:
- households listed, contacted, completed, vacant and not reached;
- usual residents by age band and sex, with unknown/not stated retained;
- school attendance/enrolment by age band, without publishing identifiable child records;
- main drinking-water source, collection time, seasonal reliability and reported service interruptions;
- sanitation facility categories using a documented definition;
- main livelihood categories and seasonal livelihood changes;
- access to electricity, roads, transport and essential services;
- priority needs ranked by respondents, with the method and response count shown.

These are proposed measurement areas, not established findings about Torro Bah. Questionnaire wording, consent, eligibility, field definitions, and VDC approval must be completed before collection.

## Statistical reporting rules

- Every percentage must show numerator, denominator, missing/unknown count, reference period and geography.
- Distinguish household-level percentages from person-level percentages.
- Do not mix households and individuals in one denominator.
- For multiple-response questions, state that totals may exceed 100%.
- For small populations, use suppression and complementary suppression where a hidden value could be reconstructed.
- Publish only approved, verified and disclosure-reviewed aggregates.
- Include uncertainty or sampling limitations for sample-survey estimates; do not report false precision.
- Never fabricate a village value by applying a national percentage to an estimated village population.

## Review note

This register is a starting catalogue of free public sources, not a claim that every underlying microdata file is freely downloadable. Before integration, verify the current download, licence, geographic granularity and data dictionary on the publisher's site. The GBoS 2024 census preliminary report and GBoS downloads portal should be checked first for any detailed tables or updated releases suitable for Lower Baddib District or smaller geographies.

## Verification update — 5 December 2026

This update records a fresh check of the public GBoS catalogue and official government reporting. It does not mean that every listed dataset has been downloaded, independently audited or approved for local statistical use.

### Confirmed catalogue and release changes

| Source | Current verification | Safe use in this platform |
|---|---|---|
| 2024 Population and Housing Census | GBoS continues to list the **2024 GPHC Preliminary Report** on its official census download page. The preliminary report is the available census document confirmed in this check. | Cite it explicitly as preliminary. Do not silently relabel it as a final census release or assume every settlement-level table is available. |
| 2024 Census thematic reports | The Office of the Vice President reported that a retreat on 23–24 November 2026 was reviewing 14 thematic reports before submission to Cabinet for consideration and clearance. | Treat thematic findings as under review unless an individually identified report has subsequently been formally cleared and published. |
| 2025 Gambia Labour Force Survey | GBoS lists the GLFS 2025 findings report. The published report compares labour-market indicators with the 2022–23 round. | Add as a national labour-market source. Record the survey year, population definition, indicator definition, sampling/methodology and any geographic domain before use. Do not assign national or rural estimates to Torro Bah. |
| 2026 Gambia Labour Force Survey | The GBoS catalogue now lists GLFS 2026 and GLFS 2026 (Q1). The catalogue listing alone does not establish that a final findings report or microdata file is publicly downloadable. | Register as a source series with access/status **catalogued — release and file access to be checked** until a specific report or dataset is opened and assessed. |
| 2025 SDGs Monitoring Survey | GBoS lists a 2025 SDGs Monitoring Survey category. The existence of the category is not proof that every report, table or microdata file is available without restriction. | Register the survey and verify the actual report, questionnaire, metadata, geography and access terms before citing a statistic. |
| 2024 Gambia Statistical Abstract | GBoS lists the 2024 Statistical Abstract among latest downloads. | Use as a compilation/reference source; for any key figure, trace it back to the originating table, agency, definition and reference period where possible. |

### Official source links checked

- GBoS 2024 Population and Housing Census: https://www.gbosdata.org/downloads/157-2024-population-and-housing-census
- GBoS downloads catalogue: https://www.gbosdata.org/downloads
- GBoS GLFS 2025 findings report: https://www.gbosdata.org/downloads-file/621-the-2025-gambia-labour-force-survey-findings-r
- Office of the Vice President — 2024 Census thematic-report review retreat, 23–24 November 2026: https://ovp.gov.gm/vp-jallow-opens-retreat-on-2024-census-reports-calls-for-data-driven-planning/

### Data governance decision

The source register must distinguish these statuses rather than using one generic “available” label:

1. **Catalogue listed** — a publisher page or series exists.
2. **Report publicly accessible** — a specific report can be opened without payment or registration.
3. **Dataset/microdata accessible** — the actual data file and its terms have been checked.
4. **Methodology reviewed** — definitions, population, sample design, weights and geography have been assessed.
5. **Approved for a stated use** — a VDC-authorised reviewer has accepted the evidence for that specific planning/reporting purpose.

A source may be publicly viewable while its microdata remains registration-only, licensed or unavailable. A report may be authoritative but unsuitable for settlement-level estimates. The application should store the access status and evidence-review status separately.

**No Torro Bah population, household, employment, poverty, health or service-access figure is established by this source-register update.** Village-specific claims still require a verified local source or an approved, properly designed VDC baseline.

## Detailed document and methodology verification — 5 December 2026

### 2024 Population and Housing Census preliminary report

- Publisher: Gambia Bureau of Statistics.
- Document identity: *The Gambia 2024 Population and Housing Census — Preliminary Report*, dated August 2024.
- Method: the foreword states that the first digital census was conducted in May/June 2024 and references CAPI and ICT systems.
- Confirmed content in this preliminary report includes national and Local Government Area (LGA) tables for population, households, density, broad age categories, compounds, buildings/structures and other characteristics.
- The report's own table of contents identifies its tabular results as LGA-level. It is therefore not sufficient by itself to establish Torro Bah settlement-level population or household totals.
- The foreword refers to thematic reports, including a directory of settlements. Each thematic report must be separately located, checked for publication status, geographic codes and definitions before its data are used.
- **Evidence status:** publicly accessible preliminary report; methodology/context source; use LGA tables only at the geography actually shown. Do not call it a final report.

Official document: https://www.gbosdata.org/downloads-file/544-2024-gphc-preliminary-report

### 2025 Gambia Labour Force Survey (GLFS)

- Publisher: Gambia Bureau of Statistics.
- Important document-status finding: although the catalogue/download path describes it as a findings report, the PDF cover itself is labelled **Draft Analytical Report**. The platform must retain this qualification and must not silently treat it as a final approved statistical publication.
- Fieldwork: February–April 2025.
- Sample reported in the PDF: 359 enumeration areas, 7,063 selected households and 31,757 completed individual interviews. The response table reports 6,800 completed household interviews (96.3%) and 31,757 completed individual interviews out of 34,486 eligible individuals aged 15+ (92.1%).
- Design: two-stage stratified sample. Enumeration areas were selected from the 2024 census frame using probability proportional to size; households were then systematically selected within sampled areas.
- Intended estimation domains described in the report include national, urban/rural and the eight LGAs. The report includes LGA comparisons, but this does not establish village-level representativeness.
- **Evidence status:** publicly accessible PDF whose cover says draft; methodology can inform instrument design and provisional contextual analysis, but do not use its figures as final official estimates until GBoS confirms final publication/approval.

Official PDF: https://www.gbosdata.org/downloads-file/621-the-2025-gambia-labour-force-survey-findings-r

### 2025 SDGs Monitoring Survey

The official GBoS category page exposes three distinct files: a 2025 SDG 16 Survey Series methodology document, a 2025 SDGs Monitoring Survey report, and the survey questionnaire. A separate 2025 Voluntary National Review is also listed. This confirms that documents are publicly linked; it does not by itself verify the report's sampling design, every indicator definition, microdata access or village-level domains.

- **Evidence status:** report, methodology and questionnaire links publicly listed; each file requires its own review before a statistic is approved.
- Official category page: https://www.gbosdata.org/downloads/154-the-2025-sdgs-monitoring-survey

### 2024 Gambia Statistical Abstract

The GBoS downloads catalogue lists a 2024 Statistical Abstract (2.53 MB at the time checked). It is a compilation source, not a substitute for the original source of each indicator. Before use, capture the table number, originating agency, definition, period, unit, geography and any footnote. The actual abstract was not fully reviewed in this verification pass.

- **Evidence status:** catalogue-listed/public download link; content-level review pending.
- Official catalogue: https://www.gbosdata.org/downloads/the-gambia-statistical-yearbooks-abstracts/

### Corrections to interpretation

1. A PDF's filename or download-page label is not enough to determine its approval status. The document cover and publisher confirmation take precedence.
2. The GLFS 2025 PDF currently linked from the GBoS catalogue is explicitly marked Draft Analytical Report. This is a material qualification and must be visible in the app.
3. The 2024 Census preliminary report contains LGA-level tables; do not treat it as settlement-level evidence. Locate and review the relevant thematic settlement directory separately.
4. Public report access does not imply unrestricted microdata access or permission to republish complete tables.
5. The 2025 SDG survey category page confirms document links, not the validity of any individual statistic for Torro Bah.



### 2025 SDGs Monitoring Survey — report and methodology review

The linked report and methodology were opened separately during this review.

- Publisher: Gambia Bureau of Statistics, with UNDP support acknowledged in the report.
- Fieldwork: 13 April to 7 May 2025.
- Survey purpose: monitor selected SDG indicators, with a strong focus on SDG 16, and support national development-plan and SDG monitoring.
- The report covers violence and harassment, perceptions of safety, bribery/corruption, discrimination, satisfaction with public services, inclusive and responsive decision-making, access to dispute resolution, land ownership/gender equity in agriculture, education/training participation, and access to infrastructure, basic services and clean energy.
- The methodology describes a two-stage stratified cluster design. The sampling frame uses the 2024 census enumeration areas; urban/rural strata are defined within the eight LGAs. The report describes estimates for national, urban/rural and LGA domains.
- The methodology reports 302 sampled enumeration areas and 6,040 sampled households. The report records 5,676 completed household interviews and 5,383 completed interviews with selected individuals aged 15+.
- One individual aged 15 or older was randomly selected from each completed household for the individual interview.
- The methodology states that sampling weights were applied because selection probabilities were unequal. Any use of survey estimates must preserve the weighting and denominator definitions in the source.
- The report contains sensitive topics, including violence, sexual violence, harassment and discrimination. These should not be copied into a VDC questionnaire or app module without a separate necessity, safeguarding, consent, referral and access-control review.
- **Geographic limitation:** the published survey design supports national, urban/rural and eight-LGA estimation domains. It does not establish statistically representative results for Torro Bah or any individual settlement. Use its results as broader context only.
- **Evidence status:** official report and methodology publicly accessible; questionnaire link listed by GBoS. This review assessed report/methodology scope and sample design, not microdata availability or licence terms.

Official links:
- GBoS 2025 SDGs Monitoring Survey document page: https://www.gbosdata.org/downloads/154-the-2025-sdgs-monitoring-survey
- 2025 SDGs Monitoring Survey report: https://www.gbosdata.org/downloads-file/587-2025-sdgs-monitoring-survey-report-the-gambia
- 2025 SDG 16 Survey Series methodology: https://www.gbosdata.org/downloads-file/588-2025-sdg-16-survey-series-survey-methodology-t

### Android synthetic Keystore CI verification update — 5 December 2026

The Android workflow run 47466139985 has completed. The APK build and artifact-upload steps succeeded, and the instrumentation test sources compiled. The connectedDebugAndroidTest step failed because the emulator/test executor did not return test results; the log includes an emulator console startup failure, an ADB settings-service error, and a cancelled gRPC test-results connection. No individual AES-GCM test assertion result was returned.

- **Build APK:** passed.
- **Upload debug/test APK artifact:** passed.
- **Instrumentation compilation:** passed.
- **Emulator instrumentation execution:** failed/inconclusive due to test-executor/emulator infrastructure.
- **Cryptographic test assertions:** no pass is claimed.
- **Production security readiness:** not established; production remains blocked.

Workflow run: https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/47466139985

This failure must not be described as a successful security test or as proof of a cryptographic defect. The next engineering step is to stabilise emulator execution and obtain a complete test report, while retaining the separate physical-device test and independent-review gates.


### 2024 Gambia Statistical Abstract — content-level review

The 82-page PDF linked by GBoS was opened and its contents and table headings reviewed.

- Publisher: Gambia Bureau of Statistics.
- Coverage includes population/demography, poverty, macroeconomic and financial statistics, labour, trade, transport/tourism, education, health and nutrition.
- Population tables include sex and age distributions, household composition and mean household size by LGA. The population tables cite the 2024 Population and Housing Census.
- Poverty tables are explicitly labelled 2020 and cite the 2020 Integrated Household Survey. They must not be presented as 2024 poverty estimates.
- Labour tables include GLFS 2022–2023 indicators and LGA/residence/sex breakdowns; the source round must remain visible.
- Education tables are mainly national-level series and 2024 national tables; they do not automatically support village-level estimates.
- Health tables include 2024 service-delivery points and primary-health-care village counts by health region, alongside other facility/service statistics. The observation unit and geographic coverage must be checked table by table.
- The abstract is a compilation across multiple source years and agencies. Its cover year does not make every indicator a 2024 observation.
- **Geographic limitation:** most relevant population and poverty breakdowns shown in the contents are national/LGA-level. The abstract does not establish Torro Bah household, population, poverty or service-access values.
- **Evidence status:** PDF publicly accessible and content/table structure reviewed; individual figures should be imported only after checking the exact table, footnotes, source year, unit and geography.

Official PDF: https://www.gbosdata.org/downloads-file/636-the-2024-gambia-statistical-abstract

### Implications for the VDC indicator catalogue

1. The app's external-indicator register should support one publication containing indicators from different reference years; publication year and observation/reference year must be separate fields.
2. Store source agency and original survey/census name for each table, not only “GBoS Statistical Abstract”.
3. Add an indicator-level geography field and prevent a national/LGA observation from being attached to a village profile as a measured local value.
4. Poverty and labour indicators need explicit source vintage and definitions; the 2020 poverty tables and 2022–2023 labour tables are historical context, not current village measurements.
5. Health facility counts and PHC village coverage should be modelled with their correct facility/administrative observation units, not as household-level prevalence.


### 2024 Census settlement directory — publication-status check, 5 December 2026

The GBoS preliminary report's foreword explicitly lists a **Directory of Settlements** among the thematic reports produced from the 2024 Population and Housing Census. This is a strong lead for the national/regional directory module, but it is not itself the settlement directory or a settlement-level data table.

The Office of the Vice President reported that a retreat on 23–24 November 2026 reviewed 14 census thematic reports, with the stated next step being submission to Cabinet for consideration and clearance. The official notice does not announce that the settlement directory has already been cleared or publicly released.

- **Confirmed:** a 2024 Census Directory of Settlements is identified as a thematic-report topic by GBoS.
- **Confirmed:** the thematic reports were undergoing government review in November 2026.
- **Not confirmed:** public release of the actual Directory of Settlements, its final approval status, settlement identifiers, geographic coordinates, settlement-level population tables, or its reuse/licensing terms.
- **Safe action:** retain the settlement directory as a high-priority source to obtain from GBoS; do not create settlement population values or treat the preliminary report as the directory.
- **Next verification request:** locate a direct GBoS download or obtain written confirmation from GBoS of publication status, available geographic fields, reference date, settlement naming/ID conventions, boundary/coordinate coverage, revision process and reuse conditions.

Official references:
- GBoS 2024 Census preliminary report and foreword: https://www.gbosdata.org/downloads-file/544-2024-gphc-preliminary-report
- GBoS 2024 Census download category: https://www.gbosdata.org/downloads/157-2024-population-and-housing-census
- Office of the Vice President, 2024 Census thematic-report review retreat (23–24 November 2026): https://ovp.gov.gm/vp-jallow-opens-retreat-on-2024-census-reports-calls-for-data-driven-planning/

### National and Regional Community Directory — source integration rule

When the official settlement directory becomes available and its use is permitted, ingest it as a versioned **geographic settlement reference dataset**, not as a register of VDCs or proof that a VDC is active.

Keep these records and statuses separate:
1. Geographic settlement record — sourced from the census or another documented geographic authority.
2. Community organisation/VDC record — recognition or registration evidence, issuing authority and verification date.
3. Operational status — active/functioning status supported by dated criteria and evidence.
4. Software participation — whether the organisation has enrolled in this platform.

A settlement can exist without a registered VDC; a VDC can serve more than one settlement; and more than one community organisation may be associated with a settlement. The data model must not impose a one-settlement/one-VDC assumption. Preserve source identifiers and original names, support aliases and spelling corrections, and record every change with provenance.
