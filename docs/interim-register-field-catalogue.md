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
| Handover & transition | Handover type, date, venue, outgoing and incoming officers, records and assets transferred, finance record references, ongoing projects, unresolved matters, acknowledgements, witnesses and follow-up status |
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

## Handover & transition register

- A handover record captures the transition date, time and venue; outgoing and incoming leadership and officer lists; registers and documents transferred; assets, equipment and keys; finance record references and reconciliation notes (not financial amounts); ongoing projects and commitments; unresolved matters; acknowledgements, witness details, report references and follow-up.
- Handover records are local drafts. A saved entry does not verify identities, signatures, completeness, approval or acceptance. Attachments and digital signature verification are not enabled in this preview; use document-register references for supporting paperwork.
- Historical handovers may be recorded with their actual dates and known details. Do not invent missing information; leave optional fields blank and clearly note items that were not verified or transferred.
- The handover register is not a substitute for the Finance module. Do not enter balances or amounts here; record only references and reconciliation notes. Finance access and approval controls remain separate.

## Draft editing and duplicate review

- Local draft records can be opened in an edit panel and saved through the database's draft-only update operation.
- System identity fields, register references, creation timestamps, storage status and VDC ownership metadata remain protected from ordinary draft edits.
- Each successful draft edit creates a local change-history event listing the changed fields and timestamp. This local history is not tamper-proof and does not verify who made the change.
- Selected registers now run a field-based possible-duplicate comparison before saving. A warning allows the operator to review matches; it does not guarantee duplicate detection and does not compare uploaded file contents.
- The app provides a reversible archive/restore workflow for eligible draft records. Archived records remain in the database and are included in backups.

## Encrypted backup and recovery

- The app creates a JSON backup encrypted in the browser using AES-256-GCM with a 256-bit key derived from the user passphrase using PBKDF2-SHA-256 (310,000 iterations), a random 16-byte salt and a random 12-byte initialisation vector.
- AES-GCM authentication detects corruption or modification of the encrypted file. This is not a digital signature and does not prove who created the backup.
- The passphrase is not stored or recoverable by the app. A lost passphrase means the encrypted backup cannot be decrypted. Use a long, unique passphrase and store it separately from the backup file.
- Preview decrypts and checks the encrypted envelope and basic snapshot structure. Full record, reference, relationship, archive lifecycle and audit-event validation is performed by the restore routine before any data is written.
- Restoration is blocked unless the embedded VDC identity matches Torro Bah and every local register on the destination device is empty. Existing data is not overwritten.
- A download request is not proof that a file was saved. Confirm it appears in Downloads, check that it has a non-zero size, and select it again in the app to complete a decrypt-and-preview test.
- Keep at least two verified copies in separate locations and keep the passphrase separately. A copy stored only on the same phone is not protection against loss of that phone. Do not use public/shared storage.
- Before changing phones, uninstalling the app, clearing browser data or resetting a device: create a backup, verify the downloaded file, transfer a copy to a separate trusted location, and test its preview. On the new device, open the same app version, preview the backup, then restore only into an empty local database.
- Backup encryption protects the exported file only. IndexedDB records on the device remain unencrypted; the preview still lacks account authentication, access control and server-side protection.
- Backup and recovery must pass browser and Android device testing before real VDC records are entered.

## Device, offline use and app updates

- The interim PWA has its own service worker under `interim-app/sw.js`. It caches only the interim app shell files needed to open the interface offline; it does not cache IndexedDB records as a backup and does not provide synchronisation.
- Records remain in the browser's IndexedDB storage on the device/profile where they were entered. Offline availability is not data protection. Browser storage may be cleared by the user, browser settings, storage pressure, uninstalling or device loss.
- Do not use private/incognito browsing for records. Do not clear site data, browser storage or app data, uninstall the browser/PWA, reset the phone or transfer to a new phone until a separately stored encrypted backup has been previewed successfully.
- To update the app, connect to the internet, open the official interim app address, allow the app shell to update, then close and reopen the app. If the screen still appears outdated, refresh the page or fully close and reopen the installed PWA. Never clear site data as an update troubleshooting step while records are present.
- Keep the phone's screen lock enabled, use a device PIN/password not shared among officers, and keep the device physically controlled. These steps reduce casual access but do not replace app-level sign-in, role permissions or encryption at rest.
- If a phone is lost or damaged, use a verified encrypted backup on a replacement device. Without an off-device backup, local-only records may be unrecoverable.
- Offline app-shell caching is not a security boundary. Do not enter real confidential, personal or financial records until the release gates below are met.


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


## Torro Bah identity and branding

- The interim app uses the Torro Bah VDC community emblem as its visible header logo, browser/PWA icon and Android launcher icon. The same emblem is used as a subtle, low-opacity page watermark; the green-and-gold identity is carried through the header, panels and highlights.
- The Android build generates density-specific launcher icon files from the repository emblem so the installed application is recognisably Torro Bah VDC. The manifest icon is scoped to the app asset directory for both hosted and packaged builds.
