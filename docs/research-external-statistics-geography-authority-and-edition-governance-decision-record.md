# External Statistics — Geography Authority and Edition Governance Decision Record

**Record ID:** GOV-05-GEO-01 (proposed tracking identifier; does not create a new governance decision ID)  
**Decision ID:** GOV-05  
**Status:** TEMPLATE — NOT SUBMITTED, NOT APPROVED  
**Prepared:** 5 December 2026  
**Decision authority:** Not yet identified; must be established under GOV-01 and GOV-02  
**Related proposal:** `docs/research-external-statistics-geography-system-identity-edition-decision-proposal.md`  
**Safety boundary:** This is a governance record template and evidence checklist only. It is not an approval, authority designation, schema freeze, migration instruction or permission grant.

## 1. Purpose

This record is to be completed by the formally authorised governance body when deciding which geography authorities/systems may be treated as authoritative for external statistics and which data model represents a system family and its editions.

It deliberately separates two questions that must not be collapsed:

1. **Authority policy:** which issuing authorities, schemes, countries/territories and intended uses are accepted, and who verifies and approves them?
2. **Identity/edition model:** how does the catalogue distinguish a continuing system family from a particular published edition?

Approval of a data model does not approve any authority or geography dataset. Approval of an authority does not approve a schema design, crosswalk, mapping, or geographic transformation.

## 2. Current decision state

| Item | Current state | Evidence |
|---|---|---|
| GOV-05 authority and version policy | OPEN | Existing governance decision register |
| System-family versus edition model | OPEN | Three-option decision proposal |
| Preferred engineering model | Option B recommended for consideration only | Decision proposal; not governance approval |
| Authoritative Gambian geography sources | NOT SELECTED | No authority evidence submitted or approved in this record |
| Other country/international sources | NOT SELECTED | No authority evidence submitted or approved in this record |
| Crosswalks and geographic transformations | NOT AUTHORISED | Separate design and approval required |
| Migration readiness | NOT READY | Current migration preflight |

No field in this table may be changed to approved without a signed/recorded decision from an authorised body and supporting evidence.

## 3. Decision authority and quorum — mandatory before substantive approval

Complete before considering the options:

- **Platform/shared-catalogue owner (GOV-01):**
- **Catalogue proposal, verification and approval roles (GOV-02):**
- **Name of authorised decision body:**
- **Legal/constitutional/organisational basis for its mandate:**
- **Decision-maker names or role identifiers:**
- **Quorum and voting/consensus rule:**
- **Conflict-of-interest declarations and handling:**
- **Independent technical reviewer:**
- **Research/statistical subject-matter reviewer:**
- **Geography/administrative-boundary authority reviewer:**
- **Rights/licensing reviewer, where relevant:**
- **Evidence location and record custodian:**

If the authority, mandate or decision procedure cannot be established, record **DEFERRED — AUTHORITY NOT ESTABLISHED**. An individual developer, VDC officer, platform operator or informal working group must not approve a platform-wide authority policy without a documented mandate.

## 4. Decision A — system family and edition identity model

Select exactly one only after reviewing the three-option proposal:

- [ ] **Option A:** each row in `research_catalogue_geography_systems` represents one exact edition; retain two geography tables and define edition-specific `system_code`.
- [ ] **Option B:** stable system-family identity plus a separate exact-edition table; proposed target inventory becomes 18 tables (13 shared, 5 VDC-owned).
- [ ] **Option C:** stable family identity with edition metadata embedded in geography entity rows; accept documented denormalisation and lifecycle limitations.
- [ ] **DEFER:** insufficient evidence or authority to decide.

**Decision rationale:**

**Accepted trade-offs and known limitations:**

**Rejected options and reasons:**

**Does this decision require blueprint/inventory amendment?**

**Does this decision require revised observation/comparison references?**

**Conditions before schema contract freeze:**

No option is preselected. Option B is the engineering proposal's recommendation only. If Option B is selected, the target inventory and every dependent relationship, field map, RLS/RPC contract, test plan and preflight must be reconciled before migration work.

## 5. Decision B — authority eligibility policy

For each proposed authority/system, complete a separate evidence entry. Do not approve an authority merely because it is government-branded, appears in a search result, is cited by a publisher, or has a downloadable file.

### 5.1 Authority evidence checklist

- [ ] Exact legal/official authority name and any former names.
- [ ] Official mandate, enabling law, regulation or formally delegated responsibility.
- [ ] Evidence that the mandate covers the proposed geography domain and intended use.
- [ ] Official source domain and verified publication location.
- [ ] Contact or institutional confirmation route.
- [ ] Scheme/system's exact official name and description.
- [ ] Country/territory and geographic coverage; document multi-country or non-country scope.
- [ ] Intended classification: administrative, statistical, electoral, service-delivery, customary, census, or other (specify).
- [ ] Edition/version label exactly as published.
- [ ] Publication/release date and effective dates, where stated.
- [ ] Correction, withdrawal and supersession notices checked.
- [ ] Code structure, code reuse policy and hierarchy documentation.
- [ ] Official level definitions and parent-child rules.
- [ ] Boundary/geometry documentation and source lineage, if geometry is in scope.
- [ ] Licence, copyright, terms of use, attribution and redistribution permissions reviewed.
- [ ] Data quality limitations, completeness and known coverage gaps documented.
- [ ] Independent reviewer and verification date recorded.
- [ ] Conflicting authorities or overlapping mandates identified and resolved or explicitly left unresolved.

**Evidence is not established** where a mandatory item is absent, contradictory or unverifiable. The safe outcome is not to approve the authority/edition for canonical mapping; source-reported labels may still be retained as provenance.

### 5.2 Proposed authority evidence entry

| Field | Entry |
|---|---|
| Authority name (exact) | |
| Official mandate / legal basis | |
| Scheme/system name | |
| Intended use and domain | |
| Country/territory/scope | |
| Official source URL(s) | |
| Edition label | |
| Publication/release date | |
| Effective date range (if stated) | |
| Correction/supersession status | |
| Licence/attribution evidence | |
| Code/hierarchy documentation | |
| Verification reviewer and date | |
| Independent reviewer and date | |
| Evidence references/checksums | |
| Proposed status | Not submitted / proposed / verified / approved / rejected / withdrawn |

Repeat this evidence entry for every authority and every edition. Approval of one edition does not automatically approve all past or future editions.

## 6. Decision C — country, territory and intended-use scope

For each approved authority/edition, specify:

- Exact geographic scope and any exclusions.
- Whether the scheme is national, subnational, cross-border, regional or global.
- Whether it is suitable for administrative, statistical, electoral, service-delivery, customary or another specific use.
- Whether it is accepted for source attribution only, canonical entity references, or a separately approved downstream purpose.
- How disputed, overlapping or changing jurisdictions are handled.
- Whether the same authority operates distinct schemes for different purposes.

A country association is descriptive scope; it does not prove every record represents a sovereign or administrative geography. Do not assume that national statistical and administrative boundaries are interchangeable.

## 7. Decision D — edition lifecycle and historical integrity

The approving body must define or explicitly defer:

- Edition identifier namespace and uniqueness.
- Whether edition labels may be reused, and how a reused label is disambiguated.
- Publication date versus entity effective date.
- Draft, verified, approved, deprecated, superseded, corrected and withdrawn states.
- Who may propose, verify, approve, correct and withdraw an edition.
- Whether an edition is immutable after approval and the controlled correction mechanism.
- Whether editions can formally supersede one another and what evidence proves succession.
- How an edition withdrawn by its publisher remains visible for historical references.
- Whether and how an edition can be restored after withdrawal.
- Retention of original files, source snapshots, licence evidence and checksums.
- Actor, timestamp, reason and independent review requirements for each lifecycle event.

Do not infer publication/effective dates from record creation timestamps. Do not silently replace a previously approved edition or rewrite observations.

## 8. Decision E — geographic entity identity and change semantics

The decision must explicitly address:
- Code uniqueness within an exact edition and temporal scope.
- Code reuse for a different place.
- Renames with confirmed continuity.
- Code changes with confirmed continuity.
- Boundary adjustments and materiality thresholds.
- Splits, mergers, dissolutions and newly created entities.
- Parent changes and hierarchy reclassification.
- Uncertain identity continuity.
- Authority corrections and retrospective notices.

For each change type, specify required authority evidence, whether a new entity/version is created, who reviews the continuity assertion, and how historical references are retained.

The platform must not infer continuity from name similarity, code equality, transliteration, geographic proximity, geometry overlap, containment or a matching parent label.

## 9. Decision F — crosswalks and transformations

**Default state: NOT AUTHORISED.**

This record does not approve:
- cross-authority equivalence;
- cross-edition entity matching;
- boundary crosswalks;
- split/merge allocation;
- parent-level aggregation or roll-up;
- geometry-based conversion;
- imputation of missing geographic identity.

If a future proposal requests any of these, it must have a separate contract specifying relation types, evidence thresholds, effective dates, uncertainty, allocation/weighting, precision, provenance, approval independence, reproducibility and disclosure controls. Approval of GOV-05 alone does not activate them.

## 10. Decision G — catalogue access, audit and operational controls

Confirm the governance decisions remain consistent with:
- GOV-01 shared catalogue ownership;
- GOV-02 proposal/verification/approval authority;
- GOV-03 catalogue read visibility;
- GOV-04 copyright/licensing/attribution;
- GOV-05 geography authority/version policy.

Minimum interim controls:
- ordinary VDC roles do not gain shared-catalogue write access;
- source-reported geography remains available even where canonical mapping is unresolved;
- canonical mapping is optional and must reference an approved exact edition/entity;
- client-supplied IDs are validated server-side;
- historical references cannot be cascade-deleted;
- tenant-owned observations and local place assessments remain isolated by VDC;
- shared catalogue actor provenance and audit are separately governed;
- no crosswalk or aggregation occurs by implication.

## 11. Formal decision outcome

Complete only after the authorised decision process:

**Decision status:** [ ] Proposed  [ ] Approved  [ ] Rejected  [ ] Deferred

**Decision text (precise and bounded):**

**Selected identity/edition model:** A / B / C / Deferred

**Authorities and editions approved (attach evidence IDs):**

**Countries/territories and intended-use scope:**

**Explicit exclusions:**

**Crosswalk/transformations:** Not authorised / Separate approval required / (any narrower approved scope must be separately specified)

**Conditions and implementation gates:**

**Review date or trigger:**

**Decision date:**

**Approving body:**

**Chair/authorised signatory:**

**Recorded vote/consensus and quorum evidence:**

**Independent reviewers:**

**Conflict-of-interest declarations:**

**Official minutes/resolution reference:**

**Evidence archive reference:**

An incomplete or unsigned record is not an approval. A recorded decision must be versioned and retained; later amendments require a new decision record and must not overwrite the historical one.

## 12. Implementation gates after approval

Even after GOV-05 is approved, no migration begins automatically. The following remain mandatory:
1. Resolve GOV-01 and GOV-02 authority/ownership and workflow.
2. Resolve relevant licensing and access decisions (GOV-03/GOV-04).
3. Update the blueprint, domain contract, integrated reconciliation, field mapping and target inventory to the selected model.
4. Reconcile exact composite keys, uniqueness, validity, lifecycle and deletion behaviour.
5. Update observation and comparison exact-version references.
6. Complete shared-catalogue RLS/grant/RPC design and independent review.
7. Define and test append-only actor provenance and audit.
8. Run adversarial tests against disposable local PostgreSQL/Supabase with synthetic fixtures.
9. Re-run the complete migration preflight and obtain explicit migration/deployment approval separately.

**Current migration readiness remains NOT READY.** Approval of this governance record alone does not authorise SQL, hosted Supabase changes, data import, permissions, deployment or PR merge.

## 13. Current disposition

This template is intentionally blank. No authority, system, edition, identity model, country scope or crosswalk is approved here. The engineering proposal's Option B recommendation remains a recommendation only. GOV-05 remains OPEN until the authorised body completes and approves this record with evidence.

## 14. Change log

- 5 December 2026: created a structured GOV-05 decision-record template separating authority policy from system-family/edition schema semantics, with evidence requirements, lifecycle questions, approval controls and post-approval implementation gates.
