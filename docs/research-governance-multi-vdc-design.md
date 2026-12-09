# VDC Nexus — Multi-VDC Research Governance Foundation

Status: engineering design baseline; not a VDC resolution, legal opinion, or fieldwork authorisation.

## 1. Purpose and separation of authority

VDC Nexus is a multi-tenant platform. Each VDC owns and controls its own records and makes decisions under its own constitution, resolutions, delegations, and applicable law. The platform operator maintains the software but does not make governance decisions for a VDC.

The system must distinguish:

- **Administrative decisions**: operational decisions a Secretary General or another officer may make only within authority delegated by that VDC. The system records the officer, scope, delegation/basis, effective date, review date, and audit history.
- **Collective VDC decisions**: decisions requiring an Executive Committee, general meeting, or other collective authority under that VDC's rules. A Secretary General may prepare and record the decision and its evidence, but must not convert an administrative action into a collective resolution.
- **Independent reviews**: privacy, legal, statistical, security, or engineering reviews. A VDC officer's approval cannot substitute for a required independent review.

No default platform rule may assume that every VDC has the same constitution, officer powers, quorum, voting method, or approval path. Each VDC's configured governance profile must define those rules and retain the source/evidence.

## 2. Secretary General authority

The Secretary General may administer the governance register and record administrative decisions where the VDC's authority/delegation permits. The interface must make the authority basis explicit and must not label an administrative record as a VDC resolution.

The Secretary General may:
- maintain governance records and evidence references;
- record delegated administrative decisions within the documented scope;
- submit proposed policies, research projects, and questionnaire versions for the required review;
- record meeting details, resolution wording, votes, conditions, dissent, abstentions, minutes references, and follow-up actions.

The Secretary General may not, merely by holding that office:
- waive a constitutional requirement for collective approval;
- certify a meeting, quorum, vote, or resolution that did not occur;
- bypass independent privacy, legal, statistical, or security review;
- authorise real respondent data collection while required safeguards remain open.

## 3. Multi-tenant data model requirements

Every governance decision, evidence record, independent review, questionnaire version, and approval must be scoped to exactly one `vdc_id`. Composite foreign keys must prevent references across VDCs. Reads and writes must use the existing VDC permission engine and Row Level Security.

A decision record should include:
- VDC and decision identifier;
- decision class: `administrative`, `collective`, or `independent_review`;
- subject and exact decision wording;
- authority basis and scope;
- status and decision date;
- actor and role at the time;
- evidence/minutes/resolution reference;
- effective and review dates;
- conditions, exclusions, dissent, abstentions, and follow-up owner;
- immutable event history.

Independent reviews must be separate records, linked to the exact decision or questionnaire version, with reviewer type, reviewer identity/organisation where appropriate, findings, limitations, evidence, date, and outcome. A review record must not be represented as a VDC vote.

## 4. Questionnaire and fieldwork gates

Questionnaire versions must be immutable once submitted for review. Every approval must bind to an exact version identifier and content digest; editing creates a new draft version and invalidates any approval for the changed content.

Questionnaire approval is limited to the named VDC, study, purpose, population, method, and version. It does not by itself authorise fieldwork.

Fieldwork remains disabled unless all required gates for that VDC and study are satisfied, including:
- the applicable VDC governance decision;
- required independent privacy/legal/statistical/security reviews;
- consent and data-subject-rights requirements;
- approved access, retention, deletion, withdrawal, correction, and anonymisation arrangements;
- device, offline-sync, and security acceptance tests;
- a separate explicit fieldwork authorisation.

No respondent data, production identity tokens, production cryptographic keys, or public statistics are enabled by this foundation. Synthetic tests only.

## 5. Required security and acceptance tests

Before any migration is deployed, tests must demonstrate:
1. VDC A cannot read, create, approve, or review VDC B records.
2. Unauthenticated and anonymous access is denied.
3. A Secretary General can administer records only within the configured administrative authority.
4. A Secretary General cannot create a collective resolution or mark one approved without the required evidence and authority path.
5. A user cannot approve their own submission where separation of duties applies.
6. Independent review is separate from VDC approval and cannot be self-certified by an officer.
7. Questionnaire approvals bind to an immutable version and digest.
8. A new version does not inherit an earlier version's approval.
9. Fieldwork remains disabled when any required gate is open or evidence is missing.
10. Audit events are append-only and preserve actor, VDC, action, time, and decision snapshot.
11. Concurrent decisions cannot silently overwrite one another.
12. The system does not assume a universal quorum, voting method, or officer authority.

## 6. Current implementation boundary

The connected preview already contains a VDC-scoped governance decision register, a Secretary General proposal/submission workflow, Chairperson endorsement/rejection, Auditor read access, and a versioned questionnaire instrument registry with separate approval permissions. This implementation step adds a bounded administrative-decision path for the Secretary General and hardens governance event integrity. It does not yet constitute a complete collective-resolution workflow or a structured independent-review register.

This document is an engineering design baseline only. It does not alter database records, assign new permissions, approve any Torro Bah governance gate, or enable research fieldwork.
