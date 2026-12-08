# Geography Evidence Archive and Review Register

**Status:** DRAFT OPERATING DESIGN — GOVERNANCE REVIEW REQUIRED — NOT ADOPTED  
**Prepared:** 5 December 2026  
**Scope:** GOV-05 geography authority, system-family and edition evidence  
**Related procedure:** `research-external-statistics-geography-source-response-evaluation-and-approval-procedure.md`

> This is a documentation and records-management proposal. It does not create a live archive, repository permissions, database tables, approval authority or licence rights. No institutional response or dataset is represented as received. Restricted source material must not be committed to a public Git repository.

---

## 1. Purpose and operating boundary

This design specifies how future evidence should be registered, preserved, reviewed and linked to a scoped geography-source decision. It is intended to prevent loss of provenance, accidental replacement of earlier editions, unauthorised redistribution and confusion between evidence records and approved catalogue entries.

The archive has two distinct layers:

1. **Evidence register (metadata/index):** records what was received, from whom, when, its provenance, access class, checksum and review status. It may contain safe metadata and references only.
2. **Controlled evidence store (original artefacts):** preserves original letters, Gazette instruments, official publications, GIS packages, metadata and licence texts under access controls appropriate to their terms.

The Git repository may hold this design, blank templates and non-confidential public-source references. It must not hold restricted datasets, confidential correspondence, personal information, credentials or files whose licence prohibits redistribution.

No actual archive has been provisioned by this document.

## 2. Record identity model

Use separate document-control identifiers; do not treat these as database primary keys or production catalogue IDs.

| Record | Suggested reference | Meaning |
|---|---|---|
| Source institution | `GEO-ORG-NNN` | Issuing body, custodian, producer, publisher or secondary provider |
| Geography system/family | `GEO-SYS-NNN` | Stable conceptual system, not an edition |
| Edition review | `GEO-REV-YYYY-NNNN` | Review of one exact edition for one stated purpose |
| Evidence artefact | `GEO-EVD-YYYY-NNNNN` | One preserved letter, instrument, dataset, metadata or licence artefact |
| Decision record | `GEO-DEC-YYYY-NNNN` | Formal scoped governance outcome |
| Change event | `GEO-CHG-YYYY-NNNN` | Correction, amendment, withdrawal, supersession or licence change |

Identifiers are assigned by the future authorised records custodian. Until that role is established, use temporary labels in working drafts and do not imply that the identifiers are allocated.

## 3. Archive classification and access

Every evidence artefact must receive exactly one handling classification, subject to later review:

- **PUBLIC-REFERENCE:** publicly accessible and redistribution permitted by its terms; retain source URL and access date. A public URL alone does not prove redistribution rights.
- **PUBLIC-LINK-ONLY:** publicly discoverable but licence or terms do not clearly permit copying; store bibliographic metadata and a link, not a redistributed copy.
- **CONTROLLED-REVIEW:** supplied for review with access conditions; store only in a suitably restricted repository.
- **CONFIDENTIAL:** explicitly confidential or containing sensitive material; access limited to authorised reviewers, subject to the sender's conditions.
- **RESTRICTED-NO-INGEST:** not to be copied into project storage or application systems; retain only a permitted reference and access note.

Classification must be determined from the source terms and content, not convenience. If uncertain, apply the more restrictive handling until clarified.

## 4. Proposed logical archive layout

This is a logical structure, not an instruction to create public folders containing source files.

```text
geography-evidence-archive/
  00-governance/
    archive-policy/
    authorised-roles/
    retention-and-access/
  01-institution-register/
    GEO-ORG-NNN/
      institution-profile.md
      mandate-evidence-index.md
  02-source-systems/
    GEO-SYS-NNN/
      system-profile.md
      geography-domain-and-scope.md
  03-edition-reviews/
    GEO-REV-YYYY-NNNN/
      review-cover-sheet.md
      evaluation-worksheet.md
      evidence-index.md
      reviewer-assessments/
      decision/
  04-evidence-artifacts/
    GEO-EVD-YYYY-NNNNN/
      artifact-metadata.yaml
      original/                 # controlled store only; not public Git
      checksum-record.txt
      access-and-licence.md
  05-decisions/
    GEO-DEC-YYYY-NNNN/
      signed-decision/
      conditions-and-limitations.md
  06-change-events/
    GEO-CHG-YYYY-NNNN/
      event-record.md
      impact-assessment.md
  07-register-exports/
    source-register.csv
    edition-review-register.csv
    evidence-artifact-register.csv
    decision-register.csv
    change-event-register.csv
```

Original artefacts remain immutable. If a corrected file arrives, create a new evidence artefact and link it to the previous one; do not overwrite the original.

## 5. Evidence artefact metadata template

One record per artefact:

| Field | Required value |
|---|---|
| Evidence reference | [GEO-EVD-YYYY-NNNNN] |
| Related review reference(s) | [One or more GEO-REV references] |
| Source institution/provider | [Exact name] |
| Issuing office / author | [As stated] |
| Artefact type | [Law / Gazette / letter / dataset / metadata / licence / map / technical report / other] |
| Exact title | [Verbatim title] |
| Document or release identifier | [Exact identifier / none stated] |
| Publication date | [Date / unknown] |
| Effective date | [Date / not applicable / unknown] |
| Reference date | [Date / not applicable / unknown] |
| Date received/accessed | [Date and time with timezone] |
| Acquisition route | [Official portal / signed email / physical copy / other] |
| Original source URL | [Exact URL / not applicable] |
| Original filename | [Exact filename] |
| Media type and size | [MIME/type, bytes] |
| SHA-256 checksum | [Computed from preserved original] |
| Evidence authenticity | [Original / signed copy / official reproduction / unofficial copy / secondary copy / unverified] |
| Handling classification | [One archive class] |
| Licence/terms reference | [Exact text/document / unresolved] |
| Copying permitted? | [Yes / no / unclear] |
| Storage permitted? | [Yes / no / unclear] |
| Internal use permitted? | [Yes / no / unclear] |
| Display permitted? | [Yes / no / unclear] |
| Derivatives permitted? | [Yes / no / unclear] |
| Redistribution permitted? | [Yes / no / unclear] |
| Access restrictions | [Exact restrictions] |
| Stored location reference | [Controlled location identifier; never expose secret credentials] |
| Registrar | [Authorised role/person] |
| Registration date | [Date] |
| Verification notes | [Checks performed and outstanding] |

Do not put private email addresses, personal telephone numbers or other personal data into public metadata unless publication is authorised and necessary.

## 6. Source institution register

One record per institution/provider:

| Field | Required value |
|---|---|
| Institution reference | [GEO-ORG-NNN] |
| Official name | [Exact name] |
| Country/jurisdiction | [As applicable] |
| Official website | [Verified URL] |
| Institutional role | [Issuer / legal demarcator / custodian / producer / publisher / repository / aggregator] |
| Mandate evidence references | [GEO-EVD references] |
| Geography domains covered | [Only domains supported by evidence] |
| Geography domains not established | [Explicit gaps] |
| Contact route | [Official published route, verified date] |
| Contact verification date | [Date] |
| Current status | [Candidate / verified for stated domain / not established / superseded] |
| Independent reviewer | [Role/name/date] |
| Notes | [Limitations and unresolved questions] |

A verified institution is not blanket approval of every dataset it publishes.

## 7. Geography system/family register

One record per conceptual geography system:

| Field | Required value |
|---|---|
| System reference | [GEO-SYS-NNN] |
| System/family name | [Exact source-native name] |
| Issuing authority | [GEO-ORG reference / unresolved] |
| Other roles | [Custodian/producer/publisher, separately identified] |
| Jurisdiction | [Country/territory] |
| Geography domain | [Administrative/electoral/statistical/planning/cadastral/settlement/other] |
| Geography classes | [Exact classes] |
| Hierarchy | [Documented levels and parent relationships] |
| Legal basis | [Evidence references / unresolved] |
| Known editions | [GEO-REV references] |
| Known limitations | [Explicit] |
| Approval status | [Not assessed / candidate / scoped approved / rejected / withdrawn] |

Do not merge systems merely because names, codes, geometry or parent labels look similar.

## 8. Edition review register

One row per exact edition **and intended use**. If the same edition is proposed for two materially different uses, create separate review records.

| Field | Required value |
|---|---|
| Review reference | [GEO-REV-YYYY-NNNN] |
| Institution reference | [GEO-ORG-NNN] |
| System reference | [GEO-SYS-NNN] |
| Exact dataset/release title | [Verbatim] |
| Edition identifier | [Exact / not established] |
| Geography class | [Exact class] |
| Geographic coverage | [Exact coverage] |
| Intended use | [Specific] |
| Publication date | [Date / unknown] |
| Reference date | [Date / unknown] |
| Legal effective date | [Date / unknown / not applicable] |
| Evidence artefacts | [GEO-EVD references] |
| Gate A authenticity | [PASS/FAIL/UNKNOWN + reviewer] |
| Gate B authority | [PASS/FAIL/UNKNOWN + reviewer] |
| Gate C semantics | [PASS/FAIL/UNKNOWN + reviewer] |
| Gate D edition/time | [PASS/FAIL/UNKNOWN + reviewer] |
| Gate E technical fitness | [PASS/FAIL/UNKNOWN + reviewer] |
| Gate F licence | [PASS/FAIL/UNKNOWN + reviewer] |
| Gate G security/governance | [PASS/FAIL/UNKNOWN + reviewer] |
| Gate H independent decision | [PASS/FAIL/UNKNOWN + reviewer] |
| Overall outcome | [Defined outcome] |
| Scope and restrictions | [Exact] |
| Decision reference | [GEO-DEC reference / none] |
| Review date / trigger | [Date or event] |

Overall approval is blocked if any mandatory gate is FAIL or UNKNOWN.

## 9. Decision register

One row per formal governance decision:

| Field | Required value |
|---|---|
| Decision reference | [GEO-DEC-YYYY-NNNN] |
| Review reference | [GEO-REV reference] |
| Decision authority | [Body and mandate evidence] |
| Meeting/date | [Date and record reference] |
| Quorum | [Required/present and evidence] |
| Conflict declarations | [Declarations and handling] |
| Voting/consensus rule | [Approved rule and result] |
| Outcome | [Approved scoped / approved restricted / deferred / rejected / research-only / withdrawn] |
| Approved authority/system/edition | [Exact references] |
| Approved geography class and purpose | [Exact scope] |
| Licence and allowed operations | [Exact scope] |
| Prohibited operations | [Exact] |
| Conditions and limitations | [Exact] |
| Dissent/minority view | [Record / none] |
| Effective date | [Date] |
| Review trigger | [Date/event] |
| Signed decision artefact | [GEO-EVD reference] |
| Catalogue custodian | [Authorised role] |

No decision record is valid without evidence of the approving body's mandate, quorum and recorded outcome.

## 10. Change-event register

Create a new change event when an issuer publishes a correction, new edition, legal amendment, withdrawal, licence change or security notice.

Record:
- change-event reference;
- affected institution, system, edition, review and decision references;
- exact issuer notice and evidence artefact;
- date published, effective date and date discovered;
- change category and source's own description;
- affected codes, names, geometry, hierarchy or licence terms;
- whether prior approval remains valid, is restricted, suspended or withdrawn;
- observations/reports/comparisons potentially affected;
- reviewer assessment and governance decision;
- implementation block or remediation requirement.

Never overwrite historical metadata or re-point historical observations to the latest edition.

## 11. Evidence archive controls

Before operational adoption, governance must select a controlled storage service and define:

- role-based least-privilege access;
- separation between evidence registration, review and approval;
- immutable or versioned originals and audit logs;
- encryption in transit and at rest where supported;
- backup frequency, recovery objectives and restoration tests;
- retention schedule and lawful disposal procedure;
- malware scanning and safe inspection of files;
- checksum generation and periodic integrity verification;
- licence-aware access, copying and export controls;
- incident reporting and access revocation;
- public/private separation and prohibition on exposing restricted artefacts in GitHub.

Do not choose a storage platform or create access permissions until security, licensing, cost and governance requirements are approved.

## 12. Review workflow

1. **Receive:** registrar records the delivery and confirms the source route.
2. **Classify:** assign a provisional handling classification; restrict access if unclear.
3. **Preserve:** retain original bytes and compute checksum in the controlled store.
4. **Index:** create artefact metadata and link the evidence to the relevant institution/system/review.
5. **Authenticate:** verify issuer, instrument and source lineage.
6. **Assess:** complete all eight evaluation gates with citations to evidence artefact references.
7. **Challenge:** independent reviewers check assumptions, contradictions and missing evidence.
8. **Decide:** authorised governance body records outcome, quorum, conflicts and conditions.
9. **Publish metadata:** expose only approved, licence-permitted catalogue metadata.
10. **Monitor:** track new editions, corrections, licence changes and withdrawal notices.

At any stage, missing material evidence returns the review to DEFERRED. There is no default approval by elapsed time.

## 13. Quality-control checks

Before closing a review, verify:

- Every evidence reference resolves to exactly one artefact.
- Every artefact has a source, date, acquisition route and handling classification.
- Every digital original has a checksum or a documented reason it cannot be computed.
- The checksum was computed from the original bytes, not a re-saved or transformed file.
- Every edition review specifies one geography class and one intended use.
- Publication, reference and legal effective dates are not conflated.
- Every licence conclusion cites the actual licence/permission evidence.
- Every gate has PASS/FAIL/UNKNOWN, reviewer and evidence reference.
- No UNKNOWN or FAIL is represented as approved.
- Every decision cites the mandate, quorum, conflicts and recorded vote/consensus.
- Every new edition/change event preserves links to prior versions and decisions.
- No restricted source file is stored in public Git or exposed in a public register.
- No source is treated as approved merely because its institution is verified.

## 14. Initial register state

At the time this draft is prepared:

- GBoS, IEC, DLS/Ministry and international/secondary sources remain candidate sources requiring evidence review.
- No formal institutional response is recorded as received in this project record.
- No source edition has completed Gates A–H.
- No GEO-ORG, GEO-SYS, GEO-REV, GEO-EVD or GEO-DEC identifiers are formally allocated.
- The three institutional information-request letters remain drafts and have not been sent.
- No evidence archive service has been provisioned.
- No source, authority, edition, licence, intended use or crosswalk is approved.

## 15. Governance dependencies and non-actions

This archive design cannot become operational until:
- GOV-01/GOV-02 define shared catalogue ownership, authority, roles and approval workflow;
- GOV-04 establishes licence and data-reuse policy;
- GOV-05 approves geography authority/edition policy and the response-evaluation procedure;
- security and retention requirements are approved;
- a suitable controlled evidence store is selected and tested.

The 17-table database inventory is unchanged. This document does not add a database table or schema object. Migration readiness remains **NOT READY**.

No SQL, database, RLS, RPC, grants, permissions, hosted Supabase settings, production deployment, respondent-data collection or source-data ingestion has occurred. PR #14 remains open and draft; no merge is authorised.

**Result: ARCHIVE DESIGN AND BLANK REGISTER TEMPLATES DOCUMENTED — NOT OPERATIONAL — GOVERNANCE APPROVAL REQUIRED.**

## 16. Change log

- 5 December 2026: initial draft of evidence archive layout, artefact metadata, institution/system/edition/decision/change registers, access classifications, workflow and quality controls.


## 17. Adversarial review and critical-control remediation

The archive design was challenged in `docs/research-external-statistics-geography-evidence-archive-adversarial-review.md`. Its critical/high findings are translated into a proposed control specification at `docs/research-external-statistics-geography-evidence-archive-critical-control-remediation-specification.md`.

The remediation specification defines quarantine states and triggers, action-specific rights checks, licence withdrawal response, secure GIS intake, restricted-data incident response, approval separation, tenant-isolation invariants, geography-join binding, historical reproducibility and backup/restore acceptance tests. It is not adopted or implemented. All listed acceptance tests remain NOT EXECUTED. No archive service or storage bucket is provisioned; no source evidence is ingested or approved.
