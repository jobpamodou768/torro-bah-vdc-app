# HLT-WEL-08 — Health and Welfare Questionnaire

**Version:** Draft v0.1  
**Status:** Content draft only — not approved for fieldwork, not implemented as an app form, and not authorised for real-data collection.  
**Collection unit:** Adult community respondent reporting general service access and community-level priorities; optional facility/service-provider key-informant schedule only with permission.  
**Sensitivity:** High. Health and welfare information can reveal intimate, stigmatizing or legally protected details. This draft is deliberately designed around service access and community-level conditions, not personal medical histories.

## 1. Purpose and scope

This instrument is intended to help the VDC understand broad access to health services, health information, emergency referral and community welfare support, so it can identify service gaps and coordinate responsibly with qualified providers and public authorities.

It is **not** a medical survey, diagnosis tool, patient register, disease surveillance system, treatment record, disability assessment, social-benefit eligibility test or substitute for the Ministry of Health, health facilities, social workers or other qualified services.

**Default design principle:** collect information about whether services and support are accessible, not who is ill or what condition a person has.

Potential outputs, subject to approval, include:
- community-reported access and travel barriers to health services;
- availability and accessibility of general health information;
- broad emergency referral and transport barriers;
- awareness of community welfare support routes;
- community priorities for improving service access.

No individual health profile or identifiable welfare case list is an intended output.

### Boundaries with other instruments

- **DIS-INC-09:** disability and accessibility needs are handled separately with voluntary participation and stricter safeguards. HLT-WEL-08 must not ask respondents to identify disabled persons.
- **WOM-14:** women-specific priorities belong there; no reproductive or intimate health questions here.
- **YTH-13:** child/youth matters require a separate child-protection protocol; no direct interviews with minors under this instrument.
- **POP-DEM-01 / HH-FAM-02:** population and household summaries; do not create patient or named household-member rosters.
- **WAT-SAN-11:** water, sanitation and hygiene infrastructure; this instrument may ask only about access to general health services, not household sanitation conditions.
- **REL-INS-04 / ETH-CULT-03:** no religion, ethnicity or cultural identity data, and no linkage to those instruments.
- **NEE-PRI-18:** overall priorities; HLT-WEL-08 records only health-service and welfare-support access priorities.
- **PRJ-IMP-20:** project outcomes and evaluation belong there; this instrument does not measure treatment outcomes.

## 2. Mandatory sensitivity gate before any use

This draft must remain **locked** unless the VDC first documents:
1. a specific, legitimate planning purpose that cannot be achieved with less sensitive service-access questions;
2. a privacy and human-rights impact assessment;
3. review under applicable Gambian law, health-data requirements and relevant ethical standards by appropriately qualified persons;
4. consultation with affected community members and relevant health/welfare authorities;
5. an approved data controller, responsible custodian, access list and incident-response contact;
6. approved consent, retention, correction, withdrawal, secure storage and deletion procedures;
7. a disclosure-risk assessment covering small groups, rare conditions, repeated queries and indirect identification;
8. an independent security review of collection, transmission, exports, backups and publication;
9. formal VDC approval of the exact instrument version and each enabled question.

If the planning purpose can be met by collecting only service availability, travel time bands or general barriers, do not collect personal health information.

## 3. Respondent eligibility, consent and administration

1. Respondents must be adults (18 years or older) who can voluntarily provide general views on service access.
2. Do not interview minors directly, ask adults to disclose a child's diagnosis, or collect child patient details.
3. Participation is voluntary. Explain purpose, data categories, who can access answers, intended reporting, limits of confidentiality, retention and withdrawal before consent.
4. A respondent may skip any question or stop without penalty. Refusal must not affect access to healthcare, welfare support, public services or VDC assistance.
5. Do not recruit respondents because they are known or suspected to have a medical condition, disability, HIV status, mental-health concern, pregnancy, addiction, or welfare need.
6. Do not ask respondents to name patients, caregivers, health workers, alleged abusers or people receiving assistance.
7. Enumerators must not inspect medication, medical records, bodies, homes or personal devices.
8. Do not promise treatment, transport, money, food, referrals, social benefits or confidentiality beyond the approved policy.
9. If someone spontaneously discloses an urgent medical emergency, stop the questionnaire and follow the approved emergency referral procedure. Do not record the person's clinical details in the research dataset.

## 4. Definitions and reference periods

Before field use, the VDC must approve:
- a plain-language definition of a health service, including which public, private and community services are in scope;
- the geographic catchment area and the meaning of “usual service”;
- a consistent reference period for service access (for example, a clearly stated recent period selected by qualified reviewers);
- the difference between “service not available”, “service exists but could not be accessed”, “not needed”, “not known” and “prefer not to answer”;
- what counts as an emergency referral barrier, without asking for personal emergency histories.

Do not ask respondents to estimate disease prevalence or the number of people with a diagnosis. Do not convert service-access responses into disease rates.

## 5. Questionnaire

### HLT-01 — Respondent eligibility and consent

- **Question/check:** Are you 18 years or older, and have you received the approved explanation and voluntarily agreed to participate?
- **Response:** `adult_and_consented` / `not_eligible` / `declined`.
- **Required:** Yes; this is a gate, not an analytical indicator.
- **Validation:** If not eligible or declined, end the interview without recording substantive answers. Store only the minimum non-identifying disposition required for fieldwork quality, if approved.
- **Enumerator note:** Never infer age or consent. No direct minor interview.

### HLT-02 — General health-service access

- **Question:** During the stated reference period, how easy or difficult was it for people in your community to reach a health service when they needed one?
- **Response:** `usually_easy` / `sometimes_difficult` / `often_difficult` / `service_not_known_or_not_available` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional after consent.
- **Validation:** This is a respondent perception of community access, not a measure of clinical quality or actual utilisation.
- **Enumerator note:** Do not ask which person needed care or what condition they had.

### HLT-03 — Broad service types

- **Question:** Which types of health service do you understand to be available to people in the community or its usual service area?
- **Response:** Multiple selections from a locally verified list of broad service types, such as general consultation, maternal services, child health services, immunisation, pharmacy/medicine dispensing, emergency care, mental-health support or other approved service; plus `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** The list must be checked with relevant health authorities before use. A respondent's awareness is not proof that a service is currently staffed, equipped or operating.
- **Enumerator note:** Do not ask about an individual's use of a particular service.

### HLT-04 — Main access barriers

- **Question:** What makes it difficult for community members to reach or use health services, if anything?
- **Response:** Select up to three from an approved list: distance/travel time, transport availability, transport cost, service hours, waiting time, medicine or supply availability as generally understood, information/language, physical access to facility, affordability, referral arrangements, other approved barrier; plus `no_barrier_reported` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** “No barrier reported” cannot be combined with a barrier. Do not collect exact fare amounts, personal debt, names or details of individual treatment.
- **Enumerator note:** Report barriers as community perceptions, not verified facility deficiencies.

### HLT-05 — Travel time band

- **Question:** In ordinary conditions, approximately how long does it take to reach the main health service people in the community would usually use?
- **Response:** Approved broad time bands (for example, under 30 minutes, 30–59 minutes, 1–2 hours, over 2 hours); plus `varies_by_transport_or_season` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** The VDC must approve bands and whether the estimate refers to walking, public transport or usual transport. Do not collect GPS routes or a respondent's home location.
- **Enumerator note:** This is an approximate community access estimate, not a navigation or ambulance response-time guarantee.

### HLT-06 — Emergency referral and transport readiness

- **Question:** Does the community have a clear, known way to seek help or arrange transport when an urgent health emergency occurs?
- **Response:** `clear_arrangement_known` / `arrangement_exists_but_not_widely_known` / `no_clear_arrangement_known` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Follow-up:** What broad improvement would help most? `clear_information` / `reliable_transport_contact` / `coordination_with_health_facility` / `community_awareness` / `other_approved_priority`.
- **Validation:** Do not request personal emergency stories, patient identities, phone numbers or details of a specific medical incident.
- **Enumerator note:** This question does not certify an emergency response plan. Any contact list or referral protocol must be developed and verified separately with authorised providers.

### HLT-07 — General health information access

- **Question:** How easy is it for adults in the community to obtain understandable, reliable general health information?
- **Response:** `usually_easy` / `sometimes_difficult` / `often_difficult` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** Which general communication channels are most accessible? Select from approved options such as health facility, community meeting, radio, printed information, trained outreach worker or other approved channel.
- **Required:** Optional.
- **Validation:** Do not ask respondents to disclose diagnoses, treatment, sexual behaviour, reproductive history, HIV status, mental-health history or other personal health matters.
- **Enumerator note:** The VDC should share only health information approved by qualified health authorities.

### HLT-08 — Preventive and outreach service awareness

- **Question:** Are you aware of any general preventive-health or outreach information/service activities available to the community?
- **Response:** `yes` / `no` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** If yes, identify only the broad activity type from a verified list. Do not ask whether the respondent or a named person attended or received a service.
- **Required:** Optional.
- **Validation:** Awareness is not the same as service coverage or uptake.
- **Enumerator note:** Any programme list must be verified with the responsible provider and date-stamped.

### HLT-09 — General welfare-support awareness

- **Question:** Do you know where an adult in the community could ask for information about appropriate welfare or social support if needed?
- **Response:** `yes_clear_route_known` / `some_information_known` / `no_route_known` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Do not ask who receives support, why they receive it, their income, family circumstances or benefit status.
- **Enumerator note:** This measures awareness of support routes, not eligibility or actual availability.

### HLT-10 — Community welfare access barriers

- **Question:** What broad barriers may make it difficult for adults to find or access appropriate welfare support?
- **Response:** Select up to three from approved options: lack of information, distance/transport, service availability, documentation requirements as generally understood, accessibility of service point, language/communication, cost of travel, stigma or fear of unfair treatment, other approved barrier; plus `no_barrier_reported` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Do not collect names, case details, benefit identifiers, income, household conflict or allegations.
- **Enumerator note:** If a respondent asks for help, provide only a verified public contact or referral route approved by the VDC; do not make an eligibility decision.

### HLT-11 — Community service improvement priorities

- **Question:** Which improvements would most help the community access health or welfare services?
- **Response:** Select up to three from approved options: better information, improved transport/referral coordination, improved physical accessibility, service outreach, clearer welfare-support information, language-access support, coordination with authorised providers, other approved priority; plus `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Do not imply that the VDC can deliver clinical services or control government/provider budgets.
- **Enumerator note:** Priorities are community-reported proposals and require separate feasibility, authority and funding processes.

### HLT-12 — Optional service-provider key-informant schedule

- **Status:** Disabled until separately approved.
- **Potential respondent:** An authorised adult representative of a health or welfare service provider, interviewed only with the provider's permission.
- **Possible topics:** publicly shareable service hours, broad service types, public contact channels, referral arrangements and accessibility information.
- **Exclusions:** patient counts that could identify individuals, patient records, diagnoses, treatment outcomes, staff personal contact details, confidential operational weaknesses or non-public security information.
- **Validation:** Provider statements must be attributed only as authorised, dated and verified before being included in a public VDC directory.
- **Enumerator note:** A provider interview is not authority to access records or publish confidential information.

### HLT-13 — Enumerator safety and completion check

- **Question/check:** Was the interview limited to general service access and community priorities, without collecting personal medical or welfare case details?
- **Response:** `confirmed` / `restricted_question_skipped` / `sensitive_disclosure_interrupted_and_referred` / `unable_to_confirm`.
- **Required:** Yes for enumerator-administered interviews.
- **Validation:** If sensitive information was inadvertently entered, follow the approved incident and secure deletion/correction procedure; do not copy it into notes or reports.
- **Enumerator note:** Do not investigate disclosures. Follow the approved safeguarding or emergency referral process.

## 6. Explicitly prohibited or disabled data

The following are **not collected** by this instrument:
- names, phone numbers, national identity numbers, addresses, GPS coordinates or patient identifiers;
- diagnoses, symptoms, medical histories, medication, treatment, test results or medical-record content;
- HIV/STI status, sexual behaviour, reproductive history, pregnancy details or fertility information;
- mental-health diagnoses, addiction/substance-use histories or suicide/self-harm histories;
- disability status or details about a named person's functional limitations;
- details about a child's health, patient status or welfare case;
- individual welfare-benefit status, income, debt, family conflict, abuse allegations or case narratives;
- religion, ethnicity, political affiliation, union membership, migration/legal status or criminal history.

Any future proposal to add a sensitive question requires a separate documented necessity assessment, applicable legal/ethical review, consultation, consent design, restricted access, retention plan, disclosure review, independent security review and formal VDC approval. A generic approval of this questionnaire cannot automatically enable those questions.

## 7. Derived statistics and interpretation rules

Potential indicators, only after definitions and data quality are approved:
- share of adult respondents reporting that health services are usually easy or difficult to reach;
- distribution of reported access barriers;
- distribution of broad travel-time bands;
- share reporting a known emergency referral arrangement;
- awareness of general health-information channels;
- awareness of where to seek welfare-support information;
- community priorities for improving access.

Every statistic must state:
1. numerator, denominator and respondent universe;
2. reference period, geography and instrument version;
3. collection mode and sampling/census method;
4. treatment of unknown, not applicable, refusal and missing responses;
5. whether multiple responses are allowed (percentages may exceed 100%);
6. whether findings are perceptions, verified service-directory facts or provider statements;
7. limitations, including awareness gaps, non-response, recall and changing service availability.

Do not calculate disease prevalence, mortality, treatment success, service quality or welfare eligibility from these questions. Do not describe a convenience survey as representative of the whole village. Apply minimum-cell and complementary-suppression rules, and test for repeated-query/subgroup differencing. Do not publish small-group responses or combinations that could identify a respondent or service user.

## 8. Privacy, access, safeguarding and retention

- Use the minimum information necessary; default to aggregate service-access information.
- Do not maintain a patient list, vulnerable-person register, welfare-case list or referral case file in the research module.
- Keep any operational emergency referral contact directory separate from survey responses, with its own authorised owner, verification date and access rules.
- Enumerators must not offer medical advice, triage, diagnosis, treatment recommendations or welfare eligibility decisions.
- Establish a documented process for urgent emergencies, safeguarding disclosures and requests for assistance before fieldwork. The procedure must be reviewed by qualified local services and must not promise absolute confidentiality where law or immediate safety requires escalation.
- Access must be purpose-limited and logged. Enumerators see only assigned survey work; reviewers see only what is necessary; public users see only disclosure-reviewed aggregates.
- Define retention, correction, withdrawal, incident response and deletion periods before collection.
- Paper forms must be controlled, securely stored and transported, and destroyed under an approved records procedure.
- Do not place raw responses in plaintext browser localStorage, device logs, analytics, screenshots, unprotected exports or general-purpose chat channels.
- Any accidental capture of sensitive personal details must trigger the approved incident process, not informal copying or onward sharing.

## 9. Printable, digital and offline parity requirements

Printable and digital versions must use identical question IDs, wording, category versions, reference periods, required/optional status, skip logic and validation. Every page must display the instrument version and approved consent information.

Digital requirements:
- consent gate prevents substantive questions before consent;
- adult eligibility is checked without retaining unnecessary identity data;
- no free-text clinical or welfare-case field;
- “not available”, “not known”, “not needed”, refusal and missing remain distinct;
- multiple-response limits and mutually exclusive selections are enforced;
- provider information is separated from respondent answers and independently verified;
- role access, audit, correction and deletion behaviour are tested;
- exports suppress small cells and prevent row-level disclosure.

**Offline collection remains disabled** until encrypted storage, device enrolment, secure key handling, sync integrity, conflict handling, device revocation, backup, deletion and recovery have been implemented and independently tested. No plaintext localStorage fallback is acceptable. Given the sensitivity of this instrument, offline enablement requires an additional explicit risk review and VDC approval.

## 10. Decisions required before approval or fieldwork

The VDC must decide and document:
1. Whether a legitimate need exists for this instrument at all, given the less-sensitive alternatives.
2. Whether service-access-only questions are sufficient; personal health questions remain prohibited in this draft.
3. Applicable legal, health-data and ethical review requirements and the qualified persons responsible.
4. Which service types and public service-area definitions can be verified with relevant authorities.
5. Reference period, geography, sampling method and respondent eligibility.
6. Consent, refusal, withdrawal, safeguarding and emergency referral procedures.
7. Data controller, custodian, approved roles, retention, incident response and deletion.
8. Whether a provider key-informant schedule is necessary and what information may be publicly shared.
9. Disclosure thresholds, small-cell protection and repeated-query controls.
10. Whether printable or digital collection is justified; offline collection remains disabled unless separately approved and independently tested.
11. How a controlled pilot can be conducted without real patient or welfare-case data.
12. Formal VDC approval of the exact version and each enabled question.

## 11. Approval and release checklist

- [ ] Necessity assessment demonstrates why less-sensitive service-access data is insufficient.
- [ ] Applicable legal, privacy, human-rights and ethics review completed.
- [ ] Relevant health and welfare authorities consulted on scope and referral procedures.
- [ ] Adult eligibility, consent, refusal, withdrawal and safeguarding processes approved.
- [ ] No personal medical history, diagnoses, patient lists or welfare case details enabled.
- [ ] Provider schedule, if any, separately authorised and limited to public information.
- [ ] Data controller, custodian, role access, retention and incident response approved.
- [ ] Disclosure and repeated-query protections independently reviewed.
- [ ] Printable/digital parity, access controls and audit tested.
- [ ] Offline safeguards independently tested and separately authorised before any offline use.
- [ ] Controlled pilot completed using synthetic or separately authorised non-sensitive test data.
- [ ] Formal VDC approval recorded with version and effective date.

**Current decision:** High-sensitivity draft v0.1, locked. No approval, field test, app implementation certification or real-data collection is claimed.
