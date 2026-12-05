# DIS-INC-09 — Disability and Inclusion Questionnaire

**Version:** Draft v0.1  
**Status:** Content draft only — not approved for fieldwork, not implemented as an app form, and not authorised for real-data collection.  
**Collection unit:** Adult community respondent reporting general inclusion and accessibility conditions; optional adult self-report section is separately gated.  
**Sensitivity:** High. Disability-related information can expose a person to stigma, discrimination or unwanted disclosure. The default instrument focuses on barriers in the environment and services, not diagnosis or identification of disabled people.

## 1. Purpose and scope

This instrument is intended to help the VDC identify practical barriers that may prevent people from participating in community life or accessing public spaces, information, meetings, services and development activities. It can inform inclusive meeting arrangements, accessible communication, safer public facilities and engagement with qualified disability organisations and service providers.

It is **not** a medical assessment, diagnostic instrument, disability certification, benefits eligibility test, rehabilitation plan, individual support-needs register or substitute for a qualified professional assessment.

**Default principle:** ask what makes a place, service or activity difficult to access; do not ask the respondent to identify, label or disclose another person as disabled.

Potential outputs, subject to approval:
- community-reported physical, communication and information-access barriers;
- accessibility of VDC meetings and public participation arrangements;
- broad priorities for improving inclusion;
- voluntary, adult self-reported functional-difficulty summaries only if a separate approval gate is satisfied.

No named list of disabled residents or individual case register is an intended output.

### Boundaries with other instruments

- **HLT-WEL-08:** health-service and welfare access; DIS-INC-09 does not collect diagnoses, treatment or health histories.
- **WOM-14:** women-specific participation and priorities; no identity linkage or assumptions.
- **YTH-13:** youth-specific participation; no direct interviews with minors under this instrument.
- **POP-DEM-01 / HH-FAM-02:** population and household summaries; do not identify household members by disability.
- **HOU-LIV-10 / INF-FAC-12:** housing and infrastructure inventories; this instrument focuses on inclusion barriers and user experience, not technical building certification.
- **WAT-SAN-11:** water and sanitation infrastructure; this instrument may note broad accessibility barriers but does not duplicate facility condition audits.
- **NEE-PRI-18:** overall community priorities; this instrument records inclusion-related priorities only.
- **PRJ-IMP-20:** project impact; do not use this instrument to claim a project improved disability outcomes without a suitable evaluation design.

## 2. Mandatory sensitivity and necessity gate

The environmental-access questions and the optional adult self-report questions must be treated separately.

Before any use, the VDC must document:
1. a legitimate and specific inclusion-planning purpose;
2. why each proposed question is necessary and whether observation of public access barriers or anonymous feedback would be sufficient;
3. privacy and human-rights impact assessment;
4. applicable legal and ethical review by appropriately qualified persons;
5. consultation with persons with disabilities and representative organisations, using accessible and supported participation;
6. consent, communication accommodation and refusal/withdrawal procedures;
7. approved categories, access roles, retention, correction, deletion and incident-response procedures;
8. disclosure-risk assessment, including small communities and indirect identification;
9. independent security review of collection, storage, exports, backups and publication;
10. formal VDC approval of the exact instrument version and each enabled section.

The adult self-report section (DIS-08) is **disabled by default**. It must not be enabled merely because the general questionnaire is approved. It requires a separate necessity decision, accessible consent, clear explanation of optionality, restricted access and explicit VDC approval.

## 3. Respondent eligibility, accessibility and consent

1. Respondents must be adults (18 years or older) who voluntarily agree to participate.
2. Do not interview minors directly. Do not ask a parent, guardian or other proxy to disclose a child's disability or functional status.
3. Do not recruit a respondent because they are believed to have a disability or because another person has identified them as disabled.
4. Offer reasonable communication accommodations that the respondent requests and that can be safely provided, such as additional time, plain language, accessible print or an approved communication support person.
5. A support person may assist communication only with the adult respondent's agreement. They must not answer in place of the respondent or override the respondent's choices.
6. Explain purpose, data categories, access, intended reporting, retention, confidentiality limits and withdrawal before consent.
7. Participation and any self-report answer are voluntary. “Prefer not to answer” must always be available for sensitive items.
8. Refusal must not affect access to VDC services, public services, community participation, employment, assistance or development benefits.
9. Do not infer disability from appearance, speech, movement, behaviour, assistive devices, a support person's presence, or information from neighbours.
10. Do not ask for proof, certificates, medical records, diagnoses or medication.
11. Do not photograph, audio-record or video-record respondents or assistive devices for this questionnaire.
12. Enumerators must not promise equipment, money, treatment, benefits, priority status or individual case support.

## 4. Definitions and response principles

The VDC must approve plain-language definitions for:
- **accessibility barrier:** a feature of a place, communication method, process or service that makes participation difficult or impossible for some people;
- **reasonable accommodation:** an adjustment considered in response to a person's expressed access requirement, subject to applicable law and available authority;
- **community participation:** ability to receive information, attend, contribute, make choices and take part without avoidable barriers.

Do not treat disability as a single category. Do not equate a functional difficulty with a medical diagnosis or legal status. Do not assume all people with similar difficulties need the same support.

For all questions, distinguish:
- barrier observed or reported;
- no barrier noticed;
- respondent does not know;
- question not applicable;
- respondent prefers not to answer;
- missing or not recorded.

Do not convert “not observed” into proof that a place is accessible.

## 5. Questionnaire

### DIS-01 — Adult eligibility and consent

- **Question/check:** Are you 18 years or older, and have you received the approved explanation and voluntarily agreed to participate?
- **Response:** `adult_and_consented` / `not_eligible` / `declined`.
- **Required:** Yes; this is a gate, not an analytical indicator.
- **Validation:** If not eligible or declined, end the interview without substantive answers. Retain only a minimum non-identifying disposition if separately approved.
- **Enumerator note:** Do not infer eligibility or consent.

### DIS-02 — Accessibility of VDC meetings

- **Question:** What, if anything, can make it difficult for community members to receive information about or participate in VDC meetings?
- **Response:** Select up to three from an approved list: meeting place access, seating or space arrangement, sound or audibility, language or communication format, timing, transport or distance, information not shared in an accessible format, meeting procedure or opportunity to contribute, other approved barrier; plus `no_barrier_noticed` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** “No barrier noticed” cannot be combined with a barrier. Do not ask who experienced the barrier.
- **Enumerator note:** Record general participation conditions, not the identity of any individual.

### DIS-03 — Public-space access barriers

- **Question:** Are there general features of commonly used public places that may make access difficult for some community members?
- **Response:** Select applicable features from a locally approved list: steps or uneven surfaces, narrow or obstructed routes, lack of usable seating/rest points, difficult entrances, inaccessible toilet facilities, poor lighting or wayfinding, other approved feature; plus `no_barrier_noticed` / `not_sure`.
- **Required:** Optional.
- **Validation:** Do not identify a person who uses or avoids the place. Do not certify technical compliance.
- **Enumerator note:** If a place is named, record only the public place identifier from an approved facility catalogue, not a person's home or route.

### DIS-04 — Information and communication access

- **Question:** What can make important community information difficult for some people to understand or receive?
- **Response:** Select up to three: text too small or difficult to read, information only shared verbally, information only shared in writing, language or terminology, lack of advance notice, inaccessible meeting announcements, no alternative communication channel, other approved barrier; plus `no_barrier_noticed` / `not_sure`.
- **Required:** Optional.
- **Validation:** Do not ask a respondent to disclose a diagnosis or explain why they personally find a format difficult.
- **Enumerator note:** Record format improvements, not personal health details.

### DIS-05 — Access to community services

- **Question:** What general barriers may make it difficult for people to use community services or facilities?
- **Response:** Select up to three from approved options: physical access, communication/information, transport/distance, service hours, cost, staff interaction or attitudes, unclear procedures, lack of a support/accommodation process, other approved barrier; plus `no_barrier_noticed` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Do not identify service users, disclose individual cases or make claims about a provider without verification.
- **Enumerator note:** This is community feedback, not a provider performance audit.

### DIS-06 — Participation in community activities

- **Question:** What general arrangements could make community activities more inclusive?
- **Response:** Select up to three: accessible venue, clear advance information, flexible participation methods, accessible communication, suitable timing, transport coordination, respectful facilitation, opportunity to contribute without speaking publicly, other approved improvement; plus `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Do not ask whether a named person attends or does not attend activities.
- **Enumerator note:** Focus on practical adjustments and participation choices.

### DIS-07 — Inclusion practices and awareness

- **Question:** Does the community have a known way to raise an accessibility or inclusion concern with the VDC?
- **Response:** `clear_route_known` / `some_route_known` / `no_route_known` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** Which communication route would be easiest to use? Select from approved options such as in-person contact with an authorised VDC officer, written submission, accessible meeting feedback, or another approved channel.
- **Required:** Optional.
- **Validation:** Do not collect the name or details of a person making a complaint.
- **Enumerator note:** A feedback route must be safe, confidential where appropriate, accessible and actually authorised before it is advertised.

### DIS-08 — Optional adult self-reported functional-difficulty section

- **Status:** **DISABLED BY DEFAULT. Separate formal approval required.**
- **Purpose:** If, and only if, a documented planning need cannot be met through environmental-access questions, an adult may voluntarily describe whether a broad functional domain affects participation or daily access.
- **Domains for possible approval:** seeing, hearing, mobility or movement, remembering or concentrating, communication, and self-care. The final wording and response scale must be reviewed with persons with disabilities and qualified experts before approval.
- **Response principle:** adult self-report only, with a neutral graduated response scale and `prefer_not_to_answer`; no proxy responses.
- **Required:** No; always optional and may be omitted entirely.
- **Validation:** No diagnosis, cause, onset, medical history, treatment, certificate, severity narrative, assistive-device serial number or named support person. Do not infer status or combine with religion, ethnicity, health, household or named membership records.
- **Enumerator note:** Do not read this section unless the separate approval is documented, the respondent has received a clear explanation, and accessible consent is obtained. A respondent may skip the entire section without explanation.

### DIS-09 — Inclusion improvement priorities

- **Question:** Which practical improvements should the VDC consider first to make community participation more inclusive?
- **Response:** Select up to three: improve meeting arrangements, improve access to public spaces, provide information in more accessible formats, establish a safe feedback route, consult representative organisations, train meeting facilitators, coordinate with relevant service providers, other approved priority; plus `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Priorities are proposals, not promises or evidence that a particular accommodation is required by a named person.
- **Enumerator note:** Do not promise that the VDC can provide specialist equipment or services.

### DIS-10 — Enumerator completion and dignity check

- **Question/check:** Was the interview conducted respectfully, with the respondent's chosen communication arrangements, without inference, pressure or collection of identifying disability details?
- **Response:** `confirmed` / `accommodation_requested_but_unavailable` / `sensitive_detail_interrupted_not_recorded` / `unable_to_confirm`.
- **Required:** Yes for enumerator-administered interviews.
- **Validation:** If an accommodation could not be provided, stop or reschedule rather than pressure the respondent. Record no diagnosis or identifying narrative.
- **Enumerator note:** Any concern about coercion, discrimination or accidental capture of sensitive information must follow the approved incident process.

## 6. Explicitly prohibited data

This instrument does not collect:
- names, phone numbers, national identity numbers, home addresses, GPS coordinates or identifiable household-member lists;
- diagnoses, medical records, medication, treatment, clinical test results, causes or onset of impairment;
- disability certificates, benefit identifiers, legal-status determinations or eligibility decisions;
- photographs, audio/video, biometric information or identifiable descriptions;
- names of caregivers, personal assistants, family members or people providing support;
- details of abuse, neglect, violence, institutionalisation, guardianship or family conflict;
- children's disability or functional status, including through adult proxy reports;
- religion, ethnicity, political affiliation, union membership, migration/legal status or criminal history.

Do not create a named register of disabled residents, a list of households with disabled members, or a map of individual homes. Any future proposal to collect a prohibited category requires a separate necessity, legal/ethical, privacy, consultation, consent, security and formal approval process; a general questionnaire approval cannot enable it.

## 7. Derived statistics and interpretation rules

Potential indicators, subject to approval and adequate data quality:
- proportion of respondents reporting specified barriers to VDC meeting participation;
- distribution of public-space accessibility features noticed;
- distribution of information and communication barriers;
- proportion reporting a known safe route to raise an inclusion concern;
- distribution of practical inclusion priorities;
- if DIS-08 is separately authorised, adult self-reported functional-domain response distributions, with strict access and disclosure restrictions.

Every statistic must state:
1. numerator, denominator and respondent universe;
2. geography, reference period and instrument/category version;
3. sampling method, collection mode and response rate where known;
4. whether responses are direct self-report, general perception or structured public-space observation;
5. treatment of unknown, not applicable, refusal and missing responses;
6. whether multiple selections are allowed (percentages may exceed 100%);
7. limitations and possible selection/non-response bias.

Do not claim prevalence of disability or estimate the number of disabled residents from a convenience sample or public-space observations. Do not treat a functional-difficulty response as a diagnosis or legal status. Do not compare groups unless the categories, methods, denominators and ethical basis are demonstrably comparable and approved.

Apply minimum-cell and complementary suppression, review combinations for indirect identification, and protect against repeated-query/subgroup differencing. Never publish individual responses or small-group results that could identify a person.

## 8. Privacy, accessibility, safeguarding and retention

- Collect only what is necessary for a documented inclusion-planning purpose.
- Prefer anonymous environmental-barrier and service-design feedback over personal functional information.
- Do not link DIS-08 responses to names, membership IDs, household records, health records or other sensitive questionnaires.
- Use purpose-limited, logged access. Enumerators see only assigned work; reviewers see only what is necessary; public users see only disclosure-reviewed aggregates.
- The respondent controls whether a support person assists communication; the respondent's own answers and choices remain authoritative.
- Make consent and survey materials available in accessible formats where feasible and approved.
- Define retention, correction, withdrawal, incident response and deletion before collection.
- Paper forms must be securely stored, transported and destroyed under an approved records procedure.
- Do not put raw answers in plaintext localStorage, device logs, analytics, screenshots, unprotected exports or general-purpose chat channels.
- Any accidental capture of sensitive personal information must trigger the approved incident and secure deletion/correction process; do not copy it into notes or reports.
- No individual case management, referral tracking or benefit allocation is performed in this research instrument.

## 9. Printable, digital and offline parity requirements

Printable and digital versions must use identical question IDs, wording, response options, category versions, required/optional status, consent and skip logic. Every page must show the instrument version and approval status.

Digital requirements:
- adult consent gate before substantive questions;
- optional self-report section hidden and technically disabled unless separately authorised;
- no free-text diagnosis, personal narrative or identifiable case field;
- accessible form labels, readable layout, keyboard/screen-reader considerations and adequate response time;
- “not sure”, “not applicable”, refusal and missing remain distinct;
- selection limits and mutually exclusive choices enforced;
- no automatic linkage to membership or household identity;
- role access, audit, correction and deletion behaviour tested;
- exports suppress small cells and prevent row-level disclosure.

**Offline collection remains disabled** until encrypted storage, device enrolment, secure key handling, sync integrity, conflict handling, device revocation, backup, deletion and recovery are implemented and independently tested. No plaintext localStorage fallback is acceptable. Because this instrument may include sensitive self-report, offline use requires an additional explicit risk assessment and separate VDC authorisation.

## 10. Decisions required before approval or fieldwork

The VDC must decide and document:
1. Whether an inclusion survey is necessary or whether accessible community consultations and public-space observations are sufficient.
2. Which public places, meetings and services are within scope and how observations will be verified.
3. Whether DIS-08 is necessary at all; it remains disabled unless separately approved.
4. How persons with disabilities and representative organisations will participate in designing and reviewing the instrument.
5. Applicable legal, privacy, human-rights and ethical requirements and qualified reviewers.
6. Accessible consent, communication accommodations, refusal, withdrawal and safeguarding arrangements.
7. Data controller, custodian, role access, retention, incident response and deletion.
8. Approved categories and question wording, if any personal self-report is authorised.
9. Disclosure thresholds, small-cell protection and repeated-query controls.
10. Whether printable or digital collection is justified; offline remains disabled unless separately approved and independently tested.
11. How a controlled pilot can be conducted using synthetic or separately authorised non-sensitive test data.
12. Formal VDC approval of the exact version and each enabled section.

## 11. Approval and release checklist

- [ ] Specific inclusion-planning purpose and necessity assessment documented.
- [ ] Persons with disabilities and representative organisations consulted accessibly.
- [ ] Applicable legal, privacy, human-rights and ethics review completed.
- [ ] Adult eligibility, consent, refusal, withdrawal and communication accommodations approved.
- [ ] No diagnosis, certificate, patient history, named list or child data enabled.
- [ ] DIS-08 remains disabled unless separately justified and formally approved.
- [ ] Data controller, custodian, role access, retention and incident response approved.
- [ ] Disclosure and repeated-query protections independently reviewed.
- [ ] Printable/digital parity, accessible design, access controls and audit tested.
- [ ] Offline safeguards independently tested and separately authorised before any offline use.
- [ ] Controlled pilot completed using synthetic or separately authorised non-sensitive test data.
- [ ] Formal VDC approval recorded with version and effective date.

**Current decision:** High-sensitivity draft v0.1, locked. No approval, field test, app implementation certification or real-data collection is claimed.
