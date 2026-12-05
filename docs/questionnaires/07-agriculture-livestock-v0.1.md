# AGR-LIV-07 — Agriculture and Livestock Questionnaire

**Version:** Draft v0.1  
**Status:** Content draft only — not approved for fieldwork, not implemented as an app form, and not authorised for real-data collection.  
**Collection unit:** Adult farmer, livestock keeper or other adult directly knowledgeable about the agricultural activity.  
**Sensitivity:** Livelihood and resource-use information. Land, water access, animal-health and production details may be commercially or socially sensitive; collect only what is necessary.

## 1. Purpose and scope

This instrument records broad patterns in crop production, gardening, livestock keeping, agricultural inputs, seasonal activity, constraints and support priorities. It is intended to help the VDC understand community-level agricultural needs and plan appropriate infrastructure, training, resource management and development proposals.

It is not a land registry, title-verification exercise, farm inspection, veterinary diagnosis, subsidy application, credit assessment or promise of agricultural assistance.

**Potential outputs:** participation in crop and livestock activities; broad crop and animal categories; seasonal production patterns; access to irrigation and inputs; reported constraints; and community priorities.

### Boundaries with other instruments

- **POP-DEM-01 / HH-FAM-02:** population and household structure; this instrument does not create named household or worker rosters.
- **EMP-OCC-06:** broad employment and occupation status; this instrument records agricultural activity and production context.
- **BUS-ENT-15:** business registration, enterprise structure, assets, sales, costs and revenue belong there. AGR-LIV-07 does not collect detailed business accounts.
- **WAT-SAN-11:** household/community water access and sanitation; this instrument asks only about water used for agricultural activity and its broad reliability.
- **ENV-NAT-16:** wider environmental and natural-resource conditions; this instrument records only activity-specific observations needed for agriculture and livestock planning.
- **VIL-AST-19:** VDC/community-owned assets; privately used farm tools or livestock are not automatically VDC assets.
- **NEE-PRI-18:** overall community priorities; this instrument records agriculture-specific priorities only.

## 2. Respondent eligibility, consent and administration

1. Interview an adult who personally undertakes or has reliable direct knowledge of the agricultural activity.
2. If the respondent has no crop or livestock activity, record that accurately and skip the relevant sections. Do not treat “no activity” as missing data.
3. Do not interview minors directly or collect children's names, labour details or individual work histories.
4. Explain purpose, voluntary participation, intended use, confidentiality limits, retention and withdrawal before starting. Obtain consent through the approved process.
5. A respondent may skip any question or stop without penalty. Do not imply that answers affect access to land, water, inputs, grants, services or assistance.
6. Do not verify land rights, resolve boundary disputes or ask enumerators to inspect farms or animals.
7. Do not record names of landowners, neighbouring farmers, suppliers, buyers or persons involved in disputes.

## 3. Definitions and reference periods

The VDC must approve plain-language definitions before fieldwork:
- **Agricultural activity:** crop cultivation, home gardening, horticulture or other locally relevant crop production.
- **Livestock activity:** keeping or raising locally relevant domesticated animals. The approved category list must be reviewed locally.
- **Agricultural season:** locally recognised season or production cycle, with start/end references explained consistently.
- **Reference period:** current or most recently completed agricultural season, stated on the form. Do not combine current-season estimates with last-year results without labelling the difference.
- **Production unit:** use a locally understandable unit only after its definition and conversion rules are approved. Never silently convert local units into standard units.

Where respondents do not know an answer, record “not sure”; do not estimate on their behalf.

## 4. Questionnaire

### AGR-01 — Respondent and activity role

- **Question:** Which best describes your connection to the agricultural activity you are answering about?
- **Response:** `person_who_carries_out_activity` / `person_who_manages_activity` / `household_member_with_direct_knowledge` / `group_or_cooperative_representative` / `other_approved_role` / `not_sure`.
- **Required:** Yes.
- **Validation:** If the respondent is a group representative, record the group as a broad approved type only; do not collect member names.
- **Enumerator note:** Do not assume the household head owns or manages the farm.

### AGR-02 — Crop or garden activity

- **Question:** During the stated reference period, did you or the group you represent cultivate crops, maintain a garden or undertake another crop-growing activity?
- **Response:** `yes` / `no` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Yes.
- **Validation:** “No” skips AGR-03 to AGR-09 unless the respondent separately reports livestock activity at AGR-10. “Not sure” and refusal are not equivalent to “no”.
- **Enumerator note:** Include household gardens where they meet the approved definition.

### AGR-03 — Broad crop categories

- **Question:** Which broad types of crops were cultivated during the reference period?
- **Response:** Multiple selections from a locally reviewed, versioned list, such as locally relevant cereals, legumes, vegetables, fruits, roots/tubers, tree crops or other approved categories; plus `other_approved_category` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Conditional on AGR-02 = yes.
- **Validation:** The final list must be locally reviewed; examples are not a pre-approved crop catalogue. Do not infer a crop from location or season.
- **Enumerator note:** Avoid collecting exact plot locations or crop varieties unless a separate approved purpose requires them.

### AGR-04 — Main production purpose

- **Question:** What was the main purpose of the crop activity?
- **Response:** `mainly_household_use` / `mainly_sale_or_exchange` / `both_household_use_and_sale` / `seed_or_other_productive_use` / `other_approved_purpose` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Conditional on AGR-02 = yes.
- **Validation:** Multiple purposes may apply; allow a secondary purpose if needed. Do not infer sales volume or income.
- **Enumerator note:** Detailed sales, revenue and business records belong in BUS-ENT-15.

### AGR-05 — Cultivated area (optional)

- **Question:** Can you provide a broad estimate of the total area cultivated during the reference period?
- **Response:** Approved area ranges and locally understood units; `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional; disabled until units and conversion rules are approved.
- **Validation:** Record the unit and category-list version. Do not request GPS coordinates, exact boundaries, title documents or neighbouring plot details.
- **Enumerator note:** This is a respondent estimate, not a land survey or proof of ownership.

### AGR-06 — Land access arrangement (optional)

- **Question:** Which broad arrangement best describes how the land used for this activity was accessed?
- **Response:** `owned_or_family_land_as_reported` / `borrowed_or_shared_with_permission_as_reported` / `rented_or_leased_as_reported` / `community_or_group_land_as_reported` / `other_approved_arrangement` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** These are respondent descriptions only. Do not infer legal ownership, title, inheritance rights or validity of an agreement. Do not collect names, documents, rent amounts or dispute narratives.
- **Enumerator note:** If a dispute is raised, do not investigate or record identifying details; direct the person to an appropriate independent process only if the VDC has an approved referral procedure.

### AGR-07 — Water and irrigation for crop activity

- **Question:** What broad water source or method was used for the crop activity?
- **Response:** Multiple selections from locally reviewed options such as rainfall, stored rainwater, borehole, well, surface water, piped supply, other approved source; and methods such as manual watering or an approved irrigation method.
- **Follow-up:** Was water availability during the reference period `usually_sufficient` / `sometimes_insufficient` / `often_insufficient` / `not_applicable` / `not_sure` / `prefer_not_to_answer`?
- **Required:** Optional; water source and reliability are separate questions.
- **Validation:** Do not collect another person's private water-access details or exact infrastructure coordinates. Do not assume a source is safe for drinking.
- **Enumerator note:** Drinking-water and sanitation conditions belong in WAT-SAN-11.

### AGR-08 — Agricultural inputs and equipment

- **Question:** Which broad inputs or equipment were used or needed for this crop activity?
- **Response:** Multiple selections from a locally approved list: seed/planting material, hand tools, farm machinery, soil improvement materials, approved crop-protection products, storage materials, transport, other approved item; plus `none` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** Were any important inputs difficult to access? `yes` / `no` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Do not request pesticide brands, quantities, mixing instructions or unsafe handling practices in this general community questionnaire. Detailed technical assessment requires a qualified agricultural professional.
- **Enumerator note:** “Needed” is a reported need, not a verified technical recommendation.

### AGR-09 — Crop output and losses (optional)

- **Question:** How would you describe the crop result for the reference period?
- **Response:** `no_harvest` / `below_expectation` / `about_as_expected` / `above_expectation` / `not_yet_harvested` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** Were there broad factors that affected the result? Select from approved options such as rainfall variability, water shortage, pests or crop disease reported by respondent, input access, labour availability, storage, transport or other approved factor.
- **Required:** Optional.
- **Validation:** This is a perception-based response, not a measured yield. Do not calculate yield without reliable production quantity, area, unit conversion and reference-period data.
- **Enumerator note:** Do not diagnose crop disease or recommend chemical treatment.

### AGR-10 — Livestock activity

- **Question:** During the stated reference period, did you or the group you represent keep or raise livestock?
- **Response:** `yes` / `no` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Yes.
- **Validation:** If “no”, skip AGR-11 to AGR-14. If “yes”, continue.
- **Enumerator note:** Do not collect animal-owner names or identify individual animals.

### AGR-11 — Broad livestock categories

- **Question:** Which broad types of livestock were kept during the reference period?
- **Response:** Multiple selections from a locally reviewed list (for example, locally relevant cattle, small ruminants, poultry or other domesticated livestock); plus `other_approved_category` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Conditional on AGR-10 = yes.
- **Validation:** The list must be locally reviewed and versioned. Do not infer species or ownership from observation alone.
- **Enumerator note:** Do not include wildlife or protected species; questions about wildlife belong in ENV-NAT-16 and must follow applicable safeguards.

### AGR-12 — Main livestock purpose

- **Question:** What are the main purposes for keeping these animals?
- **Response:** Multiple selections from approved options such as household food, sale/exchange, breeding, work/transport, cultural or community purpose, other approved purpose; plus `not_sure` / `prefer_not_to_answer`.
- **Required:** Conditional on AGR-10 = yes.
- **Validation:** Multiple purposes may apply. Do not infer household wealth or commercial scale.
- **Enumerator note:** Detailed livestock enterprise income and sales belong in BUS-ENT-15.

### AGR-13 — Animal care and service access

- **Question:** During the reference period, was it possible to access the animal-care or veterinary support you considered necessary?
- **Response:** `usually_accessible` / `sometimes_difficult` / `not_accessible` / `no_support_needed` / `not_sure` / `prefer_not_to_answer`.
- **Follow-up:** Broad access barriers: distance, cost, availability, transport, information, other approved barrier.
- **Required:** Optional.
- **Validation:** Do not ask for human health information. Do not diagnose animal illness, identify suspected disease outbreaks publicly or collect treatment records. A credible urgent animal-health concern should follow an approved referral to qualified veterinary authorities.
- **Enumerator note:** This question measures reported access, not service quality or veterinary diagnosis.

### AGR-14 — Livestock losses or constraints (optional)

- **Question:** Were there significant challenges affecting livestock during the reference period?
- **Response:** Multiple selections from locally approved broad categories such as feed or grazing access, water access, animal-care service access, shelter, theft or security concern, market access, weather-related stress, other approved factor; plus `none_reported` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Do not collect names of suspected persons, exact grazing routes, sensitive security details or unverified disease claims. “None reported” cannot be selected with another challenge.
- **Enumerator note:** Do not treat a reported loss as independently verified.

### AGR-15 — Seasonal activity calendar

- **Question:** During which locally recognised seasons or months does the crop or livestock activity usually require the most work or support?
- **Response:** Multiple selections from a VDC-approved local seasonal calendar; include `varies_by_year` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** The calendar must have a documented version and locally understandable labels. Do not assume all activities follow the same seasonal pattern.
- **Enumerator note:** Distinguish a respondent's usual pattern from a forecast.

### AGR-16 — Main agricultural constraints

- **Question:** What are the most important difficulties affecting the agricultural activity?
- **Response:** Select up to three from a locally approved list: water availability, land access (as reported), inputs/tools, labour availability, skills/information, storage, transport/roads, market access, animal-care services, crop/livestock losses, weather variability, other approved factor; plus `none_reported` / `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** “None reported” cannot be combined with a difficulty. Do not collect names, allegations, precise land disputes or sensitive security details.
- **Enumerator note:** Prioritisation is the respondent's view, not a technical ranking.

### AGR-17 — Support and development priorities

- **Question:** Which types of support would be most useful for improving the agricultural activity?
- **Response:** Select up to three from a VDC-approved list: water/irrigation infrastructure, storage, tools/equipment, training/extension, animal-care access, transport, market information/access, climate-resilience measures, cooperative/group support, other approved priority; plus `not_sure` / `prefer_not_to_answer`.
- **Required:** Optional.
- **Validation:** Do not promise funding or delivery. Record priorities as reported needs, not approved projects.
- **Enumerator note:** Any project proposal requires separate feasibility, environmental, social, cost and approval processes.

### AGR-18 — Enumerator completion and quality check

- **Question/check:** Has the respondent understood the reference period, the distinction between crop and livestock activity, and the fact that land-access responses are not legal verification?
- **Response:** `confirmed` / `clarification_given` / `unable_to_confirm`.
- **Required:** Yes for enumerator-administered interviews.
- **Validation:** If unable to confirm, flag relevant answers for review; do not silently recode.
- **Enumerator note:** Do not coach respondents toward a preferred answer.

## 5. Optional group or cooperative response

A group may respond only through a representative whose authority to speak for the group is clear and voluntarily confirmed. The record must be labelled **group-reported**, not individual or household data. Do not collect membership lists, personal contacts, member-level land holdings, individual production or financial records. Group-level reporting must not be merged with household self-reports without a separately approved method.

## 6. Derived statistics and interpretation rules

Potential indicators, only after definitions and data quality are approved:
- proportion of eligible respondents reporting crop activity in the defined reference period;
- broad distribution of crop categories among respondents reporting crop activity;
- proportion reporting each broad land-access arrangement (as self-described, not legal status);
- proportion reporting agricultural water insufficiency;
- proportion reporting livestock activity and broad livestock categories;
- distribution of reported access to animal-care services;
- frequency of reported constraints and support priorities;
- seasonal activity patterns by approved season.

Every statistic must specify:
1. numerator, denominator and respondent universe;
2. self-report, household proxy or group-report collection mode;
3. reference period and seasonal-calendar version;
4. category-list and local-unit versions;
5. treatment of unknown, not applicable, refusal and missing answers;
6. whether multiple responses are permitted (percentages may exceed 100%);
7. whether a result is measured, estimated or perception-based;
8. limitations, including recall error, seasonal variation, non-response and proxy uncertainty.

Do not calculate crop yields from qualitative response categories. Do not compare quantities recorded in different local units unless a documented conversion method has been approved and validated. Do not present self-reported land access as land ownership or title. Do not infer food security, household income or wealth from crop/livestock participation alone. Apply minimum-cell and complementary-suppression rules and protect against repeated-query or subgroup differencing. Do not publish small identifiable groups, rare livestock combinations or sensitive location-level patterns.

## 7. Privacy, access and retention

- Do not collect names of landowners, neighbouring farmers, buyers, suppliers or alleged wrongdoers.
- Do not collect national identity numbers, phone numbers, bank/payment details, exact plot boundaries, GPS coordinates, title documents or precise worksite locations.
- Do not collect detailed sales, costs, debt, household income or exact animal/crop asset valuations in this instrument.
- Do not record unverified disease allegations or information that could expose a respondent to retaliation, theft or land conflict.
- Do not collect political affiliation, union membership, religion, ethnicity, migration/legal status, human health diagnoses or criminal history.
- Access must be purpose-limited. Enumerators see only assigned interviews; reviewers receive only the information their approved role requires; public users receive only approved disclosure-reviewed aggregates.
- Retention, correction, withdrawal and deletion periods must be decided by the VDC and implemented with auditable controls before real collection.
- Paper forms must be version-controlled, securely stored, transported and destroyed under an approved records procedure.
- Never place raw answers in plaintext browser localStorage, device logs, analytics, screenshots or unprotected exports.

## 8. Printable, digital and offline parity requirements

Printable and digital versions must use identical question IDs, wording, category versions, required/optional status, reference periods, skip logic and validation. Every page must show instrument version and reference period.

Digital requirements:
- crop and livestock branches operate independently;
- “no activity”, unknown, not applicable, refusal and missing remain distinct;
- multiple-response limits and mutually exclusive options are enforced;
- local categories, seasonal calendars and measurement units are versioned;
- self-report, proxy and group-report modes remain distinguishable;
- corrections and reviews are auditable and do not silently overwrite approved history;
- sensitive free text remains disabled unless separately authorised and screened.

**Offline collection remains disabled** until encryption, device enrolment, secure key handling, sync integrity, conflict handling, device revocation, backup, deletion and recovery have been implemented and independently tested. No plaintext localStorage fallback is acceptable.

## 9. Decisions required before approval or fieldwork

The VDC must decide and document:
1. The precise planning purpose and which outputs are genuinely needed.
2. Eligible respondents and whether household proxy or group responses are necessary.
3. Locally relevant crop and livestock categories and their version owner.
4. Reference periods, local seasons and seasonal-calendar maintenance.
5. Whether cultivated-area estimates are necessary and which local units/conversions are valid.
6. Whether land-access information is necessary; default is optional and descriptive only.
7. Which agricultural water sources and reliability categories are appropriate.
8. Whether input/equipment categories require qualified technical review.
9. Whether any production quantity data is necessary; if so, units, sampling and quality assurance.
10. Safe procedures for animal-health concerns and referral to qualified services.
11. Sampling/census method, non-response handling and enumerator training.
12. Access permissions, retention, paper custody, withdrawal, disclosure and publication rules.
13. Whether and how a controlled pilot will be conducted using synthetic or separately authorised data.

## 10. Approval and release checklist

- [ ] Planning purpose and indicator definitions approved by VDC.
- [ ] Respondent eligibility, consent and reference periods approved.
- [ ] Crop/livestock categories and seasonal calendar locally reviewed and versioned.
- [ ] Local measurement units and any conversions independently checked.
- [ ] Land-access wording reviewed to prevent legal/title implications.
- [ ] Animal-health referral process agreed with qualified service providers.
- [ ] Privacy and human-rights review completed.
- [ ] Printable/digital parity and skip logic verified.
- [ ] Access, retention, audit, withdrawal and disclosure controls independently tested.
- [ ] Offline safeguards independently tested before any offline use.
- [ ] Controlled pilot and corrections documented.
- [ ] Formal VDC approval recorded with version and effective date.

**Current decision:** Draft v0.1 only. No approval, field test, app implementation certification or real-data collection is claimed.
