# External Statistics — Governance Decision Closure Plan

**Date:** 5 December 2026  
**Status:** Draft planning aid — no decision submitted, adopted or approved  
**Scope:** GOV-01 through GOV-12 in the External Statistics Governance Decision Register  
**Related readiness control:** `docs/research-external-statistics-geography-evidence-archive-test-execution-readiness-and-governance-gate-register.md`

## 1. Purpose and boundaries

This plan turns the twelve open governance questions into a controlled sequence of decision packages. It identifies the question that must be answered, the minimum evidence needed, the type of authority that must decide, the records to retain, dependencies and closure criteria.

It does **not** choose options, appoint decision-makers, establish a governance body, interpret Gambian law, approve data sources or licences, authorise crosswalks, adopt policy, or approve implementation. Suggested roles below are functions to be formally designated, not existing appointments.

Two levels of authority must remain distinct:

- **Platform-wide decisions:** rules affecting the shared catalogue, common product behaviour, all participating VDCs, shared security boundaries or platform-wide retention. One VDC cannot approve these for all other VDCs.
- **Torro Bah VDC decisions:** access to Torro Bah's private records, local responsibilities, internal review/approval and VDC-specific retention within applicable law and platform minimums. These must follow Torro Bah's authorised governance process and be recorded as such.

Where a question has both levels, record separate decisions and scopes. A platform decision does not automatically authorise a VDC-specific action, and a VDC resolution cannot grant platform-wide authority.

## 2. Closure principles

1. **Authority before outcome:** verify who is legally/constitutionally/contractually entitled to decide before asking for a substantive vote.
2. **Evidence before approval:** circulate the same versioned decision paper and supporting evidence to all authorised decision-makers.
3. **No silent consensus:** record explicit approve, reject, defer or return-for-revision outcomes.
4. **Separation of duties:** where practical, proposer, verifier, approver and implementer are distinct; conflicts are declared and managed.
5. **Scope each decision:** platform-wide, country/system-specific, dataset/release-specific or VDC-specific.
6. **No bundled approvals:** resolving one GOV item does not close another.
7. **No retroactive authority:** a later decision does not automatically legitimise earlier ingestion, publication, processing or access.
8. **Implementation follows approval:** translate decisions into specifications, security review and tests before any migration or deployment request.
9. **Preserve dissent and uncertainty:** record minority views, conditions, unresolved evidence and review dates.
10. **Maintain conservative holds:** current interim safeguards remain until the relevant decision is approved and implemented through a separately authorised change.

## 3. Decision closure matrix

| ID | Decision package to prepare | Minimum evidence and questions to resolve | Decision authority required | Dependencies | Closure evidence |
|---|---|---|---|---|---|
| GOV-01 | Shared-catalogue accountability charter | Define scope of shared catalogue; accountable entity; mandate; membership; appointment/removal; quorum; conflicts; appeals; dispute escalation; funding and continuity | Formally authorised platform-wide governance authority representing affected stakeholders | Establishment evidence and participation of affected parties | Approved charter/terms of reference, authority evidence, membership and quorum record, effective date, review process |
| GOV-02 | Catalogue stewardship and publication workflow | Define who may submit, verify, approve, publish, correct, suspend and withdraw publishers/releases/indicator definitions; independent review; emergency suspension; audit trail | Platform-wide governance authority under GOV-01; designated operational steward only after approval | GOV-01; interfaces with GOV-03/04/06/10 | Approved responsibility matrix, workflow/state transitions, separation-of-duty rules, escalation and audit requirements |
| GOV-03 | Catalogue access and publication-state policy | Decide which records/states are public, authenticated-only, controlled or restricted; metadata visibility; anonymous endpoint policy; disclosure review; public correction notices | Platform-wide data governance authority; privacy/security review | GOV-01/02; GOV-04 for rights implications | Approved access classification, state-to-audience matrix, privacy review, documented exceptions |
| GOV-04 | Rights, licence and attribution standard | For each action (discover/link/acquire/store/scan/transform/display/analyse/export/redistribute/commercial use), identify evidence threshold, licence version capture, attribution, restrictions, expiry/withdrawal and derivative rules; distinguish metadata from source content | Authorised platform rights/legal decision process, with qualified legal advice where needed; dataset-specific rights confirmation by competent source/rights holder | GOV-01/02/03; source-specific evidence | Adopted rights matrix, legal review record where needed, evidence checklist, approved attribution/expiry/withdrawal process; no generic approval of all sources |
| GOV-05 | Geography authority and edition policy | Identify accepted authority by geography domain and intended use; exact system/family and edition; legal/statistical/planning distinction; effective dates; codes/hierarchy; correction history; geometry; licence; independent validation; crosswalks separately scoped | Platform-wide authority for catalogue policy plus competent source authority for its own data; independent geography reviewer; separate VDC decision if local use requires it | GOV-01/02/04; GOV-10; technical identity model decision | Evidence-backed, scoped decision record naming exact authority, system, edition, intended use and limitations; crosswalks separately approved or explicitly excluded |
| GOV-06 | Canonical indicator identity and compatibility policy | Define canonical identity criteria; concepts, populations, units, reference periods, methodology/version, source definition, breaks in series; who may map and who independently verifies | Platform-wide research/statistical governance authority with qualified domain reviewers | GOV-01/02/04/07/09/10 | Approved mapping/compatibility rules, evidence requirements, reviewer sign-off and explicit no-match outcome |
| GOV-07 | Estimate metadata applicability standard | For each estimate type, specify required/optional/not-applicable fields for sample design, weights, standard error, confidence interval, margin of error, suppression, precision, denominator and missingness; rules for unknown values | Platform-wide statistical methods authority with domain expertise; source-specific metadata confirmed against release documentation | GOV-01/02/06; GOV-09 | Versioned applicability matrix, definitions, validation rules, missing-data treatment and independent methods review |
| GOV-08 | VDC capability and private-data access policy | Define access to private notes, drafts, observations, comparisons, exports and audit history; least privilege; role/capability mapping; joiner/mover/leaver; delegation and periodic review | Torro Bah VDC for its own tenant data; platform security authority for shared platform enforcement and minimum controls | GOV-01 for platform controls; GOV-09/12; security review | Separate platform and Torro Bah capability matrices, formal VDC resolution where required, negative-access test requirements |
| GOV-09 | Comparison review and approval policy | Distinguish technical eligibility from statistical equivalence and approved findings; define who prepares, verifies, approves, publishes and may rely on comparisons; treatment of caveats and failed comparability | Platform research governance for method rules; Torro Bah VDC for approval/use of its own research outputs | GOV-01/06/07/08; source and geography decisions GOV-04/05 | Approved workflow and decision record, role separation, allowed output labels, limitations and independent review evidence |
| GOV-10 | Correction, withdrawal and historical citation policy | Define immutable release identity, correction/supersession/withdrawal events, notice, downstream impact, historical reproducibility, citation stability and when a result must be flagged or withdrawn | Platform-wide catalogue authority; source owner controls source notices; affected VDC decides treatment of its own records under approved policy | GOV-01/02/04/05/06/09 | Adopted lifecycle/state model, event and notification rules, preservation and downstream-review procedure |
| GOV-11 | Shared publication versus VDC review separation | Define independent state machines; what happens when a shared release changes; notification and re-review triggers; no automatic transfer of VDC approval; tenant-specific override/annotation boundaries | Platform-wide authority for shared/tenant interface; each VDC for its own review decisions | GOV-01/02/08/09/10 | Approved state-transition and notification contract, ownership matrix, tenant isolation requirements and tests |
| GOV-12 | Audit, retention, legal hold and disposal policy | Identify record classes; purpose; retention basis and duration; minimum platform audit period; VDC-specific periods; legal holds; backups; export; deletion and disposal; privacy and access to audit | Platform records/privacy authority for shared minimums; each VDC for its own records within legal/platform constraints; qualified legal/privacy advice as required | GOV-01/08/09/10/11; applicable law and contracts | Approved retention schedule, legal basis/advice where needed, hold/disposal workflow, backup expiry and audit access rules |

## 4. Recommended closure sequence

The sequence below is a dependency order for preparing and considering decisions, not a declaration that one body has authority to decide them.

### Phase A — Establish who can decide

1. Identify the platform-wide sponsor and the affected stakeholder groups.
2. Obtain documentary evidence of the proposed decision body's authority, membership, appointment process and scope.
3. Establish meeting procedure, quorum, conflicts, recusal, voting/consensus method, minutes and appeal/escalation.
4. Separately identify the authorised Torro Bah VDC process for tenant-specific resolutions.
5. Do not submit GOV-02 through GOV-12 for approval until the relevant authority and scope are established.

**Primary output:** GOV-01 decision package and, separately, evidence of Torro Bah's authority for VDC-specific decisions.

### Phase B — Set catalogue stewardship, access and rights

6. Prepare GOV-02 workflow with proposer/verifier/approver roles and change history.
7. Prepare GOV-03 audience/state access matrix.
8. Prepare GOV-04 action-specific rights standard with legal review where necessary.
9. Ensure rights and access decisions are cross-checked: public visibility is not equivalent to permission to reuse or redistribute.

**Primary outputs:** approved role/workflow, access matrix and rights standard, each with separate decision records.

### Phase C — Define research identity and statistical validity

10. Prepare GOV-05 source/domain/edition decision packs; do not treat a candidate list as authority approval.
11. Prepare GOV-06 indicator identity/compatibility criteria.
12. Prepare GOV-07 estimate-type metadata applicability matrix.
13. Require explicit non-equivalence/no-match outcomes; absence of evidence must not be converted into a match.

**Primary outputs:** exact scoped geography decisions, indicator rules and estimate metadata standard.

### Phase D — Define VDC review, comparison and lifecycle

14. Prepare GOV-08 platform and VDC capability matrices separately.
15. Prepare GOV-09 comparison workflow distinguishing technical screening, independent review and formal use approval.
16. Prepare GOV-10 immutable correction/withdrawal and historical citation rules.
17. Prepare GOV-11 shared-versus-tenant lifecycle contract.
18. Prepare GOV-12 audit and retention schedule, including legal holds and backup implications.

**Primary outputs:** capability, comparison, lifecycle, tenant-boundary and retention decisions.

### Phase E — Translate approved decisions into engineering controls

19. Create a decision-to-requirement traceability record for each approved outcome.
20. Reconcile approved outcomes with the schema contracts, RPC contracts, RLS policies, role capabilities, UI labels, audit events and migration inventory.
21. Update acceptance tests to assert both permitted and prohibited outcomes.
22. Obtain independent security, privacy, statistical and legal review as applicable.
23. Only then prepare a separate implementation/migration proposal for explicit approval. This plan does not authorise it.

## 5. Decision-paper template

Use one paper per GOV ID. Do not combine multiple IDs into one approval motion.

**Decision paper fields**
- GOV ID and exact decision question
- Scope and affected parties
- Current interim control
- Authority to decide and documentary basis
- Options (including defer / no-change)
- Evidence reviewed, source and version/date
- Legal, privacy, security, statistical and operational implications
- Risks, trade-offs and unresolved uncertainties
- Recommended option, if the authorised proposer chooses to make one; clearly marked as a proposal
- Conflicts declared, recusals and quorum
- Decision text and conditions
- Approve / reject / defer / return for revision
- Rationale and dissenting views
- Decision-maker(s), meeting/resolution reference and date
- Effective date, review date and change trigger
- Implementation implications and linked tests
- Independent verification that the record is complete

## 6. Status vocabulary and closure test

Use these statuses consistently:

- **OPEN — NOT PREPARED:** no complete decision paper.
- **PREPARING:** evidence and draft paper being assembled; no submission.
- **READY FOR AUTHORITY REVIEW:** paper complete and authority/scope verified; not yet decided.
- **SUBMITTED:** formally placed before the competent authority; not yet decided.
- **APPROVED — SCOPED:** explicit outcome approved within recorded scope and conditions.
- **REJECTED:** authority rejected the proposal; rationale retained.
- **DEFERRED:** authority requires further evidence or postpones decision.
- **RETURNED FOR REVISION:** paper is incomplete or requires correction.
- **SUPERSEDED:** later valid decision replaces an earlier one; history preserved.

A GOV item is closed only when:
1. authority and scope are evidenced;
2. the decision text is explicit and unambiguous;
3. quorum/conflict/recusal requirements are satisfied;
4. evidence, rationale, conditions and dissent are recorded;
5. effective/review dates and change triggers are stated;
6. implementation consequences are traceable;
7. an independent reviewer confirms record completeness.

An approved decision may still be **not implemented**. Track policy status and technical implementation status separately.

## 7. Initial status and next actions

No GOV item is marked as submitted or approved by this plan. Based on the current register, the safe status is:

| ID | Current status | Next preparation action |
|---|---|---|
| GOV-01 | OPEN — authority not evidenced here | Assemble platform stakeholder/authority map and draft charter; separately document Torro Bah's tenant decision authority |
| GOV-02 | OPEN | Draft responsibility and publication lifecycle matrix after GOV-01 authority is confirmed |
| GOV-03 | OPEN | Draft catalogue-state audience matrix and privacy review questions |
| GOV-04 | OPEN | Build action-by-action rights evidence checklist and obtain qualified review as needed |
| GOV-05 | OPEN — NOT SUBMITTED — NOT APPROVED | Keep candidate sources as candidates; prepare one evidence pack per exact system/edition only after authority and rights gates |
| GOV-06 | OPEN | Draft indicator identity and non-equivalence criteria |
| GOV-07 | OPEN | Draft estimate-type metadata applicability matrix for expert review |
| GOV-08 | OPEN | Prepare separate platform-minimum and Torro Bah tenant capability matrices |
| GOV-09 | OPEN | Draft separation between technical comparison assessment and authorised use |
| GOV-10 | OPEN | Draft immutable release/correction/withdrawal lifecycle and historical citation rules |
| GOV-11 | OPEN | Draft shared-release and tenant-review state-transition table |
| GOV-12 | OPEN | Inventory record classes and legal/contractual retention questions; do not invent durations |

## 8. Stop conditions

Do not submit or implement a decision if:
- the decision-maker's authority or scope is unclear;
- a platform-wide decision is being made by a single VDC without a valid delegated mandate;
- the evidence pack does not identify exact sources, versions and dates;
- rights or legal implications are unresolved for the intended action;
- the proposal conflates statistical, electoral, administrative or planning geography;
- proposer, verifier or approver conflicts are undisclosed;
- tenant-private data would be exposed by a shared-catalogue decision;
- a proposed retention/deletion rule conflicts with legal holds, audit or backup obligations;
- a decision is being treated as automatic approval for SQL, permissions, migration or deployment.

## 9. Relationship to execution readiness and migration

The readiness gate register remains the operational checklist for any future tests. Closing a governance item does not automatically make a test runnable; environment, build identity, fixtures, evidence custody, named operator/reviewer and written execution authorisation are separate gates.

- Acceptance suite: 30 proposed cases, **0 executed**.
- Synthetic fixture plan: 21 recipes, **0 generated fixture files**.
- GOV-01–GOV-12: open; this plan does not approve them.
- 17-table target inventory: unchanged.
- Migration readiness: **NOT READY**.
- No SQL, database, RLS, RPC, grants, permissions, hosted Supabase or production state changed.
- No institution contacted; no source material ingested; no crosswalk approved.
- PR #14 remains open, draft and unmerged.

**Conclusion: GOVERNANCE CLOSURE PLAN PREPARED — FORMAL DECISIONS STILL REQUIRED — NO IMPLEMENTATION OR TEST EXECUTION AUTHORISED.**

## 10. Change history

- 5 December 2026: prepared GOV-01–GOV-12 closure matrix, authority separation, evidence requirements, dependency sequence, decision-paper template, status vocabulary and stop conditions. No decisions submitted or approved.


## 10. Additional closure gate — shared catalogue audit and immutable source provenance (5 December 2026)

A branch-level static inspection of the current external-statistics SQL drafts confirms that the tenant event ledger and study-management event ledger do not provide shared-catalogue curation audit. The shared publisher/release/indicator/unit/geography/population/methodology audit mechanism remains unspecified and unimplemented in the reviewed drafts.

The same inspection confirms that the source metadata RPC updates the tenant source row in place and records before/after values, while the proposed exact publication-release reference and immutable extraction snapshot are not yet present in the reviewed external-statistics SQL. Before GOV-10/GOV-11 and the technical schema can close, the decision package must specify how source metadata revisions, release corrections, withdrawals, historical observation snapshots and VDC re-review notices interact without rewriting historical evidence.

Add the following evidence to the relevant decision packages:
- **GOV-01/GOV-02:** named accountable platform-wide authority and approved shared-catalogue curator/audit responsibility matrix.
- **GOV-10/GOV-11:** immutable source/release versioning, exact observation-level release snapshot, correction/withdrawal events, affected-tenant notification and re-review rules.
- **GOV-12:** separate shared-catalogue and tenant audit record classes, actor provenance, read access, retention, legal hold, backup expiry and disposal policy.
- **Technical architecture gate:** approved choice of shared audit mechanism and enforceable source metadata version/snapshot strategy; do not infer an extra table or reuse tenant events without explicit approval.

These additions do not close any GOV decision. They sharpen the evidence required for closure. All GOV-01–GOV-12 remain OPEN until the relevant authorised decision records and supporting evidence exist. No SQL or migration is authorised by this plan.


## 11. GOV-01 decision package prepared (5 December 2026)

The formal GOV-01 package is now included as section 17 of `docs/research-external-statistics-governance-decision-register.md`. It distinguishes accountable owner/governing authority, operational custodian/platform operator and delegated catalogue steward; presents four governance models for the competent parties to assess without selecting one; specifies minimum charter terms and authority evidence; and includes a decision-record template and draft resolution wording.

The package is **PREPARED FOR REVIEW — NOT SUBMITTED — NOT APPROVED**. No governing entity or individual is appointed. The package does not close GOV-01 or authorise GOV-02 roles, shared-catalogue writes, permissions, SQL or migration. The closure criteria in this plan remain controlling.


## 12. GOV-01 circulation and evidence controls

The circulation and decision-evidence checklist is maintained at `docs/research-external-statistics-gov01-circulation-and-decision-evidence-checklist.md`. It operationalises the evidence requirements for GOV-01 without assigning an authority or recipients. It requires verified mandate, fair and version-controlled circulation, consultation/dissent records, quorum and signatory evidence, a formal outcome record and independent verification.

The checklist is a process aid only. No circulation or decision is claimed. GOV-01 remains open until the closure criteria in this plan are met; GOV-02 and implementation remain blocked by their dependencies.
