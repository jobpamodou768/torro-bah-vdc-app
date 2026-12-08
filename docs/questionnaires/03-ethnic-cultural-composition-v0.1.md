# Questionnaire 03 — Ethnic and Cultural Composition

**Instrument ID:** `ETH-CULT-03`  
**Version:** `0.1-draft`  
**Status:** HIGH-SENSITIVITY DESIGN DRAFT — NOT APPROVED FOR FIELDWORK  
**Module:** Research, Statistics & Community Intelligence  
**Unit of collection:** Voluntary individual self-identification, reported only as protected aggregates  
**Data class:** Highly restricted sensitive community information

## 1. Purpose and strict limits

This instrument is a proposal for understanding, only where a clear and legitimate VDC planning purpose exists, how community members voluntarily describe their ethnic or cultural identity and whether cultural participation or language access should inform inclusive community services.

It must never be used to rank, stigmatise, profile, target, exclude or favour a person or group. It is not an identity register, voter register, citizenship test, ancestry investigation, legal-status record or proof of membership in any ethnic community.

**Default position: do not collect this information.** The VDC must first demonstrate why less sensitive information cannot meet the stated planning purpose. If no specific purpose is approved, this questionnaire must remain disabled and no ethnic or cultural identity fields should be created in the live app.

This questionnaire does not collect religion or religious affiliation. That is a separate optional instrument (REL-INS-04) and must not be linked to this one.

## 2. Mandatory preconditions before any fieldwork

All of the following must be satisfied and documented before activation:

1. A written, specific, time-limited VDC purpose and necessity assessment.
2. A privacy and human-rights impact assessment identifying risks of stigma, discrimination, coercion, re-identification and misuse.
3. Review under applicable Gambian law and any relevant data-protection, research-ethics and safeguarding requirements by a qualified responsible authority.
4. A documented consultation process with affected communities, without assuming that any one person speaks for an entire group.
5. A voluntary, informed-consent statement in language respondents understand, with no penalty for refusal or withdrawal.
6. A VDC-approved category list based on voluntary self-identification, with “another identity”, “multiple identities”, “not sure” and “prefer not to answer” options as appropriate.
7. A documented prohibition on individual-level decisions, political targeting, law-enforcement use, public ranking or sharing identifiable responses with third parties.
8. Independent security and disclosure review, including tests for small-cell and repeated-query disclosure.
9. A defined retention and deletion schedule, restricted access list and incident-response procedure.
10. Formal approval by the authority legally and constitutionally entitled to approve this research. A general VDC project approval is not automatically sufficient.

If any precondition is absent, fieldwork remains disabled.

## 3. Respondent and administration rules

- Respond only to an adult aged 18 or older who can provide their own voluntary self-identification. Do not ask one household member to assign an ethnic identity to another person.
- Do not collect this information by observation, surname, language assumption, family origin, place of birth, appearance or another person's opinion.
- Do not infer identity from a person's name, accent, location, family connections or community membership.
- Do not interview children under this instrument. Any future research involving minors requires a separate necessity assessment and child-protection/assent protocol.
- A respondent may decline the entire instrument or any question without explanation or penalty.
- Do not ask for ancestry narratives, clan or lineage details, migration histories, political views, religious beliefs or names of relatives.
- Do not collect names, phone numbers, exact addresses, GPS coordinates, identity-document numbers or photographs.
- The enumerator must not read a list in a way that pressures a respondent toward a particular answer. Use the VDC-approved neutral wording and allow the respondent to answer in their own words only if a safe coded response process has been approved.

## 4. Proposed definitions requiring approval

### Ethnic identity

A person's own voluntary description of an ethnic identity, if they choose to provide one. It must not be assigned by an enumerator or another respondent.

### Cultural identity or affiliation

A person's own description of a cultural affiliation relevant to the specific approved planning purpose. This must not be treated as equivalent to ethnic identity, nationality, language, religion or legal status.

### Multiple identities

A respondent may identify with more than one category if the approved design allows it. Categories must not be forced into a single mutually exclusive group unless a justified and explicitly approved methodology requires that design.

### Cultural participation

Voluntary participation in cultural activities or events. Participation must not be used as a proxy for ethnic identity.

### Reference period

Identity self-description is asked as current voluntary self-identification on the interview date. Any cultural participation question must use an approved, clearly stated reference period. The application should store the period with the instrument version.

## 5. Questionnaire

The instrument must not be shown to respondents until the mandatory preconditions are met. The digital form should begin with the consent and eligibility gate. The printable form must be held back from field distribution until approval.

### Section A — Approval, eligibility and consent gate

| ID | Question / field | Response type and options | Required / validation |
|---|---|---|---|
| ETH-A01 | Approved study, VDC, instrument version and approval reference | System-generated from an approved configuration | Required; no manual override |
| ETH-A02 | Has the specific purpose and necessity for collecting this sensitive information been approved? | System policy check | Must be true before the form can open; otherwise block the instrument |
| ETH-A03 | Has the privacy and human-rights impact assessment been approved? | System policy check | Must be true before the form can open |
| ETH-A04 | Is the respondent an adult aged 18 or older answering for themselves? | Yes / No | Required; No stops the instrument |
| ETH-A05 | Has the respondent been told that participation is voluntary, refusal has no penalty and the answer will not affect access to VDC services? | Yes / No | Required; No stops the instrument |
| ETH-A06 | Has the respondent been told who can access the information, how long it is retained and the limits of confidentiality? | Yes / No | Required; No stops the instrument |
| ETH-A07 | Does the respondent freely consent to this optional sensitive-data questionnaire? | Yes / No | Required; No stops; no identity answer payload is saved |
| ETH-A08 | Does the respondent wish to continue with the identity question? | Yes / No | Required; No skips to completion without recording an identity category |

### Section B — Voluntary self-identification

This section is displayed only after all policy checks and consent gates pass. The category options must come from a versioned, VDC-approved configuration. The draft deliberately does not hard-code ethnic group names.

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| ETH-B01 | How, if at all, would you describe your own ethnic identity? | Approved versioned category list; multiple selections only if approved; another identity (coded safely); not sure; prefer not to answer | Optional; self-identification only |
| ETH-B02 | Would you describe yourself using more than one ethnic identity? | Yes; No; Not sure; Prefer not to answer | Optional; shown only if the approved design permits multiple identities |
| ETH-B03 | If you selected more than one identity, may the approved system record each selected category separately for protected aggregate analysis? | Yes; No; Prefer not to answer | Optional; separate consent; No means no category-level identity payload is stored |
| ETH-B04 | Would you like to provide a cultural identity description beyond the approved categories? | No; Yes, but only through an approved coded response route; Prefer not to answer | Optional; free text disabled by default |
| ETH-B05 | Does the approved category list adequately allow you to describe your identity? | Yes; No; Not sure; Prefer not to answer | Optional; used to assess instrument quality, not to infer identity |

### Section C — Cultural participation (separate from identity)

This section may be enabled only if it is necessary for a separately documented cultural inclusion or service-planning purpose. A person's participation must never be used to infer their ethnic identity.

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| ETH-C01 | During the approved reference period, did you voluntarily take part in any community cultural activity or event? | Yes; No; Not sure; Prefer not to answer | Optional; section may be disabled entirely |
| ETH-C02 | Which broad types of cultural activity did you choose to take part in? | VDC-approved activity categories; none; prefer not to answer | Conditional on Yes; do not identify a group or individual organiser |
| ETH-C03 | Would improved access to cultural information or community events be useful? | Yes; No; Not sure; Prefer not to answer | Optional |
| ETH-C04 | Which communication format would be most accessible? | Approved language/format options; audio; printed material; community announcement; other approved format; prefer not to answer | Optional; do not use the response to infer ethnic identity |

### Section D — Language access (only if separately justified)

Language preference is not an ethnic identity. It should normally be collected through a separate service-access question, and should not be joined to sensitive identity records unless a documented necessity assessment authorises the linkage.

| ID | Question | Response type and options | Required / validation |
|---|---|---|---|
| ETH-D01 | Would you prefer important VDC information in a language other than the current default? | Yes; No; Not sure; Prefer not to answer | Optional; may be better placed in a separate language-access instrument |
| ETH-D02 | Which approved language would you prefer for receiving VDC information? | VDC-approved language list; prefer not to answer | Conditional on Yes; store separately from ethnic identity where possible |
| ETH-D03 | Would an audio explanation or translated printed information improve access? | Audio; translated print; both; neither; prefer not to answer | Optional |

### Section E — Respondent control and completion

| ID | Question / field | Response type and options | Required / validation |
|---|---|---|---|
| ETH-E01 | Does the respondent wish to withdraw any identity answer before submission? | Yes / No | Required; Yes removes the unsent identity payload |
| ETH-E02 | Has the respondent been reminded that they may stop without penalty? | Yes / No | Required |
| ETH-E03 | Enumerator confirms that no identity was inferred, assigned or guessed | Yes / No | Required; No blocks submission |
| ETH-E04 | Enumerator confirms that no names, lineage details, political or religious views, contact details or exact locations were collected | Yes / No | Required; No blocks submission |
| ETH-E05 | Interview completion state | Completed with voluntary answer; completed with identity declined; stopped; incomplete | System-generated; must not reveal the declined identity |

## 6. Branching, validation and minimisation rules

1. If any mandatory approval precondition is absent, the form is not accessible to enumerators.
2. If the respondent is under 18, answering for another person, or does not consent, stop the instrument.
3. ETH-A08 = No: skip identity and cultural-participation sections; save only a minimal non-identifying completion state if the approved study needs it.
4. ETH-B01 is voluntary. “Prefer not to answer” must not be treated as missing data that an enumerator should resolve.
5. Multiple selections are permitted only if the approved methodology explicitly supports them.
6. Do not require a respondent to select one category. Do not create an “other” free-text box unless a separate privacy review approves a coded process.
7. Do not infer or derive ethnicity from language, religion, name, birthplace, residence, family relationship, appearance or participation.
8. ETH-C questions must remain independent of ETH-B answers. Cultural participation cannot populate or validate an identity response.
9. ETH-D language preferences should be stored separately from sensitive identity data whenever possible.
10. No small-zone or household-level cross-tabulation is allowed by default.
11. No exact counts, percentages or charts for a group may be released if they could identify respondents or enable group-level harm. The disclosure review must consider small populations, rare categories, overlapping queries and prior releases.
12. A minimum cell threshold alone is not sufficient protection against repeated-query differencing.
13. Server-side checks must enforce approved configuration version, consent, respondent eligibility, permissions and immutable instrument version. Client-side checks are not a security boundary.
14. Corrections and withdrawals must follow a documented process and preserve only the minimum audit evidence necessary; the audit log must not copy sensitive answer values.
15. Do not join this dataset to religion, health, disability, political, financial, household member-slot or individual service records unless a separate necessity and privacy review explicitly approves the exact linkage.

## 7. Permitted aggregate analysis — only after separate approval

Potential outputs, if approved and safe, are limited to:

- overall count of adults invited, eligible, consenting, declining and completing the optional instrument;
- broad, disclosure-reviewed voluntary self-identification distributions;
- an indication of whether the approved category list adequately supports voluntary self-description;
- broad cultural-information or event-access needs;
- language-access preferences, preferably from a separate dataset.

All published outputs must state:
- the approved purpose and study design;
- instrument and category-list version;
- coverage, response and refusal rates;
- denominator and treatment of missing/declined responses;
- limitations and disclosure review decision.

Do not publish:
- named or household-linked identity information;
- individual identity profiles;
- rankings of ethnic groups;
- comparisons framed as superiority, loyalty, contribution, risk or entitlement;
- very small group or geographic breakdowns;
- combined identity/religion/health/disability profiles;
- claims about the identity of people who did not respond.

## 8. Privacy, access, retention and security

- Treat all identity answers as highly restricted sensitive data.
- Do not expose individual answers in the standard VDC dashboard, membership directory, visitor book, stakeholder records, donor reports or general exports.
- Use a dedicated permission, purpose limitation and approval path; ordinary research collection permission is insufficient.
- Keep the identity dataset logically separated from directly identifying membership and household records.
- Avoid storing respondent-level identity responses if an approved anonymous aggregate method can meet the purpose.
- If any respondent-level storage is approved, use strict tenant isolation, encryption at rest and in transit, least privilege, access logging without answer values, export restrictions and tested deletion/withdrawal.
- Offline capture is disabled by default for this instrument. It may be enabled only after independent verification of device encryption, key protection, revocation, recovery, lost-device response and secure sync.
- Never store sensitive answer payloads in plaintext localStorage, browser logs, analytics, crash reports or support exports.
- Do not allow donors, political actors, external partners or general VDC members to browse individual responses.
- Define a short retention period tied to the approved purpose. Delete or irreversibly aggregate the raw identity data when the purpose ends, subject to lawful retention requirements.
- Any suspected unauthorised access, disclosure, coercion or discriminatory use triggers immediate suspension and the approved incident-response process.

## 9. Printable and digital form behaviour

The digital form must:
- remain hidden and inaccessible unless every mandatory approval control is active;
- show the purpose, privacy notice and voluntary consent before any identity question;
- never preselect a category or require an identity answer;
- separate identity, cultural participation and language-access responses;
- prevent enumerators from editing the approved category list;
- avoid offline capture unless the additional security controls are independently approved and tested;
- prevent identity values from appearing in logs, notifications, ordinary exports or analytics;
- support withdrawal before submission and the approved post-submission deletion/correction route.

The printable version must:
- not be distributed before written approval;
- display the approved purpose and consent wording prominently;
- use only the approved versioned categories;
- contain no name, signature, phone number, exact address or identity-document fields;
- be stored securely and returned or destroyed under the approved paper-record protocol;
- be marked **HIGH-SENSITIVITY DRAFT — NOT APPROVED FOR FIELDWORK**.

## 10. Decisions required before any field test

1. Is there a specific VDC planning purpose that cannot be met with less sensitive data?
2. Which lawful authority and VDC body may approve collection, and what evidence records that decision?
3. Has an independent privacy and human-rights impact assessment been completed?
4. Have affected communities been consulted safely and meaningfully?
5. Is individual-level collection necessary, or can the purpose be met through voluntary anonymous community consultation?
6. Who may define and maintain the category list, and how are changes approved?
7. What exact access roles, retention period, withdrawal method and incident-response plan apply?
8. What disclosure and repeated-query controls are required before any aggregate output?
9. Is language access better handled in a separate, less sensitive instrument?
10. What safeguards prevent political, discriminatory, commercial or enforcement misuse?

**Approval status:** No VDC approval, field test, real data collection, category list, policy activation or publication is claimed. The default remains disabled. This is the third questionnaire draft in the 20-instrument catalogue.
