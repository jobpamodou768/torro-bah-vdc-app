# Questionnaire 02 — Households and Family Arrangements

**Instrument ID:** `HH-FAM-02`  
**Version:** `0.1-draft`  
**Status:** DRAFT FOR VDC REVIEW — NOT APPROVED FOR FIELDWORK  
**Module:** Research, Statistics & Community Intelligence  
**Unit of collection:** Household-level arrangement summary; anonymous member slots only  
**Data class:** Restricted community research data; outputs require disclosure review

## 1. Purpose and boundaries

This instrument describes how a household is organised: who considers the dwelling their normal household, how people are related to an adult household reference person, whether more than one family unit shares the household, how care and shared responsibilities are arranged, and whether household members live across more than one dwelling.

It is not a population census, family genealogy, civil-status register or housing-condition inspection.

**Keep the instruments separate:**
- **Population / Demographics (POP-DEM-01)** counts usual residents and reports age-band totals. This instrument does not repeat its population totals or age-distribution questions.
- **Housing / Living Conditions (HOU-LIV-10)** assesses dwelling structure, tenure, crowding, facilities and physical conditions. This instrument does not score building quality or collect detailed housing materials.
- **Health / Welfare (HLT-WEL-08)** and **Disability / Inclusion (DIS-INC-09)** have separate necessity and access reviews. This instrument does not collect diagnoses, disability details or clinical care histories.

The VDC must approve household membership definitions, relationship categories, reference period, consent language and any family-structure breakdown before fieldwork.

## 2. Respondent and administration rules

- Respondent must be an adult aged 18 or older who is sufficiently familiar with the household's arrangements.
- Do not interview children directly. Any direct research with minors requires a separately approved child-protection, assent and guardian-consent protocol.
- Do not record names, phone numbers, exact dates of birth, identity numbers, exact addresses, GPS coordinates or named family histories.
- Use a system-generated household code and temporary anonymous member-slot numbers (for example, M01, M02). These are not identity numbers and must not be linkable to names.
- Ask only about arrangements necessary for the approved study purpose. Do not pressure respondents to disclose conflict, separation, adoption, guardianship, intimate relationships or other sensitive circumstances.
- Unknown, declined, not applicable and zero are distinct responses. Never convert one into another.
- If consent is declined or withdrawn, stop the interview and do not retain the substantive answer payload.

## 3. Proposed definitions requiring VDC approval

### Household

**Proposed working definition:** one person or a group of people who normally live together in the same dwelling or dwelling compound and share at least some common arrangements for food, daily living or household resources. People in the same compound may constitute separate households if they organise these arrangements separately.

This is a draft operational definition, not an official legal definition. The VDC must approve or revise it and apply it consistently.

### Family unit

**Proposed working definition:** one or more people within a household who identify themselves as belonging to the same family arrangement. A household may contain one or more family units, and not every household member must be related by blood or marriage.

Do not require respondents to disclose sensitive legal or intimate details to establish a family unit.

### Household reference person

The adult whom the respondent identifies as the person used to describe household relationships for this questionnaire. This is a survey reference only; it does not create legal authority, ownership or decision-making rights.

### Reference period

Use the interview date for current household arrangements and the preceding 12 months for changes in household composition. The application should generate the dates and preserve them with the interview version.

## 4. Questionnaire

The digital form should display one question at a time. The printable form should use the same question IDs, wording, response options and skip rules. Where a question requests counts, accept non-negative whole numbers only.

### Section A — Interview control and consent

| ID | Question / field | Response type and options | Required / validation |
|---|---|---|---|
| HH-A01 | Study, VDC, instrument version, enumerator, interview date and household code | System-generated metadata | Required; household code must not contain a name, phone number or exact location |
| HH-A02 | Approved broad community zone / settlement area | VDC-approved dropdown; “not configured” | Required only after the VDC approves the zone list |
| HH-A03 | Who is answering? | Adult household representative; adult member; other permitted adult respondent | Required; respondent must be 18 or older |
| HH-A04 | Has the study purpose, voluntary nature, privacy limits and withdrawal process been explained? | Yes / No | Required; No stops the interview |
| HH-A05 | Does the respondent freely consent to this interview? | Yes / No | Required; No stops the interview and substantive answers are not saved |
| HH-A06 | Is the respondent sufficiently familiar with the household's general arrangements? | Yes / No / Unsure | Required; No or Unsure allows a respectful stop |

### Section B — Household boundary and shared arrangements

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| HH-B01 | Using the approved household definition, does this dwelling or compound contain one household or more than one separately organised household? | One household; more than one; unsure | Required |
| HH-B02 | Does this household usually share food preparation or meals? | Most days; some days; rarely/never; varies; prefer not to answer | Required |
| HH-B03 | Does this household share any regular household budget or essential daily expenses? | Most expenses; some expenses; separate arrangements; varies; prefer not to answer | Required |
| HH-B04 | Are there people living in the same compound who should be counted as a separate household under the approved definition? | Yes / No / Unsure | Required |
| HH-B05 | If yes, how many separate households are believed to be in the compound, including this one? | Non-negative whole number / Unknown | Conditional on Yes; do not collect names or identify other households |
| HH-B06 | Is there any uncertainty about who belongs to this household under the proposed definition? | Yes / No | Required; if Yes, record a non-identifying clarification flag, not a person's identity |

### Section C — Anonymous household relationship structure

**Enumerator instruction:** create anonymous member slots only if the VDC approves this section and the respondent can answer without disclosing names. Do not record a named roster. The number of slots should reconcile with the household's usual-resident count recorded in POP-DEM-01, but do not copy that count automatically.

| ID | Question / field | Response type and options | Required / validation |
|---|---|---|---|
| HH-C01 | How many anonymous member slots will be used to describe the household's current arrangement? | Non-negative whole number | Required if this section is approved; must be reconciled with the separately collected population count |
| HH-C02 | For each anonymous member slot, what is this person's relationship to the household reference person? | Spouse/partner; child; parent; sibling; grandparent; grandchild; other relative; non-relative; relationship not stated | Required per slot; no names or free-text identity descriptions |
| HH-C03 | Is this member slot part of the same family unit as the household reference person? | Yes; No; Unsure; Prefer not to answer | Required per slot; use only if the respondent is comfortable |
| HH-C04 | Does this household contain more than one family unit under the approved definition? | Yes; No; Unsure; Prefer not to answer | Required |
| HH-C05 | If yes, how many family units are represented? | Positive whole number / Unknown | Conditional on Yes; do not infer from relationship categories |
| HH-C06 | Are there household members who are not related to the household reference person but share household arrangements? | Yes; No; Unsure; Prefer not to answer | Required |
| HH-C07 | If yes, how many such member slots are there? | Non-negative whole number / Unknown | Conditional on Yes; must reconcile with slots only if the respondent can answer confidently |

**Important:** anonymous member slots are still household-level personal data when combined with relationship information. Restrict access accordingly. If a safe anonymous-slot implementation is not available, omit this section and use only aggregate counts.

### Section D — Care and shared responsibilities

These questions describe general arrangements only. They do not ask for diagnoses, disability status, intimate care tasks or the identity of a caregiver.

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| HH-D01 | Do household members regularly share responsibility for caring for children, older relatives or other dependants? | Yes; No; Varies; Prefer not to answer | Required |
| HH-D02 | If yes, is care generally shared by more than one adult? | Yes; No; Unsure; Prefer not to answer | Conditional on HH-D01 = Yes |
| HH-D03 | Does the household have a usual arrangement for helping a member who temporarily needs support with daily activities? | Yes; No; Varies; Prefer not to answer | Required; no medical details |
| HH-D04 | Are household responsibilities generally organised jointly or mainly by one adult? | Jointly; mainly one adult; varies; prefer not to answer | Required |
| HH-D05 | Is there any household responsibility arrangement the respondent wants recorded for planning purposes? | No; Yes, broad non-identifying category; Prefer not to answer | Optional; no names or sensitive narratives |

### Section E — Members living across more than one dwelling

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| HH-E01 | Are any people regarded as members of this household but currently living or staying elsewhere for part of the time? | Yes; No; Unsure; Prefer not to answer | Required |
| HH-E02 | If yes, how many anonymous member slots are affected? | Non-negative whole number / Unknown | Conditional on Yes; must not exceed the number of household member slots |
| HH-E03 | What is the broad reason for the arrangement? | Work; education; seasonal activity; family arrangement; temporary travel; other broad category; not stated; prefer not to answer | Optional; no destination or employer details |
| HH-E04 | Does the household still regard these people as part of its normal household under the approved definition? | Yes; No; Unsure; Prefer not to answer | Required for each affected slot only if the approved definition requires it |
| HH-E05 | Has the household arrangement changed during the previous 12 months? | Yes; No; Unsure; Prefer not to answer | Required |
| HH-E06 | If yes, what broad type of change occurred? | Household split; household joined; family unit changed; member moved in/out; shared-expense arrangement changed; other; not stated | Conditional on Yes; no names, destinations or conflict details |

### Section F — Household support and planning needs

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| HH-F01 | Does the household know where to seek help if it faces a serious household-related difficulty? | Yes; No; Unsure; Prefer not to answer | Required |
| HH-F02 | What broad type of community support would be useful to households generally? | Information; family support services; childcare support; older-person support; livelihood support; referral information; other approved category; none; prefer not to answer | Optional; multi-select only if approved |
| HH-F03 | Would the household like information about available VDC or partner support services? | Yes; No; Prefer not to answer | Optional; this is not consent to share personal details or a service referral |
| HH-F04 | Is there a non-identifying note about a household-arrangement counting difficulty? | Optional text, maximum 250 characters | No names, contact details, exact location, medical information, allegations or identifying narrative |

### Section G — Completion and quality review

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| HH-G01 | Were the household definition and reference-person concept explained before questions began? | Yes / No | Required |
| HH-G02 | Were anonymous member slots used without names or direct identifiers? | Yes / No / Not applicable | Required |
| HH-G03 | Are any answers estimates or uncertain? | No; Yes — some; Yes — most; Unsure | Required |
| HH-G04 | Has the respondent had an opportunity to correct or decline an answer? | Yes / No | Required |
| HH-G05 | Enumerator confirms no names, phone numbers, exact addresses, GPS coordinates or identifying narratives were entered | Yes / No | Required; No blocks submission pending correction |

## 5. Branching and validation rules

1. HH-A04 = No or HH-A05 = No: stop; do not display substantive questions or save answer payload.
2. HH-A06 = No or Unsure: offer a respectful stop; do not pressure the respondent.
3. HH-B01 = Unsure: retain the uncertainty; do not force the respondent to estimate a number of households.
4. HH-B04 = No: HH-B05 is not applicable, not zero unless confirmed.
5. HH-C01 must be a non-negative whole number. If anonymous slots are disabled by VDC policy or technical controls, hide Section C.
6. Anonymous member-slot IDs must be generated by the system and must not encode a person's name, date of birth, location or other identity.
7. HH-C02 and HH-C03 must allow “relationship not stated”, “unsure” and “prefer not to answer” where appropriate.
8. Do not infer family units from marital or relationship categories.
9. HH-D02 is shown only when HH-D01 = Yes.
10. HH-E02 and HH-E03 are shown only when HH-E01 = Yes.
11. HH-E04 is asked only where the approved household definition requires the respondent to clarify membership.
12. Counts must be non-negative whole numbers. Unknown, declined, not applicable and zero remain separate stored states.
13. Any count comparison with POP-DEM-01 is a quality prompt only; it must not silently overwrite either instrument's answer.
14. The server must repeat consent, ownership, version, option, count and conditional-rule validations. Browser validation is not a security boundary.
15. Any correction after submission must use the approved revision workflow and preserve the original audit history.

## 6. Statistics and reports this instrument can support

Subject to approval, adequate coverage and disclosure review:

- number of households with one or multiple family units;
- broad distribution of household arrangements;
- share of households reporting shared or separate daily-expense arrangements;
- aggregate count of anonymous relationship categories, only where safe and justified;
- number of households reporting shared caregiving arrangements;
- number of households with members temporarily living across more than one dwelling;
- broad household-arrangement changes over the reference period;
- aggregate community support-information needs.

**Do not** use this instrument alone to claim:
- the total village population;
- legal family status, marriage, parentage, guardianship or inheritance rights;
- household income, poverty status or housing quality;
- prevalence of family conflict, neglect, abuse or health conditions;
- an individual's eligibility for benefits or services.

Every report must state the instrument version, coverage, period, denominator, missing/declined counts, method and limitations. Do not compare results from different household definitions or questionnaire versions without a documented comparability review.

## 7. Privacy, access, retention and publication

- No names, phone numbers, identity-document numbers, exact dates of birth, GPS coordinates, exact addresses or named family histories.
- Anonymous member slots are not anonymous in an absolute sense; relationship data can identify people in small households. Treat it as restricted household-level information.
- Restrict row-level records to specifically authorised research roles. A general VDC dashboard must not expose member-slot records.
- If anonymous member slots are not essential to the approved purpose, collect aggregate household arrangement counts instead.
- Keep any sensitive optional question disabled until necessity, consent, access, retention and disclosure risks are approved.
- Use encrypted offline storage only after encryption-key lifecycle, device revocation, recovery and sync conflict controls are implemented and independently tested. Do not store answer payloads in plaintext localStorage or ordinary logs.
- Household-level exports require an explicit permission and purpose. Public/donor outputs must use approved aggregates only.
- Do not release small-zone, rare-relationship or small-family-unit cells where a household could be inferred. A minimum cell threshold alone does not prevent repeated-query differencing.
- Apply the approved retention and withdrawal schedule. Do not retain records indefinitely by default.
- Do not use survey answers for enforcement, political targeting, eligibility decisions or public ranking of households.

## 8. Printable and digital form behaviour

The digital form should:
- show consent and stop rules before any substantive question;
- show conditional questions only when their parent response requires them;
- allow anonymous member slots only when the approved instrument configuration and access controls support them;
- preserve unknown, declined, not applicable and numeric zero distinctly;
- provide a safe pause/resume flow without exposing saved answers on a shared device;
- prevent direct identifiers in free-text fields and keep response payloads out of plaintext localStorage and ordinary logs;
- pin the approved questionnaire version and reject stale or altered versions at submission;
- remain unavailable for real offline collection until encrypted IndexedDB, key recovery, revocation and sync controls pass testing.

The printable form should:
- use exactly the same question IDs, wording, options, definitions and skip logic;
- include the consent statement and stop rule before substantive questions;
- provide anonymous member-slot rows only if Section C is approved;
- contain no blank fields asking for names, phone numbers, exact addresses or identity numbers;
- display instrument version, study code and page numbers;
- be marked **DRAFT — NOT APPROVED FOR FIELDWORK** until a valid VDC approval is recorded.

## 9. Decisions required before field testing

1. Approve or revise the household and family-unit definitions.
2. Decide whether households sharing one compound but organising expenses separately are counted separately.
3. Approve the respondent eligibility and consent/withdrawal wording.
4. Decide whether anonymous member slots are necessary; default to aggregate-only if the purpose can be met without them.
5. Approve the relationship category list and confirm that “other” does not invite identifying free text.
6. Decide whether the care and shared-responsibility section is necessary and proportionate.
7. Approve the 12-month reference period and treatment of members temporarily living elsewhere.
8. Approve access roles, retention, correction and disclosure rules.
9. Approve how this instrument is cross-checked with POP-DEM-01 without overwriting either instrument.
10. Confirm that no results will be used to make individual legal, political, welfare or service-eligibility decisions.

**Approval status:** No VDC approval, field test, real data collection or publication is claimed. This is the second questionnaire draft in the 20-instrument catalogue.
