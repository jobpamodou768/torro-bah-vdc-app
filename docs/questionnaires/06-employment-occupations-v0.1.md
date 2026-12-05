# EMP-OCC-06 — Employment and Occupations Questionnaire

**Version:** Draft v0.1  
**Status:** Content draft only — not approved for fieldwork, not implemented as an app form, and not authorised for real-data collection.  
**Collection unit:** Adult person self-report where practical; limited household-level summary only where explicitly identified below.  
**Sensitivity:** Ordinary livelihood information with optional higher-risk items (work barriers and any income-related information). Do not collect exact personal earnings by default.

## 1. Purpose and scope

This instrument describes broad employment participation, occupational patterns, work arrangements, job-seeking, livelihood barriers and skills priorities to support VDC planning. It is intended to help identify community-level training, infrastructure and livelihood priorities. It is not a job-placement register, benefit-eligibility assessment, employer verification exercise or individual performance assessment.

**Primary outputs:** broad employment-status counts, occupational and sector distributions, seasonal-work patterns, reported barriers and community training priorities.

### Boundaries with other instruments

- **POP-DEM-01:** supplies approved population/age-band denominators; this instrument does not rebuild the population register.
- **HH-FAM-02:** household structure and care arrangements; this instrument asks only whether care responsibilities affect work access, without collecting family histories.
- **EDU-LIT-05:** education and learning participation; this instrument asks about work-related skills/training needs, not school attendance or literacy testing.
- **YTH-13:** youth-specific issues; do not interview minors directly under this instrument.
- **BUS-ENT-15:** detailed enterprise ownership, business structure, assets, sales, costs and revenue belong there. EMP-OCC-06 records a person's broad work status and occupation only.
- **AGR-LIV-07:** detailed farming, livestock and agricultural production belong there. This instrument may record agriculture as a broad work sector only.
- **DIS-INC-09 / HLT-WEL-08:** do not collect diagnoses, disability classifications or health details here.

## 2. Respondent eligibility, consent and administration

1. The preferred respondent is the adult worker answering about their own current or recent work.
2. A household respondent may provide a clearly marked proxy summary only for broad household counts when they have reliable knowledge and the VDC approves that proxy method. Do not present proxy answers as self-reports.
3. No direct interviews with children or minors. Do not ask a parent to provide a child's individual employment history.
4. Explain the purpose, voluntary nature, expected duration, confidentiality limits, intended uses and contact route for questions before starting.
5. Record consent using the approved consent process. A refusal must end the interview without penalty. Questions may be skipped; withdrawal must follow the approved process.
6. Do not promise employment, training places, grants, loans or other benefits based on participation.
7. Enumerators must not infer work status from clothing, appearance, residence, family role or hearsay.

## 3. Definitions and reference periods

Before field use, the VDC must approve a plain-language definition of **work** that recognises paid employment, self-employment, casual/seasonal work and unpaid contributing family work. Do not equate absence of wages with absence of work.

Recommended reference periods, subject to local review:
- **Current status:** the person's situation at the interview date, with a clearly stated short reference window for work activity.
- **Seasonal pattern:** the most recent completed agricultural or other locally relevant work cycle, identified by locally understandable dates or season names.
- **Job-seeking:** active search during a specified recent period, with the period printed on every version.

The final questionnaire must use one consistent approved reference period per indicator. Never mix current status and annual experience in one statistic without explicit definitions.

## 4. Questionnaire

### EMP-01 — Respondent and collection mode

- **Question:** Is this information about you, or are you answering as a household proxy?
- **Response:** `self_report` / `household_proxy`.
- **Required:** Yes.
- **Validation:** If proxy, record proxy mode and skip person-specific self-assessment questions. Do not record the respondent's name in the research dataset.
- **Enumerator note:** A proxy response is not equivalent to a worker's own answer.

### EMP-02 — Work activity in the reference period

- **Question:** During the stated reference period, did you do any work for pay, profit, family production or as a contributing family worker?
- **Response:** `yes` / `no` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Yes for self-report.
- **Validation:** A “yes” response opens EMP-03 to EMP-06. A “no” response opens EMP-07. “Not sure” and refusal remain distinct from “no”.
- **Enumerator note:** Include informal, casual, seasonal and self-employment where they meet the approved work definition. Do not count ordinary unpaid household care as employment unless the VDC-approved definition explicitly covers a recognised productive activity.

### EMP-03 — Main current work arrangement

- **Question:** Which option best describes your main work arrangement in the reference period?
- **Response options:** `employee` / `self_employed` / `casual_or_daily_work` / `seasonal_work` / `contributing_family_work` / `multiple_equal_work_arrangements` / `other_approved_category` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Conditional on EMP-02 = yes.
- **Validation:** If multiple arrangements, allow selection of more than one and separately identify the main arrangement only if the respondent can do so. Do not force a single answer where work is genuinely mixed.
- **Enumerator note:** Final category labels require local-language testing and VDC approval.

### EMP-04 — Broad occupation

- **Question:** What kind of work do you mainly do?
- **Response:** One broad occupation group from a versioned, VDC-approved category list, plus `other_approved_category` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Conditional on EMP-02 = yes.
- **Validation:** Do not enable free-text occupation by default. If a controlled “other” explanation is approved, screen it for names, employer details and identifying information before storage.
- **Enumerator note:** Do not hardcode an international classification or assume local categories. The category list and version must be approved before fieldwork.

### EMP-05 — Broad economic sector

- **Question:** Which broad area of economic activity best describes this work?
- **Response:** Versioned, locally reviewed broad sector list; include an appropriate `multiple_sectors` / `other_approved_category` / `not_sure` / `prefer_not_to_answer` option.
- **Required:** Conditional on EMP-02 = yes.
- **Validation:** Sector and occupation are separate dimensions. Do not treat a sector selection as proof of a specific occupation or enterprise.
- **Enumerator note:** Agriculture may be selected as a broad sector; production quantities and livestock details belong in AGR-LIV-07.

### EMP-06 — Work pattern and seasonality

- **Question:** Is this work usually regular throughout the year, seasonal, occasional/casual, or variable?
- **Response:** `regular_year_round` / `seasonal` / `occasional_casual` / `variable_or_multiple` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** If seasonal or variable, select the locally approved broad season(s) or months in which work is usually available.
- **Required:** Conditional on EMP-02 = yes.
- **Validation:** Month/season selection may be multiple. Distinguish “no work in this period” from unknown information.
- **Enumerator note:** Do not infer annual days worked or full-time/part-time status from seasonality alone.

### EMP-07 — Current situation when no work was reported

- **Question:** Which option best describes your current situation?
- **Response options:** `seeking_work_available` / `seeking_work_not_available` / `not_seeking_work` / `student_or_in_training` / `retired` / `household_care_or_other_unpaid_care` / `other_personal_situation` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Conditional on EMP-02 = no.
- **Validation:** “Other personal situation” must not invite diagnosis or sensitive personal histories. Do not use a category that implies medical incapacity.
- **Enumerator note:** Care work is important activity but should not be misclassified as paid employment. The person may also undertake unpaid productive work; clarify using the approved definition.

### EMP-08 — Job search and availability

- **Question:** If you are seeking work, have you taken any steps to look for work during the stated job-search reference period?
- **Response:** `yes` / `no` / `not_applicable` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** If yes, broad methods used: `asked_about_work` / `contacted_potential_employer` / `visited_workplace_or_market` / `used_notice_or_online_channel` / `other_approved_method`.
- **Required:** Conditional on EMP-07 = seeking work.
- **Validation:** Availability and job-search activity are distinct measures. Do not classify someone as unemployed solely from one answer unless the approved statistical definition supports it.
- **Enumerator note:** Do not collect names of employers, contacts, phone numbers or application documents.

### EMP-09 — Broad work location

- **Question:** Where is this work usually carried out?
- **Response:** `within_village` / `elsewhere_in_district` / `elsewhere_in_gambia` / `outside_gambia` / `varies_or_multiple_locations` / `prefer_not_to_answer`.
- **Required:** Optional for self-report.
- **Validation:** Do not collect exact worksite, GPS coordinates, travel route or employer address.
- **Enumerator note:** Use only the broadest geography needed for VDC planning.

### EMP-10 — Work-related skills and training

- **Question:** Would you like access to any work-related skills development or training?
- **Response:** `yes` / `no` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** If yes, choose up to three VDC-approved areas (for example, practical trade skills, agricultural techniques, business basics, digital skills, transport/logistics, craft skills or other locally validated areas).
- **Required:** Optional.
- **Validation:** Category list must be locally reviewed. Do not interpret interest as a formal application or guarantee of a place.

### EMP-11 — Barriers to finding or continuing work

- **Question:** What, if anything, makes it difficult for you to find work or continue the work you want?
- **Response:** Multiple choice from a VDC-approved list: `limited_training_or_skills` / `limited_tools_or_equipment` / `limited_startup_capital` / `transport_or_distance` / `limited_market_or_customer_access` / `seasonal_or_unreliable_demand` / `care_responsibilities` / `work_schedule` / `safety_or_accessibility_of_workplace` / `lack_of_information` / `other_approved_barrier` / `no_barrier_reported` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** “No barrier reported” cannot be selected with another barrier. “Other” free text is disabled by default. Avoid asking for health, disability, legal status, migration history, union membership or political affiliation.
- **Enumerator note:** Do not assume barriers apply to every person in a selected group.

### EMP-12 — Work hours or underemployment (optional)

- **Question:** Would you be willing to provide a broad estimate of the hours you usually work in a typical week during the stated reference period?
- **Response:** `approved_hour_range` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Disabled by default; enable only after a VDC-approved indicator definition and privacy review.
- **Validation:** Use ranges rather than exact schedules. Define how multiple jobs and seasonal variation are handled. Never infer underemployment from hours alone without an approved measure of desired and available additional work.
- **Enumerator note:** Do not ask for employer attendance records or precise daily routines.

### EMP-13 — Income information (not enabled in v0.1)

- **Status:** **Disabled.** No exact salary, wage, business revenue, debt, bank details, mobile-money details or payment records are collected by this instrument.
- **Possible future approach:** Only if a specific VDC planning purpose is documented and approved, consider broad optional ranges with a separate necessity and privacy assessment, clear reference period, non-response option and restricted access. Prefer aggregate livelihood measures that do not require personal income.
- **Gate:** Separate VDC decision, legal/privacy review, category approval, disclosure review and updated instrument version are mandatory before activation.

### EMP-14 — Enumerator quality check

- **Question/check:** Has the respondent understood the reference period and the difference between paid work, self-employment, seasonal/casual work and unpaid contributing family work?
- **Response:** `confirmed` / `clarification_given` / `unable_to_confirm`.
- **Required:** Yes for enumerator-administered interviews.
- **Validation:** If unable to confirm, flag the relevant answers for review; do not silently recode them.
- **Enumerator note:** Do not coach respondents toward a particular employment category.

## 5. Household proxy summary (separate optional schedule)

If the VDC approves proxy collection, a separate schedule may ask only for broad counts of adult household members in broad work-status categories. It must:
- identify the record as proxy-reported;
- avoid names, exact ages, employer details and individual occupation histories;
- allow unknown and declined counts;
- prevent double counting where a person has more than one work arrangement;
- not be combined with self-reported records as if collection modes were identical;
- be used only for clearly labelled descriptive summaries after the method is reviewed.

The proxy schedule is not a substitute for direct adult self-report and must not be enabled by default.

## 6. Derived statistics and interpretation rules

Potential indicators, subject to approved definitions:
- adults reporting any work in the defined reference period / eligible adult respondents with valid status;
- distribution of main work arrangement among adults reporting work;
- broad occupation and sector distributions among valid responses;
- seasonal/occasional work share among respondents reporting work;
- job-search activity among respondents who report seeking work;
- training interest and reported barrier distributions among respondents who answered those items.

Every published statistic must state:
1. numerator and denominator;
2. respondent universe and collection mode (self-report or proxy);
3. reference period and category-list version;
4. treatment of unknown, not applicable, refusal and missing responses;
5. whether multiple responses are permitted (percentages may exceed 100%);
6. limitations, including informal work, seasonality and proxy-report uncertainty.

Do not label the result an official unemployment rate unless a recognised definition, sampling design, eligibility universe, reference period and quality controls have been formally adopted and independently reviewed. A VDC convenience census or partial survey must be described accurately. Apply minimum-cell and complementary-suppression rules; protect against repeated-query and subgroup differencing. Never publish small identifiable occupational groups or personal records.

## 7. Privacy, access and retention

- No names, national identity numbers, phone numbers, exact employer/worksite, account details or precise location.
- No collection of political affiliation, union membership, religion, ethnicity, migration/legal status, health diagnosis or criminal history.
- No linkage to ETH-CULT-03, REL-INS-04, HLT-WEL-08 or DIS-INC-09.
- Personal income and hours are disabled/optional and require separate approval.
- Access should be purpose-limited; enumerators see only assigned interviews, reviewers see only what their approved role requires, and public users see only approved disclosure-reviewed aggregates.
- Retention and deletion periods must be decided by the VDC and implemented with auditability before real collection.
- Printable forms must be numbered and controlled; completed paper forms must be stored securely and transferred only by an approved process.
- Do not place raw answers in plaintext browser localStorage, device logs, analytics, screenshots or unprotected exports.

## 8. Printable, digital and offline parity requirements

The printable and digital versions must share identical question IDs, wording, category versions, required/optional status, skip logic and validation. The paper form must include the reference period and version on every page.

Digital requirements include:
- conditional display exactly matching the approved skip rules;
- separate values for zero, unknown, not applicable, refused and missing;
- prevention of contradictory selections;
- visible consent and withdrawal information;
- clear proxy/self-report marking;
- versioned occupation, sector, barrier and training categories;
- accessible language and enumerator instructions;
- auditable review and correction without overwriting prior approved records.

**Offline collection remains disabled** until encryption, device enrolment, secure key handling, sync integrity, conflict handling, device revocation, backup, deletion and recovery have been implemented and independently tested. No plaintext localStorage fallback is acceptable.

## 9. Decisions required before approval or fieldwork

The VDC must decide and document:
1. The legitimate planning purpose and intended users of each output.
2. Adult respondent eligibility and whether proxy household summaries are needed at all.
3. Exact work and reference-period definitions, including local seasonal calendar.
4. Locally understandable, versioned occupation and sector categories.
5. Job-search period and whether any labour-force indicator is appropriate.
6. Whether optional hours data is necessary and how underemployment would be defined.
7. Whether any income data is necessary; default is no collection.
8. Approved training and barrier categories, languages and accessibility arrangements.
9. Sampling/census method, non-response treatment and quality assurance.
10. Role access, retention, paper custody, withdrawal, disclosure and publication rules.
11. Whether and how the questionnaire will be piloted using synthetic or separately authorised data.

## 10. Approval and release checklist

- [ ] Purpose and indicator definitions approved by VDC.
- [ ] Respondent eligibility, consent and reference periods approved.
- [ ] Category lists reviewed with community members and translated/tested.
- [ ] Privacy and human-rights review completed.
- [ ] Income questions remain disabled unless separately authorised.
- [ ] Enumerator guidance and training completed.
- [ ] Printable/digital parity verified.
- [ ] Access, retention, audit, withdrawal and disclosure controls independently tested.
- [ ] Offline safeguards independently tested before any offline use.
- [ ] Controlled pilot and corrections documented.
- [ ] Formal VDC approval recorded with version and effective date.

**Current decision:** Draft v0.1 only. No approval, field test, app implementation certification or real-data collection is claimed.
