# Torro Bah VDC Management System
## Master Development, User Understanding and Commercial Strategy Guide

**Document version:** 1.0  
**Prepared:** 5 December 2026  
**Product:** Torro Bah VDC Management System (short name: Torro Bah VDC)  
**Repository:** `jobpamodou768/torro-bah-vdc-app`  
**Status:** Living blueprint — requirements and recommendations are not automatically proof of implementation or formal VDC approval.

---

## 1. Why this guide exists

This guide is the plain-language reference for the owner, VDC leaders, future administrators, developers, pilot communities and institutional partners. It explains:

- What the platform is intended to do and why each module matters.
- How the modules connect to one another.
- What the VDC and its officers will do when using it.
- What the product owner must decide, approve or supply.
- What developers must build, test and document.
- What is implemented, what is only planned, and what is not yet safe for real operations.
- How the platform may become a sustainable software business in The Gambia and later other countries.

**Status discipline:** a feature described in this guide is a requirement unless the current application, database and test evidence prove it is implemented. A design, SQL draft, prototype screen, successful build or passing test does not by itself mean a feature is production-ready.

## 2. Product vision and purpose

The platform is intended to be a mobile-friendly, secure, multi-community management system for Village Development Committees and similar community organisations.

Its central purpose is to help communities preserve institutional memory, manage membership and responsibilities, keep accountable financial and administrative records, plan and monitor development projects, coordinate stakeholders, and report progress using reliable information.

It is not intended to replace:
- The Local Government Act, regulations, Area Council by-laws or lawful government procedures.
- A VDC constitution, community resolutions, bank mandates or donor agreements.
- Professional accounting, engineering, legal, procurement or safeguarding advice.
- Community consultation or the authority of residents and competent institutions.

The software records and supports authorised decisions. It must not invent authority or make a decision legally valid merely because a button was clicked.

## 3. Who uses the system

### 3.1 Community users
VDC members, elected or selected officers, committee members and other authorised community representatives use the relevant parts of their own VDC workspace.

### 3.2 VDC leadership and officers
The Chairperson, Secretary General/Secretary, Treasurer, Auditor, Project Officer, Procurement Officer, Mobilisation Officer, Welfare Officer, PRO and other approved roles receive permissions appropriate to their duties.

### 3.3 Institutional users
Where a contract and lawful authority permit, Area Councils, government departments, NGOs, donors, development partners and other institutions may receive selected reports or access to defined information. Sponsorship does not grant unrestricted access to a VDC's private records.

### 3.4 Platform owner and technical administrators
The software business manages the product, hosting, updates, support and platform operations. Technical administration must be separated from authority to approve a VDC's finances or community decisions. Technical support access should be limited, logged and governed.

## 4. Core design principles

1. **VDC data ownership and control:** each VDC controls its own records, users and lawful sharing decisions.
2. **Tenant isolation:** one VDC must never access another VDC's private data.
3. **Least privilege:** users receive only the permissions required for their assigned duties.
4. **Separation of duties:** no one person should create, approve and independently audit the same transaction.
5. **Traceability:** important actions need references, timestamps, responsible users and an audit trail.
6. **No invented records:** the app must not fabricate decisions, signatures, dates, receipts, quotations, prices or statistics.
7. **Accessible design:** phone-first, simple language, low data use, clear errors and training support.
8. **Resilience:** safe synchronisation and recovery must be designed; offline features must never silently bypass approvals or security.
9. **Privacy by default:** personal, welfare, financial and research information is restricted unless an approved purpose requires access.
10. **Evidence-based release:** features are not declared complete until their requirements, tests and release gates are met.
11. **Configurable governance:** role names, groups, currencies and workflows can be adapted without weakening mandatory security controls.
12. **Human accountability:** AI may assist with drafting and analysis, but authorised people review and approve all official outputs.

## 5. Product structure at a glance

The planned product consists of these connected areas:

1. Home dashboard and notifications.
2. VDC profile and organisation settings.
3. Membership, officers, appointments and groups.
4. Roles, permissions and account approvals.
5. Meetings, minutes, resolutions and action tracking.
6. Finance, bank accounts, cashbooks, currencies and exchange rates.
7. Payment requests, verification, approval and audit.
8. Budgeting, financial statements and reconciliation.
9. Procurement and supplier records.
10. Projects, proposals, work plans and monitoring.
11. Documents, forms, policies and official correspondence.
12. Assets and income-generating community resources.
13. Stakeholder and donor relations.
14. Community consultations, visitors and complaints/welfare records.
15. Research, statistics and community intelligence.
16. Communications and announcements.
17. Handover and institutional continuity.
18. National and Regional Community Directory.
19. Reports, dashboards and exports.
20. Platform administration, support, backups and security operations.

Some of these areas are future requirements. The implementation status must be checked against the current source code, database migrations and tests before use.

---

# PART A — MODULE-BY-MODULE USER GUIDE

## 6. Dashboard and notifications

**Purpose:** give each authorised user a useful summary of what is happening in their VDC.

Expected dashboard information may include:
- VDC name, logo, region and identity.
- User's account and active VDC role.
- Pending tasks, approvals and verification requests.
- Upcoming meetings and deadlines.
- Current project summaries.
- Recent documents and announcements.
- Finance summaries only where the user's permission allows.
- Alerts for incomplete records, expiring appointments or required reviews.

**User actions:** sign in, review assigned work, open relevant records, acknowledge notifications and follow links to the correct module.

**Controls:** dashboard figures must be derived from authorised records. Users must not see restricted balances, personal details or another VDC's information. A notification is not itself an approval.

## 7. VDC profile and organisation settings

**Purpose:** establish the official identity and configuration of each VDC.

Expected fields:
- Unique VDC code and registered name.
- Country, region, Local Government Area, district, ward and settlement.
- Status and any registration/recognition reference.
- Main currency and permitted additional currencies.
- Logo, document identity and approved templates.
- Contact details and official communication channels.
- Governance configuration and effective dates.

**User actions:** authorised officers maintain the profile and submit changes for approval where required.

**Controls:** preserve a history of important changes. Never assume a VDC's legal status or recognition based only on a user-entered label.

## 8. Membership, officers and appointments

**Purpose:** maintain the authoritative membership and leadership register.

Expected capabilities:
- Member profile and unique member identifier.
- Membership category and status.
- Selection/election/appointment source and date.
- Role, start date, end date and replacement history.
- Supporting resolution or appointment document.
- Member group affiliations.
- Account status kept distinct from membership status.

Known Torro Bah reference entries previously recorded:
- Modou Jobe — TBVDC-2026-0001, Secretary General and System Administrator (as recorded in the project context).
- Ousman Bah — TBVDC-2026-0002, Chairperson.
- Mairam Jallow — TBVDC-2026-0003, Vice Chairperson.
- Chanado Dem — TBVDC-2026-0004, Assistant Secretary.
- Kebba Bah — TBVDC-2026-0005, Treasurer.
- Njammeh Bah — TBVDC-2026-0006, Auditor.

These are project records to verify against approved VDC records before production use. Six approved members have been reported, with 20 formally recognised members expected in the VDC's current working record. Do not infer that the remaining 14 have been entered or approved.

**Important distinction:** being a VDC member, holding an officer role, belonging to a committee/group, having a login account and having an app permission are separate concepts. The app must not confuse them.

## 9. Groups and committees

The system must support the VDC's formal composition and additional groups without making group membership equal to software access.

Initial groups required:
- Executive Committee.
- Organisers Group (formally recognised in the user's VDC record, not merely informal volunteers).
- Water Committee.
- Forestry Committee.
- Women's Groups.
- Development Association.
- Other committees or community groups that can be added later.

A member may belong to more than one group. A group affiliation does not automatically grant finance, approval or administration permissions. Group appointments and changes should have an authorising record and history.

## 10. Accounts, roles and permissions

**Purpose:** determine what each authenticated person may see and do.

Expected functions:
- Email/password sign-in and account recovery.
- Account approval and suspension.
- Link account to the correct person and VDC.
- Assign one or more approved roles.
- Permission checks in both user interface and database/API.
- Review of role changes and access history.
- Removal or expiry of access when an appointment ends.

Roles are configurable. Examples include Chairperson, Secretary General, Treasurer, Auditor, Project Officer, Procurement Officer, Mobilisation Officer, Welfare Officer, PRO and System Administrator.

**Security rule:** hiding a button is not sufficient. The database and server-side functions must independently reject unauthorised actions.

A technical System Administrator must not automatically receive authority to approve payments, alter audit records or bypass VDC governance.

## 11. Meetings, minutes, resolutions and actions

**Purpose:** preserve the decision-making history of the VDC.

Expected capabilities:
- Meeting calendar, agenda and attendance.
- Draft and approved minutes.
- Resolution register with unique references.
- Action register with responsible person and deadline.
- Attachments and supporting papers.
- Status tracking: proposed, discussed, approved, rejected, deferred or completed, as appropriate.
- Links between a resolution and a finance, project, procurement or governance record.

**User workflow:** prepare agenda → hold meeting → record discussion and exact decisions → confirm minutes through the VDC's procedure → record resolution → assign action → follow up → report completion.

The app must distinguish discussion from an adopted decision. It must not mark a resolution approved merely because someone saved a draft.

## 12. Finance and financial records

**Purpose:** provide a reliable, traceable record of community money.

Expected capabilities:
- Multiple VDC bank accounts.
- Cashbooks and cash balances.
- Income and expenditure entries.
- Deposits, withdrawals and transfers.
- Receipts, vouchers and supporting attachments.
- Budgets and budget lines.
- Bank statement records and reconciliation.
- Financial reports and statements.
- Multiple currencies and exchange-rate records.
- Immutable or controlled posted transaction history.

**Currency rules:** each VDC chooses its main reporting currency. GMD is the initial default for the Gambian configuration, not a permanent limitation. Other currencies and exchange rates require effective dates, source and approval controls. Historical reports must not silently change because a rate is edited later.

**Controls:** draft entries can be corrected under controlled rules; approved/posted/reversed records must not be silently edited or deleted. Corrections use documented reversals or adjustments. The app does not itself move money at a bank unless a separately approved banking integration exists.

## 13. Payment request and approval workflow

The agreed separation of duties is:

1. **Treasurer:** prepares and submits the transaction.
2. **Secretary General:** independently verifies the supporting information.
3. **Chairperson:** approves or rejects the verified request.
4. **Auditor:** independently audits the records and evidence.

The Secretary General's permission for this workflow is `verify_payments` only. The Secretary General must not receive `approve_payments` or `reject_payments` for this workflow.

Expected states:
- Draft.
- Pending verification.
- Pending approval.
- Approved or rejected.
- Posted/recorded, where the accounting process requires it.
- Reversed/adjusted, with a reason and linked record where applicable.

A rejection must include a written reason. Self-approval must be prevented. The app must enforce the correct VDC, currency, monetary limits, delegation, supporting evidence and status transitions on the server/database side.

The agreed illustrative Chairperson approval limit previously discussed was GMD 10,000 for a test configuration. It is not an adopted VDC resolution or a live approved spending limit. Any real limit must be formally authorised and recorded by the VDC.

## 14. Procurement and suppliers

**Purpose:** document fair purchasing and contract management.

Expected workflow:
- Record the need and specifications.
- Confirm budget availability.
- Obtain quotations according to applicable rules.
- Record supplier details and conflict-of-interest declarations.
- Compare offers and document selection.
- Obtain required approval before commitment.
- Record purchase order/contract.
- Confirm goods or services received.
- Link invoice, payment and delivery evidence.
- Record contract completion, variations and disputes.

Thresholds and quotation requirements must be configured from current law, Area Council rules, donor conditions and VDC approvals. The software must not invent procurement thresholds.

## 15. Projects, development plans and proposal generator

**Purpose:** move from community needs to approved, monitored and completed development projects.

Expected project record:
- Problem/need and evidence.
- Location and intended beneficiaries.
- Community consultation and priority.
- Scope, outputs and activities.
- Budget, funding source and assumptions.
- Timeline, milestones and responsible officers.
- Risks, safeguards and maintenance arrangements.
- Required land, environmental, technical and government approvals.
- Procurement and contractor records.
- Progress reports, inspections, variations and completion evidence.

**AI proposal assistance:** may help organise information, draft narrative, identify missing fields and prepare budget structures. It must:
- Clearly flag unknown or unverified information.
- Never invent prices, quotations, beneficiaries, approvals or community statistics.
- Label estimates and assumptions.
- Allow human editing and review.
- Require authorised human approval before submission.
- Keep a record of source material and changes.

The borehole/water proposal context recorded for Torro Bah includes an existing borehole, dry-season shortage, pump/borehole breakdowns and high water costs, with approximately 75 households reported. Site status, technical assessment, quantities and prices remain unknown unless independently verified. Those unknowns must stay visibly unknown.

## 16. Documents, forms and correspondence

**Purpose:** store and manage official VDC records.

Expected document categories:
- Constitution and amendments.
- Code of Conduct and disciplinary procedures.
- Minutes and resolutions.
- Financial policies and reports.
- Project proposals and agreements.
- Procurement files.
- Letters and correspondence.
- Forms, templates and registers.
- Handover reports.
- Training and operating manuals.

Capabilities:
- Upload, preview, search, categorise and download.
- Version history and document status.
- Access permissions and sharing logs.
- Standard branded PDFs.
- Controlled templates and authorised signatures.
- Retention and archival rules.

**Signatures and OTP:** handwritten signature images and approval OTPs require careful identity, consent, security and audit controls. An OTP is evidence of an authentication step, not automatically a legally valid digital signature. Signature placement and authority must be reviewed and approved.

The user requested default VDC branding on generated documents, with authorised controls to manage branding and VDC-specific logo/background identity.

## 17. Assets and income-generating resources

**Purpose:** keep track of all property and resources held or managed by the VDC.

Expected fields:
- Asset name, unique ID and category.
- Description, quantity and condition.
- Acquisition source, date and cost/value if known.
- Location and custodian.
- Ownership or management basis.
- Income generated, expenses and maintenance.
- Inspection history.
- Movement, repair, loss, disposal or transfer.
- Supporting documents and photographs.

Record only verified values. Conduct periodic physical checks and reconcile assets at committee handover.

## 18. Stakeholder and donor relations

**Purpose:** maintain an organised record of institutions and people with whom the VDC works.

Potential stakeholder categories:
- Area Council.
- Ward Development Committee.
- Department of Community Development.
- Government departments and extension services.
- NGOs and civil society organisations.
- Donors and development partners.
- Private sector.
- Diaspora groups.
- Other community organisations.

Expected records: organisation, contact/role, engagement history, meeting notes, commitments, proposals submitted, support received, follow-up dates and permission to share contact details.

## 19. Visitors, consultations, complaints and welfare

**Visitors' book:** records official visitors, purpose, date, organisation, host and follow-up, with appropriate privacy controls.

**Community consultations:** records the issue, date, location, groups consulted, participation, views, decisions and follow-up. Consultation records must not falsely imply that every resident consented.

**Complaints and welfare:** sensitive records need restricted access, purpose limitation, safeguarding procedures, retention rules and safe escalation. Not every officer should see every case. Do not collect unnecessary sensitive details.

## 20. Research, statistics and community intelligence

**Purpose:** help communities understand needs and development outcomes through reliable, responsibly collected information.

Potential functions:
- Study planning and approvals.
- Questionnaire and indicator design.
- Consent and participant information.
- Data collection status and quality checks.
- De-identified analysis.
- External statistics with source, date, geography, methodology and limitations.
- Comparisons over time or between areas where methods are comparable.
- Aggregate reporting with disclosure-risk checks.

The research area is not approved for real data collection merely because a prototype or SQL draft exists. The current research UI prototype is non-collecting; draft SQL is not a live production deployment.

**Privacy/security gate:** the device-held encryption work is experimental. The target architecture requires independently reviewed per-record envelope encryption, device enrolment, recovery, revocation, retention, consent withdrawal and offline policies. No real respondent data should be entered until the complete security and governance release gates are met.

### Research encryption status — important

- A Node.js synthetic proof used AES-256-GCM and RSA-OAEP wrapping to explore context-bound encryption. It is not production crypto.
- The Android native proof creates a non-exportable AES-256 key in Android Keystore and uses biometric authentication. It directly uses one key; it does not yet implement the target per-record random DEK envelope design.
- The Android instrumentation test uses a separate temporary test key with user authentication disabled. It tests provider-level primitives, not the biometric-bound native plugin or hardware-backed security.
- Physical-device testing and independent security review remain required.
- PWA protected offline collection remains disabled until its protections are independently validated.
- No production keys, production database deployment or real respondent data are authorised by these proofs.

## 21. Communications and announcements

**Purpose:** coordinate authorised VDC work.

Potential functions:
- Official announcements.
- Direct messages and group discussions.
- Conference or meeting coordination.
- Moderation and reporting.
- Message retention and export rules.
- Eligibility for group creation and moderation.
- Access controls by VDC, role and group.

Communication features must not become an uncontrolled channel for disclosing sensitive financial, welfare or research records. Moderators should be appointed under clear rules. The user has requested moderator eligibility for both direct/group and conference communication workflows, subject to permissions.

## 22. Handover and institutional continuity

**Purpose:** ensure that new officers inherit accurate records and responsibilities.

Expected handover checklist:
- Membership and appointment register.
- Constitution, policies, minutes and resolutions.
- Bank accounts, cashbooks, statements and reconciliations.
- Outstanding liabilities and restricted funds.
- Assets and custody.
- Projects, contracts and procurement.
- Stakeholders and commitments.
- Pending approvals and actions.
- Accounts, devices and access transfers.
- Missing or disputed items.
- Outgoing and incoming acknowledgements.

The handover must record exceptions and unresolved discrepancies. Never require a person to certify an item they have not inspected or that is disputed.

## 23. National and Regional Community Directory

**Decision for product blueprint:** include a distinct National and Regional Community Directory & Development Intelligence module.

It is connected to individual VDC workspaces but must not merge or expose their confidential records.

### Geographic structure
Use a configurable hierarchy such as:

Country → Region/State → Local Government Area/Province → District → Ward → Settlement/Village → Community organisation.

This must be configurable for other countries rather than hard-coded only for The Gambia.

### Distinguish four different statuses
1. Settlement exists in a geographic source.
2. A VDC/community organisation is recognised or registered.
3. The VDC is functioning/active (based on a defined, verified standard).
4. The VDC is actively using this software.

These statuses are not interchangeable.

### Directory fields
- Official or locally used name and unique directory ID.
- Country, region, LGA, district, ward and settlement.
- Geographic source and verification date.
- Recognition/registration status and reference, where verified.
- Operational status and evidence date.
- Contact details and leadership only where authorised.
- VDC software subscription/onboarding status.
- Public development priorities and projects only where approved for publication.
- Data source, source date, confidence and correction history.

### Access model
- Public: only approved basic directory information.
- VDC: full authorised access to its own workspace.
- Institutional: contracted and authorised oversight/aggregate information only.
- Platform administrator: technical directory maintenance, not automatic unrestricted access to confidential community records.

### Data integrity
- Record provenance and last verification date.
- Allow correction requests and dispute status.
- Avoid duplicate settlements and duplicate VDC profiles.
- Do not infer one VDC per settlement.
- Do not label a VDC official or active without reliable evidence.
- Do not publish personal contacts or sensitive membership information by default.

### National baseline caveat
A historical 2013 census directory was discussed as listing 1,891 settlements. A separate historical estimate of approximately 1,500 VDCs was also discussed. Neither figure is a verified current register or a confirmed count of paying customers. Before market sizing or institutional reporting, obtain current official data and verify how settlements map to VDCs.

### Future intelligence
Once data quality, legal authority and privacy safeguards are established, the directory may support aggregate coverage statistics, service gaps, community development priorities, project coverage and partner coordination. It must not expose identifiable or confidential data through dashboards.

## 24. Reports and analytics

Reports should be role-based, source-linked and clear about reporting periods.

Possible reports:
- Membership and officer register.
- Meeting and resolution reports.
- Financial statements, bank reconciliation and audit schedules.
- Budget versus actual expenditure.
- Procurement register.
- Project progress and completion.
- Asset inventory.
- Stakeholder and donor engagement.
- Handover status.
- Community research and development indicators.
- National directory coverage and verification status.

Every statistic should show definition, source, date, geography, denominator, missing-data treatment and limitations. Comparisons should be suppressed where methods or populations are not comparable.

---

# PART B — TECHNICAL AND SECURITY UNDERSTANDING

## 25. How the platform works in simple terms

- **Android/PWA application:** the screens and controls users interact with.
- **Authentication:** checks who is signing in.
- **Authorisation/permissions:** checks what that person is allowed to do.
- **Database:** stores structured records.
- **File storage:** stores documents and attachments under access controls.
- **Server/database functions:** enforce sensitive workflows and rules.
- **Synchronisation:** transfers permitted changes between device and cloud.
- **Audit logs:** record important actions for accountability.
- **Backups and recovery:** allow restoration after failure or accidental loss.
- **CI/testing:** automated checks run when code changes are proposed.

The project uses GitHub for source code and workflow automation, Supabase for backend/database services, and a phone-friendly PWA/Capacitor Android delivery path. The precise production architecture must be verified against current source and configuration before release.

## 26. Multi-VDC architecture

The platform is intended to serve many independent VDCs. Each record must be linked to a VDC identity. Every database query, file access, report, background job and export must enforce the correct tenant boundary.

A VDC must be able to:
- Control its own membership and roles.
- Control its own records and sharing decisions.
- Export its records in a usable format.
- Leave the service under clear data export and deletion/retention terms.

Institutional sponsorship or platform ownership does not remove VDC data rights.

## 27. Offline operation and synchronisation

Offline capability is valuable where connectivity is unreliable, but it introduces risks:
- A device may be lost while holding data.
- An officer's access may be revoked while the device is offline.
- Two people may edit the same record.
- A stale device may submit an old approval.
- Sensitive information may remain on the device.

Offline features must be introduced module by module, with approved data classes, device security, encryption, expiry/lease rules, conflict handling and revocation behaviour. Do not allow offline payment approval or sensitive research collection until explicitly designed, approved and tested. Browser/PWA offline storage must not be treated as secure by default.

## 28. Security, privacy and operations

Required controls include:
- Strong authentication and account recovery.
- Least-privilege access and server-side enforcement.
- Tenant isolation tests.
- Encryption in transit and appropriate encryption at rest.
- Secure key management and recovery.
- Device registration and revocation.
- Audit logging protected from ordinary user alteration.
- Rate limiting and abuse protection.
- Secure file upload and download.
- Backup encryption, access control and restoration drills.
- Incident response and breach notification process.
- Retention, archival, deletion and legal holds.
- Privacy notice, consent and purpose limitation where applicable.
- Independent review for high-risk research and finance functions.

No security claim should exceed the evidence. A passing unit test does not prove the whole system secure.

## 29. Backups and disaster recovery

Before real operations, document:
- What data and files are backed up.
- Backup frequency and retention.
- Encryption and key custody.
- Who can initiate or restore backups.
- Recovery point and recovery time targets.
- Restoration test schedule.
- How backups are handled when a VDC leaves the platform.
- How deletion requests interact with backups and legal retention.

A backup that has never been restored in a test is not a proven recovery plan.

## 30. AI assistance boundaries

AI may help draft proposals, summarise records, prepare reports or identify missing information. It must not:
- Invent facts or evidence.
- make legal or financial approvals.
- impersonate an officer.
- fabricate signatures or resolutions.
- expose confidential records to unauthorised users.
- train on or reuse community data outside the agreed purpose.

AI-generated outputs must be labelled as drafts and reviewed by an authorised human.

---

# PART C — DEVELOPMENT PROCESS AND RELEASE GATES

## 31. How development will be managed

Each module should follow this sequence:

1. **Requirement:** define the user problem and expected result.
2. **Governance approval:** identify who is authorised to approve the rule or policy.
3. **Design:** screens, data model, permissions and workflow.
4. **Implementation:** code and database changes on a controlled branch.
5. **Automated testing:** unit, integration, security and regression tests.
6. **Manual testing:** realistic device and user testing with synthetic data.
7. **Independent review:** required for high-risk security, finance and research areas.
8. **Documentation:** user instructions, admin guide and known limitations.
9. **Release decision:** explicit approval; do not infer approval from a successful build.
10. **Monitoring:** support, incidents, feedback and corrective updates.

### Change control
- Preserve existing working features.
- Inspect current implementation before changing it.
- Avoid duplicate or conflicting migrations.
- Review schema, permissions, triggers and existing data before database changes.
- Use development/test environments and synthetic data.
- Do not deploy to live Supabase or merge a risky branch without explicit authorisation.
- Record the change, reason, tests, risks and rollback plan.
- Do not make unnecessary commits while a relevant CI run is active.

## 32. Release gates

### Gate 1 — Functional completeness
Every required workflow works end to end, including errors, empty states and role-specific views.

### Gate 2 — Security
Authentication, server-side permissions, tenant isolation, file access, audit logs, key management and privacy controls pass review.

### Gate 3 — Financial integrity
No self-approval; correct role separation; monetary limits and currencies enforced; no silent alteration of posted records; reconciliation and audit evidence available.

### Gate 4 — Data resilience
Backups restore successfully; sync conflicts are handled; device loss and account revocation are tested.

### Gate 5 — Usability and accessibility
Tested with actual intended users on common Android devices and variable connectivity; instructions available in understandable language.

### Gate 6 — Governance and legal readiness
Constitutional, Area Council, statutory, privacy, donor and banking requirements are reviewed by competent people. Software configuration does not substitute for approval.

### Gate 7 — Operational readiness
Support, incident response, monitoring, administrator guide, training, service terms, pricing and customer onboarding are ready.

### Gate 8 — Pilot acceptance
A controlled pilot has measurable success criteria, user feedback, issue tracking and explicit acceptance before broader rollout.

## 33. What the product owner (you) will need to do

You do not need to become a programmer. You do need to provide governance decisions, validate real-world workflows and protect the community's interests.

Your responsibilities include:
- Confirm the VDC's approved membership, roles and group structure.
- Supply authentic documents, policies, logo and approved templates.
- Obtain VDC decisions on financial limits, meeting rules, retention and access.
- Identify authorised officers and test users.
- Review screens and explain where a workflow does not match actual practice.
- Approve or reject business and product priorities.
- Arrange pilot participants and training.
- Ensure real data is used only after security and governance approval.
- Keep official records accurate and resolve conflicting source information.
- Give explicit approval for production deployment, external sharing, commercial commitments and release decisions.

Never send passwords, secret keys, bank credentials or sensitive personal records into ordinary chat or test pages.

## 34. What the development team/assistant should do

- Inspect existing code and database state before changes.
- Maintain a clear backlog and avoid repeating completed work.
- Explain technical work in plain language.
- Make changes in controlled branches and show commit/PR references.
- Run tests and report exact outcomes.
- Separate completed, in-progress, blocked and planned items.
- Never claim a test passed if it was cancelled, skipped, inconclusive or not run.
- Never deploy production changes without explicit permission.
- Maintain the guide, progress reports and technical administrator documentation.
- Preserve security and governance controls even when speed is requested.

## 35. Current known project status — snapshot 5 December 2026

This is a carefully scoped snapshot from the project history and latest available workflow result. It is not a complete fresh source-code audit.

### Confirmed or recorded
- The repository exists at `jobpamodou768/torro-bah-vdc-app`.
- The initial v1.0 prototype had phone-friendly PWA screens, officer recording templates, local draft/save/search/view, print/PDF, JSON backup import/export and basic app-shell caching.
- The original README explicitly warned that the v1.0 prototype used browser localStorage and did not provide secure production accounts, cloud sync, encrypted storage, multi-device backups or a full audit trail.
- Supabase work has included VDC registry and membership/account/permission foundations; the exact current production state must be rechecked before any live use.
- Research/statistics SQL and security checks have been tested in disposable infrastructure.
- The SQL workflow associated with the latest recorded research change passed all three jobs: disposable Supabase Auth/RLS integration, PostgreSQL runtime/catalog checks, and static security checks.
- The latest Android debug APK build and artifact upload succeeded.

### Not passed or not established
- The latest Android emulator instrumentation job ended **cancelled** during the instrumentation step. It is not a pass.
- The Android primitive test, even if later passed, only tests provider-level AES-GCM primitives with a temporary test key; it does not validate the biometric-bound native plugin or hardware backing.
- Physical-device biometric testing has not been completed.
- Production per-record envelope encryption, device enrolment, dual-custodian recovery, revocation and offline lease governance are not implemented/approved.
- Full multi-VDC production isolation and all module workflows require current end-to-end verification.
- No production research collection or real respondent data is authorised by the current proof work.
- No live production database deployment or production-key creation is authorised by the research proof work.
- Commercial launch readiness is not established.

### Research security branch and review
A draft PR #16 exists for research device-held encryption architecture and proof work:
https://github.com/jobpamodou768/torro-bah-vdc-app/pull/16

It remains a draft/unmerged change unless a later verified status says otherwise. Do not merge or use its test APK for real VDC data without explicit review and approval.

## 36. Development priorities

Recommended order; priorities may change after fresh repository inspection.

**Priority 0 — Protect the foundation**
- Resolve the cancelled Android CI verification without claiming success.
- Maintain branch and CI discipline.
- Reconcile stale documentation and verify the current default branch/source state.
- Preserve the no-production-deployment boundary until approved.

**Priority 1 — Core VDC operations**
- Membership, officers, appointments and group affiliations.
- Accounts, role assignment and permission enforcement.
- Meetings, minutes, resolutions and action tracking.
- Documents and official forms.

**Priority 2 — Financial integrity**
- Bank accounts, cashbooks, currencies and exchange rates.
- Payment requests and agreed four-stage separation of duties.
- Budgets, reconciliation, statements, immutable audit history.
- Procurement and supplier controls.

**Priority 3 — Development delivery**
- Projects and proposal generator.
- Assets and income-generating resources.
- Stakeholders, donors, visitors and handovers.
- Reporting and branded documents.

**Priority 4 — National platform capabilities**
- National/Regional Community Directory.
- Multi-VDC tenant administration.
- Institutional dashboards with privacy-safe aggregation.
- Country-specific configuration for future markets.

**Priority 5 — High-risk advanced capabilities**
- Research/statistics data collection and encryption.
- Communications and moderation.
- Offline sensitive workflows.
- Advanced AI assistance and integrations.

Each priority still requires requirements, implementation, testing, documentation and release approval.

---

# PART D — COMMERCIAL AND NATIONAL STRATEGY

## 37. Recommended business model: community + institutional

The agreed direction is a dual-revenue model.

### Community revenue
- Monthly or annual VDC subscriptions.
- Setup and onboarding.
- Training and optional support.

### Institutional revenue
- Area Council and government contracts.
- NGO/donor sponsorship of community access.
- Multi-community licences.
- Advanced reporting and approved analytics.
- Customisation, integrations and support agreements.

VDC subscriptions create a recurring customer base. Institutional contracts can fund wider adoption and reduce the burden on communities with limited resources.

## 38. Pricing and financial modelling

Previously discussed sample prices (D500, D1,000 and D2,500+ per month) are illustrative only. They are not validated market prices or approved offers.

Financial projections must include:
- Number of verified eligible organisations.
- Adoption and conversion rates.
- Affordability and willingness to pay.
- Hosting, storage, monitoring and backups.
- Development and security maintenance.
- Training, travel and support.
- Payment processing, taxes and legal costs.
- Staff, sales and customer acquisition.
- Contract delays, non-payment and churn.

Distinguish gross revenue, operating costs, cash flow and net profit. Never present a theoretical total market as guaranteed sales.

## 39. Ownership and data rights

Recommended principles for legal review:
- The software company owns/licenses the platform and its code, subject to contracts and third-party licences.
- Each VDC controls its own community data and authorised access.
- Sponsors receive only the information explicitly permitted by contract and VDC governance.
- No sale of identifiable community data.
- Transparent export, retention, termination and deletion terms.
- Support access is limited, time-bound where possible and logged.
- The platform should remain usable by VDCs without surrendering ownership of their official records.

Obtain appropriate legal, tax, privacy and company-formation advice before commercial launch.

## 40. Market validation and expansion

The Gambia is the first target market. The historical figures discussed include 1,891 settlements in a 2013 census directory and an older estimate of approximately 1,500 VDCs. These are not current verified customer counts.

Before relying on market size:
- Obtain current official settlement and VDC lists.
- Confirm definitions and legal/administrative status with competent authorities.
- Determine which settlements share a VDC or other community organisation.
- Identify active, inactive, unverified and software-subscribed organisations separately.
- Pilot with Torro Bah and a small group of other communities.
- Measure willingness to pay and real operating costs.

Potential later markets include other West African countries, but each requires local governance, language, currency, privacy, legal and administrative adaptation.

---

# PART E — TRAINING, SUPPORT AND PERIODIC REPORTING

## 41. Training plan for VDC users

Training should be role-based and practical.

- All users: sign-in, password safety, navigation, notifications and help.
- Chairperson: approvals, decisions, oversight and handover.
- Secretary: membership, meetings, minutes, resolutions, documents and correspondence.
- Treasurer: accounts, receipts, cashbooks, payment preparation and reporting.
- Auditor: read-only audit access, evidence, reconciliations and exceptions.
- Project Officer: needs, proposals, work plans, progress and completion.
- Procurement Officer: quotations, conflicts, approvals and delivery records.
- Mobilisation/Welfare/PRO: role-specific work with restricted access for sensitive records.
- System Administrator: accounts, permissions, support and safe configuration, without bypassing governance.

Provide simple written guides, screenshots, short demonstrations and a route to report problems.

## 42. Technical Administrator Guide — required deliverable

After core development and before operational handover, prepare a separate administrator guide covering:
- Accounts, roles and permissions.
- VDC setup and member onboarding.
- Supabase/database basics.
- Environment variables and secret handling (never expose actual secrets in the guide).
- GitHub branches, pull requests and releases.
- Hosting and Android/PWA deployment.
- Backups and restoration.
- Security monitoring and audit logs.
- Troubleshooting and incident response.
- Device replacement and account recovery.
- Data export and organisation exit.
- Contact/escalation procedures.

This is a required project deliverable, not an optional extra.

## 43. Periodic PDF progress report

Prepare a dated report at agreed milestones and after material verification stages. Each report should contain:

1. Overall status and reporting period.
2. Current development stage and estimated progress (clearly labelled estimates).
3. Work completed with commit, PR, migration or test references.
4. Work in progress.
5. Failed, cancelled, skipped or inconclusive tests.
6. Modules not started or blocked.
7. Security and governance risks.
8. Decisions needed from the product owner/VDC.
9. Next actions and dependencies.
10. Whether any production deployment or real-data use is authorised.

Use these status labels:
- **Verified complete:** evidence exists and acceptance criteria pass.
- **Implemented, not fully verified:** code exists but required tests/review remain.
- **In progress:** work underway.
- **Planned:** requirement agreed but not implemented.
- **Blocked:** cannot proceed until a dependency or decision is resolved.
- **Not authorised:** explicitly outside current approval.
- **Failed/cancelled/inconclusive:** test result is not a pass.

Do not use a single overall percentage to conceal module-specific gaps. If percentages are shown, state what they measure and that they are estimates.

## 44. Product-owner learning checklist

You should be able to explain, in your own words:
- What each module is for.
- Which officer uses it.
- What information is entered and what evidence is required.
- Who can view, create, verify, approve, reject and audit.
- What happens when a record is wrong.
- How a new officer takes over.
- How the VDC exports its data.
- What happens when internet or a device fails.
- Which records are confidential.
- What the app cannot legally or technically guarantee.
- How to request help and report a security incident.

The purpose of this guide is not to make you a programmer. It is to make you an informed product owner who understands the system, can challenge unsafe design choices and can make sound decisions.

---

## 45. Glossary

- **VDC:** Village Development Committee.
- **WDC:** Ward Development Committee.
- **LGA:** Local Government Area.
- **PWA:** Progressive Web App; a website that can be installed and behave like an app.
- **APK:** Android application package used to install an Android app.
- **Supabase:** Backend platform used for database, authentication and related services.
- **RLS:** Row Level Security; database rules restricting which records a user can access.
- **Tenant isolation:** preventing one organisation from accessing another organisation's private records.
- **CI:** Continuous Integration; automated checks run against code changes.
- **Migration:** a controlled database schema change.
- **Audit trail:** protected history of important actions and changes.
- **Envelope encryption:** encrypting data with a per-record data key, then protecting that key with another key.
- **DEK:** Data Encryption Key.
- **AAD:** Additional Authenticated Data; context bound to an encryption operation so ciphertext cannot be moved to a different record/purpose without detection.
- **Offline lease:** a time-limited permission to use approved data on a device while disconnected.
- **RPO/RTO:** recovery point objective (acceptable data-loss window) and recovery time objective (acceptable restoration time).
- **Pilot:** limited real-world trial with defined safeguards and success measures.

---

## 46. Change log and document authority

**Version 1.0 — 5 December 2026**
- Consolidates previously agreed VDC requirements and development constraints.
- Adds National and Regional Community Directory as a distinct core platform module.
- Records the community + institutional dual-revenue strategy.
- Adds explicit user/developer responsibilities, release gates and periodic reporting requirements.
- Records research encryption and CI limitations to prevent unsupported production claims.

This is a living product blueprint. Update it when decisions change, but retain the history. VDC constitutional or financial rules require formal VDC approval; this guide does not itself adopt or amend them.

**End of guide.**
