# Questionnaire 04 — Religion and Religious Institutions

**Instrument ID:** `REL-INS-04`  
**Version:** `0.1-draft`  
**Status:** SENSITIVE DESIGN DRAFT — NOT APPROVED FOR FIELDWORK  
**Module:** Research, Statistics & Community Intelligence  
**Collection units:** (A) public-facing religious institution or service; (B) voluntary adult self-description, only if separately authorised  
**Data classification:** Institution directory information may be public or restricted according to consent; individual religious-belief information is highly restricted sensitive data

## 1. Purpose and strict separation

This instrument has two deliberately separate parts:

- **Part A — Institutions and services:** an institution-level inventory to help the VDC understand the availability, location at an appropriately broad level, facilities, accessibility, community services and coordination contacts of religious institutions or faith-based services.
- **Part B — Individual religious self-description:** an optional, highly restricted research component that must remain disabled by default. It may only be considered where a specific, legitimate planning purpose cannot be met through institution-level or other less sensitive information.

The VDC should prefer Part A and should not collect individual religious affiliation merely to estimate the number of adherents, compare faith communities or build a population register. A directory of institutions is not a register of people's beliefs.

No part may be used to rank, stigmatise, discriminate, proselytise, target politically, determine eligibility for services, or favour or exclude any person or institution. Participation or non-participation must not affect access to VDC services, assistance, membership or opportunities.

This instrument does not collect ethnicity, clan, lineage or political opinion. It must not be linked to ETH-CULT-03 or used to infer any other identity.

## 2. Mandatory preconditions

### Part A — Institution-level inventory

Before fieldwork:
1. The VDC must approve a written planning purpose, scope and responsible officers.
2. The institution or an authorised representative must be told what information is requested, how it will be used, who may see it and whether any part may be published.
3. Public listing of an institution's name, broad location, services or contact details requires confirmation that the information is already public or explicit permission from an authorised representative.
4. A representative's personal name, private telephone number, personal address, photograph or direct contact details must not be recorded or published without specific consent.
5. The VDC must define correction, review and removal procedures for directory entries.

### Part B — Individual religious self-description

All of the following are mandatory before any activation:
1. A written, specific, legitimate, time-limited purpose and necessity assessment explaining why institution-level or less sensitive information is insufficient.
2. A privacy and human-rights impact assessment, including risks of coercion, stigma, discrimination, re-identification and misuse.
3. Review by a qualified responsible authority under applicable Gambian law and relevant research-ethics requirements.
4. Consultation with affected communities using a neutral process; no individual or institution is presumed to speak for everyone.
5. An approved, translated and understandable consent statement; refusal and withdrawal must carry no penalty.
6. A versioned category design approved by the competent VDC authority. Do not hard-code faith categories in the application.
7. A prohibition on individual-level decisions, political or commercial targeting, proselytising, public ranking and disclosure to unauthorised third parties.
8. Independent security and disclosure review, including small-cell and repeated-query testing.
9. A restricted access list, retention/deletion schedule and incident-response procedure.
10. Formal approval by the authority legally and constitutionally entitled to authorise this sensitive research.

If any condition is absent, Part B remains disabled. A general VDC approval to conduct a village survey is not sufficient authorisation for individual religious-belief data.

## 3. Respondent and enumerator rules

- Part A should be completed with an authorised institution representative or from verified public information. Record the representative's authority, not an assumption based on title or prominence.
- Part B, if ever authorised, is for adults aged 18 or older answering for themselves. Do not ask a household member, religious leader or enumerator to assign another person's belief.
- Never infer religion from a person's name, dress, language, appearance, attendance, family, location or institution membership.
- Do not interview minors about their religious beliefs under this instrument.
- Do not ask about conversion, reasons for belief or non-belief, religious disputes, political views, private practices, donations, or family members' beliefs.
- Do not pressure respondents to answer or to select from a list. “Prefer not to answer” and stopping the interview must always be available.
- Do not collect identity-document numbers, exact home addresses, GPS coordinates, photographs or unrelated personal details.
- Enumerators must use neutral wording and must not advocate for, criticise or compare any religion or institution.

## 4. Proposed definitions requiring VDC review

**Religious institution:** An identifiable institution, congregation, centre or organised service that has an authorised representative willing to provide institution-level information. The term does not imply legal registration or endorsement by the VDC.

**Institutional service:** A community-facing activity or facility voluntarily reported by the institution, such as educational, welfare, charitable, counselling or emergency support. Record only what is relevant to the approved planning purpose.

**Institution representative:** A person who confirms that they are authorised to provide information on behalf of the institution. Their authority and permission to be listed must be checked.

**Individual religious self-description:** A person's own voluntary statement, if they choose to provide one. It is not an institutional membership record and must not be inferred from attendance or affiliation.

**Reference date:** The date on which the institution information was checked or the adult respondent voluntarily answered. Store it with the questionnaire version.

## 5. Questionnaire

### Part A — Institution and service inventory

Part A must be institution-centred. The digital and printable versions must use identical wording and question IDs.

| ID | Question / field | Response type and options | Required / validation |
|---|---|---|---|
| REL-A01 | VDC, study, instrument version, enumerator and reference date | System-generated approved study metadata | Required; no manual override of VDC or version |
| REL-A02 | Is the respondent authorised to provide information for this institution? | Yes / No / Not sure | Required; No or Not sure stops institutional claims and routes to verification |
| REL-A03 | Institution's name as it wishes to be listed | Institution-provided text | Optional; neutral validation; publication requires permission |
| REL-A04 | Does the institution consent to inclusion in the VDC directory? | Yes / No / Wants to review first | Required for directory listing; No means do not publish/list |
| REL-A05 | Broad village zone or commonly understood area | VDC-approved broad zone list / Not sure | Optional; no exact coordinates or private address |
| REL-A06 | What type of institution or service is this, using the VDC-approved neutral classification? | Versioned approved categories / Other coded category / Prefer not to say | Optional; category list must be approved and must not imply ranking |
| REL-A07 | Is the institution currently operating or providing services? | Yes / No / Temporarily inactive / Seasonal / Not sure | Required for status; record verification date |
| REL-A08 | Which community-facing services does the institution choose to report? | Versioned multi-select list / Other coded category / None to report | Optional; no assumption that every institution provides the same services |
| REL-A09 | Are any facilities or services accessible to people with mobility or other access needs? | Yes / Partly / No / Not sure / Not applicable | Optional; do not collect names or diagnoses |
| REL-A10 | Are there public opening or service times the institution wishes to share? | Days/times / By arrangement / Not published | Optional; validate format and publication permission |
| REL-A11 | Is there a public contact channel the institution authorises the VDC to list? | Public institutional phone/email/office channel / None | Optional; verify channel belongs to institution; do not enter private contact details without separate consent |
| REL-A12 | May the VDC contact the institution for development coordination? | Yes / No / Ask again later | Required for contact permission; no contact if No |
| REL-A13 | Which VDC coordination topics may the institution wish to discuss? | Water, sanitation, education, welfare, youth, environment, emergency support, other approved topics / None | Optional; no inference about beliefs or adherents |
| REL-A14 | Has the institution reviewed the information recorded in this form? | Yes / No / Representative unavailable | Required before marking institution record verified |
| REL-A15 | Does the institution request correction, restricted visibility or removal of any information? | No / Yes — record a restricted follow-up task / Not sure | Optional; do not expose the request in public directory |
| REL-A16 | Verification notes and evidence reference | Restricted structured note / evidence reference | Optional; no unnecessary personal details; access limited |

**Part A validation and workflow**
- An institution record must have a unique internal record ID and VDC scope; it must not be keyed by a person's religious identity.
- A record is “unverified” until an authorised representative or reliable public source has been checked and the verification date and method recorded.
- Directory publication requires explicit institution listing permission and a separate publication review.
- “No”, “not sure”, “temporarily inactive” and “not applicable” are distinct values; do not silently convert them to missing or “yes”.
- A correction request creates a review task. It must not silently overwrite the audit history.
- Institution-level aggregate counts must describe institutions/services, not the number of believers or members.

### Part B — Optional adult self-description (disabled by default)

This part must not appear in digital or printable fieldwork forms unless all Part B preconditions are approved and the feature is explicitly enabled by an authorised policy. The approved category list must be versioned and supplied by a controlled configuration; this draft intentionally names no religions or belief groups.

| ID | Question / field | Response type and options | Required / validation |
|---|---|---|---|
| REL-B01 | Has the approved purpose, necessity assessment and privacy review for this sensitive question been authorised? | System policy gate | Must be true before the section can open; otherwise block |
| REL-B02 | Is the respondent an adult aged 18 or older answering for themselves? | Yes / No | Required; No stops Part B |
| REL-B03 | Have you been told that answering is voluntary, refusal has no penalty, and the answer will not affect services or assistance? | Yes / No | Required; No stops Part B |
| REL-B04 | Have you been told who may access the answer, its retention period and the limits of confidentiality? | Yes / No | Required; No stops Part B |
| REL-B05 | Do you freely consent to this optional sensitive question? | Yes / No | Required; No stops without storing a belief response |
| REL-B06 | Would you like to describe your own religious affiliation or belief, if any? | Yes / No / Prefer not to answer | Optional; No and Prefer not to answer store no category |
| REL-B07 | How would you describe your own religious affiliation or belief, if you choose to answer? | Approved versioned category list; “another description” only if safely coded and approved; “not sure”; “prefer not to answer” | Optional; adult self-description only; no free text by default |
| REL-B08 | Would you prefer not to have this answer included in any aggregate analysis? | Yes / No | Optional; Yes excludes it from analysis and publication |
| REL-B09 | Do you wish to withdraw this answer now? | Yes / No | Optional; Yes invokes approved withdrawal workflow and confirms outcome without exposing the prior answer |

**Part B handling**
- Do not record a response category if consent is absent, declined, withdrawn or the respondent chooses not to answer.
- Do not create an individual religious profile, household religion field, adherent register or institution-to-person membership link.
- No individual-level result may be visible to enumerators, general VDC members, institutions or public users. If collection is ever approved, access must be limited to specifically authorised, trained personnel under audited, purpose-bound access.
- Do not cross-tabulate religion with ethnicity, health, political views, household vulnerability, named persons or other sensitive attributes.
- Suppress small groups and apply repeated-query/differencing safeguards before any aggregate output. A minimum cell threshold alone is not sufficient.
- Do not publish individual responses or institution-specific adherent estimates.

## 6. Data quality and review

- Separate institution facts, representative permission, verification evidence and publication consent into distinct fields.
- Record the source and verification date for every directory attribute that may change.
- Avoid duplicate institutions by a controlled matching workflow; do not merge records solely because names are similar.
- Review institution operating status periodically using a VDC-approved interval; do not invent a review period in the application.
- Preserve correction and removal history with actor, timestamp, reason and affected fields, while ensuring restricted personal contact data is removed when no longer necessary.
- For Part B, record only the minimum policy/consent evidence needed to demonstrate lawful and ethical handling. Never retain a declined belief answer.

## 7. Printable, digital and offline requirements

- Printable and digital Part A forms must have identical question IDs, wording, response options and consent language.
- Part B must be omitted entirely from printable forms unless its separate activation gate has passed; a printed copy must not bypass a digital policy lock.
- Printed forms must be numbered and stored securely; transfer into the system must be limited to authorised staff and verified before paper destruction under an approved schedule.
- Do not store sensitive answers in plaintext browser storage, ordinary exports, device notifications or unprotected offline queues.
- Protected offline collection remains disabled until the encryption, device security, recovery, sync, revocation and deletion requirements have been implemented and independently tested.
- If secure offline controls are unavailable, collect Part A only using an approved secure process and do not collect Part B.

## 8. Statistics and reporting

**Part A may support**, subject to VDC approval and disclosure review:
- number of verified institutions willing to be listed;
- broad distribution by approved village zone;
- counts of institution-reported services and accessibility features;
- number of institutions consenting to coordination contact;
- directory verification and review status.

Every statistic must state its unit and denominator. For example, “institutions reporting a service” must not be described as “residents receiving the service”. Do not estimate attendance, adherents or community religious composition from institution counts.

**Part B has no approved statistics in this draft.** If ever authorised, any analysis must be justified in advance, strictly aggregate, privacy-reviewed and protected against small-cell, overlapping-group and repeated-query disclosure. No ranking or public breakdown is permitted by default.

## 9. Privacy, access and retention

- Treat individual belief responses as highly restricted sensitive information.
- Do not collect individual belief data by default; the safest default is no Part B fields, no database columns and no enabled form.
- Institution directory data must have field-level visibility and publication controls. An institution's permission to be contacted is not permission to publish private contact details.
- Personal contact details require specific consent, purpose limitation, restricted access and a defined deletion/review process.
- All reads of any future Part B data must be purpose-bound and audited. Exports and reports must apply the same controls as the application.
- Define retention and deletion periods through a formal VDC decision and applicable legal review; this draft does not invent a period.
- Any breach, coercion complaint, unauthorised disclosure or misuse allegation must trigger the approved incident process and immediate suspension of Part B.

## 10. Decisions required before approval

The VDC must decide and document:
1. The exact planning purpose and responsible owner for Part A.
2. Whether an institution directory is needed and which fields may be public, restricted or omitted.
3. Who may verify institution authority and approve listing, correction, restriction or removal.
4. The approved broad-zone and institution/service classification lists.
5. The review interval and retention period for institution records.
6. Whether Part B is unnecessary and should remain permanently disabled. This is the recommended default.
7. If Part B is proposed, the necessity case, legal/ethics authority, privacy impact assessment, consent wording, category governance, access list, retention and independent disclosure/security approval.
8. The competent authority that may authorise any sensitive-data collection and publication.

## 11. Approval and implementation status

- This is a content draft only, not a VDC resolution or legal opinion.
- No religious affiliation or belief data has been collected through this document.
- Part B is disabled by default and must remain unavailable until every mandatory precondition is evidenced and approved.
- Part A is also not approved for fieldwork until the VDC approves its purpose, institution contact process, directory fields and privacy rules.
- No digital form, printable field form, database schema, offline workflow, publication process or live application feature is certified by this draft.
- No real community data collection is authorised.

**Recommended decision:** develop Part A as a consent-based institution/service directory only if the VDC confirms a practical planning need; keep individual religious self-description (Part B) disabled unless an exceptional, documented necessity is established.
