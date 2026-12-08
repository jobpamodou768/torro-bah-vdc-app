# External Statistics — Governance Decision Register

**Status:** Draft for governance discussion; no decisions approved by this document  
**Scope:** Shared external-statistics catalogue and VDC-owned source reviews, observations, comparisons and audit history  
**Related design records:**
- `docs/research-hybrid-catalogue-rls-security-review.md`
- `docs/research-external-statistics-field-mapping.md`
- `docs/research-external-statistics-additive-migration-blueprint.md`

## 1. Purpose and decision discipline

This register converts the unresolved governance questions in the related design records into explicit decision items. It is intended to prevent engineering assumptions from becoming VDC policy or platform governance.

No option below is selected or approved. The interim controls are conservative engineering holds, not policy decisions. Each item must be recorded as **proposed**, **approved**, **rejected**, or **deferred**, with the approving authority, date, rationale and any conditions before implementation.

A decision affecting all VDCs must not be approved solely by one VDC. A decision affecting Torro Bah's own data or operational responsibilities must be confirmed by the authorised Torro Bah VDC governance process. Legal, licensing and data-protection questions may require qualified advice.

## 2. Decision register

| ID | Decision required | Options to consider (not recommendations or approvals) | Why it matters | Safe interim control |
|---|---|---|---|---|
| GOV-01 | Who owns and is accountable for the shared catalogue? | Platform operator; independent research-governance group; multi-party editorial body; another formally constituted authority | Establishes accountability for definitions, corrections, access and disputes | No shared-catalogue write authority or curator role |
| GOV-02 | Who may propose, verify and approve publishers, releases and indicator definitions? | Separate proposer/verifier/approver; delegated editorial team; external authoritative publisher feed with human review | Prevents unverified or self-approved catalogue content | No catalogue publication workflow or global write RPC |
| GOV-03 | Who may read catalogue records, and at what publication states? | Authenticated VDC users only; public access to approved records; tiered access by state | Determines exposure of metadata and whether public endpoints are needed | Authenticated-only access; no anonymous access |
| GOV-04 | What evidence is required for copyright, licence and attribution? | Publisher licence URL and terms snapshot; explicit permission; public-domain/official open-data basis; case-by-case review | Metadata and extracted values may have different reuse conditions | Do not enable redistribution/export of catalogue content until rights are reviewed |
| GOV-05 | Which geography systems and versions are authoritative? | Official national statistical/geographic sources; defined international systems; explicitly governed crosswalks; source-native geography only | Same-looking codes can refer to different places across systems or versions | Do not equate codes across authorities; retain source label and authority as provenance |
| GOV-06 | Who approves canonical indicator identities, definitions and version compatibility? | Research-governance group; domain experts; source-owner mapping with independent review | Indicator names alone do not establish equivalent concepts or definitions | No automatic indicator mapping or harmonisation |
| GOV-07 | What statistical metadata is mandatory by estimate type? | Applicability matrix for standard error, confidence interval, margin of error, weighting, sample design, suppression and precision; source-specific requirements | Prevents false precision and invalid comparison of unlike estimates | Preserve unknowns as unknown; never invent uncertainty values |
| GOV-08 | Which VDC capabilities permit access to private notes, drafts, comparisons and audit history? | Separate capabilities for each data class; narrowly grouped capabilities; role templates subject to VDC approval | Prevents broad role access and disclosure of internal review material | No new role assignments; deny access unless existing explicit permission is validated |
| GOV-09 | Who may persist a comparison decision and who may approve its use? | Reviewer may save a technical assessment; independent approver required; comparison remains advisory and cannot be formally approved | A technical eligibility result is not necessarily an authorised research conclusion | Treat comparison output as screening only; do not present it as approved analysis |
| GOV-10 | How are source corrections, withdrawal and historical citations handled? | Versioned replacement; withdrawal state; correction event with preserved prior version; source-owner notice and VDC review | Preserves provenance and prevents silent changes to previously reviewed evidence | Never overwrite historical provenance; no destructive correction or deletion |
| GOV-11 | How are VDC source reviews and observation decisions kept separate from shared publication status? | Independent state machines; tenant review references a specific immutable release; explicit notification when release changes | A publisher correction must not silently approve, invalidate or rewrite a VDC decision | Keep VDC curation status separate; no automatic propagation of approval |
| GOV-12 | What is the approval and retention policy for comparison records and audit events? | VDC-defined retention; platform minimum audit retention; legally required retention; documented hold and disposal process | Affects privacy, accountability, backups and historical reproducibility | Keep current audit events append-only; do not invent retention periods or purge rules |

## 3. Required decision record format

For every item resolved, record:

- Decision ID and exact question.
- Approved outcome and rejected alternatives.
- Approving body/person and evidence of authority.
- Date, meeting/resolution reference and effective date.
- Scope: platform-wide, country-specific, VDC-specific or dataset-specific.
- Conditions, review date and change-control process.
- Required schema, permission, RPC, UI, documentation and test consequences.

An informal discussion or an engineering preference is not approval. Where authority is unclear, the item remains deferred.

## 4. Dependencies and implementation gates

The following order is required; it is not permission to start a live migration:

1. Confirm the governance authority and decision process (GOV-01).
2. Resolve catalogue submission, verification and publication responsibilities (GOV-02).
3. Resolve access and rights conditions (GOV-03 and GOV-04).
4. Approve geography and indicator authorities/versioning (GOV-05 and GOV-06).
5. Approve estimate-type metadata requirements (GOV-07).
6. Define VDC permission boundaries and comparison approval responsibilities (GOV-08 and GOV-09).
7. Define correction, withdrawal, provenance and retention handling (GOV-10 through GOV-12).
8. Translate approved decisions into a versioned schema/RPC specification.
9. Add disposable local Supabase tests for every approved rule, including negative and cross-tenant cases.
10. Obtain independent security/design review and explicit deployment approval before any hosted change.

A decision in one area does not imply approval in another. For example, approving authenticated catalogue reads does not authorise catalogue writes, and approving a comparison workflow does not establish that two observations are statistically equivalent.

## 5. Non-negotiable technical safeguards pending approval

- Shared catalogue writes remain disabled.
- VDC permissions do not grant global catalogue authority.
- No anonymous catalogue access is enabled.
- No cross-publisher unit conversion, geography roll-up/down, period alignment or denominator substitution is inferred.
- No missing statistical uncertainty, source attribution or provenance is fabricated.
- VDC-owned records remain tenant-scoped; cross-VDC reads and writes remain denied.
- State changes remain permission-checked, actor-derived from authentication, revision-checked and recorded in append-only events.
- Comparisons remain conservative eligibility screening, not proof of equivalence or an approved research finding.
- No hosted database, production role, permission, policy, migration or deployment is changed by this register.

## 6. Current verification boundary

The repository's automated checks currently exercise the existing external-statistics register, lifecycle and comparison drafts, including disposable PostgreSQL runtime checks and local Supabase Auth/PostgREST tenant-isolation tests. They do not prove that the proposed future shared-catalogue schema, governance workflow, every proposed v2 RPC, legal/licensing compliance or statistical harmonisation is implemented.

Before any future migration, tests must be extended to cover the final approved decisions and the proposed schema. A successful CI run is evidence about the tested code and fixtures only; it is not a governance resolution or production security certification.

## 7. Change log

- Initial draft: consolidates the outstanding external-statistics governance decisions into traceable decision IDs and implementation gates.
- No governance choices have been made or approved.


## 7. GOV-05 geography authority and edition decision package

A dedicated, unapproved decision package has been prepared:
- `docs/research-external-statistics-geography-system-identity-edition-decision-proposal.md` compares three system-family/edition data models and recommends Option B for engineering consideration only.
- `docs/research-external-statistics-geography-authority-and-edition-governance-decision-record.md` is the formal decision-record template and evidence checklist.

The package deliberately separates:
1. who has authority to approve shared catalogue policy (GOV-01/GOV-02);
2. which geography authorities, systems, editions, countries/territories and intended uses are accepted (GOV-05);
3. how a stable system family and its editions are represented in the schema;
4. whether any crosswalk or geographic transformation is separately authorised (none is authorised by this package).

Before a GOV-05 decision, the record requires evidence of the issuing authority's mandate, exact scheme and edition, scope and intended use, publication/effective dates, code/hierarchy rules, correction/withdrawal notices, licensing/attribution, independent verification, decision-maker mandate, quorum and conflict-of-interest handling.

**Current status: OPEN — NOT SUBMITTED — NOT APPROVED.** No Gambian authority or geography edition is selected in this work. Option B remains an engineering recommendation only. No authority, edition, crosswalk, country scope, schema change or migration is approved. Migration readiness remains NOT READY.


## 8. GOV-05 Gambian geography source evidence catalogue

A documentation-only public-source evidence catalogue has been prepared at:
`docs/research-external-statistics-gambia-geography-source-evidence-catalogue.md`.

It records candidate evidence for:
- Gambia Bureau of Statistics (GBoS): official statistics, census outputs and statistical geography;
- Independent Electoral Commission (IEC): electoral boundaries and legally assigned local-government boundary functions;
- Department of Lands and Survey / Ministry of Lands and Regional Government: national geospatial, survey and cartographic evidence;
- Ministry local-government and physical-planning departments: institutional and planning responsibilities;
- UN SALB: international discovery listing, which currently shows no Gambia geospatial datasets;
- geoBoundaries/other aggregators: secondary comparison sources only.

The catalogue separates institutional mandate, geography domain, exact edition, Gazette/publication evidence, geometry availability and licensing. It does not approve any source or dataset. In particular, GBoS census reporting geography is not assumed to be identical to IEC legal boundaries; a settlement directory is not treated as a village polygon; and third-party boundaries are not treated as legally authoritative.

**Current status: CANDIDATES IDENTIFIED — FORMAL VERIFICATION REQUIRED — NO AUTHORITY OR EDITION APPROVED.** GOV-05 remains OPEN; GOV-01/GOV-02 and licensing decision GOV-04 remain relevant prerequisites. The 17-table inventory is unchanged and migration readiness remains NOT READY.


## 9. GOV-05 institutional information-request letter drafts

Draft, unsent information-request letters have been prepared for:
- Gambia Bureau of Statistics (GBoS);
- Independent Electoral Commission (IEC);
- Department of Lands and Survey, through the Ministry of Lands, Regional Government and Religious Affairs.

Document: `docs/research-external-statistics-gambia-geography-institutional-information-request-letters.md`.

The drafts request legal mandate, exact geography classes, Gazette instruments, named editions, official codes/hierarchies, GIS metadata, publication/effective dates, correction history, access and reuse terms. They include a pre-send contact verification checklist and response-evidence register. The GBoS contact route is explicitly flagged for confirmation because public listings display differing email addresses.

**No letter has been sent and no institution has been contacted.** The drafts do not request endorsement or imply approval. GOV-05 remains OPEN — NOT SUBMITTED — NOT APPROVED; migration readiness remains NOT READY.


## 10. GOV-05 geography source response evaluation procedure

A draft evaluation and approval procedure has been prepared:
`docs/research-external-statistics-geography-source-response-evaluation-and-approval-procedure.md`.

It establishes proposed evidence-intake controls, source authenticity and legal-mandate checks, geography semantics, exact-edition and temporal validation, technical fitness, licence/reuse review, security and tenant-boundary review, independent reviewer roles, formal decision outcomes, edition-change handling and 30 future adversarial acceptance tests.

The procedure is **not adopted** and does not create an approval authority or permission. It requires governance decisions GOV-01/GOV-02/GOV-04/GOV-05 before it can be operational. No institution reply has been received or evaluated; no source or edition is approved.

## 11. GOV-05 evidence archive and review register design

A draft archive and register design has been added:
`docs/research-external-statistics-geography-evidence-archive-and-review-register.md`.

It defines separate institution, system-family, edition-review, evidence-artifact, decision and change-event records; handling classifications; controlled original storage; checksum/provenance metadata; review workflow; access controls; and quality checks. It explicitly prohibits putting restricted or licence-incompatible source files in public GitHub.

This is a documentation design only. No archive service or register identifiers have been provisioned, no source material is recorded as received, and no approvals are created. GOV-01/GOV-02/GOV-04/GOV-05 remain dependencies.


## 12. GOV-05 geography evidence archive adversarial design review

A documentation-only adversarial review is recorded at:
`docs/research-external-statistics-geography-evidence-archive-adversarial-review.md`.

The review defines 25 proposed scenarios covering conflicting legal notices, code reuse and boundary changes, duplicate/corrupt evidence, licence withdrawal, public-access versus reuse rights, mandate and geometry mismatches, authenticity, hostile GIS files, accidental public exposure, approval governance, tenant isolation, unapproved crosswalks, historical reproducibility, backup/restore and approval bypass. All scenarios are **NOT EXECUTED**; no runtime test is claimed to pass.

The review identifies critical and high design gaps and recommends against operationalising the archive until controls, accountable owners, governance decisions and acceptance evidence are established. This is not a source approval, policy adoption or implementation authorisation. No archive has been provisioned and no evidence ingested. GOV-01/GOV-02/GOV-04/GOV-05 remain dependencies.


## 13. GOV-05 critical-control remediation specification

The critical/high archive findings have been translated into a proposed control specification:
`docs/research-external-statistics-geography-evidence-archive-critical-control-remediation-specification.md`.

It specifies quarantine lifecycle and triggers, action-specific rights and licence-change response, secure GIS intake, restricted-data incident handling, approval/quorum and recusal rules, tenant/shared-catalogue isolation invariants, approved geography-join binding, historical reproducibility, and backup/restore acceptance criteria. The specification does not adopt policy or create authority. All acceptance tests remain NOT EXECUTED. GOV-01/GOV-02/GOV-04/GOV-05 and the required governance approvals remain unresolved.


## 14. GOV-05 control-to-test traceability matrix

A design-level traceability matrix has been added at `docs/research-external-statistics-geography-evidence-archive-control-to-test-traceability-matrix.md`. It maps all 25 adversarial scenarios to proposed controls, acceptance tests, governance dependencies and accountable functions still to be designated. It identifies 10 scenarios without a dedicated test and partial mappings that require stronger fixtures. No owner or authority is assigned by the matrix. All tests remain NOT EXECUTED; this is not policy adoption or implementation approval.


## 15. Expanded acceptance test specification

The former ten dedicated-test gaps and partial mappings have been expanded in `docs/research-external-statistics-geography-evidence-archive-expanded-acceptance-test-specification.md`. The specification contains 25 dedicated scenario cases plus five cross-cutting cases (30 total), with synthetic fixture requirements, preconditions, steps, expected safe outcomes, negative assertions, evidence requirements, owner functions to be designated and governance dependencies.

Coverage is now specified for all 25 GEO-ADV scenarios. This is design-level coverage only: **30/30 cases remain NOT EXECUTED**. Environment, build/schema/config identifiers, named owners and controlled evidence location remain TBD. No policies are adopted and no authority is assigned. The 17-table target remains unchanged; migration remains NOT READY.


## 16. Synthetic fixture and execution evidence plan

The follow-on plan is documented in `docs/research-external-statistics-geography-evidence-archive-synthetic-fixture-and-execution-evidence-plan.md`. It defines a fictional test-only namespace, 21 synthetic fixture recipes, a mapping to all 30 acceptance cases, execution prerequisites/waves, evidence-record requirements, defect/retest controls and suite reporting criteria. Fixture recipes are not generated files. **No tests have been executed.** Environment, build/schema/config, named owners and evidence repository remain unapproved/TBD. No authority or implementation approval is created.

## 15. Test execution readiness and governance gate register

A consolidated readiness register is now available at `docs/research-external-statistics-geography-evidence-archive-test-execution-readiness-and-governance-gate-register.md`. It retains GOV-01–GOV-12 as unresolved, adds explicit environment, software identity, fixture, evidence, accountability, recovery and execution-authorisation gates, and maps all 30 acceptance cases to their declared dependencies. All 30 remain NOT EXECUTED; zero cases are runtime-ready or authorised. No policy or authority is adopted by this addition. The 17-table target is unchanged and migration remains NOT READY.

## 16. GOV-01–GOV-12 decision closure plan

A separate closure plan is available at `docs/research-external-statistics-governance-decision-closure-plan.md`. It defines platform-wide versus VDC-specific authority boundaries, a per-decision evidence and authority matrix, closure sequence, decision-paper template, status vocabulary and stop conditions. It does not select or approve any option. GOV-01–GOV-12 remain open; the plan does not authorise implementation.


## 17. GOV-01 formal decision package — shared catalogue accountability charter

**Decision ID:** GOV-01  
**Package status:** PREPARED FOR REVIEW — NOT SUBMITTED — NOT APPROVED  
**Decision scope:** Platform-wide shared research catalogue used by participating VDCs and other authorised platform participants.  
**Related decisions:** GOV-02 (stewardship and publication workflow), GOV-03 (read access), GOV-04 (rights and reuse), GOV-06 (indicator governance), GOV-10/GOV-11 (correction, withdrawal and tenant separation), GOV-12 (audit and retention).  
**Interim control:** No shared-catalogue write authority, curator role, publication RPC or shared-catalogue approval grant.

### 17.1 Decision sought

Identify the legally, constitutionally, contractually or otherwise formally authorised entity that is accountable for the shared catalogue's purpose, policy, integrity, stewardship oversight, disputes, continuity and controlled delegation.

The decision must distinguish three functions; they may be held by different entities:

1. **Accountable owner / governing authority:** the entity with a documented mandate to set policy, appoint or delegate stewards, approve the catalogue charter, hear escalations and remain answerable for the shared catalogue.
2. **Operational custodian / platform operator:** the entity or service responsible for hosting, security, backups, technical operations and carrying out authorised instructions. Technical possession of the database does not by itself confer editorial or policy authority.
3. **Catalogue steward / editorial function:** persons or a team authorised under a written delegation to receive proposals, verify evidence, prepare recommendations and execute approved publication/correction workflows. Stewardship does not itself confer the right to change policy or self-approve submissions.

The GOV-01 decision identifies the accountable authority and its mandate. Detailed appointment and separation of proposer, verifier, approver and publisher roles remain GOV-02 and must not be presumed closed by GOV-01.

### 17.2 Governance models for the authorised parties to consider

No option is selected or endorsed in this package. The deciding parties may adopt one model, combine compatible features, or submit another evidence-backed model.

| Model | Structure | Advantages to assess | Risks / safeguards to assess |
|---|---|---|---|
| A. Platform-accountable model | A formally identified platform-owning entity is accountable under a published charter; an independent advisory/review body provides oversight | Clear legal/contractual point of accountability; operational continuity may be simpler | Avoid unilateral editorial control; define independent review, stakeholder representation, appeals and conflicts |
| B. Independent multi-stakeholder authority | A formally constituted independent research/data governance body is accountable; the platform operator acts only as technical custodian | Separates platform commercial interests from catalogue policy; supports neutral multi-party oversight | Requires valid establishment, funding, appointments, quorum, continuity and enforceable delegation |
| C. Participating-member consortium | Participating VDCs and other defined stakeholders establish a committee or consortium under a written agreement; a named legal host/custodian handles contracting and technical operations | Gives participating data communities a defined voice and shared accountability | Requires clear membership, representation, voting rights, disputes, liability, withdrawal and a legal/contractual host |
| D. Transitional no-publication model | No body is appointed yet; catalogue records remain proposed/restricted and no global write or publication authority is enabled | Safest where mandate and participation are not yet established | Does not provide a route to production publication; must include a review date and conditions for re-opening |

The decision paper must explain why the selected model is lawful and workable for the actual participating entities. A software developer, repository administrator, database owner or individual VDC officer is not automatically the shared catalogue's governing authority.

### 17.3 Minimum charter terms required before approval

The proposed accountable authority must review and expressly decide each item below. Blank or unknown items remain open; they must not be silently filled by engineering.

1. **Constitution and mandate:** legal/contractual basis, purpose, geographic and subject scope, participating classes, authority limits and relationship to source publishers and competent public authorities.
2. **Membership and representation:** who is eligible to participate; representation for VDCs, research/statistical expertise, source owners, platform operator and other affected stakeholders; appointment, term, removal, replacement and vacancies.
3. **Decision procedure:** quorum, voting thresholds, consensus or dissent recording, written/remote decisions, emergency decisions, conflicts of interest, recusal and minutes.
4. **Accountability and independence:** public or member-facing charter, declarations of interest, oversight, periodic reporting, independent review and complaints process.
5. **Delegation boundary:** which policy decisions are reserved to the governing authority and which operational tasks may be delegated to a custodian or steward; no sub-delegation without written authority.
6. **Disputes and appeals:** source-owner challenges, contested definitions, VDC objections, correction/withdrawal appeals, escalation route, response times to be determined by the authority and interim treatment while a dispute is pending.
7. **Data and rights boundary:** the authority governs catalogue records only within rights it can demonstrate; it does not acquire ownership of source publications, raw datasets, personal data or VDC-owned records merely by cataloguing metadata.
8. **Funding and continuity:** funding responsibility, conflicts arising from sponsorship, service continuity, custodian replacement, insolvency/termination, handover and preservation of historical audit evidence.
9. **Transparency and review:** publication of decisions where lawful, versioned policy changes, periodic charter review, amendment procedure and effective date.
10. **Liability and advice:** responsibility allocation, insurance/indemnity where relevant, and legal/data-protection/statistical advice required before adopting the charter.

### 17.4 Evidence required to establish decision authority

Before a substantive GOV-01 vote or signature is treated as valid, retain:

- the proposed governing entity's exact legal or organisational name and jurisdiction;
- constituting instrument, registration/constitutional/contractual authority or other evidence establishing its mandate;
- evidence that the instrument covers the proposed shared-catalogue function and participating parties;
- current appointment/delegation evidence for the persons signing or voting;
- approved membership/representation list and conflict declarations;
- meeting notice, agenda, versioned decision paper, attendance, quorum calculation, vote/consensus record and minutes;
- signed resolution or approved charter, effective date, conditions, dissent and review date;
- confirmation of the platform operator's acceptance of its distinct custodian obligations, if it is not itself the accountable authority.

If the proposed authority does not yet exist, its establishment instrument and founding approvals must be completed first. A project proposal, draft constitution, GitHub PR, software ownership claim, informal discussion or single VDC resolution is not sufficient evidence of platform-wide mandate.

### 17.5 Decision record template

Complete this record only after the competent parties have considered the package.

| Field | Required entry |
|---|---|
| Decision ID | GOV-01 |
| Status | Proposed / Approved / Rejected / Deferred |
| Selected model | A / B / C / D / Other (explain) |
| Accountable entity | Exact legal/organisational name; do not use an individual name alone |
| Governing instrument | Exact title, version/date and retained evidence reference |
| Scope and mandate | Catalogue domains, participants, jurisdiction and explicit exclusions |
| Governing membership | Approved representation, appointment basis and terms |
| Quorum and decision rule | Exact adopted rule and authority for it |
| Custodian | Exact entity and written operational delegation |
| Stewardship boundary | Reserved decisions versus delegated tasks; detailed role design remains GOV-02 |
| Conflicts and appeals | Adopted process and responsible body |
| Funding and continuity | Approved arrangements and exit/transfer process |
| Approval evidence | Meeting/minutes/resolution references and signatories' authority |
| Conditions | Conditions precedent, limitations and unresolved items |
| Effective/review dates | Exact dates adopted by the authority |
| Independent verification | Reviewer, date, scope and findings |

### 17.6 Draft resolution wording (for review, not adoption)

> **Proposed resolution — GOV-01 Shared Catalogue Accountability**
>
> Having reviewed the GOV-01 decision paper and the supporting evidence of mandate, the [exact name of authorised body] resolves that [exact name of accountable entity] is accountable for the shared research catalogue within the scope and limitations set out in the attached charter, version [identifier/date].
>
> The [exact name of platform operator/custodian] is responsible only for the technical and operational duties expressly delegated in the charter and does not obtain editorial or policy authority solely through hosting or database access.
>
> Any catalogue stewardship or publication authority shall be appointed and bounded through the separate GOV-02 decision and written delegation. No person may approve their own proposal where independent review is required.
>
> This resolution does not approve any particular publisher, publication release, indicator, geography authority, dataset licence, VDC observation, comparison, database migration or deployment. Those matters remain subject to their separate governance and technical approvals.
>
> This resolution takes effect on [date], subject to [conditions], and will be reviewed under [adopted review process].

This wording is a drafting aid. It must be adapted by the competent authority and qualified advisers where required; it is not a claim that such an authority has already been constituted.

### 17.7 Dependencies and consequences

- GOV-02 cannot appoint a global curator or approve publication workflow until the accountable authority and its delegation power are evidenced.
- GOV-03 cannot enable public or anonymous catalogue reads without the authority's approved access classification and separate privacy/security review.
- GOV-04 cannot treat a catalogue owner as the owner of third-party source rights; rights must be evidenced separately for each relevant action and release.
- GOV-05 and GOV-06 require the authority to define the policy process, but source-specific geography and indicator decisions still require competent domain/source evidence and independent review.
- GOV-10/GOV-11 require the authority to govern release corrections and withdrawals while preserving each VDC's independent review and approval.
- GOV-12 requires a separate approved audit/retention policy and technical architecture; this GOV-01 package does not select an audit implementation or retention period.
- No GOV-01 outcome alone authorises a new role, permission, RLS policy, RPC, table, migration, data ingestion, deployment or PR merge.

### 17.8 Safe interim position and closure test

Until a valid decision record and charter are approved and independently checked:
- keep shared-catalogue writes and global curator permissions disabled;
- do not publish proposed catalogue records as authoritative;
- do not treat the platform operator or Torro Bah VDC as the shared catalogue owner without mandate evidence;
- preserve tenant-scoped VDC source and observation workflows separately;
- retain the current conservative authenticated-read proposal only as a design hold, not as a grant or approved policy;
- leave GOV-01 status **OPEN — NOT SUBMITTED — NOT APPROVED**.

**GOV-01 closure requires:** (a) verified mandate; (b) an adopted charter covering all mandatory terms or explicitly recording justified exclusions; (c) valid appointment/representation, quorum and signed decision evidence; (d) explicit custodian/steward boundary; and (e) independent verification that the decision is platform-wide and not merely a single-tenant resolution.

**Package conclusion:** GOV-01 decision material is prepared for circulation to the competent parties. No governing authority is named or appointed by this document; no vote, signature, policy adoption or implementation approval is claimed. Migration readiness remains **NOT READY**.


## 18. GOV-01 circulation and decision-evidence checklist

A companion process checklist is available at `docs/research-external-statistics-gov01-circulation-and-decision-evidence-checklist.md`. It defines circulation readiness, stakeholder classes to consider, consultation logging, meeting/quorum/signatory evidence, decision outcome recording, stop conditions and the handover to GOV-02 after a valid GOV-01 decision.

It does not identify recipients or a governing authority, and it does not claim that the package has been circulated. **GOV-01 remains OPEN — NOT SUBMITTED — NOT APPROVED.** No global curator authority or implementation permission is created.
