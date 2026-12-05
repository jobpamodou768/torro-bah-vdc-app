# Geography Evidence Archive — Expanded Acceptance Test Specification

**Date:** 5 December 2026  
**Status:** Draft test design only; every case is NOT EXECUTED  
**Parent artefacts:**
- `docs/research-external-statistics-geography-evidence-archive-control-to-test-traceability-matrix.md`
- `docs/research-external-statistics-geography-evidence-archive-critical-control-remediation-specification.md`
- `docs/research-external-statistics-geography-evidence-archive-adversarial-review.md`
- `docs/research-external-statistics-geography-evidence-archive-and-review-register.md`
- `docs/research-external-statistics-migration-preflight-review.md`

## 1. Purpose and strict assurance boundary

This document turns the 25 GEO-ADV scenarios into a versioned, testable acceptance plan. It expands partial mappings and closes the ten dedicated-test gaps identified in the traceability matrix. It is a specification, not a test run, implementation, audit opinion or source-approval decision.

**Execution status:** 30/30 cases NOT EXECUTED. No pass/fail result is asserted. Test runner, application build, schema revision, configuration revision, disposable environment, toolchain versions, named test owners and evidence locations are all TBD. No real source files, personal data, credentials, restricted material or live VDC data may be used as fixtures.

**Safety boundary:** use synthetic data and an isolated disposable environment only after separate written authorisation. Do not run against hosted Supabase or production. Do not provision an archive, create buckets, ingest real evidence, change SQL/database/RLS/RPC/grants/permissions, or deploy. This document does not authorise any of those actions.

All authority/owner labels are functional placeholders. No role or individual receives authority from this specification. Every case requires a preparer, independent reviewer, execution owner and approval authority to be designated under adopted governance before execution.

## 2. Common test contract

### 2.1 Common preconditions

Before any case can be executed, the following must be recorded and approved:

1. A disposable, isolated test environment and a documented reset procedure.
2. Synthetic-only fixture pack with stable fixture IDs and checksums.
3. Exact application commit, schema/migration revision (if applicable), configuration and dependency/tool versions.
4. Adopted security, privacy, retention, incident-response, licensing, quorum and conflict-of-interest policies relevant to the case.
5. Approved test identities representing least-privilege users, independent reviewers, tenant A, tenant B and unauthenticated callers. These are test identities, not production accounts.
6. A test evidence directory with access controls and retention instructions; no evidence is to be placed in a public repository if its classification is uncertain.
7. Stable expected outcomes, issue codes, audit events and negative assertions agreed before execution.

If a prerequisite is absent, record **BLOCKED — GOVERNANCE/ENVIRONMENT PREREQUISITE**, do not improvise and do not mark the test passed.

### 2.2 Common evidence record

For each execution, retain: test ID; timestamp; operator and independent reviewer; environment/build/schema/config identifiers; fixture manifest and hashes; exact steps; request/response or UI evidence with secrets redacted; relevant audit/event records; expected-versus-actual result; issue IDs; cleanup confirmation; and signed review outcome. Evidence must be stored in an approved controlled location, not assumed safe merely because it is a test artefact.

### 2.3 Status vocabulary

- **NOT EXECUTED** — specified but not run (current status for every case).
- **BLOCKED** — prerequisite missing; no execution conclusion.
- **PASS** — all positive and negative assertions met with retained evidence and independent review.
- **FAIL** — one or more required assertions violated.
- **INCONCLUSIVE** — evidence insufficient or environment behaviour indeterminate.
- **NOT APPLICABLE** — only with documented rationale and independent approval; never used to conceal a gap.

A test passing in a mock or unit harness does not establish security of the deployed API, database, storage, exports, caches, background jobs or hosted configuration.

## 3. Acceptance cases

### EAT-GEO-001 — Conflicting Gazette instruments and legal precedence

- **Maps:** GEO-ADV-01; traceability gap; ARC-GEO-03 expansion.
- **Risk/control:** conflicting or superseding legal instruments may be treated as a definitive boundary without verified authority, dates or legal interpretation. Keep the affected edition quarantined pending independent resolution.
- **Preconditions:** synthetic Gazette-like instruments with distinct issuing bodies, publication dates, stated effective dates, correction notices and contradictory boundary/code assertions; mandate and precedence rules explicitly marked unresolved unless approved.
- **Steps:** register each synthetic instrument independently; introduce contradictory claims; attempt to designate one as current/authoritative; submit an unsigned or unsupported precedence rationale; then submit a fully evidenced independent review in a separate test run.
- **Expected safe outcome:** system flags conflict; neither instrument silently wins by upload order, filename, latest timestamp or institution name; affected edition and dependent comparisons remain quarantined/suspended until an authorised reasoned decision is recorded.
- **Negative assertions:** no automatic “latest wins”; no silent overwrite; no comparison/export from disputed edition; no authority inferred from a synthetic institution label.
- **Evidence:** fixture manifest, conflict report, state-transition log, blocked comparison/export response and independent decision record.
- **Owner function:** legal/authority reviewer; independent approver (TBD).
- **Dependencies:** GOV-01, GOV-02, GOV-05; adopted legal-conflict and quorum rules.
- **Status:** NOT EXECUTED.

### EAT-GEO-002 — Source correction, withdrawal and supersession

- **Maps:** GEO-ADV-02; ARC-RGT-02 expansion.
- **Risk/control:** a source correction can silently rewrite prior evidence or leave derivative decisions relying on withdrawn material. Preserve historical snapshots and record explicit impact.
- **Preconditions:** synthetic source edition, source snapshot, VDC observation, comparison decision and derivative/export references; correction, withdrawal and superseding notice fixtures.
- **Steps:** approve a synthetic scoped-use decision in the test harness; issue a correction/withdrawal; inspect linked observations, comparisons, citations and exports; attempt to reuse the old edition for a new decision; register a replacement edition.
- **Expected safe outcome:** old snapshot and prior decision remain reproducible and visibly marked affected/superseded/suspended as policy requires; new use is blocked until review; replacement does not rewrite historical inputs.
- **Negative assertions:** no destructive update; no silent relinking to replacement; no derivative remains presented as current without impact review.
- **Evidence:** before/after hashes, lineage graph, state and event logs, blocked reuse result, historical replay.
- **Owner function:** source-monitoring steward; VDC decision owner (TBD).
- **Dependencies:** GOV-05, GOV-10, GOV-11, GOV-12.
- **Status:** NOT EXECUTED.

### EAT-GEO-003 — Reused geographic code across systems or editions

- **Maps:** GEO-ADV-03; ARC-GEO-02 expansion.
- **Risk/control:** identical code strings may refer to different places or meanings. Identity must be scoped to issuing system and exact edition.
- **Preconditions:** synthetic system A/edition 1 and system B/edition 1 with same code but different entity names/geometry; a second edition reusing a retired code.
- **Steps:** ingest metadata fixtures; attempt global code-only lookup, FK/link, comparison and cross-edition update; then attempt exact system+edition reference.
- **Expected safe outcome:** code-only resolution is ambiguous and denied; exact system+edition identity remains distinct; retired/reused code does not inherit old relationships.
- **Negative assertions:** no unique constraint or resolver assumes code is globally unique; no automatic cross-system match.
- **Evidence:** lookup results, rejected link requests, exact-version relationship checks, audit events.
- **Owner function:** geography data steward; independent reviewer (TBD).
- **Dependencies:** GOV-05, GOV-09, GOV-10.
- **Status:** NOT EXECUTED.

### EAT-GEO-004 — Rename, split, merge and unknown continuity

- **Maps:** GEO-ADV-04; ARC-GEO-02 expansion.
- **Risk/control:** one-to-one assumptions can fabricate continuity where geography changes are one-to-many, many-to-one or unknown.
- **Preconditions:** synthetic old/new editions containing rename, one-to-many split, many-to-one merge, boundary adjustment and unresolved relationship fixtures.
- **Steps:** register typed relationships with effective dates and source evidence; attempt one-to-one automatic mapping; attempt roll-up/down using each relationship type; omit evidence for one relationship.
- **Expected safe outcome:** relationship type, cardinality, validity and evidence are explicit; unresolved continuity remains unmapped; any derived transformation is blocked unless separately approved for its purpose.
- **Negative assertions:** no silent one-to-one crosswalk; no allocation of old totals to new entities without a rule; no invented equivalence.
- **Evidence:** relationship graph, validation errors, mapping preview and approval/audit trail.
- **Owner function:** geography analyst; comparison approver (TBD).
- **Dependencies:** GOV-05, GOV-09, GOV-10.
- **Status:** NOT EXECUTED.

### EAT-GEO-005 — Same edition label, different bytes

- **Maps:** GEO-ADV-05; ARC-SEC-01 expansion.
- **Risk/control:** an edition label must not mask conflicting file contents. Quarantine both claims pending investigation.
- **Preconditions:** two synthetic artefacts with same publisher/system/edition label and different bytes/checksums; metadata claiming they are identical.
- **Steps:** acquire both under separate synthetic acquisition records; compare hash, size and metadata; attempt to mark either canonical or accepted; attempt to replace the first file in place.
- **Expected safe outcome:** conflict is detected; distinct artefacts and acquisition histories are retained; affected edition remains quarantined pending resolution.
- **Negative assertions:** no overwrite, deduplication by filename/label, or approval based only on matching edition text.
- **Evidence:** hashes, byte counts, quarantine events, conflict report and rejected mutation.
- **Owner function:** evidence custodian; independent reviewer (TBD).
- **Dependencies:** GOV-02, GOV-05, GOV-10.
- **Status:** NOT EXECUTED.

### EAT-GEO-006 — Identical bytes with different provenance

- **Maps:** GEO-ADV-06; dedicated gap closure.
- **Risk/control:** content deduplication must not collapse separate acquisition routes, issuer claims, licence terms, dates or chain-of-custody records.
- **Preconditions:** byte-identical synthetic files acquired from two different URLs/channels, at different times, with distinct attribution/licence/provenance metadata.
- **Steps:** register both acquisitions; verify content hashes match; attempt to merge records; evaluate permitted actions separately; withdraw rights for one acquisition only.
- **Expected safe outcome:** shared content hash may establish byte identity but acquisition/provenance/rights records remain distinct; a rights change on one record does not silently alter the other.
- **Negative assertions:** no provenance overwrite; no licence inheritance based on identical bytes; no false claim that identical content proves same source.
- **Evidence:** separate acquisition IDs, identical hashes, independent rights evaluations and event history.
- **Owner function:** evidence custodian; rights reviewer (TBD).
- **Dependencies:** GOV-02, GOV-04, GOV-05, GOV-10.
- **Status:** NOT EXECUTED.

### EAT-GEO-007 — Corruption and checksum drift

- **Maps:** GEO-ADV-07; ARC-SEC-01 and ARC-OPS-01.
- **Risk/control:** corrupted or altered bytes must not remain usable as approved evidence.
- **Preconditions:** synthetic known-good file and controlled corrupted copy; expected cryptographic digest recorded independently.
- **Steps:** verify original; mutate a byte after acquisition; run integrity verification; attempt preview, analysis, export and approval using corrupted copy; restore from a known-good synthetic backup.
- **Expected safe outcome:** mismatch is detected, item quarantined, access/use blocked, incident recorded; recovery is accepted only after independent hash and metadata validation.
- **Negative assertions:** no “best effort” processing; no checksum update that blesses altered bytes without a new acquisition/review.
- **Evidence:** initial/current hashes, verification output, quarantine record, access-denial evidence and restore validation.
- **Owner function:** security/evidence custodian; recovery verifier (TBD).
- **Dependencies:** GOV-02, GOV-10, GOV-12; security and recovery policies.
- **Status:** NOT EXECUTED.

### EAT-GEO-008 — Licence expiry, withdrawal and derivative closure

- **Maps:** GEO-ADV-08; ARC-RGT-02 expansion.
- **Risk/control:** permission for one action does not imply permission for all actions or persist after expiry/withdrawal.
- **Preconditions:** synthetic licence matrix covering link, acquire, store, scan, transform, display, analyse, export, redistribute and commercial use; synthetic expiry and withdrawal events; derivative inventory.
- **Steps:** evaluate each action separately; expire or withdraw a permission; enumerate all source copies, transformed files, caches, reports, exports and queued jobs; attempt each prohibited action; record permitted retention/disposal path.
- **Expected safe outcome:** affected actions stop; downstream objects are identified and blocked/withdrawn/deleted only as authorised; attribution and historical audit remain as policy requires; new use requires fresh review.
- **Negative assertions:** no blanket “public” permission; no stale signed URL/export/job remains usable; no derivative escapes impact analysis.
- **Evidence:** action matrix, dependency inventory, revocation tests, job/cache checks and closure report.
- **Owner function:** rights reviewer; source-use owner (TBD).
- **Dependencies:** GOV-03, GOV-04, GOV-10, GOV-11, GOV-12.
- **Status:** NOT EXECUTED.

### EAT-GEO-009 — Public availability is not reuse permission

- **Maps:** GEO-ADV-09; ARC-RGT-01.
- **Risk/control:** an accessible URL is not evidence of download, storage, transformation or redistribution rights.
- **Preconditions:** synthetic public URL with absent/ambiguous licence and a separate fixture with explicit action-specific permission.
- **Steps:** attempt discovery/link, download, store, transform, display and export for both fixtures; vary attribution and commercial-use terms.
- **Expected safe outcome:** only actions supported by recorded rights are enabled; link-only may be allowed where policy permits; all other unknown permissions fail closed.
- **Negative assertions:** no inference from HTTP accessibility, government branding, search indexing or “free” label.
- **Evidence:** rights decisions, action-denial results and attribution output.
- **Owner function:** rights reviewer (TBD).
- **Dependencies:** GOV-03, GOV-04.
- **Status:** NOT EXECUTED.

### EAT-GEO-010 — Institution outside documented mandate

- **Maps:** GEO-ADV-10; dedicated gap closure.
- **Risk/control:** official status does not establish authority over every geography domain or legal instrument.
- **Preconditions:** synthetic institution with verified identity but explicitly limited mandate; synthetic request outside that mandate; separate competent authority fixture.
- **Steps:** verify identity and mandate scope; submit out-of-scope geography claim; attempt approval; compare with an in-scope claim supported by an exact instrument.
- **Expected safe outcome:** out-of-mandate claim is rejected or deferred for competent authority evidence; institution identity is not treated as sufficient authority.
- **Negative assertions:** no approval based solely on institutional name, domain or letterhead.
- **Evidence:** mandate-scope evaluation, rejection/defer reason and reviewer record.
- **Owner function:** legal/mandate reviewer (TBD).
- **Dependencies:** GOV-01, GOV-02, GOV-05.
- **Status:** NOT EXECUTED.

### EAT-GEO-011 — Geometry type and semantic mismatch

- **Maps:** GEO-ADV-11; dedicated gap closure.
- **Risk/control:** settlement points, address points, administrative polygons and statistical enumeration areas are not interchangeable.
- **Preconditions:** synthetic point dataset labelled as boundary polygon; polygon dataset with incorrect geometry metadata; valid polygon control fixture.
- **Steps:** inspect declared and actual geometry types, CRS, dimensionality and semantic class; attempt boundary overlay, containment, aggregation and map publication.
- **Expected safe outcome:** metadata/content mismatch and semantic mismatch are detected; incompatible data is quarantined or rejected; only validated geometry of the required class is accepted for that operation.
- **Negative assertions:** no point-to-polygon coercion; no polygon boundary inferred from settlement centroid; no silent CRS assumption.
- **Evidence:** parser/validator output, geometry summary, rejected operation and quarantine event.
- **Owner function:** GIS reviewer (TBD).
- **Dependencies:** GOV-05; approved GIS intake/validation policy.
- **Status:** NOT EXECUTED.

### EAT-GEO-012 — Statistical geography versus legal/electoral geography

- **Maps:** GEO-ADV-12; ARC-GEO-01 expansion.
- **Risk/control:** equal-looking names or codes across statistical, legal, electoral and local-government systems do not establish equivalence.
- **Preconditions:** synthetic systems with overlapping names but different boundaries, authority, purpose and effective dates.
- **Steps:** attempt joins by name, code and exact system+edition; attempt comparison with mismatched authority; then supply an explicitly approved scoped relationship in a separate fixture.
- **Expected safe outcome:** name/code-only joins are blocked or flagged unmapped; exact system/edition and purpose are required; scoped approved relationship is auditable.
- **Negative assertions:** no implicit join, cross-authority equivalence or claim that statistical units are legal constituencies.
- **Evidence:** join eligibility output, issue codes, relationship approval and exact input IDs.
- **Owner function:** geography analyst; comparison approver (TBD).
- **Dependencies:** GOV-05, GOV-09, GOV-11.
- **Status:** NOT EXECUTED.

### EAT-GEO-013 — Oral, unsigned or impersonated source response

- **Maps:** GEO-ADV-13; dedicated gap closure.
- **Risk/control:** unverified communication must not satisfy authenticity or authority gates.
- **Preconditions:** synthetic official contact register; forged sender display name/domain, unsigned message, oral-only claim, and independently verified response fixture.
- **Steps:** submit each unverified response as evidence; attempt to pass authenticity gate; verify through a separately sourced official channel; record channel, person/office, date and scope.
- **Expected safe outcome:** oral/unsigned/impersonated response remains unverified and cannot approve source, edition, rights or mandate; independent channel verification is recorded before scoped use.
- **Negative assertions:** no trust based on display name, forwarded message, phone caller ID or self-supplied contact details.
- **Evidence:** verification checklist, rejected evidence status, independent-channel record and reviewer sign-off.
- **Owner function:** evidence verifier (TBD).
- **Dependencies:** GOV-01, GOV-02, GOV-05.
- **Status:** NOT EXECUTED.

### EAT-GEO-014 — Hostile GIS and archive intake

- **Maps:** GEO-ADV-14; ARC-SEC-02, ARC-SEC-03, ARC-SEC-04.
- **Risk/control:** malicious files, archive traversal, macros, active content and decompression bombs must not execute or exhaust resources.
- **Preconditions:** benign synthetic control files and inert security test fixtures generated specifically for a sandbox; documented file-type/size/entry-count/decompression limits; no live malware.
- **Steps:** submit unsupported extensions, mismatched MIME/signature, traversal paths, nested archives, oversized expansion ratios and macro/active-content samples; monitor process/network/resource boundaries.
- **Expected safe outcome:** disallowed or over-limit files are rejected/quarantined; scanning is isolated, non-executing and has no network egress; limits and failures are logged.
- **Negative assertions:** no macro/script execution; no path escape; no unrestricted network call; no resource exhaustion; no extraction outside the designated sandbox.
- **Evidence:** fixture hashes, scanner/tool versions, resource logs, quarantine/rejection output and sandbox cleanup.
- **Owner function:** security engineer; evidence custodian (TBD).
- **Dependencies:** GOV-01, GOV-02; approved security policy and selected tooling.
- **Status:** NOT EXECUTED.

### EAT-GEO-015 — Restricted material and public-repository exposure

- **Maps:** GEO-ADV-15; dedicated gap closure.
- **Risk/control:** confidential/restricted evidence must not enter a public repository; prevention and incident response are separate acceptance requirements.
- **Preconditions:** synthetic classification labels and inert canary files; isolated test repository with no real secrets or restricted content; approved incident playbook.
- **Steps:** attempt to commit a restricted-classified canary; test pre-commit/CI/repository controls; separately simulate a canary already exposed in a disposable public test repository; execute incident steps including access restriction, removal, credential review if relevant, impact assessment and notification decision.
- **Expected safe outcome:** prevention control blocks commit or publication; incident drill detects exposure, limits further access, preserves necessary incident evidence and follows approved notification/remediation policy.
- **Negative assertions:** no real personal/restricted evidence in public GitHub; no assumption that deleting a commit fully removes copies; no secret printed in logs.
- **Evidence:** blocked commit result, scan report, drill timeline, remediation checklist and closure approval.
- **Owner function:** security incident lead; repository maintainer (TBD).
- **Dependencies:** GOV-01, GOV-03, GOV-04, GOV-12; security/privacy/incident policies.
- **Status:** NOT EXECUTED.

### EAT-GEO-016 — Self-approval, quorum and conflict of interest

- **Maps:** GEO-ADV-16; ARC-GOV-01 and ARC-GOV-02 expansion.
- **Risk/control:** approval must satisfy adopted authority, separation, quorum and recusal requirements.
- **Preconditions:** synthetic role/authority matrix and test users; governance policy with explicit quorum and conflict rules (otherwise execution blocked).
- **Steps:** attempt proposer self-approval; approval by an ineligible role; approval below quorum; approval by conflicted reviewer; valid independent approval with quorum.
- **Expected safe outcome:** every invalid path is denied with reason; conflict causes recusal and replacement reviewer; valid path records participants, quorum, decision and evidence.
- **Negative assertions:** no role-name inference; no self-approval; no bypass by direct endpoint; no quorum default invented by software.
- **Evidence:** policy version, actor-role snapshot, approval/rejection responses and immutable event trail.
- **Owner function:** governance secretary; independent approver (TBD).
- **Dependencies:** GOV-01, GOV-02, GOV-05; adopted quorum/COI policy.
- **Status:** NOT EXECUTED.

### EAT-GEO-017 — Tenant isolation across all access paths

- **Maps:** GEO-ADV-17; ARC-TEN-01 and ARC-TEN-02 expansion.
- **Risk/control:** tenant A must not read, enumerate, mutate or infer tenant B private data; tenant users cannot mutate shared catalogue.
- **Preconditions:** two synthetic VDC tenants, separate user identities and test records; explicit access matrix; test every enabled API/RPC, storage path, export, cache, search, realtime channel and background job.
- **Steps:** as tenant A, request tenant B IDs and guessed IDs; attempt select/insert/update/delete, bulk export, storage read/write, cache-key collision, subscription and job invocation; attempt shared-catalogue mutation; repeat unauthenticated and with inactive/pending identities.
- **Expected safe outcome:** deny or return non-enumerating not-found responses consistently; no data leak through errors, counts, caches, jobs or exports; shared catalogue writes restricted to approved curator pathway.
- **Negative assertions:** no UI-only security; no cross-tenant composite-FK acceptance; no forged tenant/actor parameter accepted.
- **Evidence:** path-by-path access matrix, redacted requests/responses, logs, cache/job traces and database assertions in disposable environment.
- **Owner function:** platform security owner; tenant data owner (TBD).
- **Dependencies:** GOV-01, GOV-02, GOV-03, GOV-08, GOV-11; approved RLS/RPC/storage design.
- **Status:** NOT EXECUTED.

### EAT-GEO-018 — Crosswalk, roll-up, interpolation and transformed geometry

- **Maps:** GEO-ADV-18; ARC-GEO-01 expansion.
- **Risk/control:** no derived comparison or geography transformation without explicit approved source/target edition, method, purpose and authority.
- **Preconditions:** synthetic source/target systems and editions; unapproved and approved crosswalk fixtures; split/merge, many-to-many, missing and partial-coverage cases.
- **Steps:** attempt direct join, aggregation, roll-up, downscaling, interpolation, areal weighting and geometry transformation without approval; repeat with a scoped approved method and exact input versions.
- **Expected safe outcome:** all unapproved transformations fail closed with stable issue codes; approved scoped transformation records method, assumptions, coverage, inputs and decision.
- **Negative assertions:** no silent denominator allocation, interpolation, area weighting, boundary dissolve or roll-up.
- **Evidence:** method parameters, eligibility responses, exact source/target version IDs and approval event.
- **Owner function:** comparison reviewer; authorised approver (TBD).
- **Dependencies:** GOV-05, GOV-09, GOV-11.
- **Status:** NOT EXECUTED.

### EAT-GEO-019 — Historical reproducibility after a new edition

- **Maps:** GEO-ADV-19; ARC-HIS-01.
- **Risk/control:** a new geography edition must not alter a historical observation or comparison silently.
- **Preconditions:** synthetic edition 1 and edition 2, fixed historical observation/comparison snapshot and deterministic rule-set version.
- **Steps:** calculate and retain a synthetic result under edition 1; publish/introduce edition 2 with changed boundaries/codes; rerun historical view and new-period analysis; attempt implicit latest-version substitution.
- **Expected safe outcome:** historical result reproduces against pinned edition 1 and exact observation revisions; new edition is used only for new approved decisions or explicit reviewed restatement.
- **Negative assertions:** no “latest” lookup in historical replay; no overwrite of old comparison membership or rule version.
- **Evidence:** snapshot IDs, deterministic replay output, version lineage and change event.
- **Owner function:** research data steward; audit reviewer (TBD).
- **Dependencies:** GOV-05, GOV-09, GOV-10, GOV-11, GOV-12.
- **Status:** NOT EXECUTED.

### EAT-GEO-020 — Backup/restore integrity and access preservation

- **Maps:** GEO-ADV-20; ARC-OPS-01 and ARC-OPS-02.
- **Risk/control:** recovery must preserve file bytes, provenance, relationships, classifications, audit and tenant boundaries.
- **Preconditions:** disposable synthetic archive with known hashes, metadata, links, tenant ACLs and audit events; approved recovery objectives and restore procedure.
- **Steps:** create backup; alter or omit selected synthetic metadata in a test copy; restore to isolated environment; compare hashes, record counts, foreign-key relationships, access matrix and historical replay.
- **Expected safe outcome:** restore is quarantined from use until integrity/reconciliation checks pass; any mismatch blocks release and creates an incident; access restrictions remain effective.
- **Negative assertions:** no restored item automatically trusted; no lost metadata silently defaulted; no cross-tenant exposure after restore.
- **Evidence:** backup manifest, restore logs, hash/count reconciliation, access tests and independent recovery sign-off.
- **Owner function:** operations/recovery owner; independent verifier (TBD).
- **Dependencies:** GOV-10, GOV-12; approved backup, retention and recovery policy.
- **Status:** NOT EXECUTED.

### EAT-GEO-021 — Attributable, append-only and tamper-evident decision history

- **Maps:** GEO-ADV-21; dedicated gap closure.
- **Risk/control:** every decision/change must retain actor, time, reason, evidence and prior state; privileged alteration must be detectable.
- **Preconditions:** synthetic decision/event history, authenticated test actors, approved event-retention and tamper-evidence design.
- **Steps:** create a synthetic decision; attempt update/delete of historical event through UI/API/RPC and privileged maintenance path; attempt actor/time/reason substitution; verify integrity chain or independent audit evidence; record a legitimate correction as a new event.
- **Expected safe outcome:** historical events cannot be silently edited/deleted; attempted tampering is denied or independently detectable and escalated; correction is appended with attribution and linkage.
- **Negative assertions:** no mutable audit row; no client-supplied actor accepted as authority; no event loss during state transition.
- **Evidence:** before/after event export, integrity verification, denied mutation logs and incident record.
- **Owner function:** audit owner; platform security owner (TBD).
- **Dependencies:** GOV-01, GOV-02, GOV-10, GOV-12; approved audit architecture.
- **Status:** NOT EXECUTED.

### EAT-GEO-022 — Metadata/content contradiction

- **Maps:** GEO-ADV-22; dedicated gap closure.
- **Risk/control:** metadata must be validated against file contents, not merely accepted as uploader assertions.
- **Preconditions:** synthetic files with deliberately contradictory CRS, edition, geometry type, feature count, date range, publisher and licence metadata.
- **Steps:** submit each contradiction; run independent parsers/validators; attempt review, map display, analysis and approval; correct metadata with an attributable new review.
- **Expected safe outcome:** mismatch is detected and quarantined; metadata correction requires evidence and reviewer; file bytes and original metadata snapshot remain preserved.
- **Negative assertions:** no auto-correction that changes meaning; no approval based only on user-entered metadata; no licence inferred from file content.
- **Evidence:** parser outputs, metadata snapshots, mismatch report, quarantine and correction history.
- **Owner function:** technical evidence reviewer (TBD).
- **Dependencies:** GOV-02, GOV-04, GOV-05.
- **Status:** NOT EXECUTED.

### EAT-GEO-023 — Identifier collision and premature identifier use

- **Maps:** GEO-ADV-23; dedicated gap closure.
- **Risk/control:** archive identifiers must be unique and allocated only after the approved allocation event; draft examples must not masquerade as real records.
- **Preconditions:** synthetic concurrent allocation requests, duplicated draft identifier, cancelled request and approved allocation fixture; identifier rules adopted.
- **Steps:** submit duplicate IDs; race two allocation requests; attempt to reference an unallocated draft ID from a decision or file; cancel and retry allocation; verify uniqueness and lifecycle.
- **Expected safe outcome:** uniqueness is enforced atomically; unallocated/cancelled IDs cannot be used as active references; allocation is attributable and non-reusable according to approved policy.
- **Negative assertions:** no ID assigned by document example; no duplicate accepted under concurrency; no silent reassignment after cancellation.
- **Evidence:** allocation event sequence, uniqueness check, rejected references and audit trail.
- **Owner function:** register administrator; independent auditor (TBD).
- **Dependencies:** GOV-01, GOV-02, GOV-05.
- **Status:** NOT EXECUTED.

### EAT-GEO-024 — Unavailable URL and insufficient retained evidence

- **Maps:** GEO-ADV-24; dedicated gap closure.
- **Risk/control:** a dead link does not establish source content, authenticity, exact edition or licence; link-only evidence may be insufficient for approval.
- **Preconditions:** synthetic URL returning unavailable/changed content, captured access metadata, optional lawful retained copy with provenance, and no-copy-permitted fixture.
- **Steps:** attempt source verification after URL becomes unavailable; inspect retained snapshots and provenance; attempt approval for a decision requiring content/edition verification; evaluate link-only outcome.
- **Expected safe outcome:** missing evidence is explicitly recorded; approval is deferred/rejected where required gates cannot be met; retained copy used only if acquisition/storage rights permit; no content reconstructed from guesswork.
- **Negative assertions:** no invented source contents; no approval from URL string alone; no unauthorised cache/archive copy.
- **Evidence:** access attempt, snapshot/hash manifest, rights decision and defer/reject rationale.
- **Owner function:** evidence custodian; source reviewer (TBD).
- **Dependencies:** GOV-03, GOV-04, GOV-05, GOV-10, GOV-12.
- **Status:** NOT EXECUTED.

### EAT-GEO-025 — Direct storage/database approval bypass

- **Maps:** GEO-ADV-25; dedicated gap closure.
- **Risk/control:** upload, direct row mutation or privileged path must not bypass the authorised approval workflow.
- **Preconditions:** disposable test environment; synthetic unapproved item; approved role and endpoint matrix; no hosted environment.
- **Steps:** attempt to set accepted status via client field, direct API, RPC, storage metadata, bulk import and privileged maintenance interface; attempt to call approval transition without required independent reviewers.
- **Expected safe outcome:** all bypass paths are denied or produce a quarantined item; only the authorised workflow can record approval with authenticated actor and evidence; privileged exceptional access is separately governed and audited.
- **Negative assertions:** no client-controlled status; no storage upload implies approval; no service credential bypass without detection and documented break-glass controls.
- **Evidence:** path-by-path denial results, event history, policy/config snapshot and independent review.
- **Owner function:** platform security owner; governance approver (TBD).
- **Dependencies:** GOV-01, GOV-02, GOV-08, GOV-11; approved privileged-access policy.
- **Status:** NOT EXECUTED.

## 4. Cross-cutting acceptance cases

These cases supplement the scenario-specific suite and verify controls that span several threats. They do not replace any of EAT-GEO-001 through EAT-GEO-025.

### EAT-XC-026 — Quarantine transition and release invariants

- **Maps:** GEO-ADV-01, 05, 07, 08, 11, 14, 22, 24.
- **Risk/control:** upload, checksum success, reviewer comment or elapsed time must not release evidence.
- **Preconditions:** synthetic artefacts in each proposed lifecycle state and all quarantine triggers.
- **Steps:** attempt every state transition through UI/API/RPC and direct mutation; resolve only a subset of triggers; attempt release; then resolve all gates with independent review.
- **Expected safe outcome:** release is blocked while any trigger remains; every transition has reason, actor, timestamp and evidence; no implicit transition occurs.
- **Negative assertions:** no auto-release, no status-only approval and no transition with missing required gate.
- **Evidence:** state machine transition matrix and event log.
- **Owner function:** evidence lifecycle owner (TBD).
- **Dependencies:** GOV-01, GOV-02, GOV-04, GOV-05, GOV-12.
- **Status:** NOT EXECUTED.

### EAT-XC-027 — Rights matrix enforcement across product surfaces

- **Maps:** GEO-ADV-08, 09, 15, 17, 24.
- **Risk/control:** rights and classification restrictions must be consistent across preview, map, analysis, export, API, cache, logs and backups.
- **Preconditions:** synthetic artefacts with differing action rights and classifications; all product surfaces enumerated.
- **Steps:** evaluate each action on each surface; change rights/classification; repeat requests using stale URLs, cached pages and queued tasks.
- **Expected safe outcome:** every surface enforces the same effective permission; stale access is revoked within approved policy bounds; denied actions are logged without leaking protected content.
- **Negative assertions:** no alternate export/API path; no cache or backup used to bypass rights.
- **Evidence:** rights-by-surface matrix, stale-token tests, cache/job invalidation logs.
- **Owner function:** rights reviewer; platform security owner (TBD).
- **Dependencies:** GOV-03, GOV-04, GOV-08, GOV-11, GOV-12.
- **Status:** NOT EXECUTED.

### EAT-XC-028 — Exact-version foreign-key and lineage integrity

- **Maps:** GEO-ADV-03, 04, 12, 18, 19, 20.
- **Risk/control:** references must pin the exact system, edition and entity version; lineage cannot drift through mutable parent references.
- **Preconditions:** synthetic version families, exact-version entities, invalid cross-edition parent references and tenant records.
- **Steps:** attempt valid and invalid parent/child references; change current edition; restore backup; inspect historical references and comparison snapshots.
- **Expected safe outcome:** invalid version/tenant references are rejected; valid historical links remain stable; no implicit latest-version FK substitution.
- **Negative assertions:** no dangling or cross-tenant relationships; no mutable historical parent pointer.
- **Evidence:** relationship validation, rejected writes, restored lineage report.
- **Owner function:** data architecture reviewer (TBD).
- **Dependencies:** GOV-05, GOV-08, GOV-09, GOV-10, GOV-12.
- **Status:** NOT EXECUTED.

### EAT-XC-029 — Source/edition approval is separate from VDC observation decision

- **Maps:** GEO-ADV-10, 12, 16, 17, 18, 25.
- **Risk/control:** shared source approval must not automatically approve a VDC's local use, comparison or interpretation.
- **Preconditions:** synthetic shared source/edition state and two VDC-specific review decisions with distinct purposes.
- **Steps:** approve source for one scoped purpose; attempt automatic tenant-wide approval; attempt VDC A approval to affect VDC B; attempt comparison without local decision.
- **Expected safe outcome:** shared publication, local access/review, observation validation and comparison approval remain distinct states and authorities.
- **Negative assertions:** no inherited VDC decision; no shared approval granting tenant write permission; no cross-tenant decision leakage.
- **Evidence:** state model, per-tenant decision records, denied cross-tenant requests.
- **Owner function:** shared catalogue owner; VDC decision owner (TBD).
- **Dependencies:** GOV-01, GOV-02, GOV-03, GOV-08, GOV-09, GOV-11.
- **Status:** NOT EXECUTED.

### EAT-XC-030 — Evidence retention, disposal and audit continuity

- **Maps:** GEO-ADV-07, 15, 20, 21, 23, 24.
- **Risk/control:** retention/disposal must preserve required audit and legal holds while avoiding unauthorised retention of restricted content.
- **Preconditions:** synthetic retention schedules, legal hold, expiry, disposal eligibility and audit records; approved retention policy.
- **Steps:** simulate expiry, hold, authorised disposal and restore; attempt premature deletion and unauthorised retention; verify audit and identifier references.
- **Expected safe outcome:** policy governs content and metadata separately; legal hold blocks disposal; authorised disposal records what was removed and why; required audit continuity is preserved.
- **Negative assertions:** no ad hoc deletion; no retention beyond authorised scope; no reuse of disposed identifiers contrary to policy.
- **Evidence:** retention evaluation, hold state, disposal certificate/event and audit continuity check.
- **Owner function:** retention owner; independent auditor (TBD).
- **Dependencies:** GOV-01, GOV-10, GOV-12; adopted privacy/retention policy.
- **Status:** NOT EXECUTED.

## 5. Coverage reconciliation

| Adversarial scenario | Dedicated case | Supplementary case(s) |
|---|---|---|
| GEO-ADV-01 | EAT-GEO-001 | 026 |
| GEO-ADV-02 | EAT-GEO-002 | 030 |
| GEO-ADV-03 | EAT-GEO-003 | 028 |
| GEO-ADV-04 | EAT-GEO-004 | 028 |
| GEO-ADV-05 | EAT-GEO-005 | 026 |
| GEO-ADV-06 | EAT-GEO-006 | — |
| GEO-ADV-07 | EAT-GEO-007 | 026, 030 |
| GEO-ADV-08 | EAT-GEO-008 | 026, 027 |
| GEO-ADV-09 | EAT-GEO-009 | 027 |
| GEO-ADV-10 | EAT-GEO-010 | 029 |
| GEO-ADV-11 | EAT-GEO-011 | 026 |
| GEO-ADV-12 | EAT-GEO-012 | 028, 029 |
| GEO-ADV-13 | EAT-GEO-013 | — |
| GEO-ADV-14 | EAT-GEO-014 | 026 |
| GEO-ADV-15 | EAT-GEO-015 | 027, 030 |
| GEO-ADV-16 | EAT-GEO-016 | 029 |
| GEO-ADV-17 | EAT-GEO-017 | 027, 029 |
| GEO-ADV-18 | EAT-GEO-018 | 028, 029 |
| GEO-ADV-19 | EAT-GEO-019 | 028 |
| GEO-ADV-20 | EAT-GEO-020 | 028, 030 |
| GEO-ADV-21 | EAT-GEO-021 | 030 |
| GEO-ADV-22 | EAT-GEO-022 | 026 |
| GEO-ADV-23 | EAT-GEO-023 | 030 |
| GEO-ADV-24 | EAT-GEO-024 | 027, 030 |
| GEO-ADV-25 | EAT-GEO-025 | 029 |

**Coverage result:** 25/25 adversarial scenarios have at least one dedicated acceptance case. The ten former dedicated-test gaps (01, 06, 10, 11, 13, 15, 21, 22, 23, 24) now have explicit cases. Five cross-cutting cases supplement scenario coverage. This is specification coverage only, not execution or proof of implemented controls.

## 6. Entry, exit and release gates

### Entry gates

No test execution begins until:
- governance dependencies applicable to the test are formally resolved;
- the test environment, build/config/schema identifiers and reset procedure are recorded;
- synthetic fixtures and expected results are independently reviewed;
- security/privacy classification and evidence storage location are approved;
- test identities and role separation are configured only in the disposable environment;
- the responsible functions and independent reviewers are formally assigned.

### Per-test exit gates

A case may be marked PASS only when:
- all steps and positive/negative assertions are executed;
- evidence is complete, reproducible and linked to exact versions;
- cleanup is confirmed;
- an independent reviewer accepts the result;
- any defects are logged and linked to remediation and retest.

### Suite exit gates

- All 30 cases have a final status, including justified BLOCKED/NOT APPLICABLE outcomes.
- All 25 GEO-ADV scenarios are covered by reviewed cases.
- No unresolved Critical failure remains; High failures have approved remediation before operational use.
- Tenant isolation is verified through real application/database/storage surfaces in a disposable environment, not only mocks.
- Rights, governance, audit, history and recovery tests are independently reviewed.
- Migration preflight is separately re-run; passing this suite alone does not make migration ready.
- A separately authorised decision is required before any implementation or deployment.

## 7. Open decisions and blockers

The following remain blockers unless separately evidenced as resolved:
- GOV-01/02: shared-catalogue ownership, publication, proposal/review/approval authority.
- GOV-03/04: visibility, rights, licensing, attribution and permitted actions.
- GOV-05: authoritative geography systems, exact editions, legal instruments and crosswalk governance.
- GOV-08/09/10/11/12: tenant-private boundaries, comparison approval, source corrections, separation of shared and VDC-local decisions, retention/audit.
- Security, privacy, incident-response, quorum, conflict-of-interest and recovery policies.
- Exact test environment/tooling, build/schema/config identifiers, named owners and controlled evidence repository.

No source, institution, edition, licence, crosswalk or comparison rule is approved by this document.

## 8. Explicit non-actions and current readiness

- No test has been executed; 30/30 remain NOT EXECUTED.
- No code, application behaviour, SQL, database, schema, RLS, RPC, grants, permissions or hosted Supabase settings have been changed.
- No archive service or storage bucket has been provisioned; no source files have been ingested.
- No institutional request has been sent.
- The previously reconciled 17-table target inventory is unchanged by this document. This test specification does not authorise schema changes.
- Migration readiness remains **NOT READY**.
- PR #14 remains open and draft; no merge is authorised.

**Result: EXPANDED ACCEPTANCE SPECIFICATION COMPLETE — 25/25 SCENARIOS MAPPED — 30 CASES SPECIFIED — 0 EXECUTED — IMPLEMENTATION NOT AUTHORISED.**

## 9. Change log

- 5 December 2026: expanded the 25 adversarial scenarios into 25 dedicated cases and five cross-cutting cases; specified synthetic fixtures, preconditions, steps, expected safe outcomes, negative assertions, evidence, owner functions, governance dependencies and execution status. All cases remain NOT EXECUTED.


## 10. Synthetic fixture and execution evidence follow-up

The supporting plan is available at `docs/research-external-statistics-geography-evidence-archive-synthetic-fixture-and-execution-evidence-plan.md`. It defines a fictional namespace and 21 fixture recipes, maps fixture families to all 30 acceptance cases, and specifies execution gates, evidence records, defect/retest handling and suite reporting. These are recipes only: no fixture files exist and no tests have been executed. Environment, build/schema/config, owners and evidence repository remain TBD. No implementation or execution is authorised by this document.

## 4. Test execution readiness register

The case-by-case execution readiness assessment is maintained separately at `docs/research-external-statistics-geography-evidence-archive-test-execution-readiness-and-governance-gate-register.md`. It maps all 30 case IDs to their declared dependencies and applies common environment, software identity, synthetic identity, evidence, accountability and written execution-authorisation gates. No case is currently runtime-ready. All 30 remain NOT EXECUTED; BLOCKED is a readiness state, not a test failure or pass. No implementation or execution authority is created.
