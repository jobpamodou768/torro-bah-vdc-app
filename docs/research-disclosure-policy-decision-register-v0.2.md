# Research disclosure policy — decision register v0.2

**Status:** Product-owner development defaults selected through design review; VDC-specific adoption and required independent reviews remain pending.
**Decision date:** 5 December 2026.
**Applies to:** Multi-VDC Research and Statistics platform design.
**Evidence:** Design review and synthetic repository tests only. No real participant data used.

## Decision protocol

This register distinguishes three things:

1. **Platform development default:** A product-level rule selected for the shared software design.
2. **VDC-specific adoption/configuration:** A VDC's authorised decision about its own research purposes, data, consent and publication.
3. **Independent or legal review:** Any review required by applicable law, privacy obligations, statistical practice, security assurance or the VDC's own rules.

A development default is not a VDC resolution, legal determination, consent, fieldwork authorisation or publication approval. The software must preserve those distinctions. A VDC may adopt stricter protections; it must not weaken platform minimum safeguards. Any exception to a platform default must be explicit, scoped, justified, reviewed and auditable.

## Selected development defaults

### G1 — Protected reporting unit

**Status:** SELECTED AS PLATFORM DEVELOPMENT DEFAULT; VDC-specific adoption and independent review pending.

**Decision wording:** Apply purpose-dependent disclosure protection. Individual privacy is the baseline. Select the protected reporting unit according to the research purpose, data sensitivity, realistic re-identification risk and the unit actually represented by the measure. Household-level reporting may be appropriate for household service-access measures; personal-experience measures require protection against disclosure about individuals. Do not assume that household aggregation alone protects individuals.

**Options considered:** Individual-only protection; household-only protection; both; purpose-dependent protection.

**Selected option and rationale:** Purpose-dependent protection, with individual privacy as the baseline. This avoids a one-size-fits-all rule and recognises that the correct unit depends on the question and disclosure risk.

**Scope and exclusions:** This is a policy-design default, not a numeric suppression threshold or an approval to publish. Thresholds, reporting profiles, dimensions and exceptions remain subject to G7 and applicable VDC review.

**Required controls and evidence:** Every reporting profile must declare its protected unit and rationale; small-cell and complementary-disclosure risks must be evaluated; missing or ambiguous unit configuration must fail closed. Test only with synthetic data until the required approvals exist.

### G2 — Repeat visits, duplicate detection and cross-study linkage

**Status:** SELECTED AS PLATFORM DEVELOPMENT DEFAULT; VDC-specific adoption and independent privacy/legal/statistical review pending.

**Decision wording:** Permit duplicate detection and record matching only within the scope of an authorised study and only where the study purpose, notice/consent basis and approved method support it. Preserve legitimate follow-up visits as distinct observations where the study design calls for repeated measurement. Do not automatically link participants or households across separate studies. Cross-study linkage requires a separately documented purpose, compatible authority/consent, proportionality assessment, privacy safeguards and appropriate approval before any implementation or use. Do not create a permanent universal research identifier.

**Options considered:** No linkage; within-study linkage only; cross-study linkage; purpose-limited linkage.

**Selected option and rationale:** Purpose-limited linkage. It supports legitimate longitudinal research and duplicate control without making cross-project identity correlation the default.

**Scope and exclusions:** This decision does not choose a matching algorithm, token format, identifier source, cryptographic key design or retention period. Those depend on G3, G4, G5 and G6. It does not authorise real-data matching.

**Required controls and evidence:** Study-scoped matching; no cross-study linkage by default; no universal identifier; preserve legitimate repeat observations; keep corrections, withdrawals and superseded records auditable under an approved retention policy; fail closed when study scope or authority is missing. Validate with synthetic fixtures and adversarial tests only.

## Validation against multi-VDC platform principles

The selected defaults are intended to apply consistently across VDC tenants:

- **Privacy minimum:** A VDC may select stricter protections, but cannot turn off platform minimum safeguards.
- **Tenant separation:** A VDC's research records, configuration, approvals and evidence must remain isolated from other VDCs.
- **Purpose limitation:** A technical ability to match or aggregate records does not itself establish permission to do so.
- **No silent identity correlation:** Cross-study linkage is off by default; no universal research identifier is introduced.
- **Repeat-measure integrity:** Legitimate follow-up observations are not automatically treated as duplicates.
- **Fail-closed operation:** Missing purpose, protected-unit, authority or scope configuration must prevent publication or linkage.
- **Human accountability:** The platform records who configured, reviewed and authorised a VDC-specific activity; it does not manufacture authority.
- **No real-data activation by this register:** These decisions do not authorise fieldwork, collection, matching, disclosure or publication.

## Implementation boundary

The engineering team may implement the safe, non-production foundations of these defaults: versioned policy configuration, explicit per-study scope, validation that rejects missing policy settings, tenant-isolation tests, synthetic duplicate/follow-up test cases, and audit-ready decision metadata.

Do not implement or enable production identity tokens, cross-study matching, a production cohort-evidence ledger, disclosure thresholds, real-data collection, or publication based solely on this register. Those require the relevant remaining decisions, independent reviews and VDC-specific authority.

## Decision log and remaining gates

| ID | Development decision | Status | Remaining dependency |
|---|---|---|---|
| G1 | Purpose-dependent protected unit; individual privacy baseline | SELECTED — development default | VDC-specific adoption; independent privacy/statistical review; G7 reporting profiles |
| G2 | Purpose-limited linkage; within-study only where justified; cross-study off by default | SELECTED — development default | VDC-specific adoption; G3 purpose/authority; G4 identity method; G5 key design; G6 lifecycle |
| G3 | Lawful purpose, consent compatibility, proportionality and data-subject rights | OPEN | Appropriate VDC and privacy/legal review |
| G4 | Membership evidence representation and linkability/collision analysis | OPEN | Independent security/cryptography review |
| G5 | Key custody, non-exportability, backup, rotation, compromise and revocation | OPEN | Security owner and independent review |
| G6 | Retention, deletion, withdrawal, correction and anonymisation | OPEN | VDC-specific policy and privacy review |
| G7 | Reporting catalogue, periods, dimensions, frequency and thresholds | OPEN | VDC-specific review and statistical review |
| G8 | Approval roles, independent review, audit evidence and publication channels | OPEN | VDC governance and role separation |
| G9 | Artifact binding, renderer inventory, service-role paths and bypass threat model | OPEN | Engineering and security acceptance |

## VDC-specific adoption record

For each VDC, record the tenant, policy version, authorised decision-maker(s), decision date, scope, any stricter settings, required independent reviewer, review date and evidence reference. Do not mark a VDC policy adopted without the applicable authority and evidence. Where a VDC has not configured or adopted a policy, retain safe restrictive defaults and do not enable real-data fieldwork or publication.

## Current governance and release state

- Questionnaire schemas drafted: 20/20.
- Formal questionnaire approvals: 0/20 (last verified state).
- Real-data fieldwork: not authorised (last verified state).
- G1 and G2: selected as platform development defaults only; VDC-specific adoption and reviews pending.
- G3–G9: open.
- Repeated-query production enforcement: not implemented.
- Production migration, deployment, merge and publication enablement: not authorised by this register.

**This document records product-development decisions, not approval on behalf of any VDC.** Technical CI success and synthetic tests do not replace legal review, independent assurance or VDC-specific authority.
