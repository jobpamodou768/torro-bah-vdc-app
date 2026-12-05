# Torro Bah VDC — Research and Statistics governance decision pack v0.1

**Status:** Draft for discussion only. This is not an approval, consent form, fieldwork authorisation or publication permission.
**Prepared:** 5 December 2026
**Evidence basis:** Repository review and synthetic-only tests; no respondent data used.

## 1. Purpose

The Research and Statistics module has 20 draft questionnaire schemas. Formal approvals remain 0/20. All schemas remain disabled, real-data fieldwork is not authorised, and no public or donor-facing statistics are authorised.

Before safe statistical publication can be considered, the VDC must decide what units reports protect, whether records may be linked, what minimum evidence may be retained to prevent repeated-query disclosure, who approves releases, and which reports/channels are permitted. These are governance decisions, not engineering defaults.

Repeated-query disclosure can occur when individually acceptable reports are compared over time or across studies. Small changes in the included population may allow inferences about a person, household or other protected unit. Minimum cell-size rules alone do not address every such risk.

## 2. Current status

| Item | Status |
|---|---|
| Draft questionnaire schemas | 20/20 |
| Formal questionnaire approvals | 0/20 |
| Real-data fieldwork and collection | Not authorised; schemas disabled |
| Production repeated-query enforcement | Not implemented |
| Production cohort-evidence table or key | Not created |
| Public/donor-facing statistics | Not authorised |
| Engineering tests | Synthetic fixtures in disposable PostgreSQL/local Supabase only |

The latest Research CI run **47545695594** passed all three jobs: static security/contract tests, PostgreSQL runtime tests and isolated Supabase Auth/RLS integration. Its two-session concurrency test also passed. This is technical test evidence only; it is not VDC approval or proof of production integration.

## 3. Nine decisions requiring VDC and independent review

All gates G1–G9 are currently OPEN. The VDC may discuss them, but specialist decisions must receive the independent review stated below. No default is assumed.

### G1 — Protected unit for each reporting profile
**Question:** What unit must be protected when reports are compared?
Options to assess include an individual, household, institution, business, community group or another purpose-specific unit.
**Why it matters:** A household survey and an institutional assessment may require different units. A wrong choice can expose information or make useful reporting impossible.
**Record:** Define the unit for each approved reporting profile, exceptions and rationale.
**Review:** VDC plus independent statistician/privacy reviewer.

### G2 — Repeat visits, deduplication and cross-study linkage
**Question:** Should repeat visits count as one protected unit? May the same unit be recognised across studies or reporting profiles?
Options to assess: within-study deduplication only; specified cross-study linkage for a documented purpose; no cross-study linkage; or narrowly controlled exceptions.
**Why it matters:** Treating the same household as unrelated across reports can hide overlap. Cross-study linkage can itself create tracking risks. No cross-study linkage is currently approved.
**Record:** Permitted scope, exclusions, purpose, exception authority and safeguards.
**Review:** VDC plus independent privacy/legal/statistical review.

### G3 — Purpose, consent compatibility and data-subject rights
**Question:** What documented purpose and authority would permit retaining the minimum evidence needed to prevent unsafe repeated releases?
Consider participant information and consent, necessity, proportionality, rights and whether a less linkable method would work. Applicable Gambian legal requirements should be assessed by a qualified reviewer.
**Why it matters:** A technical control can still create privacy risks if linkable evidence is retained without a clear, valid purpose.
**Record:** Approved purpose, scope, necessity assessment, participant-information/consent implications and review evidence.
**Review:** VDC plus appropriate independent privacy/legal reviewer. This pack is not legal advice.

### G4 — Representation of protected membership evidence
**Question:** If retention is permitted, what technical representation may allow comparison without exposing identities to ordinary users?
Experts may assess keyed pseudonymous tokens, encrypted cohort representations evaluated only within a restricted server boundary, or another method. None is selected or approved. Plain hashes of respondent/interview IDs are not an acceptable shortcut; pseudonymous tokens may remain sensitive/linkable data.
**Record:** Method/version, linkability and collision analysis, VDC separation, leakage risks, access controls and rationale.
**Review:** Independent security/cryptography reviewer.

### G5 — Key custody and cryptographic lifecycle
**Question:** If a keyed/encrypted method is approved, who owns key custody and what happens on loss, exposure, rotation or revocation?
Address accountable ownership, separation of duties, non-exportability, backup/disaster recovery, rotation, compromise response, audit and fail-closed behavior when keys are unavailable.
**Record:** Approved key-management and recovery plan.
**Review:** Security owner plus independent security reviewer. No production key before approval.

### G6 — Retention, deletion, withdrawal, correction and anonymisation
**Question:** How long is evidence retained for unpublished candidates, denied candidates and actually published releases? What happens after participant withdrawal, source anonymisation, correction, supersession or key expiry?
**Why it matters:** Deleting all history may remove the ability to detect overlap; keeping it indefinitely may be excessive or inconsistent with participants' rights.
**Record:** Retention criteria, deletion triggers, handling of failed candidates, withdrawal/correction process and review date.
**Review:** VDC plus independent privacy reviewer.

### G7 — Approved reporting catalogue, periods and thresholds
**Question:** Which report profiles may be produced, for what purpose and audience, using which studies, periods, frequencies and breakdowns?
Define minimum denominator/cell thresholds, complementary suppression, rare-category/small-area restrictions, and who may request profile changes.
**Why it matters:** Unrestricted combinations and repeated date ranges can increase disclosure risk.
**Record:** Versioned approved reporting catalogue and restrictions.
**Review:** VDC plus independent statistician.

### G8 — Approval roles, audit and publication channels
**Question:** Who prepares, reviews, independently assesses, approves and publishes each release? Which channels are allowed: internal dashboard, meeting paper, PDF, CSV, website, donor report or public link?
Define separation of duties, whether every release needs recorded approval, intended audience, correction/withdrawal process and audit evidence.
**Why it matters:** A preparer must not bypass review and publish alone. Approval must apply to the exact content and destination.
**Record:** Roles/permissions, approval sequence, allowed channels and audit requirements.
**Review:** VDC governance, with independent review where the policy requires it.

### G9 — Route coverage and bypass acceptance
**Question:** What evidence is required to prove every way of viewing, exporting or sharing statistics uses the same approved release?
Engineering must inventory dashboard/API, PDF, CSV, spreadsheet, print, proposal generators, scheduled reports, caches, shared links, manual aggregate entry, administrative/service-role paths, direct database access and status changes.
**Why it matters:** Protecting one screen or export is insufficient if another route bypasses the checks.
**Record:** Approved route inventory, bypass-test evidence and acceptance criteria.
**Review:** Engineering plus independent security reviewer.

## 4. What has been tested — and what has not

Synthetic tests currently cover overlap blocking despite changed labels/periods, disjoint cohorts, VDC isolation, cross-profile overlap in the test model, immutable history, invalid evidence rejection, exact content/policy binding and a two-session race in which one overlapping release is rejected.

These tests exercise draft SQL and synthetic models. They do **not** prove production integration with the actual Research calculator, manual aggregate route, update/review/approve/publish lifecycle or every renderer/export path. That work remains unimplemented and unauthorised.

## 5. Decisions not requested by this pack

This pack does not automatically approve the 20 questionnaires; authorise enumerators or real-data collection; select an identity-linkage or cryptographic method without review; approve a production migration/deployment; or authorise public/donor-facing releases. Each requires its own evidence and formal process.

## 6. Suggested VDC meeting procedure

1. Circulate this draft to the 20 recognised members before the meeting.
2. Explain each gate and allow questions.
3. Record options and discussion; refer specialist questions to the independent reviewers listed.
4. Adopt only resolutions members understand and that fall within VDC authority.
5. Record exact resolution wording, decision method/outcome, approvers and roles, date, minutes reference, conditions, dissent/abstentions and required independent review.
6. Leave unresolved gates OPEN. Silence, absence, an unsigned draft or technical test success is not approval.
7. Send formally adopted and independently reviewed decisions to engineering for a separate implementation plan.

## 7. Resolution record template

Copy this for each gate:
- **Gate ID/title:**
- **Meeting date and venue:**
- **Exact resolution proposed:**
- **Options considered:**
- **Outcome:** adopted / deferred / rejected
- **Decision method and recorded result:**
- **Rationale, conditions, scope and exclusions:**
- **VDC minutes/reference number:**
- **Authorised approvers and roles:**
- **Independent reviewer and evidence (if required):**
- **Effective date and review/expiry date:**
- **Policy/document version:**
- **Outstanding actions and responsible persons:**

Do not mark a gate approved until its required independent review is complete. Changes to an approved policy must be versioned and reviewed again.

## 8. Interim safeguards

Until the relevant decisions and reviews are complete:
1. Keep all 20 questionnaire schemas draft-only and disabled.
2. Do not conduct real-data fieldwork or collection.
3. Do not create production cohort-evidence tables, persistent identity tokens or production cryptographic keys.
4. Do not enable production repeated-query publication.
5. Keep manual aggregate payloads non-publishable.
6. Continue synthetic-only tests in disposable environments.
7. Do not merge, deploy or activate production changes without separate required authorisation.

**Prepared for discussion by Torro Bah VDC. This is a governance aid, not a substitute for the VDC constitution, formal minutes, qualified independent advice or applicable law.**
