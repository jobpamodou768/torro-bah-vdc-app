# Questionnaire 01 — Population and Demographics

**Instrument ID:** `POP-DEM-01`  
**Version:** `0.1-draft`  
**Status:** DRAFT FOR VDC REVIEW — NOT APPROVED FOR FIELDWORK  
**Module:** Research, Statistics & Community Intelligence  
**Unit of collection:** Household-level summary; no named person roster  
**Data class:** Restricted community research data; outputs require disclosure review

## 1. Purpose and boundaries

This questionnaire is intended to establish a consistent, de-identified picture of the population normally resident in a community: the number of usual residents, broad age structure, temporary absence, and aggregate population movement.

It is deliberately separate from the **Households / Families** questionnaire, which will cover family relationships, household arrangements and living conditions. It does not collect names, telephone numbers, exact dates of birth, identity-document numbers, exact household coordinates, medical diagnoses, ethnicity or religion.

This is a proposed instrument. The VDC must approve the operational definition of a usual resident, the reference period, the geographic grouping list, the respondent/consent wording and any optional demographic breakdown before it is used.

## 2. Respondent and administration rules

- Respondent: an adult aged 18 or older who is sufficiently familiar with the household's usual-resident count.
- Do not interview a child directly under this instrument. A separate child-protection and consent protocol would be required before any research involving direct interviews with minors.
- Ask about household totals, not names or a person-by-person roster.
- If the respondent is unsure, record **unknown / not stated** rather than asking them to guess.
- Do not pressure anyone to answer. A question may be skipped or declined without penalty.
- If consent is declined, stop the interview and retain only the minimum non-identifying refusal event needed for study accounting.
- The instrument is not a civil registration exercise and must not be presented as an official census.

## 3. Proposed definitions requiring approval

### Usual resident

**Proposed working definition:** a person whose normal home is in the household and who has lived there for at least six months, or intends to live there for at least six months. A usual resident who is temporarily away for work, education, medical care or travel remains included if the household still regards that household as their normal home.

This definition is a draft only. Before publication, the VDC must decide whether it is suitable for local circumstances and ensure the same definition is used in every household questionnaire and report.

### Reference period

Use the 12 months immediately before the interview date for movement and vital-event questions. The application should calculate and store the reference-period dates; enumerators should not invent or manually alter them.

### Geographic grouping

Use a VDC-approved list of broad zones/settlement areas. Do not collect GPS coordinates or free-text directions to a particular home in this instrument. If no approved zone list exists, record the geographic grouping as **not configured** and do not improvise one.

## 4. Questionnaire

The application should display one question at a time on mobile, while the printable form groups the same questions under the sections below. All response fields must support **not known**, **prefer not to answer** where relevant, and **not applicable** where specified. These dispositions must not be silently converted to zero.

### Section A — Interview control and consent

| ID | Question / field | Response type and options | Required / validation |
|---|---|---|---|
| POP-A01 | Study, instrument version, VDC, enumerator, interview date and household code | System-generated metadata | Required; immutable after submission; no names in the household code |
| POP-A02 | Broad community zone / settlement area | Approved VDC dropdown; “not configured” | Required only after an approved zone list exists; no exact address or GPS |
| POP-A03 | Who is answering? | Adult household representative; adult individual; other (explain only if study permits) | Required; this household instrument continues only for an adult household representative |
| POP-A04 | Has the approved study purpose, voluntary nature, privacy limits and withdrawal process been explained? | Yes / No | Required; “No” stops the interview |
| POP-A05 | Does the respondent freely consent to this interview? | Yes / No | Required; “No” stops the interview; no answer payload may be saved |
| POP-A06 | Is the respondent comfortable answering household population totals? | Yes / No / Unsure | Required; “No” or “Unsure” allows the interview to stop without penalty |

### Section B — Household population total

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| POP-B01 | How many people usually live in this household and regard it as their normal home, using the approved definition? | Non-negative whole number | Required; minimum 1 for a completed household interview; do not include visitors who do not usually live here |
| POP-B02 | Are any usual residents temporarily away today but still part of this household? | Yes / No / Not sure | Required |
| POP-B03 | If yes, how many usual residents are temporarily away? | Non-negative whole number | Conditional on POP-B02 = Yes; must not exceed POP-B01 |
| POP-B04 | Are there any people staying here temporarily who do not usually live in this household? | Yes / No / Not sure | Required |
| POP-B05 | If yes, how many temporary visitors are staying here? | Non-negative whole number | Conditional on POP-B04 = Yes; visitors are not added to the usual-resident total |

### Section C — Age structure (household totals only)

**Enumerator instruction:** ask for the number of usual residents in each age band. Do not record names, exact birth dates or a named roster. If the household cannot determine a person's age band, use “age not known” rather than guessing.

| ID | Age band | Response type | Required / validation |
|---|---|---|---|
| POP-C01 | Under 5 years | Non-negative whole number | Required; count only usual residents |
| POP-C02 | 5–9 years | Non-negative whole number | Required |
| POP-C03 | 10–14 years | Non-negative whole number | Required |
| POP-C04 | 15–17 years | Non-negative whole number | Required |
| POP-C05 | 18–24 years | Non-negative whole number | Required |
| POP-C06 | 25–34 years | Non-negative whole number | Required |
| POP-C07 | 35–44 years | Non-negative whole number | Required |
| POP-C08 | 45–54 years | Non-negative whole number | Required |
| POP-C09 | 55–64 years | Non-negative whole number | Required |
| POP-C10 | 65 years and over | Non-negative whole number | Required |
| POP-C11 | Age band not known | Non-negative whole number | Required; may be zero |

**Validation:** the sum of POP-C01 through POP-C11 must equal POP-B01. If it does not, show the difference and ask the respondent to review the totals. Do not silently adjust any answer. A manager may allow an explicitly recorded incomplete age breakdown only under a study rule approved before fieldwork.

### Section D — Population movement in the previous 12 months

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| POP-D01 | Did anyone become a usual resident of this household during the reference period? | Yes / No / Not sure | Required |
| POP-D02 | If yes, how many people became usual residents? | Non-negative whole number | Conditional on Yes; count only people who meet the approved usual-resident definition |
| POP-D03 | Did anyone who was a usual resident leave this household and cease to be a usual resident during the reference period? | Yes / No / Not sure | Required |
| POP-D04 | If yes, how many people ceased to be usual residents? | Non-negative whole number | Conditional on Yes; do not record names or destinations |
| POP-D05 | Is the household aware of any usual resident who is temporarily away for an extended period? | Yes / No / Not sure | Required; use the same approved usual-resident definition |
| POP-D06 | If yes, how many? | Non-negative whole number | Conditional on Yes; must not exceed POP-B03 |

### Section E — Aggregate vital events (optional and subject to VDC approval)

These questions are more sensitive and may be omitted entirely from the first approved release. If the VDC approves them, collect counts only; do not ask for names, dates, causes, diagnoses, pregnancy details or identifying descriptions.

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| POP-E01 | During the previous 12 months, were there any births to people who were usual members of this household? | Yes / No / Prefer not to answer | Optional; if not approved, hide this section |
| POP-E02 | If yes, how many births? | Non-negative whole number | Conditional on Yes; count only |
| POP-E03 | During the previous 12 months, did any usual member of this household die? | Yes / No / Prefer not to answer | Optional; if not approved, hide this section |
| POP-E04 | If yes, how many deaths? | Non-negative whole number | Conditional on Yes; count only; never ask cause of death |

### Section F — Completion and quality check

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| POP-F01 | Was the household population total reviewed with the respondent before submission? | Yes / No | Required |
| POP-F02 | Is any answer an estimate rather than a number the respondent knows with confidence? | No; Yes — some totals; Yes — most totals | Required; preserve estimate flag |
| POP-F03 | Is there any non-identifying note about a counting difficulty? | Optional short text, maximum 300 characters | No names, phone numbers, exact addresses, health details or identifying narratives; redact/reject unsafe content |
| POP-F04 | Enumerator confirms no names, phone numbers, exact coordinates or identifying details were entered | Yes / No | Required; “No” blocks submission pending correction |

## 5. Branching and validation rules

1. POP-A05 = No: stop; do not show population questions or save answers.
2. POP-A06 = No or Unsure: offer a respectful stop; do not pressure the respondent.
3. POP-B02 = No: POP-B03 is not applicable, not zero unless the respondent confirms none.
4. POP-B04 = No: POP-B05 is not applicable.
5. POP-D01 = No: POP-D02 is not applicable.
6. POP-D03 = No: POP-D04 is not applicable.
7. POP-D05 = No: POP-D06 is not applicable.
8. POP-E01 and POP-E03 are hidden unless the VDC has approved the optional vital-events section for this study.
9. Age-band totals must reconcile to the household total; any discrepancy is shown to the respondent and recorded as unresolved if it cannot be corrected.
10. All counts are whole numbers, never negative, and are not silently rounded.
11. A “not known”, “prefer not to answer” or “not applicable” state remains distinct from numeric zero.
12. The server must repeat every critical validation; browser-side checks are for usability only.

## 6. Statistics this instrument can support

Subject to the study design and disclosure review, this instrument can support:

- number of households interviewed and coverage status;
- total usual residents represented in completed household records;
- population distribution by the approved age bands;
- average household population size, where the sampling/enumeration method supports that calculation;
- counts of temporary absences and temporary visitors;
- aggregate household population inflow/outflow over the reference period;
- optional aggregate birth/death counts only if the VDC approves the section and disclosure review permits release.

**Do not** extrapolate the sample total to a village population estimate unless the study has an approved enumeration or sampling design, known coverage and documented limitations. A household survey count is not automatically a complete village population count.

## 7. Privacy, retention and publication controls

- No personal names, phone numbers, exact dates of birth, identity numbers, exact coordinates or named household roster.
- Household code must be random or system-generated and must not encode a name, phone number or location.
- Restrict household-level records to authorised research roles; aggregate-only viewers receive only approved aggregate snapshots.
- Use encrypted offline storage only after the separate key lifecycle, device revocation and recovery controls are implemented and tested.
- Record consent and restricted access events without storing unnecessary personal details in logs.
- Keep optional vital-event counts disabled until the VDC approves the purpose and retention rule.
- Do not publish small-zone or small-cell breakdowns that could identify a household. The current minimum-cell control is only one safeguard; repeated-query differencing remains a separate publication blocker.
- Apply the approved retention schedule and withdrawal process; this instrument does not authorise indefinite retention.

## 8. Printable and digital form behaviour

The digital version should:
- display the consent section first and stop immediately when consent is declined;
- show conditional questions only when their parent answer requires them;
- display the age-band total and household-total difference without changing answers automatically;
- preserve zero, unknown, declined and not-applicable as different values;
- allow an enumerator to pause an interview safely;
- keep the respondent's answers out of localStorage and ordinary logs;
- remain unavailable for real offline collection until encrypted storage and key recovery are approved and tested.

The printable version should:
- include the same question IDs, wording, options, definitions and skip instructions;
- provide one clearly labelled field for each answer;
- show the consent statement and stop rule before any demographic questions;
- include the instrument version, study code and page numbering;
- avoid printing household names or personal contact details;
- be marked **DRAFT — NOT APPROVED FOR FIELDWORK** until formally approved.

## 9. Decisions required before field testing

1. Approve or revise the six-month usual-resident definition.
2. Approve the broad zone/settlement list and who may maintain it.
3. Decide whether the optional births/deaths section is necessary, lawful and ethically appropriate; default is disabled.
4. Decide whether any sex/gender breakdown is necessary. It is deliberately absent from this draft pending a clear purpose, voluntary self-report design and privacy review.
5. Approve the consent wording, respondent eligibility and withdrawal procedure.
6. Approve the reference period and how partial/estimated age totals are reported.
7. Approve the sampling or complete-enumeration method before any village-wide population total is claimed.
8. Approve access roles, retention period and disclosure rules for household-level records.

**Approval status:** No VDC approval, field test, real data collection or publication is claimed. This is the first questionnaire draft in the 20-instrument catalogue.
