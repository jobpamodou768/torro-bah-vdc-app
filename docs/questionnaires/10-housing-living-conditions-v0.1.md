# HOU-LIV-10 — Housing and Living Conditions Questionnaire

**Version:** Draft v0.1  
**Status:** Content draft only — not approved for fieldwork, not implemented as an app form, and not authorised for real-data collection.  
**Collection unit:** Household-level summary supplied voluntarily by an eligible adult respondent.  
**Sensitivity:** Moderate to high. Housing, tenure and living-condition information can reveal financial hardship, property disputes, household vulnerability or security risks. Collect only broad planning information.

## 1. Purpose and scope

This instrument helps the VDC understand broad housing conditions and household living arrangements relevant to community planning, safe settlement development, service access and potential housing-improvement priorities.

It may describe:
- broad dwelling type and construction materials;
- general condition and maintenance needs;
- household occupancy and sleeping-space adequacy, using carefully defined household counts;
- respondent-described tenure or occupancy arrangement;
- basic household facilities and energy/cooking arrangements, without duplicating specialist water and sanitation inventories;
- broad exposure to housing-related environmental risks;
- household-reported improvement priorities.

It is **not** a land, cadastral, valuation, building-code, engineering, tenancy-rights, title verification, poverty-scoring, mortgage, insurance or compensation assessment. Survey answers must never be treated as proof of ownership, lawful possession, boundary, title, rent debt, entitlement or eligibility for assistance.

**Default principle:** use broad categories and anonymous household summaries. Do not collect names of owners, landlords, tenants, neighbours or household members; exact dwelling coordinates; title or identity documents; or detailed financial records.

### Boundaries with other instruments

- **HH-FAM-02:** household composition and family arrangements; HOU-LIV-10 may use a household size total only where necessary and consistent with an approved definition, not a named roster.
- **POP-DEM-01:** population and age-band counts; do not repeat demographic profiling.
- **WAT-SAN-11:** detailed water, toilet, drainage and sanitation services; HOU-LIV-10 records only broad household facility presence/use if approved and refers service-level analysis to WAT-SAN-11.
- **INF-FAC-12:** public/community infrastructure; HOU-LIV-10 concerns household dwellings, not public facility asset registers.
- **AGR-LIV-07:** agricultural land access and production; no farm-plot title or boundary records.
- **DIS-INC-09:** inclusion and accessibility barriers; do not infer disability or identify residents requiring adaptations.
- **HLT-WEL-08:** health and welfare access; no medical, diagnosis or welfare case details.
- **NEE-PRI-18:** overall community priorities; this instrument records housing-related priorities only.
- **PRJ-IMP-20:** project impact; do not attribute changes to a project without a suitable evaluation design.

## 2. Respondent eligibility, consent and household selection

1. Respondent must be an adult (18 years or older) who lives in the household or is otherwise authorised by the household to provide a broad household-level summary.
2. Do not interview minors directly or accept a child's responses as a substitute.
3. Do not interview a neighbour, landlord, local leader or other third party about a household without a separately approved method and legitimate basis.
4. Where more than one adult could respond, use a consistent, approved selection method; do not select someone based on assumed ownership or household authority.
5. Explain purpose, topics, voluntary participation, data use, access, reporting, retention and withdrawal before consent.
6. A respondent may decline any question or stop at any time without losing access to services, community participation or assistance.
7. Do not enter a dwelling or inspect private rooms without explicit permission. The questionnaire is not an inspection warrant.
8. Do not photograph, video, audio-record or GPS-map a dwelling.
9. Do not ask the respondent to produce a deed, lease, rent receipt, identity card, utility bill, mortgage document or other proof.
10. If a housing dispute, eviction threat, safety concern or urgent need is disclosed, do not investigate or record identifying details; follow only an approved referral or safeguarding procedure.

## 3. Definitions and collection rules

Before fieldwork, the VDC must approve:
- the meaning of a household for this instrument, aligned with HH-FAM-02;
- reference period for current occupancy and condition;
- locally understandable dwelling and construction categories;
- the definition of a room used for sleeping, excluding kitchens, bathrooms, corridors and storage areas;
- treatment of shared compounds, multiple households in one structure, and one household using multiple structures;
- whether household facilities questions are included or left to WAT-SAN-11.

Use **respondent-described occupancy arrangement** rather than legal tenure classification. A respondent's description is not a legal finding.

Keep response states distinct:
- known answer;
- unknown / respondent does not know;
- not applicable;
- prefer not to answer;
- not observed / not assessed;
- missing due to collection error.

Do not convert missing, refused or unknown responses into “no”, “none” or zero.

## 4. Questionnaire

### HOU-01 — Adult eligibility and consent

- **Question/check:** Are you 18 years or older, and have you received the approved explanation and voluntarily agreed to participate?
- **Response:** `adult_and_consented` / `not_eligible` / `declined`.
- **Required:** Yes; this is a gate, not an analytical indicator.
- **Validation:** If not eligible or declined, end the interview without substantive answers. Retain only a minimum non-identifying disposition if separately approved.
- **Enumerator note:** Do not infer consent or eligibility.

### HOU-02 — Household and dwelling relationship

- **Question:** Does this household usually live in this dwelling or living space?
- **Response:** `usual_residence` / `shared_or_part_time_use` / `temporary_stay` / `other_approved_arrangement` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Do not record the address or identity of another household sharing the structure.
- **Enumerator note:** If multiple households share one structure, follow the approved household definition; do not merge them automatically.

### HOU-03 — Main dwelling type

- **Question:** Which broad description best fits the main dwelling used by this household?
- **Response:** Locally reviewed categories, potentially including detached house, semi-detached/attached dwelling, room(s) in a shared compound or structure, apartment/flat, temporary or movable shelter, other approved type, not sure, prefer not to answer.
- **Required:** Optional.
- **Validation:** Category list must be reviewed locally and versioned before use. Do not infer quality, legal status or wealth from dwelling type.
- **Enumerator note:** Ask the respondent; do not inspect or photograph the dwelling.

### HOU-04 — Main construction materials

- **Question:** What are the main materials used for the outer walls of the dwelling?
- **Response:** Locally approved broad categories, such as cement/concrete or block, fired brick, earth/mud-based material, timber, metal sheet, mixed materials, other approved material, not sure, prefer not to answer.
- **Follow-up:** What is the main roof material? Use a separately approved list such as metal sheet, concrete, tile, thatch/plant material, mixed, other, not sure, prefer not to answer.
- **Required:** Optional.
- **Validation:** Wall and roof answers are separate. Do not infer structural safety or durability from materials alone.
- **Enumerator note:** No technical assessment or destructive inspection.

### HOU-05 — General dwelling condition

- **Question:** How would you describe the general condition of the dwelling, based on what the household knows?
- **Response:** `good_no_major_issue_reported` / `minor_maintenance_needed` / `major_repair_needed` / `unsafe_or_unusable_area_reported` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** This is respondent perception, not an engineering or safety certification.
- **Enumerator note:** If immediate danger is apparent or reported, do not conduct an inspection; follow the approved emergency/safeguarding procedure.

### HOU-06 — Main occupancy arrangement

- **Question:** Which description best reflects how this household occupies the dwelling?
- **Response:** `owner_occupied_self_described` / `rented` / `family_or_relative_provided` / `provided_by_employer_or_institution` / `shared_or_joint_arrangement` / `caretaker_or_other_permission` / `other_respondent_description` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Never label a response “verified owner”, “legal tenant”, “illegal occupant” or equivalent. No title, lease or identity evidence is collected.
- **Enumerator note:** Ask only for the broad arrangement. Do not ask who owns the property or who granted permission.

### HOU-07 — Occupancy stability (optional)

- **Question:** Does the household expect to remain in this dwelling for the next 12 months?
- **Response:** `expects_to_remain` / `expects_to_move` / `uncertain` / `prefer_not_to_answer`.
- **Follow-up:** If the respondent volunteers a reason, select only a broad non-identifying category if approved: household choice, work/education, housing cost, dwelling condition, family arrangement, land or occupancy uncertainty, other, prefer not to answer.
- **Required:** Optional and may be omitted if it creates risk.
- **Validation:** No names, dispute narratives, eviction notices, landlord details or exact move dates.
- **Enumerator note:** Do not interpret this as proof of insecure tenure or a prediction of displacement.

### HOU-08 — Household occupancy and sleeping-space summary

- **Question:** How many people usually live and sleep in this household's dwelling arrangement?
- **Response:** Non-negative whole number, or unknown / prefer not to answer.
- **Follow-up:** How many rooms are usually used for sleeping by this household?
- **Required:** Optional; only if the VDC has approved a consistent household definition and the respondent can answer safely.
- **Validation:** Counts must be whole numbers and non-negative. Do not collect names, ages, sex, relationship, room-by-room occupancy or a roster. Shared sleeping spaces must be treated consistently.
- **Enumerator note:** Do not label a household “overcrowded” from a raw count without an approved, locally appropriate definition and analysis method.

### HOU-09 — Household facilities (limited summary)

- **Question:** Which of the following facilities does the household report having access to at its dwelling or compound?
- **Response:** Approved high-level categories only, potentially cooking area, electricity connection or other household energy source, solid-waste storage/collection arrangement, toilet facility, bathing/washing area; each as `available` / `not_available` / `shared` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Detailed water source, water reliability, sanitation type, drainage and hygiene questions belong to WAT-SAN-11. Avoid duplicating those records.
- **Enumerator note:** “Access” does not establish ownership, safety, compliance or continuous availability.

### HOU-10 — Main household energy and cooking arrangement

- **Question:** What is the household's main cooking energy source?
- **Response:** Locally approved options such as electricity, gas, charcoal, firewood, other biomass, mixed sources, other, not sure, prefer not to answer.
- **Follow-up:** What is the main lighting source? Approved options such as grid electricity, solar, battery/torch, generator, other, not sure, prefer not to answer.
- **Required:** Optional.
- **Validation:** Do not ask for supplier account numbers, exact bills, fuel expenditure or storage locations.
- **Enumerator note:** Multiple or seasonal sources may be recorded only if the form clearly identifies the primary versus additional source.

### HOU-11 — Housing-related environmental exposure

- **Question:** Which broad conditions does the respondent believe may affect the dwelling or its immediate living environment?
- **Response:** Select all that apply from locally reviewed options: heavy rain or surface-water exposure, coastal/river/erosion exposure where locally relevant, strong wind or storm exposure, excessive heat, smoke/poor ventilation, nearby waste or drainage issue, pests, other approved condition, none reported, not sure, prefer not to answer.
- **Required:** Optional.
- **Validation:** This is respondent-reported exposure, not a hazard map or professional risk assessment. “None reported” cannot be combined with a reported condition.
- **Enumerator note:** Do not collect exact coordinates, photographs, structural details that could create a security risk, or speculative hazard classifications.

### HOU-12 — Maintenance and improvement needs

- **Question:** What broad housing improvements would the household consider most important?
- **Response:** Select up to three: roof repair, wall or floor repair, ventilation, lighting/electrical improvement, safer access or entrance, additional sleeping space, cooking-area improvement, household facility improvement, drainage/environmental improvement, other approved priority, not sure, prefer not to answer.
- **Required:** Optional.
- **Validation:** This is a priority statement, not a funding application, engineering scope or promise of assistance.
- **Enumerator note:** Do not record detailed cost estimates or contractor quotations in this instrument.

### HOU-13 — Enumerator quality and privacy check

- **Question/check:** Was consent obtained, were only approved household-level categories collected, and were private areas, documents, photographs and identifying details avoided?
- **Response:** `confirmed` / `consent_or_privacy_issue` / `respondent_withdrew` / `unable_to_confirm`.
- **Required:** Yes for enumerator-administered interviews.
- **Validation:** Any consent or privacy issue must be handled under the approved incident process; do not continue collecting substantive answers after withdrawal.
- **Enumerator note:** Never add identifying narrative to explain a refusal or incident.

## 5. Explicitly prohibited data

This instrument does not collect:
- names, phone numbers, national identity numbers, exact home addresses, GPS coordinates or parcel/plot identifiers;
- names or contact details of owners, landlords, tenants, neighbours, agents or household members;
- title deeds, leases, rent receipts, mortgage papers, utility account numbers, tax records or identity documents;
- legal ownership, title validity, boundary, inheritance, dispute, eviction or occupancy-rights determinations;
- exact rent, mortgage balance, household income, debt, asset valuation or payment arrears;
- photographs, audio/video, floor plans, security layouts, access codes or detailed room-by-room inventories;
- diagnosis, disability status, medical history, welfare eligibility or identifiable vulnerability narratives;
- political affiliation, religion, ethnicity, union membership, migration/legal status or criminal history.

Do not publish a dwelling-level map, named housing condition list, household ranking, “poor housing” register or list of households considered eligible for assistance. Any future proposal to collect a prohibited category requires separate necessity, legal/ethical, privacy, consultation, consent, security and formal approval.

## 6. Derived statistics and interpretation rules

Potential indicators, subject to approval and data quality:
- distribution of broad dwelling types and wall/roof material categories;
- share of respondents describing the dwelling as needing minor maintenance or major repair;
- distribution of respondent-described occupancy arrangements;
- household-reported access to selected facilities;
- distribution of main cooking and lighting sources;
- share of respondents reporting selected environmental conditions;
- distribution of household-stated improvement priorities;
- where HOU-08 is approved, carefully qualified people-per-sleeping-room summaries.

Every statistic must state:
1. numerator, denominator and respondent universe;
2. geography, reference period and questionnaire/category version;
3. sampling method, collection mode and response rate where known;
4. whether the value is respondent-reported, observed under an approved protocol or verified by another authorised source;
5. treatment of unknown, not applicable, refusal and missing responses;
6. whether multiple selections are allowed (percentages may exceed 100%);
7. limitations and possible selection/non-response bias.

Do not infer legal ownership from occupancy responses, structural safety from material categories, wealth from dwelling type, or poverty from repair needs. Do not create a housing quality index, overcrowding classification or vulnerability score without a documented, validated and formally approved methodology. Do not compare groups unless definitions, denominators, collection methods and reference periods are comparable.

Apply minimum-cell and complementary suppression, assess indirect identification risk in small settlements, and protect against repeated-query/subgroup differencing. Never publish household-level rows or small-group breakdowns that could identify a household.

## 7. Privacy, safeguarding and retention

- Collect only broad household-level data necessary for an approved VDC planning purpose.
- Prefer respondent-reported categories over inspection or document collection.
- No linkage to membership IDs, named household rosters, land records, financial accounts or individual health/disability data.
- Enumerators see only assigned work; reviewers see only what is necessary; public users see only disclosure-reviewed aggregates.
- Do not enter private rooms or inspect structures without explicit permission.
- Do not photograph, record, map or describe security-sensitive dwelling features.
- Define retention, correction, withdrawal, incident response and deletion before collection.
- Paper forms must be securely stored, transported and destroyed under an approved records procedure.
- Do not put raw answers in plaintext localStorage, device logs, analytics, screenshots, unprotected exports or general-purpose chat channels.
- Accidental capture of prohibited identifying or legal information must trigger the approved incident and secure deletion/correction process; do not copy it into notes or reports.
- Survey participation must not be used to determine eligibility for housing, land, welfare, compensation, loans or development assistance.

## 8. Printable, digital and offline parity requirements

Printable and digital versions must use identical question IDs, wording, response options, category versions, required/optional status, consent and skip logic. Every page must show instrument version and approval status.

Digital requirements:
- adult consent gate before substantive questions;
- no fields for names, exact address, GPS, legal documents, landlord/owner identity or financial amounts;
- consistent validation for counts, mutually exclusive choices and selection limits;
- unknown, not applicable, refusal and missing remain distinct;
- optional questions may be skipped without blocking submission;
- no automatic linkage to membership or land/property records;
- role access, audit, correction and deletion behaviour tested;
- exports suppress small cells and prevent row-level disclosure.

**Offline collection remains disabled** until encrypted storage, device enrolment, secure key handling, sync integrity, conflict handling, device revocation, backup, deletion and recovery are implemented and independently tested. No plaintext localStorage fallback is acceptable.

## 9. Decisions required before approval or fieldwork

The VDC must decide and document:
1. Whether household housing data is necessary for a defined VDC planning purpose.
2. The approved household and dwelling definitions, including shared compounds and multi-household structures.
3. Which locally appropriate dwelling/material/condition categories to use and who maintains their versions.
4. Whether occupancy stability and household sleeping-space counts are necessary and safe.
5. Which household facility questions remain here and which are reserved for WAT-SAN-11.
6. Whether any observation is permitted, and the exact consent and enumerator protocol.
7. Applicable legal, privacy and ethical requirements and qualified reviewers.
8. Data controller, custodian, role access, retention, correction, withdrawal and incident response.
9. Disclosure thresholds, small-cell protection and repeated-query controls.
10. Printable/digital design and accessibility review; offline remains disabled unless separately approved and independently tested.
11. How a controlled pilot can be conducted using synthetic or separately authorised non-sensitive test data.
12. Formal VDC approval of the exact instrument version and effective date.

## 10. Approval and release checklist

- [ ] Specific housing-planning purpose and necessity assessment documented.
- [ ] Household/dwelling definitions and shared-compound rules approved.
- [ ] Local response categories reviewed and versioned.
- [ ] Adult eligibility, consent, refusal and withdrawal procedures approved.
- [ ] No names, exact addresses, GPS, title documents, legal claims or financial details enabled.
- [ ] No ownership, tenancy-rights, safety, valuation or assistance-eligibility determination implied.
- [ ] Boundaries with population, household, water/sanitation and infrastructure instruments confirmed.
- [ ] Data controller, custodian, role access, retention and incident response approved.
- [ ] Disclosure and repeated-query protections independently reviewed.
- [ ] Printable/digital parity, validation, access controls and audit tested.
- [ ] Offline safeguards independently tested and separately authorised before any offline use.
- [ ] Controlled pilot completed using synthetic or separately authorised non-sensitive test data.
- [ ] Formal VDC approval recorded with version and effective date.

**Current decision:** Draft v0.1, locked. No approval, field test, app implementation certification or real-data collection is claimed.
