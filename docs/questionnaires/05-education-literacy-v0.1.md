# Questionnaire 05 — Education and Literacy

**Instrument ID:** `EDU-LIT-05`  
**Version:** `0.1-draft`  
**Status:** DRAFT FOR VDC REVIEW — NOT APPROVED FOR FIELDWORK  
**Module:** Research, Statistics & Community Intelligence  
**Unit of collection:** Household-level education summary reported by a knowledgeable adult; optional adult self-report where separately authorised  
**Data class:** Restricted community research data; education information about children requires heightened safeguarding and must not be individually identifiable

## 1. Purpose and boundaries

This instrument is intended to help the VDC understand broad education access and learning needs: participation in early learning, primary and secondary education, post-secondary or vocational learning, adult learning opportunities, self-reported literacy and numeracy, barriers to participation, and community priorities for education support.

It should support practical planning such as school access discussions, adult literacy opportunities, learning materials, vocational training and coordination with education providers. It is not a school enrolment register, examination record, learner assessment, child-protection case file or official education census.

**Keep the instruments distinct:**
- **POP-DEM-01** provides household population totals and age bands. EDU-LIT-05 may use approved aggregate age bands as denominators but must not repeat the population count.
- **HH-FAM-02** describes household and family arrangements, not education outcomes.
- **YTH-13** will address youth-specific priorities and safeguarding. This instrument must not become a direct interview with children.
- **EMP-OCC-06** will cover employment and occupations; this instrument may record broad training interests but not detailed job histories.
- **INF-FAC-12** may inventory school buildings and facilities. EDU-LIT-05 focuses on access and learning participation, not structural inspection.
- **DIS-INC-09** has a separate necessity and privacy review. Do not ask for diagnoses or infer disability from school attendance or learning difficulty.

The VDC must approve the reference period, age bands, education-stage categories, local-language terminology, consent wording and reporting rules before fieldwork.

## 2. Respondent and administration rules

- The respondent must be an adult aged 18 or older who is sufficiently familiar with the household's general education circumstances, or an adult answering about their own learning.
- Do not interview children directly under this instrument. Do not ask a child to disclose attendance, literacy, disability, school performance or reasons for absence to an enumerator.
- An adult may provide broad household-level counts by approved age band and education stage only where they know the information. If uncertain, record “not known”; never estimate or pressure the respondent to guess.
- Do not collect names of learners, exact dates of birth, student numbers, examination identifiers, individual grades, disciplinary history, teacher assessments, photographs, exact home addresses or GPS coordinates.
- Do not request school reports, certificates, passwords, logins or copies of personal education records.
- Participation is voluntary. Refusal or skipping a question must not affect access to VDC services, school support, scholarships or other assistance.
- Do not identify, label or rank a household, learner, school or community as “illiterate”, “backward”, “failing” or “uneducated”.
- Questions about reading and writing must be self-reported. Enumerators must not test, embarrass or publicly assess a respondent.
- If a household-level count could identify a particular child or a very small group, do not record or publish that breakdown; use a broader approved category or suppress it.

## 3. Proposed definitions requiring approval

**Currently participating:** The person is enrolled in or regularly taking part in the stated learning programme during the VDC-approved reference period. The precise reference period must be configured before fieldwork.

**Education stage:** A broad, locally understandable stage of formal or non-formal learning. The VDC must approve a versioned mapping that does not assume every learner follows the same pathway.

**Adult literacy self-report:** An adult's own description of their ability to read and understand a short everyday text and to write a simple message in a language they use. This is not a formal literacy test or certification.

**Numeracy self-report:** An adult's own description of their comfort with everyday number tasks, such as counting, simple calculations or handling basic amounts. This is not a standardised assessment.

**Not currently participating:** A person is not taking part in a learning programme during the approved reference period. This answer alone does not establish the reason.

**Reference period:** A fixed period selected and displayed by the approved study configuration. Do not combine answers collected under different periods without an explicit methodological decision.

## 4. Questionnaire

### Section A — Study, respondent and consent

| ID | Question / field | Response type and options | Required / validation |
|---|---|---|---|
| EDU-A01 | VDC, study, questionnaire version, enumerator and reference period | System-generated approved study metadata | Required; no manual VDC/version override |
| EDU-A02 | Is the respondent an adult aged 18 or older? | Yes / No | Required; No stops the interview |
| EDU-A03 | Is the respondent sufficiently familiar with the household's general education circumstances, or answering about their own learning? | Yes / No / Not sure | Required; No or Not sure stops household questions and offers adult self-report only if appropriate |
| EDU-A04 | Has the respondent been told the purpose, voluntary nature, intended use and access rules? | Yes / No | Required; No stops |
| EDU-A05 | Does the respondent freely consent to this questionnaire? | Yes / No | Required; No stops and records no education answers |
| EDU-A06 | Which response mode is being used? | Household summary / Adult self-report | Required; controls which sections are displayed |

### Section B — Household learning participation summary

Ask only for broad counts. Do not create a named list or a person-by-person roster. The approved age bands should match the relevant population instrument where possible.

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| EDU-B01 | During the approved reference period, how many household members in each approved age band are currently participating in an early-learning programme? | Non-negative integer by approved age band / Not known / Prefer not to answer | Optional; integer bounds and consistency checks |
| EDU-B02 | How many household members in each approved age band are currently participating in primary-level learning? | Non-negative integer by approved age band / Not known / Prefer not to answer | Optional; do not require a count if respondent does not know |
| EDU-B03 | How many household members in each approved age band are currently participating in lower or upper secondary-level learning? | Non-negative integer by approved age band / Not known / Prefer not to answer | Optional; stage mapping must be locally approved |
| EDU-B04 | How many household members in each approved age band are participating in post-secondary, tertiary or professional education? | Non-negative integer by approved age band / Not known / Prefer not to answer | Optional; broad stage only |
| EDU-B05 | How many household members are currently participating in technical, vocational, apprenticeship or skills training? | Non-negative integer by approved age band / Not known / Prefer not to answer | Optional; categories may overlap with formal education and must be reported separately |
| EDU-B06 | How many household members are participating in adult or community learning programmes? | Non-negative integer / Not known / Prefer not to answer | Optional; adult learning only |
| EDU-B07 | Are any household members who would otherwise be expected to participate currently not participating? | Yes / No / Not known / Prefer not to answer | Optional; do not infer expected participation from age alone |
| EDU-B08 | If Yes, how many people are not currently participating, by approved broad age band? | Non-negative integer by age band / Not known / Prefer not to answer | Conditional on EDU-B07 = Yes; avoid small identifiable cells |
| EDU-B09 | Has participation changed during the approved reference period? | Increased / Decreased / No major change / Not known / Prefer not to answer | Optional; household-level perception, not an official trend estimate |

**Count validation:** The application must not force the sum of stage counts to equal the household population because people may participate in more than one type of learning and some counts may be unknown. Where the study needs mutually exclusive education-stage totals, it must define a separate, approved counting rule and prevent double counting. Record unknown and refusal separately from zero.

### Section C — Reasons for non-participation and access barriers

This section is asked only if EDU-B07 = Yes or the adult respondent wishes to describe a general access barrier. Do not attribute a reason to a named learner.

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| EDU-C01 | What broad factors make it difficult for household members to participate in learning? | Multi-select: cost of fees/materials; distance or transport; limited places; timetable; caring or household responsibilities; need to work; language of instruction; safety or route concerns; lack of suitable learning options; temporary interruption; other approved coded category; not known; prefer not to answer | Optional; neutral, non-judgmental wording |
| EDU-C02 | Is the main barrier different for adults and younger household members? | Adults; younger members; both; not sure; prefer not to answer | Optional; no named attribution |
| EDU-C03 | Are learning materials or suitable study space difficult to access? | Often / Sometimes / Rarely / No / Not known / Prefer not to answer | Optional; do not assess household wealth |
| EDU-C04 | Is transport or travel to a learning location a barrier? | Yes / No / Sometimes / Not known / Prefer not to answer | Optional; no exact route or location |
| EDU-C05 | Are there language or communication barriers to participating in learning? | Yes / No / Sometimes / Not known / Prefer not to answer | Optional; do not infer ethnicity, nationality or religion from language |
| EDU-C06 | Would flexible schedules, local classes or community learning options help? | Yes / No / Maybe / Not known / Prefer not to answer | Optional |

### Section D — Adult self-reported literacy and numeracy

This section is for the consenting adult respondent's own self-description only. It is not a test. It must not be completed by proxy for another person.

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| EDU-D01 | Would you like to answer optional questions about your own everyday reading and writing? | Yes / No / Prefer not to answer | Optional; No skips this section |
| EDU-D02 | In a language you use, how comfortable are you reading and understanding a short everyday message? | Very comfortable / Somewhat comfortable / Not comfortable / Not sure / Prefer not to answer | Optional; self-report only |
| EDU-D03 | In a language you use, how comfortable are you writing a simple everyday message? | Very comfortable / Somewhat comfortable / Not comfortable / Not sure / Prefer not to answer | Optional; self-report only |
| EDU-D04 | How comfortable are you with everyday number tasks, such as counting or simple calculations? | Very comfortable / Somewhat comfortable / Not comfortable / Not sure / Prefer not to answer | Optional; self-report only |
| EDU-D05 | In which language or languages would you prefer adult learning materials or classes? | Approved language list / Other coded option / No preference / Prefer not to answer | Optional; do not use language as a proxy for identity |
| EDU-D06 | Would you be interested in an adult literacy, numeracy or continuing-learning opportunity? | Literacy / Numeracy / Digital skills / Vocational skills / Other approved learning area / Not interested / Not sure / Prefer not to answer | Optional; multiple selections may be allowed |
| EDU-D07 | What learning format would be easiest for you to access? | Community class / Flexible evening or weekend class / Self-study materials / Mobile or digital learning / Workplace or practical learning / Other approved option / Not sure / Prefer not to answer | Optional |

### Section E — Community learning environment (respondent's general observations)

This section records perceptions, not an inspection or official rating of schools.

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| EDU-E01 | Are there learning opportunities in or reasonably accessible from the community? | Yes / No / Some / Not sure | Optional; broad perception |
| EDU-E02 | Which types of learning opportunities would be useful to the community? | Early learning support; foundational literacy/numeracy; school learning support; adult learning; vocational/technical training; digital skills; language learning; inclusive learning support; other approved option | Optional; multi-select |
| EDU-E03 | What improvements should the VDC prioritise when discussing education with relevant authorities or partners? | Learning materials; access/transport; safe access; adult learning; vocational opportunities; language support; facilities referral; teacher or programme availability; other approved coded priority; no suggestion; prefer not to answer | Optional; no promise of funding or delivery |
| EDU-E04 | Is there a specific education concern the respondent wishes to raise privately with an authorised VDC officer? | Yes / No | Optional; Yes creates a restricted follow-up task without collecting case details in this questionnaire |

### Section F — Enumerator checks and completion

| ID | Field | Response type and options | Required / validation |
|---|---|---|---|
| EDU-F01 | Were any answers estimated rather than known by the respondent? | Yes / No | Required; if Yes, identify affected question IDs, not learner identities |
| EDU-F02 | Were any questions skipped or declined? | System-derived from response states | Required; distinguish not asked, not known, not applicable and prefer not to answer |
| EDU-F03 | Was the respondent able to answer privately and without pressure? | Yes / No / Not sure | Required; No flags record for supervisor review and prevents sensitive follow-up |
| EDU-F04 | Enumerator quality note | Restricted coded note | Optional; no names, diagnoses or identifying narratives |
| EDU-F05 | Respondent confirms the interview is complete | Yes / No | Required; No leaves the interview incomplete and does not submit |

## 5. Skip logic and validation rules

1. A respondent under 18 cannot proceed; do not substitute a child interview.
2. If consent is declined, stop and do not save education answer payloads.
3. Household summary and adult self-report must be clearly distinguished in the record.
4. EDU-B questions may be skipped independently; “not known” is not zero.
5. EDU-C is shown only when non-participation or a general access-barrier discussion makes it relevant.
6. EDU-D is shown only when the adult respondent opts in. No proxy response is permitted.
7. EDU-E records community perceptions, not verified institutional facts.
8. Integer counts must be whole numbers greater than or equal to zero and within configured study bounds. Out-of-range values require correction or an explicit “not known” response, never silent truncation.
9. The system must preserve question eligibility and skip reasons so that denominators exclude questions not shown or not applicable.
10. If a response suggests a small identifiable group, the system must not create a public breakdown. Disclosure checks must consider linked tables and repeated queries, not only a single minimum-cell threshold.
11. No question may request a named learner, school ID, grade, examination score or personal education record.
12. Enumerators cannot change approved options or reference periods during an interview.

## 6. Data quality and review

- Store the questionnaire version, study reference period, response mode and approved age/stage category versions with each interview.
- Distinguish household counts from adult self-reports and community perceptions in every report.
- Do not combine “zero”, “not known”, “not asked”, “not applicable” and “prefer not to answer”.
- Check count values against the household's approved population summary only as a quality prompt, not as an automatic rejection; the population and education instruments may use different reference dates or categories.
- Detect likely duplicate submissions using study/assignment and idempotency controls, not names or student identifiers.
- Flag estimated answers and contradictory counts for supervisor review without asking enumerators to invent corrections.
- Corrections must preserve the original answer revision and record the reviewer, timestamp and reason.
- Any safeguarding concern or request for individual assistance must be referred through a separate approved VDC safeguarding process; do not record case details here.

## 7. Printable, digital and offline requirements

- Printable and digital forms must use identical question IDs, wording, response options, consent and skip logic.
- The printable version must not contain a named learner roster or a field for school/examination identifiers.
- If paper forms are used, store them securely, restrict access, transfer responses through an authorised process and follow an approved paper retention/destruction schedule.
- Do not store research answers in plaintext browser storage, ordinary localStorage, unprotected exports or device notifications.
- Protected offline collection remains disabled until encryption, device security, recovery, sync integrity, revocation and deletion requirements have been implemented and independently tested.
- If protected offline controls are unavailable, do not collect identifiable or sensitive education details offline. This draft is designed to minimise personal information but still requires approved secure handling.
- Enumerators must be trained to explain that this is voluntary VDC planning research, not a school registration or eligibility assessment.

## 8. Statistics and reporting

Subject to VDC approval, data-quality review and disclosure checks, the instrument may support:

- number and proportion of responding households reporting participation in broad learning stages;
- reported non-participation counts, with clear age-band and reference-period definitions;
- reported barriers to learning access;
- adult self-reported reading, writing and everyday numeracy comfort levels;
- adult interest in literacy, numeracy, digital or vocational learning;
- community-stated priorities for education planning.

Every statistic must state its unit, numerator, denominator, reference period and missing-data treatment. Household percentages must use responding eligible households as the denominator, not the entire village population unless a valid population frame and weighting method are separately approved.

Adult self-report must be labelled as self-reported comfort, not tested literacy or a certified literacy rate. Household proxy reports must not be presented as individually verified learner status. Stage counts may overlap; do not add them into a total number of learners unless an approved mutually exclusive rule prevents double counting.

Do not publish small age-band cells, rare learning situations or cross-tabulations that could identify a learner or household. Apply complementary suppression and repeated-query/differencing review. A minimum cell size alone does not guarantee confidentiality.

## 9. Privacy, access and retention

- Collect only broad household summaries and optional adult self-report needed for the approved planning purpose.
- Do not create named student or learner records under this instrument.
- Household-level raw responses are restricted; aggregate reports require review before wider VDC access or publication.
- Adult self-reported literacy information must not be used to shame, rank, exclude or determine eligibility for assistance.
- Access to raw records must be role-based, purpose-bound and audited. Enumerators should see only assigned interviews; aggregate viewers should see only approved aggregates.
- Do not link education responses to ethnicity, religion, health, disability, political opinion, named employment records or individual school records.
- Define retention and deletion periods through a formal VDC decision and applicable legal review; this draft does not invent a period.
- A request for correction or withdrawal must follow the approved privacy lifecycle and preserve only the minimum lawful audit evidence.

## 10. Decisions required before approval

The VDC must decide and document:

1. The specific planning purpose, study owner and intended users of the findings.
2. The approved reference period and age bands, consistent with POP-DEM-01 where practical.
3. The local education-stage and training-category mapping, including treatment of overlapping programmes.
4. Whether household proxy counts are necessary and how uncertainty will be recorded.
5. The approved local-language versions and neutral enumerator guidance.
6. Whether adult self-reported literacy and numeracy questions are needed; they may be omitted if not necessary.
7. The privacy classification, role access, retention period, withdrawal process and incident response.
8. The reporting denominators, suppression rules and approval authority for publication.
9. The separate safeguarding referral process for concerns raised during interviews.
10. Whether and how this instrument should be coordinated with education authorities and learning providers without disclosing raw household responses.

## 11. Approval and implementation status

- This is a questionnaire content draft only, not a VDC resolution, official census instrument or education assessment.
- No learner or household education data has been collected through this document.
- No direct interviews with minors are authorised.
- No printable field form, digital form, database schema, offline workflow, report or live application feature is certified by this draft.
- No real community data collection is authorised.

**Recommended approach:** use a low-detail adult household summary for community planning, keep adult literacy self-report optional, and do not create named learner records or directly interview children under this instrument.
