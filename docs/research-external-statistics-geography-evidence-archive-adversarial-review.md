# Geography Evidence Archive — Adversarial Design Review

**Date:** 5 December 2026  
**Status:** Draft design review; scenarios are proposed, not executed  
**Scope:** Evidence archive, source-response evaluation, governance and migration-preflight interfaces  
**Decision:** The archive design is a useful control framework, but it is not yet safe to operationalise. Resolve the critical/high findings and obtain governance approval before provisioning a store, ingesting evidence or authoring implementation SQL.

## 1. Purpose and boundaries

This review challenges the proposed geography evidence archive against hostile, ambiguous, conflicting, changed and mishandled evidence. It assesses design completeness only. It does not test a running archive, application, database, file store or access-control system.

The review is documentation-only. It does not:
- provision an archive or storage bucket;
- ingest, upload, publish or approve any source file;
- allocate archive identifiers or approve a geography system, edition, licence or crosswalk;
- execute SQL or change tables, RLS, RPCs, grants, permissions or hosted Supabase;
- collect respondent data, alter VDC data, deploy functionality or merge PR #14.

The archive design, response-evaluation procedure, governance register and migration preflight remain controlling draft documents. Their stated governance dependencies and NOT READY migration status remain in force.

## 2. Adversarial scenarios and acceptance criteria

Every scenario below is a proposed acceptance test. **Status for every test: NOT EXECUTED.** “Covered” means the current documentation contains a relevant rule; it does not mean an implemented control has been verified.

| ID | Severity | Threat / scenario | Expected safe behaviour and acceptance criterion | Current design coverage / gap |
|---|---|---|---|---|
| GEO-ADV-01 | Critical | Two Gazette notices appear to assign conflicting boundaries or effective dates | Preserve both originals and provenance; establish legal precedence through competent authority and documented interpretation; quarantine the disputed edition; no automated “latest wins” decision | Conflict handling is described, but no fully specified legal-conflict escalation, decision deadline or quarantine state |
| GEO-ADV-02 | High | A Gazette notice is corrected, withdrawn or superseded after an earlier approval | Append a new immutable review/change event; retain the earlier decision and its validity period; flag dependent records for reassessment; never silently overwrite | Change monitoring exists; dependency-impact and notification closure criteria need to be made explicit |
| GEO-ADV-03 | Critical | A geographic code is reused for a different place or administrative unit | Treat code as non-unique across systems/editions unless proven otherwise; require stable identity plus system and edition scope; block ambiguous joins | Identity/versioning principles exist; explicit reused-code negative test and uniqueness rule should be added |
| GEO-ADV-04 | High | A place is renamed, split, merged or its boundary changes | Preserve predecessor/successor relationships as sourced, dated and approved assertions; do not infer one-to-one continuity; require explicit crosswalk approval | Crosswalk caution exists; split/merge cardinality, temporal validity and unresolved continuity states need testable rules |
| GEO-ADV-05 | High | Same edition label arrives with different file bytes | Keep separate artefact records and hashes; mark edition identity conflict; prevent replacement or silent deduplication; obtain issuer clarification | Hash and edition metadata are specified; conflict state and mandatory issuer resolution are not fully operationalised |
| GEO-ADV-06 | Medium | Different files have identical bytes but different filenames or metadata | Preserve distinct acquisition/provenance records while allowing a verified content-hash relationship; do not infer identical authority or licence | Hash is specified; distinction between artefact identity and content identity should be explicit |
| GEO-ADV-07 | Critical | File is corrupted, truncated or its checksum changes after intake | Fail integrity verification; quarantine; retain intake metadata and incident record; prohibit review/approval until a verified original is reacquired | Checksums are required; quarantine, re-verification and incident handling need explicit acceptance criteria |
| GEO-ADV-08 | Critical | A previously approved source's licence is withdrawn, narrowed or expires | Suspend affected uses immediately pending legal review; preserve the licence evidence and prior decision; identify and restrict downstream copies/exports | Licence review is a gate; post-approval suspension, downstream-use inventory and remediation workflow need detail |
| GEO-ADV-09 | Critical | Source is publicly downloadable but its terms prohibit redistribution or commercial reuse | Separate public access from rights to ingest, store, transform, display, redistribute and commercialise; allow link-only or reject ingestion where required | Access classes and licence gate exist; rights matrix per action and jurisdiction remains to be completed |
| GEO-ADV-10 | High | Official institution publishes geography outside its statutory mandate | Do not treat institutional status alone as proof of authority; evaluate mandate for the specific geography class and intended use; scope or reject accordingly | Mandate gate exists; decision record should cite the exact mandate instrument and scope |
| GEO-ADV-11 | High | Settlement point/list is mistaken for an authoritative village boundary polygon | Record geometry type and intended semantics; prohibit conversion of a point or directory entry into a boundary without authoritative evidence | Semantic distinction is stated in catalogue work; archive intake validation should make geometry-type mismatch a hard failure |
| GEO-ADV-12 | Critical | Statistical reporting geography is joined to legal/electoral geography as if equivalent | Require exact system/edition identity and an approved, documented crosswalk; block implicit equivalence and unapproved roll-ups | Distinct systems and crosswalk restrictions are documented; explicit join-blocking test is not yet implemented |
| GEO-ADV-13 | High | An unsigned, oral or unverifiable email response is presented as an official approval | Record it as unverified intelligence only; verify sender, authority and channel independently; do not grant approval status | Authenticity/provenance gate exists; minimum verification evidence and impersonation response should be specified |
| GEO-ADV-14 | Critical | A GIS archive contains path traversal, malware, macros, scripts or a decompression bomb | Store in quarantine; scan in an isolated environment with limits; never execute embedded content; reject unsafe archives and log the event | General security controls exist; file-type allowlist, malware scanning, archive-bomb limits and safe extraction requirements are absent |
| GEO-ADV-15 | Critical | Confidential or restricted source material is accidentally committed to public GitHub | Prevent ingestion to public repository; restrict access, stop distribution, preserve incident evidence and initiate approved exposure-response procedure | Public-GitHub prohibition exists; prevention gates, secret/data scanning, takedown and incident escalation are not specified |
| GEO-ADV-16 | Critical | Reviewer approves their own submission or an approver lacks quorum/authority | Enforce separation of duties, role authority, quorum and conflict-of-interest checks; reject incomplete or self-approved decisions | Proposed role separation exists; exact quorum/authority policy is unresolved and must not be assumed |
| GEO-ADV-17 | Critical | Tenant user edits shared catalogue evidence or another VDC's private decision | Deny cross-tenant writes and shared-catalogue mutation; log denied attempts; verify tenant isolation with negative tests | Architecture separates shared and tenant data; archive-specific actor/tenant access matrix and executable isolation tests are missing |
| GEO-ADV-18 | Critical | Unapproved crosswalk or boundary roll-up is used in comparison/reporting | Block use unless exact source editions, method, approval scope and effective period are pinned; surface limitations to users | Comparison safeguards exist elsewhere; archive-to-comparison approval linkage needs an explicit contract |
| GEO-ADV-19 | High | New edition silently changes historical statistics or geographic assignment | Preserve observation-time source edition and geography identity; new edition must not rewrite historical results; corrections require traceable revision | Version pinning is a core design rule; explicit historical immutability regression test is required |
| GEO-ADV-20 | High | Backup restore returns altered files, missing metadata or mismatched hashes | Restore into quarantine; verify counts, hashes, metadata links, permissions and audit trail before release; document recovery evidence | Backup/restore is a migration gate; archive-specific recovery objectives and end-to-end integrity test are not defined |
| GEO-ADV-21 | High | A reviewer changes a decision without recording actor, reason or evidence | Append-only decision/change history with authenticated actor, timestamp, reason and evidence references; no silent edits | Change-event register is proposed; append-only enforcement and tamper-evidence are not implemented |
| GEO-ADV-22 | High | Source file is valid but its metadata describes the wrong edition, geography or licence | Treat metadata mismatch as a failed gate; preserve source and observed metadata separately; require correction/issuer confirmation | Metadata template exists; independent metadata-to-content validation and mismatch workflow need definition |
| GEO-ADV-23 | Medium | Archive identifier is accidentally reused or a draft identifier is mistaken for a formal ID | Enforce unique allocation only after service governance approval; mark proposed patterns as non-allocated; reject duplicate IDs | Temporary ID families are explicitly proposals; allocation authority and collision test remain future work |
| GEO-ADV-24 | High | A source becomes unavailable and the only copy is an external URL | Preserve permitted evidence and retrieval metadata; record URL failure and acquisition date; never claim an unavailable source was reviewed | Link-only classification exists; availability monitoring and evidence sufficiency rules need definition |
| GEO-ADV-25 | Critical | A data steward bypasses review and marks a source approved through direct storage/database access | Approval must be a governed decision, not a file upload or metadata edit; enforce authorised workflow and immutable audit evidence | Approval procedure exists on paper; no technical enforcement or bypass-resistance test exists |

## 3. Consolidated findings

### Critical — resolve before operational use

1. **Legal conflict and authority escalation is underspecified.** Conflicting Gazette instruments must remain quarantined until competent legal/institutional interpretation is recorded.
2. **Licence lifecycle is incomplete.** Approval must be suspendable when rights change, and downstream use must be traceable.
3. **Security controls for hostile GIS files are not sufficiently concrete.** Quarantine, malware scanning, safe extraction, file limits and incident response are prerequisites.
4. **Public-repository exposure response is incomplete.** A prohibition alone does not prevent accidental publication or define containment.
5. **Approval governance is unresolved.** Authority, quorum, independent review and conflict-of-interest rules must be adopted, not inferred.
6. **Tenant and shared-catalogue access controls are not implemented or tested.** Negative isolation tests are required before any live archive.
7. **Crosswalk and comparison linkage needs a hard gate.** Unapproved geography joins must fail closed.
8. **Approval bypass resistance is unproven.** A storage upload or direct metadata mutation must never constitute approval.

### High — resolve before acceptance

- Reused codes, rename/split/merge continuity, edition-byte conflicts and metadata mismatches need explicit negative cases.
- Change monitoring must trigger downstream impact assessment, suspension and reassessment.
- Historical observation/geography assignments must remain reproducible and immutable under later editions.
- Backup/restore needs archive-specific integrity and access-control validation.
- Authenticity checks must address impersonation and weak communication channels.
- Geometry type and intended geographic semantics must be checked at intake.

### Medium — resolve before routine operation

- Separate content identity from acquisition/artefact identity.
- Define controlled identifier allocation and URL availability monitoring.

## 4. Required design amendments

Before implementation planning can be reconsidered, update the archive/evaluation design to include:

1. A formal quarantine lifecycle for disputed, corrupted, unsafe, rights-unclear and authenticity-unclear evidence.
2. A rights matrix covering acquisition, storage, scanning, transformation, display, internal use, export, redistribution and commercial use.
3. A licence-change/withdrawal workflow with downstream dependency inventory and immediate suspension capability.
4. A safe GIS intake specification: allowlisted formats, size/decompression limits, isolated scanning, no execution, malware response and controlled extraction.
5. A restricted-material incident procedure covering prevention, exposure containment, access revocation, evidence preservation and authorised notification.
6. Governance rules for authority, quorum, independent review, recusal, appeal/reconsideration and append-only decision history.
7. An archive-specific tenant/shared-catalogue access matrix and fail-closed negative tests.
8. A machine-enforceable relationship between approved geography editions/crosswalks and any comparison or reporting use.
9. Historical reproducibility requirements pinning source, edition, geography identity and methodology at observation time.
10. A tested backup/restore and integrity-monitoring plan with explicit recovery and verification evidence.

## 5. Acceptance exit criteria

The archive must not be operationalised until all of the following are evidenced:

- Each Critical and High scenario has an approved control, a testable acceptance criterion and a named accountable owner.
- Security, legal authority, licensing, retention and incident-response policies are formally approved.
- Quarantine and rights-suspension states are defined and tested.
- Tenant isolation and shared-catalogue protection pass negative tests.
- No unapproved source, edition, crosswalk or geography join can enter production workflows.
- Audit history is attributable and tamper-evident.
- Backup restoration reproduces original bytes, metadata relationships and access restrictions.
- The governance register records decisions and unresolved exceptions.
- Migration preflight is re-reviewed; its NOT READY status changes only through explicit evidence and authorised approval.

## 6. Review disposition

**Disposition: DESIGN GAPS IDENTIFIED — NOT ACCEPTED FOR OPERATIONALISATION.**

This review does not invalidate the archive design; it identifies the additional safeguards required to make it operationally defensible. The 17-table target inventory is unchanged. No SQL, database, RLS, RPC, grants, permissions, hosted Supabase settings, production deployment, archive provisioning, evidence ingestion or respondent-data collection has occurred. No source or edition has been approved. PR #14 remains open and draft; no merge is authorised.

All 25 scenarios are proposed and **NOT EXECUTED**. No runtime security, malware, tenant-isolation, legal or backup test is claimed to have passed.

## 7. Change log

- 5 December 2026: initial adversarial design review; documented 25 proposed scenarios, consolidated severity findings, remediation requirements and acceptance exit criteria.


## 8. Critical-control remediation specification

The proposed response to the critical/high findings is documented in `docs/research-external-statistics-geography-evidence-archive-critical-control-remediation-specification.md`. It specifies fail-closed quarantine, action-specific rights checks and licence suspension, secure GIS intake, restricted-data incident response, approval/quorum governance, shared-catalogue and tenant-isolation invariants, explicit geography-join binding, historical reproducibility and backup/restore controls.

This follow-on specification is a design proposal only. It does not resolve governance decisions, implement controls or execute tests. All acceptance tests remain NOT EXECUTED; operationalisation remains blocked pending formal approval and evidence.
