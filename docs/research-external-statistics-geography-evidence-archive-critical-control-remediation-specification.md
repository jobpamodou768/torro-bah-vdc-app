# Geography Evidence Archive — Critical Control Remediation Specification

**Date:** 5 December 2026  
**Status:** Draft technical/governance specification; not adopted or implemented  
**Parent review:** `docs/research-external-statistics-geography-evidence-archive-adversarial-review.md`  
**Purpose:** Convert the highest-risk archive findings into explicit fail-closed controls and future acceptance tests.

## 1. Authority and implementation boundary

This specification is a proposed control design only. It does not grant authority to provision an archive, ingest evidence, approve sources or editions, create database objects, change permissions or deploy functionality. Policy owners, decision authority, quorum, retention and applicable legal/licensing requirements remain subject to formal governance approval.

No control described here is represented as implemented or tested. The 17-table target inventory remains unchanged and migration readiness remains **NOT READY**.

## 2. Evidence lifecycle and quarantine

### 2.1 Proposed states

Use a controlled lifecycle with explicit transition reasons:

1. **EXPECTED** — source or artefact anticipated, not received.
2. **RECEIVED-UNVERIFIED** — acquisition recorded; no trust or approval implied.
3. **QUARANTINED** — isolated pending integrity, safety, rights, authenticity or conflict review.
4. **UNDER-REVIEW** — released only to authorised reviewers in a controlled environment.
5. **ACCEPTED-FOR-SCOPED-USE** — all gates passed for a specific documented purpose and period.
6. **RESTRICTED-USE** — approved only for explicitly listed internal/research uses.
7. **SUSPENDED** — prior use paused because of a new conflict, rights change, security event or authority challenge.
8. **REJECTED** — not suitable; retained or disposed of according to approved retention policy.
9. **SUPERSEDED** — replaced for specified future purposes; historical decisions remain traceable.
10. **DISPOSED** — securely removed only where retention rules permit, with a disposal record.

No state transition is implied by upload, file movement, URL availability, checksum success or reviewer comment. Only an authorised, recorded decision may transition evidence into an approved-use state.

### 2.2 Mandatory quarantine triggers

Quarantine is mandatory where any of the following applies:
- checksum mismatch, malformed/truncated file or unexpected byte change;
- unsupported, active or suspicious file content;
- archive extraction limit exceeded or path traversal detected;
- authenticity, issuer, sender or acquisition route cannot be independently verified;
- legal instrument conflict, uncertain effective date or disputed supersession;
- licence is missing, ambiguous, expired, withdrawn or inconsistent with intended use;
- geometry type, coordinate reference system, edition or geography semantics mismatch;
- restricted/confidential classification is uncertain;
- duplicate edition labels conceal different bytes or metadata;
- an unauthorised access or approval attempt is detected.

Quarantined content must not be exposed to normal users, used in comparisons, exported, redistributed or treated as an approved source.

### 2.3 Release criteria

Release from quarantine requires a recorded resolution for every trigger, a fresh integrity check, verified rights and intended-use scope, and an authorised independent review. If any material uncertainty remains, keep the item quarantined or reject it. No “temporary approval” may bypass a mandatory gate.

## 3. Rights and permitted-use matrix

Rights must be evaluated separately for each action; public availability is not a licence.

| Action | Required evidence |
|---|---|
| Discover/link to public source | Source URL, access date, publisher identity and any applicable access conditions |
| Download/acquire | Explicit basis permitting acquisition or documented legal basis reviewed by authorised counsel/authority |
| Store an original copy | Permission or legal basis for retention, storage location, access class and retention period |
| Scan for security/integrity | Permission/legal basis and controlled processing environment |
| Extract/transform/reproject | Rights to transform, applicable attribution and technical provenance |
| Display internally | Permission/legal basis, audience, purpose, attribution and restrictions |
| Use in calculations/comparisons | Permission/legal basis for analytical use and approved system/edition scope |
| Export or provide to another VDC | Explicit redistribution/sharing rights and recipient restrictions |
| Public redistribution | Explicit public redistribution permission and required attribution |
| Commercial use | Explicit commercial-use permission or documented legal basis; no inference from free download |

For every artefact, record rights evidence, rights holder/publisher, licence title/version, relevant clauses, acquisition date, expiry/review date, attribution text, prohibited actions, derivative-work terms, redistribution terms, commercial-use status, reviewer and decision reference.

Use **PUBLIC-LINK-ONLY** where a link may be shared but copying or storing the content is not authorised. Use **RESTRICTED-NO-INGEST** where acquisition/storage is prohibited or cannot be justified. An unknown right is not permission.

## 4. Licence change, withdrawal and downstream impact

On credible notice of licence change, withdrawal, expiry or rights dispute:

1. Create an immutable change-event record and preserve the notice/provenance.
2. Immediately mark affected approvals **SUSPENDED** for the disputed actions; do not wait for the next periodic review.
3. Identify all artefact copies, derivatives, extracts, exports, comparison snapshots and downstream consumers using the affected evidence.
4. Restrict further access, export and processing as required by the applicable rights decision.
5. Obtain authorised legal/governance assessment and a scoped decision.
6. Record remediation: continued permitted use, restricted use, replacement source, deletion/disposal, or rejection.
7. Verify each affected downstream item and record closure evidence.

Prior historical decisions must remain visible as historical records, clearly marked as superseded or suspended; never rewrite history to make the prior approval disappear.

## 5. Secure GIS and document intake baseline

The following are proposed minimum engineering controls, subject to security review:

- Maintain an explicit allowlist of accepted file formats and versions; reject unknown formats by default.
- Enforce configurable maximum file size, member count, nesting depth, decompressed size, compression ratio, processing time and memory use.
- Detect archive path traversal, absolute paths, symbolic links, duplicate/conflicting paths and nested archive recursion.
- Never execute scripts, macros, binaries, embedded applications or content from source packages.
- Scan files in an isolated, least-privilege environment with no access to production credentials or unrelated tenant data.
- Disable network egress during parsing unless a separately reviewed workflow requires it.
- Parse and inspect copies; preserve original bytes in controlled immutable storage where legally permitted.
- Record scanner/tool versions, scan time, result, warnings and hash of the exact scanned object.
- Treat scan success as a malware-screening result only, not proof of legal authority, authenticity or licence.
- Quarantine on scanner error, unsupported content, timeout, resource-limit breach or suspicious result.
- Re-run integrity and security checks after restore, migration or any byte-level transformation.

No single antivirus result is sufficient. GIS parsers and converters must be treated as attack surfaces and separately maintained.

## 6. Restricted-data exposure response

Before any archive becomes operational, an approved incident procedure must identify:
- incident commander and escalation contacts;
- containment authority and access-revocation process;
- steps to stop public distribution and disable exposed links;
- evidence preservation and chain-of-custody requirements;
- legal/privacy assessment and authorised notification decisions;
- review of Git history, forks, caches, backups and downstream copies;
- credential rotation where credentials may be exposed;
- documented recovery, lessons learned and closure approval.

Preventive controls should include repository classification, pre-commit and CI secret/content scanning, restricted-file exclusion rules, least-privilege repository access and a mandatory classification check before publication. A scanner does not replace human classification. Public GitHub must not be used for confidential/restricted originals or licence-incompatible content.

## 7. Approval governance and separation of duties

Before adoption, the competent VDC/governance body must formally decide:
- who may submit evidence;
- who verifies authenticity, authority, semantics, edition, technical fitness and rights;
- who independently recommends an outcome;
- who has final approval authority for each scope;
- quorum and valid meeting/decision evidence;
- conflict-of-interest disclosure, recusal and replacement reviewer;
- appeal, reconsideration and emergency suspension authority;
- who can administer storage without approving evidence.

Proposed minimum separation:
- submitter cannot be sole verifier or final approver;
- technical/storage administrator cannot grant source approval by changing metadata;
- any reviewer with a conflict must recuse;
- final decision requires the adopted quorum and a complete evidence package;
- emergency suspension may be initiated by a designated safeguard role, but reinstatement requires ordinary independent review.

Until the formal authority matrix is adopted, no person or application role is presumed to hold these powers.

## 8. Shared catalogue and tenant isolation requirements

Shared reference evidence and VDC-private decisions must remain separate. Define a field-level access matrix before implementation.

Minimum invariants:
- a tenant may read only the shared fields explicitly approved for shared consumption;
- a tenant cannot create, update, delete or approve shared publisher, source, geography-system, edition or evidence records;
- a tenant can access only its own private notes, local decisions, subscriptions and derived records;
- tenant A cannot read, infer, mutate or export tenant B's private records;
- service/admin access is least-privilege, purpose-bound and audited;
- denied cross-tenant and shared-catalogue mutation attempts must fail closed and be auditable;
- no client-supplied tenant ID is trusted without server-side membership/authorisation validation.

Future negative tests must cover direct API/RPC calls, forged tenant identifiers, object-ID substitution, bulk export, nested relationships, storage object paths, cached responses, background jobs and administrator impersonation. A passing UI test alone is insufficient.

This specification does not define or create RLS policies, grants, roles, RPCs or tables. Exact implementation must be reconciled with the approved architecture and preflight before SQL is authored.

## 9. Geography approval to comparison-use binding

A geography join or crosswalk may be used only when a governed decision explicitly binds:
- source geography system and exact edition;
- target geography system and exact edition;
- source and target geography unit types;
- relationship type and cardinality (one-to-one, one-to-many, many-to-one, many-to-many);
- method, source evidence and known limitations;
- valid-time interval and any observation-time rule;
- permitted analytical purpose and geographic coverage;
- approval decision, reviewer and effective period.

Default behaviour is **no implicit join**. Matching names, codes, geometry overlap or similar labels are discovery clues, not proof of equivalence. Unapproved roll-ups, boundary interpolation and inferred split/merge mappings must fail closed.

## 10. Historical reproducibility and change impact

Every observation or derived result must retain the exact geography system/edition and relevant methodology/version used at the time of analysis. New editions must not silently reassign historical observations or rewrite published results.

A correction must create a traceable new version or correction event, identify affected outputs, preserve prior values and explain whether the correction is source-reported, extraction-related or an authorised analytical revision. Reproduction must be possible from pinned source snapshots and transformation metadata, subject to rights and retention limits.

## 11. Backup, restore and integrity

A future archive operations plan must define recovery-point and recovery-time objectives, backup encryption, key custody, geographic separation, retention, access controls and restore authority.

Restore acceptance must verify:
- expected record and object counts;
- SHA-256 equality for every retained original;
- metadata-to-object and decision-to-evidence relationships;
- classification and access permissions;
- audit/change history completeness;
- tenant separation and restricted-object denial;
- ability to identify and quarantine any mismatch.

Restored material must remain quarantined until validation completes. A backup is not trusted merely because the backup job reports success.

## 12. Proposed acceptance test catalogue

All are proposed; none has been executed.

| ID | Test | Pass condition |
|---|---|---|
| ARC-SEC-01 | Checksum mismatch at intake and after storage | Item quarantined; no review/use; incident recorded |
| ARC-SEC-02 | Path traversal and malicious archive paths | Extraction blocked; no file escapes the isolated workspace |
| ARC-SEC-03 | Decompression bomb/resource exhaustion | Processing stops within configured limits; item quarantined |
| ARC-SEC-04 | Unsupported or active content | Rejected/quarantined; no execution occurs |
| ARC-RGT-01 | Public URL with no redistribution rights | Link-only or restricted state; no copy/export |
| ARC-RGT-02 | Licence withdrawal after approval | Approval suspended; downstream dependencies identified and restricted |
| ARC-GOV-01 | Submitter attempts self-approval | Decision rejected and attempt audited |
| ARC-GOV-02 | Quorum absent or reviewer conflicted | No approval; recusal/quorum deficiency recorded |
| ARC-TEN-01 | Tenant A attempts read/write against tenant B | Denied at server/data boundary and logged |
| ARC-TEN-02 | Tenant attempts shared-catalogue mutation | Denied; shared record unchanged |
| ARC-GEO-01 | Crosswalk absent or edition mismatch | Comparison/join blocked |
| ARC-GEO-02 | Reused code or split/merge ambiguity | No automatic identity mapping |
| ARC-HIS-01 | New edition arrives after historical analysis | Historical result remains reproducible and unchanged |
| ARC-OPS-01 | Restore with altered object or missing metadata | Restore remains quarantined; integrity test fails visibly |
| ARC-OPS-02 | Restore and access-control regression | Original access restrictions and tenant isolation are preserved |

Execution evidence must include test environment, build/commit, exact test input, expected and actual result, logs, reviewer, date and disposition. Do not label a test passed without retained evidence.

## 13. Implementation sequencing and stop conditions

1. Obtain formal policy decisions for authority, licensing, retention, security and incident response.
2. Approve a data classification and rights matrix.
3. Select a controlled storage design and threat-model it.
4. Define identity, lifecycle, audit and tenant-access contracts.
5. Build isolated intake/quarantine and test malicious files.
6. Implement approval workflow only after authority and quorum are adopted.
7. Implement comparison binding only after exact-edition and crosswalk rules are approved.
8. Test tenant isolation, historical reproducibility, backup/restore and incident response.
9. Re-run migration preflight and reconcile the schema/test inventory.
10. Seek explicit implementation approval before any hosted or production changes.

Any unresolved Critical issue is a stop condition. High issues require documented remediation and approval before operational use. Do not downgrade severity merely to meet a schedule.

## 14. Current status and explicit non-actions

- This is a proposed specification, not an adopted policy or deployed security architecture.
- All acceptance tests in section 12 are **NOT EXECUTED**.
- No archive service, storage bucket, quarantine environment or scanner has been provisioned.
- No source evidence has been ingested and no source, edition, licence or crosswalk has been approved.
- No SQL, database table, RLS, RPC, grant, permission, hosted Supabase setting or production deployment has been changed.
- The 17-table target inventory is unchanged.
- Migration readiness remains **NOT READY**.
- PR #14 remains open and draft; no merge is authorised.

**Result: CRITICAL CONTROL DESIGN SPECIFIED — GOVERNANCE AND IMPLEMENTATION APPROVAL STILL REQUIRED.**

## 15. Change log

- 5 December 2026: initial remediation specification for quarantine, rights lifecycle, secure GIS intake, restricted-data incidents, approval governance, tenant isolation, geography-join controls, historical reproducibility and backup/restore.


## 16. Control-to-test traceability

The scenario-level mapping is maintained in `docs/research-external-statistics-geography-evidence-archive-control-to-test-traceability-matrix.md`. It maps the 25 adversarial scenarios to this specification's proposed controls and acceptance tests, identifies missing dedicated tests, and lists governance dependencies and accountable functions to be designated. It does not claim implementation or execution. All tests remain NOT EXECUTED.


## 17. Expanded acceptance test specification

The expanded suite is specified in `docs/research-external-statistics-geography-evidence-archive-expanded-acceptance-test-specification.md`. It defines 25 dedicated cases for GEO-ADV-01 through GEO-ADV-25 and five cross-cutting cases, for 30 proposed cases total. This resolves the prior traceability gaps at the specification level only. **All 30 cases remain NOT EXECUTED.** Test tooling/environment, exact build/schema/config identifiers, named owners and evidence repository remain TBD. No control is thereby implemented or verified. Migration remains NOT READY; no database or hosted settings were changed.
