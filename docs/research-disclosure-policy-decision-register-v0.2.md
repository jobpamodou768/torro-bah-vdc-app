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

### G3 — Research purpose, consent compatibility and participant rights

**Status:** SELECTED AS PLATFORM DEVELOPMENT DEFAULT; VDC-specific adoption and applicable legal/privacy review pending.

**Decision wording:** Require every research project to declare and document its purpose before collection. Provide participants with clear, accessible information about what is collected, why, intended uses, access and relevant rights. Use informed consent as the normal default for voluntary community surveys; where another lawful basis is relied upon, document and review it rather than assuming it. Do not automatically reuse information for a different study or secondary purpose. Collect only information necessary for the declared purpose. Allow participants to decline optional questions without unfair penalty. Provide controlled, auditable processes for correction, withdrawal and handling of existing records, subject to applicable law and approved retention rules.

**Options considered:** Broad reusable consent; purpose-specific consent; consent as default with documented lawful alternatives; unrestricted secondary use.

**Selected option and rationale:** Purpose-specific, informed participation with consent as the normal default and documented lawful alternatives where appropriate. This gives participants understandable choices and limits unexpected reuse while allowing legitimate research where a different lawful basis is properly established.

**Scope and exclusions:** This is a platform safeguard, not legal advice or a determination that consent is the lawful basis for every processing activity. It does not set retention periods or decide the consequences of withdrawal; those remain for G6 and applicable legal review. It does not authorise real-data collection.

**Required controls and evidence:** Store purpose declarations, participant information/consent evidence and research responses as separate, access-controlled records. Version consent materials and record the version presented and participant choice. Enforce purpose scope on exports, analysis and reuse. Make optional questions genuinely skippable. Route correction/withdrawal requests through an auditable workflow and apply the approved retention policy. Fail closed when purpose or authority is missing.

### G4 — Membership evidence and research identity separation

**Status:** SELECTED AS PLATFORM DEVELOPMENT DEFAULT; independent security/cryptography review and VDC-specific adoption pending.

**Decision wording:** Keep official VDC membership records separate from research response records. Do not expose membership IDs, names, telephone numbers or other direct identifiers in research datasets, and do not reuse a VDC membership number as a research identifier. Where participant matching is genuinely necessary and authorised for a specific study, use a study-scoped pseudonymous identifier. Keep any identity-to-research mapping separately protected with narrowly restricted access; ordinary researchers must not be able to reverse the pseudonym to identify a participant. Identity matching must be optional and disabled unless the study has a documented need and appropriate authority. Validate uniqueness, collision handling and access controls before any use.

**Options considered:** Direct membership identifiers in research; one universal pseudonym; study-scoped pseudonyms; no participant matching.

**Selected option and rationale:** Separate membership and research systems, with study-scoped pseudonyms only when necessary and authorised. This reduces unnecessary identity exposure and prevents a membership register from becoming a general research-tracking system.

**Scope and exclusions:** This decision does not select a token-generation algorithm, cryptographic construction, secret/key storage method, mapping-table schema or retention period. Those require G5 and G6 plus independent security review. A pseudonym is not anonymous data; it remains sensitive where re-identification is possible. This decision does not authorise real-data matching.

**Required controls and evidence:** Enforce tenant and study scope; never use membership IDs as research IDs; separate mapping access from research access; prohibit researcher-facing reverse lookup; audit authorised mapping access; assess collision and linkability risks; fail closed when study purpose or authority is absent. Use synthetic data only for tests until required reviews and approvals exist.

### G5 — Encryption key custody, lifecycle and recovery

**Status:** SELECTED AS PLATFORM DEVELOPMENT DEFAULT; security architecture selection and independent security review pending.

**Decision wording:** Protect sensitive research data with modern, authenticated encryption in transit and at rest. Keep cryptographic keys separate from the data they protect. Restrict key use to explicitly authorised services and workflows, with least-privilege access and auditable key lifecycle events. Support key rotation, revocation, compromise response and documented recovery procedures. Do not give administrators routine access to plaintext participant data merely because they administer the platform. Maintain cryptographic and administrative separation between VDC tenants; one VDC's keys must not decrypt another VDC's research data. Protect identity-mapping material separately from research response data so compromise of one protection domain does not automatically expose the other.

**Options considered:** Shared platform-wide key; per-VDC key domains; per-study or per-data-class key separation; device-held encryption; managed key-management service or hardware security module; hybrid envelope encryption.

**Selected option and rationale:** Adopt tenant-isolated key domains and separate protection domains for identity mappings and research responses, with least-privilege access, auditable lifecycle management and a tested recovery/compromise process. The exact cryptographic architecture remains open pending threat modelling and independent review. Device-held encryption may be an additional protection layer, not the sole recovery or availability mechanism for multi-user VDC workflows.

**Scope and exclusions:** This is a security requirement, not approval of a particular key provider, algorithm, key hierarchy, backup design or recovery custodian. Do not place raw keys in application code, ordinary database rows, logs, exports or client-readable configuration. Recovery must not create an undocumented universal administrator decryption path. This decision does not authorise production key creation or real-data processing.

**Required controls and evidence:** Document key generation, storage, access, rotation, revocation, backup/recovery, compromise response and destruction. Separate tenant and data-class cryptographic domains. Enforce authenticated encryption and context binding. Audit key lifecycle events without logging key material or plaintext. Test tenant isolation, access denial, rotation, revocation, recovery and loss scenarios with synthetic data. Complete independent security review before production use. The existing Android Keystore prototype and emulator tests are not production assurance; physical-device verification remains outstanding.

### G6 — Retention, deletion, withdrawal, correction and VDC exit

**Status:** SELECTED AS PLATFORM DEVELOPMENT DEFAULT; retention schedules and VDC-specific adoption require applicable legal/privacy review.

**Decision wording:** Require every study to define a documented retention period, review date and disposal process before collection. Retain identifiable and pseudonymous research information only for the approved period and purpose; prohibit indefinite retention by default. Provide controlled workflows for participant withdrawal and correction requests, assessing applicable law, consent terms, research integrity and whether records can lawfully be deleted, restricted, excluded or retained. Never silently overwrite an approved research record; preserve an auditable correction history. Securely delete information when its approved retention period expires unless a documented lawful obligation or justified exception requires retention. Ensure backups have defined expiry and restoration safeguards so deleted data is not silently reintroduced. Each VDC controls its own schedule within platform minimum safeguards. Provide secure, authorised export and deletion processes when a VDC exits, subject to applicable obligations.

**Options considered:** Indefinite retention; one fixed platform-wide period; study-specific documented schedules; deletion on every withdrawal request; controlled case-by-case withdrawal and correction handling.

**Selected option and rationale:** Study-specific, purpose-based retention schedules with mandatory review dates, controlled rights-request workflows and auditable corrections. A single fixed period is unlikely to suit every study; indefinite retention is not acceptable as a default.

**Scope and exclusions:** This is not a legal determination of mandatory retention periods or an assertion that every withdrawal request requires erasure of every record. The consequences depend on applicable law, the information provided to participants, the lawful basis, research integrity and approved policy. Published statistics and audit records require separate assessment; withdrawal must not automatically erase an entire research history or invalidate published outputs. Backup expiry, legal holds and VDC exit procedures must be specified before production use.

**Required controls and evidence:** Require a retention schedule, review date, purpose and disposal method in each study configuration. Record requests and decisions with restricted access and audit evidence. Preserve approved corrections as versioned events, not silent edits. Implement deletion across primary stores, derived datasets, exports and backup lifecycle according to approved rules. Prevent restored backups from reintroducing data already subject to deletion. Support tenant-scoped export and verified deletion on exit. Test lifecycle cases with synthetic data only; fail closed when retention policy is missing.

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
| G2 | Purpose-limited linkage; within-study only where justified; cross-study off by default | SELECTED — development default | VDC-specific adoption; G3 purpose/authority; G4 identity method; G5 key design; G6 lifecycle |\n| G3 | Declared purpose, informed participation, consent default, purpose limitation and participant-rights workflows | SELECTED — development default | Applicable legal/privacy review; VDC-specific adoption; G6 retention and withdrawal rules |\n| G4 | Separate membership and research identity; study-scoped pseudonyms only when justified | SELECTED — development default | Independent security/cryptography review; G5 key design; G6 lifecycle rules |\n| G5 | Tenant-isolated key domains, separate protection domains, least privilege and auditable lifecycle/recovery | SELECTED — development default | Detailed architecture and threat model; independent security review |\n| G6 | Study-specific retention schedules, controlled withdrawal/correction and auditable deletion/exit | SELECTED — development default | Applicable legal/privacy review; VDC-specific retention schedule and adoption |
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
- G1–G6: selected as platform development defaults only; VDC-specific adoption and required reviews pending.
- G4–G9: open.
- Repeated-query production enforcement: not implemented.
- Production migration, deployment, merge and publication enablement: not authorised by this register.

**This document records product-development decisions, not approval on behalf of any VDC.** Technical CI success and synthetic tests do not replace legal review, independent assurance or VDC-specific authority.
