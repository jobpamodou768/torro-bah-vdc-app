# Interim VDC Record-Keeping App — Core Record Model

Status: foundation specification  
Scope: interim Torro Bah VDC Record-Keeping App only  
Branch: `interim/torro-bah-record-keeping-app`

## 1. Scope boundary

This specification covers the practical record-keeping app. It does not include the separate Research & Statistics development track or the full multi-VDC VDC Management System. It does not import research questionnaires, research identifiers, research datasets, or research workflows.

This specification does not authorize changes to either existing Supabase project, existing VDC records, authentication, finance approvals, or deployment.

## 2. Design objectives

Every record should be:
- uniquely identifiable and traceable;
- associated with a record module and record type;
- dated and attributable to its preparer;
- searchable and printable;
- capable of being linked to related records;
- versioned so later edits can be tracked;
- portable for future migration to a properly isolated server database.

The model must work with the current local-only prototype while clearly identifying that local browser storage is not secure multi-user storage.

## 3. Standard record envelope

The future canonical record shape is:

```json
{
  "schemaVersion": 1,
  "id": "UUID",
  "vdcCode": "TORRO-BAH",
  "module": "governance",
  "recordType": "meeting_minutes",
  "reference": "VDC/MIN/2026/001",
  "title": "Monthly VDC meeting",
  "recordDate": "2026-12-06",
  "summary": "Short non-sensitive summary",
  "details": "Full record content",
  "status": "draft",
  "preparedBy": {
    "memberId": null,
    "displayName": "Name entered by authorised officer",
    "role": "Secretary General"
  },
  "responsibleOfficer": null,
  "relatedRecordIds": [],
  "attachments": [],
  "classification": "internal",
  "createdAt": "ISO-8601 timestamp",
  "updatedAt": "ISO-8601 timestamp",
  "version": 1,
  "history": [
    {
      "event": "created",
      "at": "ISO-8601 timestamp",
      "actorMemberId": null,
      "actorDisplayName": "Name",
      "note": "Record created"
    }
  ],
  "data": {}
}
```

The example is a design template, not a real VDC record. The app must generate UUIDs and timestamps rather than reuse the example values.

## 4. Controlled module identifiers

Use stable machine identifiers and human-readable labels:

| Module ID | Label | Initial record types |
|---|---|---|
| `membership` | Membership & officers | member_register_entry, officer_appointment |
| `governance` | Meetings & governance | meeting, meeting_minutes, attendance_register, resolution, action_item |
| `correspondence` | Correspondence & documents | incoming_correspondence, outgoing_correspondence, document_register_entry |
| `projects` | Projects & activities | project, project_proposal, project_work_plan, project_activity, project_progress_update, project_site_inspection, project_completion_report |
| `finance` | Basic financial records | cashbook_entry, income_receipt, expenditure_record, financial_summary |
| `assets` | Assets & village property | asset_register_entry, asset_inspection, asset_maintenance_record, asset_allocation_record, asset_disposal_record |
| `stakeholders` | Visitors & stakeholders | visitor_entry, stakeholder_contact, engagement_record |
| `reports` | Reports | periodic_report, record_summary |

These identifiers do not by themselves grant access. Access must be enforced separately before confidential or financial records are exposed.

## 5. Status lifecycle

The common lifecycle is:

- `draft`: saved but not submitted;
- `submitted`: submitted by its preparer;
- `under_review`: awaiting an authorised review;
- `approved`: approved by the designated authority, where approval is required;
- `rejected`: rejected with a recorded reason, where review applies;
- `in_progress`: work is actively being implemented; use only for project/activity records that need this additional operational status;
- `completed`: work or follow-up is complete;
- `closed`: administratively closed;
- `archived`: retained as a historical record.

Not every record type needs every status. The module workflow must define allowed transitions. A generic record status must never be treated as proof of financial authorisation or payment.

## 6. History and edit rules

- Creation and each material update should add a history event.
- Each update should increment `version` and refresh `updatedAt`.
- A history event should identify the actor where a verified account is available.
- Rejection events must retain the reason.
- Financial postings, approvals and audit evidence must not be silently overwritten or deleted. Their controls remain governed by the dedicated financial workflow and separation-of-duties rules.
- The current local prototype cannot guarantee tamper-proof history. That guarantee requires server-side enforcement and protected audit storage.

## 7. Classification and privacy

Initial classification values:
- `public`: approved for public release;
- `internal`: routine VDC working record;
- `confidential`: restricted to specifically authorised officers;
- `financial`: restricted financial information.

Classification is metadata only until real access controls are implemented. Do not enter confidential welfare details, sensitive personal information, bank credentials, passwords, or other high-risk information into the current local-only prototype.

## 8. Attachments and relationships

Attachment metadata should include an identifier, filename, media type, size, upload timestamp, uploader identity, and storage reference. Actual file storage must be designed separately; do not put large files or private file URLs into generic record fields.

Related records should be linked by stable record IDs, not by matching titles. Examples include:
- meeting → attendance register → minutes → resolutions → action items;
- project → work plan → progress reports → completion report;
- incoming letter → response letter;
- asset → inspection → maintenance record.

## 9. Storage and migration boundary

For the current prototype:
- general records remain in browser localStorage;
- backups remain user-exported JSON files;
- localStorage is device/browser-specific and is not encrypted or synchronised;
- imported backups must be treated as untrusted input and validated before acceptance.

Do not connect this generic record store to either existing Supabase project. Both contain existing VDC data and are not approved as isolated interim-app storage. A future cloud implementation requires a separately reviewed schema, access policies, backup/restore plan, migration plan, and explicit approval before any database changes.

## 10. Acceptance checks before integration

1. Every saved record has a valid UUID, schema version, module, type, title, record date, status, and timestamps.
2. Invalid or unknown module/status values are rejected or safely flagged.
3. Search and print continue to work for existing legacy records.
4. Existing localStorage records are not discarded or silently rewritten.
5. Backup export includes both legacy and new-format records without data loss.
6. Backup import validates records, handles duplicate IDs deliberately, and reports rejected entries.
7. A record marked confidential or financial is not represented as protected until access controls are actually enforced.
8. No change is made to existing Supabase projects, financial workflows, authentication, or deployment as part of this foundation stage.

## 11. Next implementation sequence

1. Add a backward-compatible record normalisation and validation layer.
2. Preserve and display legacy records without destructive migration.
3. Add dedicated governance registers: meetings, attendance, minutes, resolutions, and action tracking.
4. Add membership/officer, correspondence/document, project/activity, asset, and stakeholder registers.
5. Add reports and a tested backup/restore process.
6. Only after review, design isolated secure multi-user storage and role enforcement.


## 12. Assets and village property workspace

The interim assets workspace maintains a local register for physical assets and village property. It includes a master asset entry and linked supporting registers for inspections, maintenance, allocation/custody, and disposal/transfer history. Each master asset receives a generated reference; each supporting record must identify an existing master asset reference and stores its stable record ID in `relatedRecordIds`. Supporting records also retain the master asset reference in their structured data for human-readable exports.

The workspace captures category, source/acquisition method, ownership or title status as recorded, evidence reference, location, condition, custodian, acquisition date, serial/identifying number, inspection findings, maintenance work, next service date, allocation recipient/purpose, and disposal authority/destination where relevant. It does not determine legal ownership, authorise expenditure, or approve sale/transfer/disposal. Users should record the supporting evidence and official decision reference rather than treat an entry as proof of title or authority.

All asset entries remain in the existing browser localStorage store and backup JSON. No database, authentication, finance workflow, or deployment changes are part of this workspace. The same local-only and access-control limitations in Sections 7 and 9 apply.


## 13. Visitors and stakeholders workspace

The interim app includes four locally stored registers: stakeholder directory entries, visitor log entries, stakeholder engagement/consultation records, and follow-up actions. Stakeholder directory entries receive generated references. Engagement and follow-up records require a matching existing stakeholder directory reference and retain the linked record ID. Visitor records may optionally refer to an existing stakeholder. The registers support search, opening individual records, printing, and inclusion in the existing JSON backup/import process.

The directory captures stakeholder category, organisation/group, contact person and role, contact phone/email (only with permission), office/location, and area of work or potential support. Visitor records capture visitor, organisation/community, purpose, VDC host, and arrival/departure times. Engagement records capture type, venue, participants, agenda, discussion outcomes and commitments actually stated. Follow-up records capture action, responsible officer/group, target date, status and outcome. The app does not infer commitments or follow-up owners from meeting notes.

Contact details should be limited to what is needed for VDC work, collected with permission, and not treated as a secure shared directory. Records remain in browser localStorage and unencrypted JSON backups. No database, authentication, finance workflow, or deployment changes are included.


## 14. Reports and record summaries workspace

The interim app provides a reports workspace that filters existing standard-format records by date range, record module, and status. It summarises record counts by module and status and lists the records included in the report. Reports are derived from stored records only; the app does not estimate missing values, infer outcomes, or generate unsupported statistics. Records without standard core metadata are not included in the summary.

General reports deliberately exclude the finance module and any record classified as financial or confidential. This is a conservative presentation safeguard, not a replacement for server-side role-based access controls. The finance workflow remains separate and unchanged. Reports can be printed or saved as PDF through the device/browser print function. The report workspace does not write new records or alter source records.

The report filters and summaries operate on the user's current local browser record store. Results may differ between devices because general records are not synchronised. No database, authentication, financial workflow, or deployment changes are included.


## 15. Membership and officer appointment workspace

The interim app includes a local membership register and a separate officer appointment history register. Member entries capture the member's full name, optional official membership number, locally generated record reference, membership status, category as officially recorded, optional contact details and residence, joining/record date, and recorder. An official membership number is not generated or invented by the app.

Officer appointment entries must link to an existing member record by its stable record ID. They capture the position title, optional committee/group, appointment date, optional term end, appointment status, and the authority or VDC decision reference where available. Each new appointment is a separate history record; it does not overwrite earlier appointments. A member record with linked appointment history cannot be deleted through the generic record dialog.

The generated `TBVDC-MBR-YYYY-NNN` and `TBVDC-OFF-YYYY-NNN` references identify local register entries only. They are not official membership numbers, appointment approvals, or proof of VDC authority. The workspace supports search, opening and printing the two registers, and its records are included in the existing local JSON backup/import process.

This workspace does not update the existing Supabase membership tables, approve membership applications, create or activate user accounts, or enforce role-based access. It remains local-only and is not suitable for storing sensitive personal details. Verify membership status and appointment authority against the official VDC records and decisions. No existing database, account approval, finance workflow, or deployment is changed by this workspace.

## 16. Cashbook and local finance safety boundary

The current finance workspace is a separate, permission-controlled payment-request workflow. It is not a complete cashbook. The existing Treasurer Officer Toolkit templates (income receipt, expenditure voucher, cashbook entry, donation register, monthly financial report, budget proposal and bank reconciliation) use the general local browser record store. That store is not encrypted, shared securely, or protected by server-enforced role permissions. Classification labels and report exclusions do not make those records secure.

As a safety measure, new Officer Toolkit saves are blocked whenever their core record is classified as financial or confidential, or belongs to the finance module. Existing local financial/confidential records are not deleted or modified, but are hidden from the general record list and blocked from the general record viewer and print action. This is a client-side precaution, not a substitute for secure server-side access control. Existing backup files may still contain older local records and are unencrypted; handle them accordingly.

A real cashbook is deferred until a separately reviewed design provides, at minimum:
- authenticated, server-enforced role and VDC scoping;
- Treasurer preparation and submission;
- independent Secretary General verification;
- Chairperson approval where required by VDC authority;
- independent Auditor read/audit access without posting or approval powers;
- immutable or append-only transaction history and correction/reversal records;
- receipt/voucher references, transaction dates, account/cashbook selection and running balances;
- reconciliation and printable period summaries;
- protected backup and recovery.

The existing payment-request and approval workflow must not be weakened or repurposed as a cashbook. No database changes or deployment are authorised by this specification.

## 17. General Officer Toolkit record editing

The first editing stage is limited to records created from the standard Officer Toolkit templates, whose editable fields are the shared record title, reference, date, preparer, details, action-required note, supporting-document references, status and template-specific value. Records created by dedicated membership, governance, correspondence, project, asset and stakeholder workspaces continue to open as read-only in the general record viewer until their own form-specific edit workflows are implemented.

When a supported Officer Toolkit record is edited, the app retains its original record ID and creation timestamp, retains its reference unless the user changes it, checks changed references for duplicates, preserves existing module/type/classification metadata and existing data keys, increments the core-record version and appends an update event to history. Linked records are not rewritten. Financial and confidential records remain blocked from general editing. This is a local prototype history trail and is not tamper-proof or a substitute for server-side audit controls.


## 18. Governance register editing

The interim governance workspace supports form-based editing for its five formal registers: meeting records, attendance registers, meeting minutes, resolutions/decisions, and action points. Editing retains the original record ID and creation timestamp, preserves the existing classification and attachments, increments the record version, and appends an update event to the local history. A meeting reference cannot be changed through this editor when other records are linked to that meeting. Child records retain or re-resolve their meeting relationship by stable record ID; an existing relationship that cannot be verified blocks the save rather than being silently discarded. The user can cancel editing without changing the saved record.

The separate Meeting Workspace records — Secretary working notes and individual officer contributions — remain read-only in this stage. They are not merged with one another or promoted automatically to official minutes. Their original notes and suggested formatted drafts remain separate. The editor does not infer decisions, resolutions, action owners, or deadlines. These controls operate in local browser storage only; they do not provide server-enforced authorisation, tamper-proof audit history, or secure multi-user collaboration. No Supabase tables, existing finance or authentication workflows, research module, deployment, or main branch are changed.


## 19. Correspondence and document register editing

The correspondence workspace supports form-based editing for incoming correspondence, outgoing correspondence, and document-register entries. It retains the original record ID and creation timestamp, preserves attachments and existing metadata, increments the version, and appends an update event to local history. The register type is fixed during an edit. A changed reference is checked for duplicates. A related correspondence/document reference must resolve to an existing correspondence record before a new relationship is accepted; an unchanged historical relationship is retained if its target is no longer available. Clearing the related-reference field clears the stored relationship. The user can cancel without changing the saved record.

The current workspace is local-only and cannot enforce confidential or financial access restrictions. Therefore new saves and edits of entries marked confidential or financial are blocked, and such older restricted entries are omitted from the correspondence registers. Their stored data is not deleted or modified. Only Internal and Public (approved for release) entries are supported in this local workspace. The document register records a copy's location/format; it does not upload, encrypt, or securely store the document itself. This does not provide secure multi-user sharing or tamper-proof history. No Supabase, authentication, finance approval, research, deployment, or main-branch changes are included.


## 19. Correspondence and document register editing

The interim Correspondence & Documents workspace supports editing incoming correspondence, outgoing correspondence, and document-register entries. The editor retains the record ID and creation timestamp, preserves the existing classification and attachments, increments the version, and appends a local history event. Register type cannot be changed during editing; duplicate references are rejected; related references must resolve to another correspondence/document record or the existing relationship is preserved. Confidential and financial entries are excluded from the general register and cannot be edited in this local-only workspace. The workspace records document format and storage location only; it does not upload or securely store files. This remains local browser storage without server-enforced permissions or secure multi-user collaboration. No Supabase, finance workflow, research track, deployment, or main branch changes are made.

## 20. Projects and community activities editing

The interim Projects & Community Activities workspace supports form-based editing of all seven project record types: project master records, proposals, work plans, community activities, progress updates, site inspections, and completion reports. The editor retains the record ID and original creation timestamp, fixes the register type during editing, preserves the existing classification and attachment metadata, increments the version, and appends a local history event. Duplicate record references are rejected.

Supporting records remain linked to their parent project by stable record ID. The editor accepts a changed parent reference only when it resolves to an existing project master record. If an unchanged historical parent reference no longer resolves, the prior relationship is retained rather than silently discarded. An unverified changed relationship blocks saving. Cancelling editing leaves the saved record unchanged.

The workspace remains a local record-keeping tool. Editing does not approve funding, authorise expenditure, certify completion, or establish project permissions. Existing financial workflows, authentication, Supabase data, the separate Research & Statistics track, deployments, and the main branch are not changed. No runtime browser or Android test is implied by static source checks.

## 21. Assets and village property editing

The interim Assets & Village Property workspace supports form-based editing of the five asset record types: master asset register entries, inspections, maintenance records, allocation/custody records, and disposal/transfer history. Editing retains the record ID and original creation timestamp, fixes the register type, preserves existing classification and attachment metadata, increments the version, and appends a local history event. Duplicate references are rejected.

Supporting records remain linked to their master asset by stable record ID. A changed parent reference is accepted only when it resolves to an existing master asset. An unchanged historical reference that no longer resolves retains its previous relationship; an unverified changed relationship blocks saving. Cancelling editing leaves the saved record unchanged.

This workspace records asset information; it does not establish legal ownership, authorise sale, disposal or transfer, or prove that an approval was validly granted. The local record history is not tamper-proof and there are no server-enforced permissions or secure multi-user controls. No Supabase, finance workflow, research track, deployment, or main branch changes are made.


## 22. Income-generating assets and activities workspace

The interim app includes a dedicated local register for productive VDC assets, income-generating activities/ventures, and linked operating/performance reviews. Master records capture category, location, ownership or control as recorded, operator/managing group, responsible officer, purpose, start/acquisition date, operating status, productive use, and maintenance needs. Performance reviews link to an existing asset or activity by stable record ID and capture the review period, outputs/services delivered, operating challenges, downtime, corrective actions, next steps, and related income receipt, cashbook, expense-voucher, payment or reconciliation references.

Financial amounts, balances, bank details, and personal financial data are deliberately not stored in this local-only workspace. Monetary figures must be recorded in an approved access-controlled finance system. This protects the VDC's separation of duties: Treasurer preparation, independent Secretary General verification, Chairperson approval where required, and Auditor review. The workspace does not approve a venture, establish legal ownership, authorise spending, or certify profit. Records remain in the current browser/device local store and unencrypted JSON backup; there is no secure shared sync or server-enforced access control. No existing Supabase project, finance workflow, research track, deployment, or main branch is changed.


## 23. Visitors and stakeholders editing safeguards

The stakeholder workspace supports editing all four register types: stakeholder directory entries, visitor log entries, engagements/consultations, and follow-up actions. Editing preserves the record ID, original creation timestamp, module and record type, classification, attachments, version history, and existing relationship IDs. The register type is locked while editing. Engagements and follow-up actions require a reference to an existing stakeholder directory entry. Visitor links remain optional. A changed parent reference must resolve to an existing directory entry; an unchanged historical reference may retain its saved relationship if the original parent entry is no longer available. Cancel exits editing without saving changes. Contact details remain subject to the existing permission/necessity notice and local-only storage warning; no secure shared contact database or role-enforced privacy controls are introduced.


## 24. Local backup and restore scope

The app's JSON export contains the general record array held under the interim app's local record store. This includes the interim membership/officer, governance, correspondence/document, project/activity, asset/property, income-generating asset/activity, stakeholder/visitor, and report-source records saved in that store. The export is a plain, unencrypted JSON file and must be kept securely. It is not a secure cloud backup and does not include Supabase-managed sign-in/account data, payment-request/finance records held separately, membership-card issue history, private member photographs, or other server-managed records.

Import validates the backup structure and each record's core metadata when present. Malformed entries are skipped. Existing local records with matching IDs are not overwritten; import adds only records not already present and reports the added/skipped totals. This is an additive restore/merge, not a replace-all restore. After import, every register—including income-generating asset/activity registers—is refreshed. Users should export a fresh backup before changing devices or clearing browser data, and should retain a second copy in a safe location. Never treat this JSON file as encrypted or suitable for sharing sensitive/confidential information.


## 25. Signed-in member identity on the dashboard

The dashboard identity panel displays the signed-in member's name, active VDC role labels, and private member photograph when the account is linked to a VDC member record. The photograph is retrieved through a short-lived signed URL from the existing private `vdc-member-photos` storage bucket; it is not made public or copied into local record storage. If the photo cannot be loaded, a placeholder remains visible. Identity and role data are read-only and do not alter membership records, roles, permissions, or finance workflows. Sign-out clears the displayed photo and identity state. The identity panel is a display aid, not proof of current appointment authority.


## 26. Official membership card issuance and verification

The interim app includes a separate, permission-gated membership-card workspace that reads approved member identity, membership number, private photograph path, and official appointment information from the existing VDC Supabase records. It does not convert the local membership register into official membership records. Card preview requires an approved member, membership number, and private photograph. Card issue/reissue is permitted only when the existing `issue_membership_cards` permission is granted and is recorded through the existing `issue_vdc_membership_card` server function; a written reason is required for reissue. Existing card history is retrieved through `get_vdc_membership_card_history`; issued cards are retrieved through `get_vdc_membership_card_details`. The QR code resolves to a public verification page that calls the existing `verify_vdc_membership_card` function. Member photographs are loaded with private, time-limited signed URLs. No membership schema, card history, photo bucket, permission grants, or Supabase records are changed by adding this interface.


Card issue UI safeguards: the Issue button is blocked until the selected member's private photograph has actually loaded. If the server records a card issue but QR rendering fails afterward, the interface reports that the card was issued and directs the operator to reopen card history; it does not imply that issuance failed or encourage a duplicate retry.


Card reissue guard: issuing is disabled unless both the selected member's private photograph and the card-issue history have loaded successfully. This prevents a history retrieval failure from being mistaken for a first issue and bypassing the written reissue-reason requirement. A new member preview clears any QR left from the previously viewed card.


## 27. Handover records

The interim app includes a dedicated handover register for change-of-office, committee transition, project handover, asset custody and other documented transfers. Each record captures the handover date and venue, outgoing and incoming representatives and positions, start/end times where recorded, scope, records/documents transferred, keys/equipment/property transferred, outstanding matters, acknowledgements, witnesses and the related meeting/resolution reference where available. Handover records are local draft evidence only; they do not constitute a legal release, financial clearance, proof of title, approval, or verified signature. Do not record account passwords, bank credentials, cash balances or other restricted financial details in this register. Any financial reconciliation must remain in the separately authorised finance process. Records remain in local browser storage and unencrypted backup files, with no secure multi-user permissions or tamper-proof audit history. The register is added through an additive IndexedDB version upgrade; existing stores and records are retained.
