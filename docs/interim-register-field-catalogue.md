# Interim VDC register field catalogue

This catalogue describes the first-pass data-entry fields for the local-only Torro Bah VDC interim app. The executable source of truth is `interim-app/schemas.js`.

## General rules

- Required fields are checked before a record is saved.
- Text values have maximum lengths; enumerated values must match the allowed list.
- Dates use the strict `YYYY-MM-DD` calendar format (invalid dates such as 31 February are rejected). Where both dates are supplied, officer appointment end, resolution due, correspondence follow-up, project target end, cashbook period end and asset-maintenance next-due dates cannot precede their respective starting dates. Optional or historical dates are not filled in automatically.
- Numeric values reject booleans and non-numeric text; count/order fields must be whole numbers, while money fields may contain decimals. Values must be non-negative. Currency is GMD for financial records.
- Blank optional fields are allowed.
- The database adds local IDs, timestamps, draft status and local-only markers.
- These validations improve data quality; they do not authenticate users, enforce role permissions, encrypt data or provide tamper-proof audit logs.

## Register coverage

| Register | Key required fields |
|---|---|
| Members | Full name |
| Officer appointments | Member record ID, position, appointment date |
| Committees | Committee name |
| Meetings | Meeting title, meeting date, venue |
| Agenda items | Meeting record ID, agenda item |
| Attendance | Meeting record ID, person name, attendance status |
| Minutes | Meeting record ID, prepared by, minutes date, minutes text |
| Resolutions | Title, originating meeting ID, resolution text, adoption date |
| Action items | Action, assigned person, status |
| Correspondence | Direction, subject, correspondent, date, confidentiality |
| Documents | Title, category, confidentiality |
| Document versions | Document record ID, version, change date |
| Projects | Project name |
| Project milestones | Project record ID, milestone |
| Activities | Activity title |
| Progress updates | Update date, update text, reporter |
| Financial entries | Entry date, type, description, amount, GMD currency, preparer |
| Payment requests | Request date, payee, purpose, amount, GMD currency, preparer |
| Financial verifications | Financial record ID, verifier, date, result |
| Financial approvals | Financial record ID, decision-maker, date, decision |
| Cashbook periods | Period start/end, opening balance, preparer |
| Assets | Name, category, ownership, acquisition evidence, location, custodian, operating responsibility, condition, status, productive use, income-generating potential, VDC authorisation reference and inspection date |
| Asset movements | Asset record ID, movement date, authoriser |
| Asset maintenance | Asset record ID, maintenance date, work description, performer, cost and next due date |
| Income-generating activities | Activity name and type, linked asset, operator and operating arrangement, contract and VDC resolution references, status, beneficiaries, community benefit purpose, risks, finance record references and non-financial performance notes |
| Visitors | Visitor name, visit date, category, organisation, purpose, VDC receiving officer, matters discussed, outcome and follow-up |
| Stakeholders | Name, stakeholder type, relationship status, contact person, areas of interest, support type, responsible VDC officer and follow-up |
| Engagements | Stakeholder link or name, date, type, subject, participants, discussion summary, outcome, commitments and follow-up |

## Draft editing and duplicate review

- Local draft records can be opened in an edit panel and saved through the database's draft-only update operation.
- System identity fields, register references, creation timestamps, storage status and VDC ownership metadata remain protected from ordinary draft edits.
- Each successful draft edit creates a local change-history event listing the changed fields and timestamp. This local history is not tamper-proof and does not verify who made the change.
- Selected registers now run a field-based possible-duplicate comparison before saving. A warning allows the operator to review matches; it does not guarantee duplicate detection and does not compare uploaded file contents.
- The preview does not provide a deletion or archival workflow. Records are not automatically deleted or hidden. A proper archive feature requires an append-only archive/restore history and corresponding backup/restore validation; it should not be simulated by deleting records or changing the original record reference.

## Archiving and restoration

- Archive is available only for local draft records in eligible non-financial registers. It does not delete the original record or change its ID, register reference, creation date, or linked-record references.
- Archived records are hidden from the normal active register list and can be viewed in the Archived records section and restored.
- Archive and restore actions are written to the local audit history with timestamps and the original record reference.
- Archived records must be restored before they can be edited. Submitted or approved records, finance registers, correction proposals and evidence-reference records are excluded from this preview archive workflow.
- Backup export includes archived records and their archive metadata. Backup restore validates archive timestamps and the sequence of archive/restore events before restoring.
- This is a local browser feature, not secure retention, tamper-proof audit, access control, or off-device backup. Export and safely store a backup separately. Do not use this preview for real confidential or financial records.

## Reports

- Reports provide aggregate counts by register, draft counts, reporting period and latest update time.
- Optional start/end filters apply to record creation dates; the selected start date cannot be later than the end date.
- Reports exclude finance registers and do not display personal details, correspondence narratives, document contents, visitor contact details or privacy-classification values.
- Counts may still include records held in registers marked confidential or restricted; classification labels are not access controls.
- Reports reflect only the current browser profile and are not signed, approved, independently verified or synchronised with other devices.
- The report can be printed or saved as PDF using the device/browser print function.

## Workflow and accountability notes

- Finance roles remain separated: Treasurer prepares, Secretary General verifies, Chairperson approves/rejects, Auditor independently audits.
- Secretary General must not receive approval or rejection authority through the verification role.
- Finance status changes are not exposed through the generic draft-update function. A dedicated, independently enforced workflow is still required before real financial use.
- Approved, posted and reversed financial records are protected from generic editing by a preliminary local check only. This is not a secure control until backed by trusted server-side enforcement.
- Confidentiality values classify records but do not yet restrict who can read them. Access control is a later required gate.
- Research questionnaires and research respondent data are not part of this interim record app.

## Release gate

Do not enter real member, personal, confidential, research or financial information until authentication, role-based access, encryption, backup/restore, recovery, audit integrity and independent finance controls have been implemented and tested.
