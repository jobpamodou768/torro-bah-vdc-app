# Geography Source Response Evaluation and Approval Procedure

**Status:** DRAFT PROCEDURE — GOVERNANCE REVIEW REQUIRED — NOT ADOPTED  
**Prepared:** 5 December 2026  
**Decision dependency:** GOV-05; governance ownership and authority dependencies GOV-01/GOV-02; licensing dependency GOV-04  
**Related documents:**
- `research-external-statistics-gambia-geography-source-evidence-catalogue.md`
- `research-external-statistics-gambia-geography-institutional-information-request-letters.md`
- `research-external-statistics-geography-authority-and-edition-governance-decision-record.md`
- `research-external-statistics-geography-system-identity-edition-decision-proposal.md`
- `research-external-statistics-integrated-catalogue-schema-reconciliation.md`
- `research-external-statistics-migration-preflight-review.md`

> **Non-operative draft:** This document proposes a repeatable review method. It does not establish an authorised approver, grant anyone permission, approve any institution or dataset, or authorise ingestion, migration, publication or use in production. The governance body, quorum, voting rules, conflicts process and delegated technical reviewers must first be formally established under the relevant governance decisions.

---

## 1. Purpose

This procedure defines how the project should receive, authenticate, assess, record and decide on evidence supplied by a national institution or other geography-data publisher.

The purpose is to prevent a common category error: treating an institution's general official status, a public webpage, a statistical table, a map image or a third-party boundary file as proof that a particular dataset edition is authoritative and suitable for a particular geography purpose.

Approval is always scoped to a **specific issuing authority, geography system/family, edition, geography class, intended use, geographic coverage and licence**. Approval of one does not imply approval of another.

## 2. Scope and non-scope

### In scope

- Official statistical geography, administrative geography, electoral geography, planning geography, settlement/places reference and geospatial reference sources.
- Replies to the draft GBoS, IEC, DLS and Ministry information requests.
- Public official instruments and releases discovered independently.
- Secondary datasets submitted for comparison, validation or clearly labelled illustrative use.
- New editions, corrections, withdrawals and supersession events.
- Evidence provenance, licence review, approval records and change control.

### Out of scope

- Deciding which institution has legal authority where the law is unclear; that requires documented legal/governance review.
- Defining or adjudicating a disputed boundary.
- Automatically reconciling different source codes or names.
- Treating an external dataset as a legal determination of village, ward, district or property boundaries.
- Authorising crosswalks, geographic aggregation, imputation or transformations.
- Collecting respondent data or changing VDC-owned observations.
- Database schema changes, SQL, migrations, RLS, RPCs, grants, permissions, hosted deployment or production configuration.

## 3. Governing principles

1. **Authority is domain-specific.** A body may be authoritative for electoral boundaries but not for census enumeration areas or cadastral parcels.
2. **Dataset approval is edition-specific.** A source institution may be accepted for one edition and one purpose without all its products being accepted.
3. **Legal status is not inferred from technical appearance.** A polished GIS layer or official-looking map does not substitute for the governing instrument.
4. **Statistical geography is not presumed to be administrative geography.**
5. **Publication date, reference date and legal effective date are separate fields.** Unknown dates remain unknown.
6. **Primary evidence takes precedence.** Secondary directories and aggregators are leads, not proof of national authority.
7. **Preserve source truth.** Keep source labels, codes, spelling, hierarchy and original files unchanged in the evidence archive.
8. **No silent equivalence.** Matching names, coordinates, codes or totals do not establish identity across systems or editions.
9. **No compensating score.** A strong technical score cannot offset missing legal authority, missing licence rights or uncertain provenance.
10. **Least privilege and tenant separation.** VDC users must not write to shared authority/edition records; shared-catalogue review must not expose private VDC records.
11. **Independent review.** The person compiling evidence must not be the sole reviewer or final approver.
12. **Traceable decisions.** Every approval, restriction, deferral or rejection must identify the evidence, scope, decision-maker, date and reasons.

## 4. Review roles — proposed, not assigned

The following are functional roles only. They do not grant permissions or establish who currently holds the authority.

| Function | Responsibility | Independence requirement |
|---|---|---|
| Evidence registrar | Logs receipt, preserves original files, records hashes and metadata | Must not alter source evidence |
| Institutional/mandate reviewer | Checks legal mandate and geography-domain authority | Must cite primary instruments |
| Geospatial/statistical reviewer | Checks geography semantics, geometry, codes, reference dates and suitability | Must be competent for the dataset type |
| Licensing reviewer | Checks rights for storage, display, analysis, derivatives and redistribution | Must record exact licence evidence |
| Security/data-governance reviewer | Checks provenance, access, privacy, integrity and tenant/shared boundaries | Independent of source ingestion |
| Decision authority | Approves, restricts, defers or rejects within a documented mandate | Quorum, conflicts and vote/consensus recorded |
| Catalogue custodian | Maintains approved record and lifecycle state after authorisation | Cannot self-approve changes |

The project must not invent a decision authority or assume that the Secretary, Chairperson, project developer or VDC executive automatically has authority to approve a national shared geography catalogue. GOV-01/GOV-02 and GOV-05 must define the governance body and its mandate first.

## 5. Evidence intake and preservation

For every received response or discovered artifact:

1. Assign a unique review reference, for example `GEO-REVIEW-YYYY-NNNN`; this is a document tracking reference, not a production catalogue ID.
2. Record date/time received, delivery route, sender institution, sending office and official role where verifiable.
3. Preserve the original email, signed letter, Gazette scan, dataset package, metadata, licence and attachments in a controlled evidence archive.
4. Record the exact document title, issuer, publication date, version/edition, reference date, legal effective date if stated, URL and access date.
5. Compute a cryptographic checksum for every digital source file in the later approved evidence-handling workflow; do not edit the original.
6. Record whether the item is an original, certified copy, official reproduction, unofficial scan, transcription, web summary or secondary copy.
7. Record all access conditions, confidentiality notices, fees and redistribution restrictions.
8. Link related instruments and versions, but do not overwrite prior evidence.
9. If a response is oral, prepare a dated note and seek written confirmation for material claims. An oral statement alone does not satisfy a hard approval gate.
10. If no response is received, record “no response received as of [date]”; do not interpret silence as confirmation.

Evidence must be stored with access appropriate to its licence and confidentiality. Do not place restricted datasets or personal information in a public repository.

## 6. Evidence hierarchy and conflict handling

### 6.1 Preferred evidence order

The following is a practical hierarchy, subject to the applicable legal framework:

1. Current primary legislation and legally operative Gazette instrument issued under that legislation.
2. Official signed/certified instrument or formal written confirmation from the competent authority.
3. Officially published dataset, technical specification, metadata and edition notes issued by that authority.
4. Official institutional catalogue or website entry.
5. International institutional directory that identifies a national authority or contact.
6. Secondary publisher/aggregator documentation with traceable upstream provenance.
7. Unattributed map, copied spreadsheet, community recollection or undocumented GIS file.

A lower-tier source can help locate primary evidence but cannot override a conflicting higher-tier legal instrument.

### 6.2 Conflicting evidence

When evidence conflicts:
- pause the approval;
- list the exact conflicting claims and documents;
- identify whether the conflict concerns legal authority, names/codes, geometry, publication/effective date, licence or scope;
- seek written clarification from the competent issuing body;
- request the current consolidated law and all amendments where legal texts conflict;
- preserve both versions and the resolution trail;
- do not select the newest-looking map, latest upload timestamp or largest dataset by default.

Unresolved material conflicts require **DEFERRED — EVIDENCE CONFLICT**.

## 7. Mandatory evaluation gates

Each gate must be marked **PASS**, **FAIL**, or **UNKNOWN** with evidence references and reviewer notes. UNKNOWN is not a pass. All mandatory gates must pass for approval.

### Gate A — Authenticity and provenance

- Can the issuer and issuing office be authenticated?
- Is the document/file traceable to the issuer's official channel or a verifiable signed/certified copy?
- Is the dataset's upstream source and production lineage known?
- Are the exact original files, metadata and checksums preserved?
- Are copies, transformations and processing steps identified?

**Fail/unknown outcome:** no canonical approval. A secondary copy may remain a research-only candidate.

### Gate B — Legal mandate and authority

- Is there a primary legal instrument or formal official confirmation supporting the institution's authority for this exact geography domain?
- Does the mandate cover the exact geography class and intended use?
- Is the institution the issuing authority, custodian, technical producer, repository, requesting body or publisher? Record these separately.
- If another institution demarcates or approves boundaries, are its instrument and role documented?
- Are relevant amendments and current legal status checked?

**Hard stop:** a general government mandate, official website or international directory alone does not establish authority for a specific boundary class.

### Gate C — System identity and geography semantics

- Is the geography system/family explicitly named?
- Is the geography type defined (LGA, district, ward, constituency, census area, settlement, cadastral unit, planning area, etc.)?
- Are parent-child relationships and level meanings documented?
- Is the dataset a polygon, point, line, code list, address/settlement register or statistical reporting table?
- Are geographic coverage, exclusions and boundary meaning clear?
- Is it explicitly distinguished from similarly named geography systems?

**Hard stop:** if a settlement list is mistaken for a village polygon, or electoral/statistical/administrative units are conflated, the record cannot pass.

### Gate D — Exact edition and temporal validity

- Is there an exact edition/release identifier, not merely a year inferred from a filename?
- Are publication date, reference date and legal effective date recorded separately?
- Is the applicable geography period known?
- Are correction, amendment, withdrawal and supersession histories known?
- Is historical version availability documented?
- Are code reuse, renaming, split and merger events explained?

**Hard stop:** no current or historical canonical approval where the edition cannot be identified or its temporal meaning is material but unknown.

### Gate E — Technical integrity and fitness for purpose

- Are official codes, names, levels and hierarchy supplied?
- Are file format, coordinate reference system, geometry type and metadata documented?
- Are scale/resolution, positional accuracy, coverage and known limitations disclosed?
- Are geometry validity and duplicate/overlap/gap checks defined for future testing?
- Is the dataset fit for the proposed use and geographic granularity?
- Is there a reconciliation path to the legal instrument where applicable?
- Can the project preserve source-native identifiers without forced normalization?

A dataset can pass for a limited reference/display purpose but fail for precision spatial analysis. The approval scope must say so.

### Gate F — Licence and permitted use

The exact rights must be confirmed for each intended operation:
- download and storage;
- internal VDC analysis;
- display in the authenticated application;
- display in exported reports/PDFs;
- derived maps or calculations;
- transformation or conversion;
- redistribution to other VDCs;
- public web publication;
- retention of historical editions.

Check attribution, copyright notices, fees, non-commercial restrictions, share-alike clauses, no-derivatives clauses, access controls, expiry and termination terms.

**Hard stop:** no ingestion, display or redistribution beyond the documented permission. Public accessibility does not itself grant a licence.

### Gate G — Data protection, security and governance

- Does the package contain personal, confidential, security-sensitive or restricted information?
- Are there terms limiting storage location, onward transfer or access?
- Is the source record suitable for shared-catalogue storage?
- Are source evidence and VDC-specific interpretation separated?
- Are actor provenance, audit and change history requirements satisfied?
- Are tenant isolation and read/write boundaries preserved?
- Is the source free from malicious files or unsafe macros/scripts, and can it be safely inspected?

Any privacy, security or confidentiality concern requires security review and may prohibit shared publication.

### Gate H — Independent validation and decision completeness

- Have the relevant independent reviewers signed their assessments?
- Are all mandatory gates PASS?
- Are limitations and approved use clearly written?
- Is the governance authority established, quorate and free of unresolved conflicts?
- Is the decision record complete, including dissent, conditions and review date?
- Is the decision explicitly scoped to one system, edition, geography class, intended use and licence?

No reviewer may turn UNKNOWN into PASS by assumption.

## 8. Decision outcomes

Use one of the following outcomes:

### APPROVED — SCOPED

Permitted only when every mandatory gate passes and the authorised governance body formally approves the exact scope. Record:
- authority and mandate evidence;
- system/family and edition identifiers;
- geography classes and levels;
- intended and prohibited uses;
- geographic coverage;
- reference/effective period;
- exact licence and attribution;
- limitations and required caveats;
- effective date of the catalogue decision;
- review/expiry trigger;
- decision authority, quorum, vote/consensus and conflicts.

Approval does not authorise crosswalks, conversions, roll-ups or substitutions unless separately decided.

### APPROVED — RESTRICTED USE

Use only where all hard gates pass but permitted uses are narrower than the proposed project scope. State the precise allowed operations. The application must technically and operationally prevent prohibited uses before enabling the source.

### DEFERRED — EVIDENCE INCOMPLETE

Use where material evidence is missing, such as a Gazette order, edition identifier, licence or metadata. List each missing item, responsible institution/contact and next review trigger. Do not ingest or treat as canonical.

### DEFERRED — EVIDENCE CONFLICT

Use where authoritative records conflict or the legal/technical relationship is unresolved. Preserve all evidence and request formal clarification.

### REJECTED — NOT SUITABLE

Use where authority, provenance, licence, quality or fitness-for-purpose fails, or the issuer confirms the source is not intended for the proposed use. Record reasons and whether limited research-only use remains permissible.

### RESEARCH-ONLY — NON-AUTHORITATIVE

Use for international directories, aggregators or other secondary material that may help discovery or comparison but is not approved as a national authority or canonical boundary system. Label visibly in any permitted output.

### WITHDRAWN / SUPERSEDED

A previously approved edition is withdrawn or superseded following an official event or governance review. Preserve the historical record and any observations that reference it. Do not silently rewrite historical records.

## 9. Required evaluation worksheet

Create one worksheet per source edition and intended use. Do not combine multiple editions or geography classes into a single approval decision.

| Field | Required entry |
|---|---|
| Review reference | [GEO-REVIEW-YYYY-NNNN] |
| Institution / issuing body | [Exact official name] |
| Issuing office | [Exact office] |
| Role | [Issuer / demarcator / custodian / producer / publisher / repository / secondary source] |
| Legal mandate | [Instrument, section, date, official link/copy] |
| Geography system/family | [Exact name] |
| Geography class and levels | [Exact class/levels] |
| Intended use | [Specific application purpose] |
| Dataset/document title | [Exact title] |
| Edition/release ID | [Exact ID] |
| Publication date | [Date / unknown] |
| Reference date | [Date / unknown] |
| Legal effective date | [Date / not applicable / unknown] |
| Coverage and exclusions | [Details] |
| Codes and hierarchy | [Evidence / missing] |
| Geometry and CRS | [Type, format, CRS / not applicable] |
| Accuracy and limitations | [Details / missing] |
| Source lineage | [Evidence] |
| Corrections/supersession | [Evidence / unknown] |
| Licence and attribution | [Exact text and link/copy] |
| Allowed operations | [Storage/display/analysis/derivatives/redistribution] |
| Restricted operations | [Exact restrictions] |
| Evidence archive references | [Document/file references and checksums] |
| Gate A–H results | [PASS/FAIL/UNKNOWN with evidence] |
| Technical reviewer | [Name, role, date, signature] |
| Legal/mandate reviewer | [Name, role, date, signature] |
| Licence reviewer | [Name, role, date, signature] |
| Security reviewer | [Name, role, date, signature] |
| Decision authority | [Approved body and mandate] |
| Quorum and conflicts | [Evidence] |
| Outcome | [One defined outcome] |
| Scope/conditions | [Exact restrictions] |
| Decision reference/date | [Reference/date] |
| Next review trigger | [Date or event] |

## 10. Special rules for Gambian candidate sources

### GBoS

- Evaluate census statistical geography separately from legal administrative geography.
- A census report or LGA-level table is not proof of an official boundary polygon edition.
- Verify whether the 2024 preliminary report was superseded and identify final geography metadata.
- Confirm the statistical mandate and the intended reuse rights for each product.

### IEC

- Obtain the current consolidated legal framework and relevant Gazette instruments.
- Separate constituency, ward, district and LGA records by geography class and legal instrument.
- Do not infer boundary geometry from constituency voter totals or a statistics page.
- Confirm legal effective dates and amendment history.

### Department of Lands and Survey / Ministry

- Confirm the current statutory or formal basis for the national geospatial authority designation.
- Distinguish technical custodian, map producer, cadastral authority, administrative boundary issuer and planning authority.
- Reconcile digital geometry with the relevant Gazette instrument where legal boundaries are involved.
- Treat land parcels, planning areas and administrative boundaries as separate systems.

### UN SALB and third-party aggregators

- Use as discovery/comparison sources unless a national issuing authority and the exact edition are independently confirmed.
- Trace each boundary file to the upstream source, version, date and licence.
- Never label a third-party product “official Gambian boundary data” solely because it is hosted by a reputable international platform.

## 11. Version changes and ongoing monitoring

Approval is not permanent approval of every future release.

For a new edition, correction or withdrawal:
1. Open a new review reference linked to the previous approved edition.
2. Preserve the old source package, metadata, checksum and decision.
3. Re-evaluate the legal authority, edition, effective dates, licence and technical changes.
4. Record whether identifiers persist, are reused, renamed, split or merged.
5. Identify affected observations, comparisons and reports.
6. Do not rewrite historical observation geography or comparison snapshots.
7. Do not infer crosswalks or geographic continuity.
8. Obtain a new scoped decision before activating the new edition.

Monitor official notices and publisher release channels at a frequency set by the authorised governance body. A material correction, licence change, legal amendment or security incident triggers an immediate review rather than waiting for a scheduled check.

## 12. Implementation gates after approval

Even after a source/edition is approved on paper, implementation is separately blocked until:
- the governance decisions establish shared catalogue ownership and approval workflow;
- the approved schema design represents stable system identity and exact editions correctly;
- the shared catalogue audit and actor provenance mechanism is resolved;
- licence restrictions can be enforced in application behaviour and exports;
- exact-version foreign keys and historical references are tested;
- tenant isolation and shared/private data boundaries are tested;
- source ingestion, file integrity and correction workflows are tested;
- comparison rules prohibit implicit cross-system or cross-edition joins;
- all required adversarial tests pass in disposable local test infrastructure;
- migration preflight is updated and explicitly re-reviewed;
- separate deployment approval is obtained.

Paper approval is not database approval, migration approval or production deployment approval.

## 13. Adversarial acceptance tests

These are proposed future tests, not implemented or passed tests.

1. An official institution's general website is submitted without a mandate instrument for the geography class; evaluation does not pass Gate B.
2. A UN directory lists a national geospatial authority but no dataset; the directory is not accepted as an edition.
3. A government-hosted third-party file has no issuing authority; it remains research-only or deferred.
4. A census table reports LGAs but no boundary metadata; it cannot approve LGA polygons.
5. An electoral statistics page contains current voter totals but no boundary instrument; it cannot establish the boundary edition.
6. A Gazette order and GIS layer disagree; approval is deferred pending reconciliation.
7. Publication date is supplied but legal effective date is absent; the effective date remains unknown.
8. A filename contains a year but the publisher has no release ID; the year is not promoted to an edition ID without evidence.
9. Two geography systems share a label but differ in legal meaning; they remain separate.
10. A settlement directory is submitted as village geometry; Gate C fails.
11. A cadastral parcel map is submitted as an administrative boundary; Gate C fails.
12. A licence permits viewing but prohibits redistribution; exports and onward distribution remain blocked.
13. A dataset is open to download but no reuse licence exists; Gate F remains UNKNOWN.
14. A licence changes after approval; a new review is triggered.
15. An official correction reuses a code for a different unit; historical records remain pinned to their original edition.
16. A district splits; no automatic parent/child continuity or crosswalk is created.
17. A reviewer has a conflict of interest; the conflict is recorded and handled before decision.
18. The evidence registrar attempts to approve their own submission; separation-of-duties control rejects the action.
19. A decision lacks quorum evidence; outcome cannot be APPROVED.
20. A source is approved for internal research but not public display; application/export permissions enforce the narrower scope.
21. A VDC user attempts to edit shared authority/edition data; tenant boundary rejects the action.
22. A new edition is ingested without a new decision; activation is blocked.
23. An expired or withdrawn licence is ignored; source use is suspended pending review.
24. A comparison attempts to join census statistical areas to electoral wards by similar names; the comparison is blocked absent a separately approved crosswalk.
25. A source reply is only oral and undocumented; material mandate or licence gates remain UNKNOWN.
26. A source is officially published but its geographic coverage excludes a relevant region; approval scope records the exclusion.
27. A secondary aggregator's geometry checksum changes without a version notice; the new artifact requires fresh provenance review.
28. A legal instrument is superseded; the old edition remains historically traceable but cannot be selected as current without explicit approval.
29. A reviewer tries to convert a deferred decision into approved by adding a narrative note without new evidence; approval remains blocked.
30. A dataset includes personal or restricted attributes not required for geography; security review requires minimisation or rejects ingestion.

## 14. Current status and explicit non-actions

**This procedure is a draft only. It is not adopted.**

- GOV-05 remains OPEN — NOT SUBMITTED — NOT APPROVED.
- No institutional response has been received or evaluated by this procedure.
- No source, authority, geography system, edition, intended use, licence or crosswalk is approved.
- GOV-01/GOV-02 governance ownership and authority remain unresolved.
- GOV-04 licensing governance remains unresolved.
- The 17-table inventory remains unchanged.
- Migration readiness remains NOT READY.
- No source files have been ingested.
- No SQL, database, RLS, RPC, grants, permissions, migrations, hosted Supabase settings or production deployment have been changed.
- No pull request has been merged and PR #14 remains open and draft.

**Result: REVIEW PROCEDURE DRAFTED — GOVERNANCE ADOPTION REQUIRED — NO SOURCE APPROVAL OR IMPLEMENTATION AUTHORITY CREATED.**

## 15. Change log

- 5 December 2026: drafted mandatory evidence gates, reviewer separation, scoped decision outcomes, evidence hierarchy, conflict handling, Gambian source-specific rules, version monitoring and 30 future adversarial acceptance tests.
