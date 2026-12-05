# WAT-SAN-11 — Water and Sanitation Questionnaire

**Version:** Draft v0.1  
**Status:** Content draft only — not approved for fieldwork, not implemented as an app form, and not authorised for real-data collection.  
**Collection units:** Household-level water and sanitation summary, plus separately identified community water-point/service observations where the VDC has authority and an approved protocol.  
**Sensitivity:** Moderate to high. Water access patterns, household facilities and service failures can expose household circumstances or create conflict. Collect broad, non-identifying information and separate household reports from facility records.

## 1. Purpose and scope

This instrument is intended to help the VDC understand household water access, source types, reliability, collection burden, affordability barriers, sanitation and hygiene facilities, drainage and community water-service priorities.

It may support:
- understanding which broad water-source types households report using;
- recording seasonal availability and service interruptions;
- identifying broad access, distance, queueing, transport and affordability barriers;
- understanding household-reported sanitation and handwashing facility access;
- identifying community-level water-point and sanitation maintenance priorities;
- supporting evidence-based planning for boreholes, pumps, storage, distribution, sanitation and hygiene improvements.

It is **not** a water-quality laboratory test, engineering inspection, hydrogeological assessment, public-health survey, disease surveillance system, water-rights adjudication, billing audit or guarantee of safe drinking water.

**Important distinction:** a respondent saying that water looks, tastes or smells acceptable does not establish that it is safe. Only appropriately collected and analysed samples using a recognised method can support water-quality claims.

### Boundaries with other instruments

- **HOU-LIV-10:** housing questionnaire may record broad household facility presence only; this instrument owns detailed household water, sanitation, handwashing and drainage questions.
- **INF-FAC-12:** public infrastructure inventory; this instrument records water/sanitation service functionality and user access, not a complete asset register or engineering inspection.
- **HLT-WEL-08:** health-service access; do not collect illness, symptoms, diagnoses, disease histories or health outcomes here.
- **AGR-LIV-07:** agricultural water and irrigation; this instrument focuses on household/domestic and community drinking-water service, not farm production or irrigation demand.
- **DIS-INC-09:** inclusion; do not identify individuals with disabilities. Record only general accessibility barriers in service design.
- **NEE-PRI-18:** overall priorities; this instrument records water and sanitation priorities only.
- **PRJ-IMP-20:** project impact; do not claim a water project caused an outcome without a suitable evaluation design and baseline/comparison method.

## 2. Respondent eligibility, consent and collection modes

1. Household respondent must be an adult (18 years or older) who usually lives in the household or is otherwise authorised by the household to provide a broad household-level summary.
2. Do not interview minors directly or accept a child's response as a substitute.
3. Community water-point observations may be completed only by an authorised adult enumerator using an approved observation checklist and without entering restricted premises.
4. Do not interview a water-point caretaker, committee member or service provider about confidential employment, payment or disciplinary matters under this instrument.
5. Explain purpose, topics, voluntary participation, intended use, access, reporting, retention and withdrawal before consent.
6. Respondents may decline any question or stop at any time without losing access to water, sanitation facilities, VDC services or assistance.
7. Do not demand a bill, payment receipt, water sample, identity document or proof of residence.
8. Do not collect names, phone numbers, exact household addresses, GPS coordinates or identifiable household rosters.
9. For a named public water point, use only an approved public asset identifier. Do not publish a household's precise collection route or schedule.
10. If a respondent reports an immediate water-service emergency or contamination concern, record no speculative health details; follow the VDC's approved escalation and competent-authority notification procedure.

## 3. Definitions and collection rules

The VDC must approve locally understandable definitions before fieldwork:
- **main drinking-water source:** source the household reports relying on most often for drinking during the reference period;
- **main other-domestic source:** source mainly used for washing, cleaning and other domestic purposes, if collected separately;
- **improved/unimproved source:** do not use these classifications unless an adopted, recognised definition and exact source-category mapping are documented;
- **available:** water can be obtained at the time or within the stated reference period; this does not imply potability;
- **functional water point:** a service point observed to provide water during the approved inspection, not a certification of sustainable yield or water safety;
- **service interruption:** a period when the usual service was unavailable or materially reduced;
- **sanitation facility:** the household-reported facility type and access arrangement, not an inspection or certification.

Set a clear reference period for source use and reliability (for example, the last 30 days and a separately defined dry-season reference). Do not combine different periods in one indicator.

Keep response states distinct:
- known answer;
- unknown / respondent does not know;
- not applicable;
- prefer not to answer;
- not observed / not assessed;
- missing due to collection error.

A source being reported as “available” must not be interpreted as safe, sufficient, affordable or continuously reliable.

## 4. Questionnaire

### WAT-01 — Adult eligibility and consent

- **Question/check:** Are you 18 years or older, and have you received the approved explanation and voluntarily agreed to participate?
- **Response:** `adult_and_consented` / `not_eligible` / `declined`.
- **Required:** Yes; this is a gate, not an analytical indicator.
- **Validation:** If not eligible or declined, end the interview without substantive answers. Retain only a minimum non-identifying disposition if separately approved.
- **Enumerator note:** Do not infer consent or eligibility.

### WAT-02 — Main drinking-water source

- **Question:** What is the household's main source of water for drinking during the approved reference period?
- **Response:** Locally reviewed categories, potentially: household piped connection, public standpipe/tap, borehole with hand pump, mechanised borehole/water kiosk, protected well, unprotected well, surface water, rainwater collection, delivered/vendor water, packaged/bottled water, other approved source, not sure, prefer not to answer.
- **Required:** Optional.
- **Validation:** One main source only. If multiple sources are used, record additional sources only through a separate optional multi-select question and clearly identify the primary source.
- **Enumerator note:** Do not assume a source is safe based on its category or appearance.

### WAT-03 — Main other-domestic water source

- **Question:** If different from the drinking-water source, what is the household's main source for other domestic uses such as washing or cleaning?
- **Response:** Same approved source categories, plus `same_as_drinking_source`, `not_applicable`, `not_sure`, `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Do not infer that all water uses share one source.
- **Enumerator note:** This question concerns reported use, not source quality.

### WAT-04 — Source location and collection arrangement

- **Question:** Where does the household usually obtain its main drinking water?
- **Response:** `inside_dwelling` / `within_compound` / `nearby_public_point` / `outside_neighbourhood_or_village` / `delivered_to_household` / `other_approved_arrangement` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** Who usually collects it? Optional broad categories: adult household member, shared household arrangement, delivery/vendor, other arrangement, not sure, prefer not to answer. Do not collect a person's name or age.
- **Required:** Optional.
- **Validation:** No precise distance, route, collection time or individual collector identity.
- **Enumerator note:** Avoid implying that one household member is responsible or should be responsible.

### WAT-05 — Water availability and reliability

- **Question:** During the last 30 days, how often was the household's main drinking-water source available when needed?
- **Response:** `available_almost_always` / `available_most_days` / `available_some_days` / `available_rarely` / `not_available` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** Did the household experience any interruption or shortage during that period? `yes` / `no` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** The 30-day reference period must be displayed. Do not treat a single observation as proof of year-round reliability.
- **Enumerator note:** If the household uses several sources, ask about the source selected in WAT-02.

### WAT-06 — Seasonal changes

- **Question:** Does the household's water access change between the dry and rainy seasons?
- **Response:** `less_available_in_dry_season` / `less_available_in_rainy_season` / `similar_in_both_seasons` / `varies_for_other_reason` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** Which broad change is most important? Source dries up, pump/service failure, longer collection effort, quality concern reported, price/cost change, other approved reason, not sure.
- **Required:** Optional.
- **Validation:** Seasonal recall is not a measured time series. Do not ask for exact failure dates unless a separate service log exists.
- **Enumerator note:** Do not assume all households experience the same seasonal pattern.

### WAT-07 — Collection time and access burden

- **Question:** About how long does a usual one-way trip take to obtain the household's main drinking water, including ordinary waiting time?
- **Response:** Approved bands, for example: on premises, under 15 minutes, 15–29 minutes, 30–59 minutes, 60 minutes or more, delivered, varies, not sure, prefer not to answer.
- **Required:** Optional.
- **Validation:** The final bands and whether waiting time is included must be fixed before fieldwork. Do not calculate exact distance from time bands.
- **Enumerator note:** Do not ask for the collector's name or personal schedule.

### WAT-08 — Water affordability and purchase

- **Question:** Does the household usually pay money or provide another contribution to obtain its main drinking water?
- **Response:** `regular_payment` / `occasional_payment` / `non_cash_contribution` / `no_payment_reported` / `varies` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** Does cost ever make it difficult for the household to obtain enough water for its needs? `often` / `sometimes` / `never_reported` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Do not collect exact household income, debt, account number, arrears or named supplier. No affordability score without an approved methodology.
- **Enumerator note:** A “no payment” answer does not imply that water has no collection or maintenance cost.

### WAT-09 — Household water storage

- **Question:** Does the household usually store water for drinking or domestic use?
- **Response:** `yes` / `no` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** If yes, what broad type of storage is used? Covered container/tank, uncovered container/tank, underground storage, other approved type, not sure, prefer not to answer.
- **Required:** Optional.
- **Validation:** Do not inspect containers or make microbiological safety claims. Do not record exact storage capacity unless separately justified and approved.
- **Enumerator note:** Storage type alone does not establish water safety.

### WAT-10 — Water treatment and handling (self-reported)

- **Question:** Does the household usually do anything to treat drinking water before use?
- **Response:** `boiling` / `filtering` / `chlorination_or_approved_disinfection` / `other_reported_method` / `no_treatment_reported` / `varies` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Do not provide treatment instructions or judge the effectiveness of a method in this questionnaire. Any method list must be reviewed by a competent public-health/water authority.
- **Enumerator note:** This is self-report, not observation or a water-quality test.

### WAT-11 — Water quality concerns (perception only)

- **Question:** Has the household noticed any concern about the appearance, smell or taste of its drinking water during the approved reference period?
- **Response:** `appearance_concern` / `smell_concern` / `taste_concern` / `no_concern_noticed` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** This records perception only. Do not classify water as safe or unsafe, infer contamination or record a medical consequence.
- **Enumerator note:** For a credible immediate contamination concern, stop the questionnaire discussion and follow the approved escalation process to the competent authority. Do not advise people to consume or avoid a source based solely on this survey.

### WAT-12 — Household sanitation facility

- **Question:** What type of sanitation/toilet facility does the household usually use?
- **Response:** Locally reviewed categories, potentially household private facility, shared household/compound facility, public/community facility, other facility, no facility/uses open area, other approved arrangement, not sure, prefer not to answer.
- **Follow-up:** Is the facility usually accessible when needed? `yes` / `sometimes` / `no` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Do not inspect the facility without permission. Do not collect details that identify users or expose a household to stigma.
- **Enumerator note:** Category definitions must be reviewed against the locally appropriate statistical framework before use.

### WAT-13 — Sanitation sharing and maintenance

- **Question:** Is the facility shared with other households or users?
- **Response:** `household_only` / `shared_with_other_households` / `public_or_community_use` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** How would the respondent describe general maintenance? `usually_maintained` / `maintenance_needed` / `often_unavailable` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Do not count or name other households/users. Do not infer compliance or safety from a general response.
- **Enumerator note:** Use neutral language and protect dignity.

### WAT-14 — Handwashing facility and materials

- **Question:** Is there a place the household can usually use for handwashing with water?
- **Response:** `fixed_facility` / `mobile_or_temporary_setup` / `other_arrangement` / `no_place_reported` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** Is soap or another locally approved cleansing material usually available at that place? `yes` / `sometimes` / `no` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Do not conduct a hygiene inspection or shame respondents. No health outcome inference.
- **Enumerator note:** This is a household report at the time/reference period defined by the approved protocol.

### WAT-15 — Drainage, wastewater and solid-waste concerns

- **Question:** Are there general drainage or wastewater conditions that affect the household's immediate living environment?
- **Response:** Select approved categories: standing water, blocked drainage, wastewater disposal concern, flooding around shared access, solid-waste obstruction, no concern noticed, not sure, prefer not to answer.
- **Required:** Optional.
- **Validation:** “No concern noticed” cannot be combined with a reported condition. Do not identify or accuse a neighbour or household.
- **Enumerator note:** Detailed public drainage infrastructure belongs in INF-FAC-12; environmental impacts may be recorded in ENV-NAT-16.

### WAT-16 — Community water-point/service observation

- **Status:** Use only if a separate community asset/service observation protocol is approved.
- **Question/check:** For an approved public water point, was it accessible and providing water at the time of the authorised observation?
- **Response:** `accessible_and_flowing` / `accessible_no_water` / `not_accessible` / `closed_or_restricted` / `not_assessed`.
- **Optional observation fields:** broad public asset ID; observation date; observer role; approved functional features (for example, pump/valve/visible leak) without technical diagnosis; reported service interruption if confirmed by an authorised log.
- **Required:** No; separate protocol gate.
- **Validation:** No household coordinates, private property entry, photographs or unverified repair diagnosis. One visit is not a full functionality or sustainability assessment.
- **Enumerator note:** Do not operate, dismantle or repair equipment. Refer technical matters to qualified personnel.

### WAT-17 — Water and sanitation improvement priorities

- **Question:** Which water or sanitation improvements should the VDC consider as priorities?
- **Response:** Select up to three: source reliability, pump/borehole maintenance, additional storage, distribution/standpipe access, reduced collection burden, affordability, water-quality testing by a competent provider, household sanitation access, shared-facility maintenance, handwashing facilities, drainage, accessible service design, other approved priority, not sure, prefer not to answer.
- **Required:** Optional.
- **Validation:** Priorities are proposals, not promises, approved projects or technical recommendations.
- **Enumerator note:** Do not promise borehole construction, free water, repairs, chemicals or funding.

### WAT-18 — Enumerator completion and safety check

- **Question/check:** Was consent obtained, were reference periods stated, were household and public-point records kept separate, and were no identifying or unverified water-safety claims recorded?
- **Response:** `confirmed` / `consent_or_privacy_issue` / `urgent_concern_referred_under_protocol` / `respondent_withdrew` / `unable_to_confirm`.
- **Required:** Yes for enumerator-administered interviews.
- **Validation:** Stop after withdrawal. Any urgent concern must follow the approved escalation process; do not record medical histories or speculate about contamination.
- **Enumerator note:** Do not add identifiable narrative to explain a refusal or incident.

## 5. Explicitly prohibited data

This instrument does not collect:
- names, phone numbers, national identity numbers, exact household addresses, GPS coordinates or named household-member rosters;
- exact collection routes, predictable collection schedules or security-sensitive water-point access details;
- medical symptoms, diagnoses, disease histories, treatment records, mortality or suspected disease attribution;
- exact household income, debt, account numbers, payment arrears or detailed water bills;
- water samples or laboratory results unless handled under a separate authorised technical programme with chain-of-custody and competent laboratory controls;
- private well/borehole ownership claims, land title, water rights, boundary or compensation determinations;
- names of water vendors, caretakers or alleged wrongdoers in free text;
- photographs, audio/video, biometrics or detailed descriptions that identify a household;
- religion, ethnicity, political affiliation, union membership, migration/legal status or criminal history.

Do not publish household-level water-source maps, named sanitation-condition lists, water-user lists or a ranking of households by hardship. Any future proposal to collect a prohibited category requires separate necessity, legal/ethical, privacy, consultation, consent, security and formal approval.

## 6. Derived statistics and interpretation rules

Potential indicators, subject to approval and data quality:
- distribution of main drinking-water sources and other-domestic sources;
- share of households reporting source availability at each frequency band;
- share reporting interruption or seasonal access changes;
- distribution of one-way collection-time bands;
- share reporting payment and affordability barriers;
- distribution of household water-storage and self-reported treatment practices;
- distribution of perceived appearance, smell or taste concerns;
- distribution of sanitation facility types and reported access/maintenance;
- share reporting a handwashing place and cleansing material availability;
- distribution of household-reported drainage/wastewater concerns;
- public water-point observation status, only from the separate approved observation protocol.

Every statistic must state:
1. numerator, denominator and respondent universe;
2. geography, reference period and instrument/category version;
3. sampling method, collection mode and response rate where known;
4. whether the value is household self-report, enumerator observation, service log or laboratory result;
5. treatment of unknown, not applicable, refusal and missing responses;
6. whether multiple selections are allowed (percentages may exceed 100%);
7. limitations and possible selection/non-response bias.

Never describe a source as “safe” or “potable” from respondent opinion or source category. Never infer disease prevalence, waterborne illness, contamination, adequacy of supply or compliance from these questions. Do not combine household reports with public water-point observations unless the linkage and denominator are explicit and approved. Do not claim a project caused improvements without a suitable evaluation design.

Apply minimum-cell and complementary suppression, assess indirect identification risk in small settlements, and protect against repeated-query/subgroup differencing. Never publish household-level rows, exact source locations or small-group breakdowns that could identify a household or create security risks.

## 7. Privacy, safeguarding and incident response

- Collect only broad, non-identifying information needed for an approved water and sanitation planning purpose.
- Keep household survey answers separate from public asset/service observations and technical water-quality records.
- Do not link to membership IDs, named household rosters, health records, land records or financial accounts.
- Enumerators see only assigned work; reviewers see only what is necessary; public users see only disclosure-reviewed aggregates.
- Do not enter private premises or inspect facilities without explicit permission.
- Do not sample, test, repair or operate water infrastructure unless separately authorised and qualified.
- Define retention, correction, withdrawal, incident response and deletion before collection.
- Paper forms must be securely stored, transported and destroyed under an approved records procedure.
- Do not put raw answers in plaintext localStorage, device logs, analytics, screenshots, unprotected exports or general-purpose chat channels.
- Accidental capture of prohibited identifying or health information must trigger the approved incident and secure deletion/correction process; do not copy it into notes or reports.
- A credible immediate water-service or contamination concern must be referred only through a documented escalation route to the competent authority. The survey is not an emergency-response system.

## 8. Printable, digital and offline parity requirements

Printable and digital versions must use identical question IDs, wording, response options, category versions, reference periods, required/optional status, consent and skip logic. Every page must show instrument version and approval status.

Digital requirements:
- adult consent gate before household questions;
- separate permission gate for WAT-16 public-point observation;
- no name, phone, exact address, GPS, medical, financial or free-text accusation fields;
- primary-source selection and multiple-source follow-up enforced consistently;
- reference periods displayed for availability, seasonal and quality-perception questions;
- unknown, not applicable, refusal, not assessed and missing remain distinct;
- mutually exclusive choices and selection limits enforced;
- no automatic linkage to membership, health, household identity or land records;
- role access, audit, correction and deletion behaviour tested;
- exports suppress small cells and prevent household-level disclosure;
- no automated “safe water” label or disease-risk score.

**Offline collection remains disabled** until encrypted storage, device enrolment, secure key handling, sync integrity, conflict handling, device revocation, backup, deletion and recovery are implemented and independently tested. No plaintext localStorage fallback is acceptable. Any future offline water-point observations must also be protected against unauthorised changes to asset status or technical records.

## 9. Decisions required before approval or fieldwork

The VDC must decide and document:
1. Whether household water and sanitation data is necessary for a defined planning purpose.
2. The exact reference periods for current access, interruption and seasonal variation.
3. The locally appropriate source, sanitation, storage and treatment response categories.
4. Whether drinking and other-domestic water sources should be recorded separately.
5. Whether collection time, payment and affordability questions are necessary and safe.
6. Whether WAT-16 public water-point observations are needed and who is authorised to conduct them.
7. Which public asset identifiers are approved and how asset observations link to INF-FAC-12 without exposing private locations.
8. The competent authority and escalation route for urgent service or suspected contamination concerns.
9. Which technical testing, sampling and water-quality claims require a separate qualified programme and laboratory evidence.
10. Applicable legal, privacy and ethical requirements and qualified reviewers.
11. Data controller, custodian, role access, retention, correction, withdrawal and incident response.
12. Disclosure thresholds, small-cell protection and repeated-query controls.
13. Printable/digital design and accessibility review; offline remains disabled unless separately approved and independently tested.
14. How a controlled pilot can be conducted using synthetic or separately authorised non-sensitive test data.
15. Formal VDC approval of the exact instrument version and effective date.

## 10. Approval and release checklist

- [ ] Specific water/sanitation planning purpose and necessity assessment documented.
- [ ] Adult eligibility, consent, refusal and withdrawal procedures approved.
- [ ] Local source, sanitation and facility categories reviewed and versioned.
- [ ] Reference periods and household definitions approved.
- [ ] Household self-report and public-point observation kept separate.
- [ ] No medical, named, exact-location, financial or water-rights data enabled.
- [ ] No water-safety or potability claims based solely on survey responses.
- [ ] WAT-16 observation protocol, asset authority and escalation route separately approved if used.
- [ ] Competent authority and laboratory arrangements defined for any technical water-quality programme.
- [ ] Data controller, custodian, role access, retention and incident response approved.
- [ ] Disclosure and repeated-query protections independently reviewed.
- [ ] Printable/digital parity, validation, access controls and audit tested.
- [ ] Offline safeguards independently tested and separately authorised before any offline use.
- [ ] Controlled pilot completed using synthetic or separately authorised non-sensitive test data.
- [ ] Formal VDC approval recorded with version and effective date.

**Current decision:** Draft v0.1, locked. No approval, field test, app implementation certification or real-data collection is claimed.
