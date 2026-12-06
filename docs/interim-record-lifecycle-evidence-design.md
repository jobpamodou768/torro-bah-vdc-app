# Interim record lifecycle and evidence-management design

Review date: 2026-12-05
Target branch: `interim/torro-bah-record-keeping-app`

## 1. Current implementation — verified from source

The current preview has a deliberately small lifecycle:

- A record is created with system-managed `status: "draft"`.
- The record receives a generated register reference, ID, creation/update timestamps and local-only marker.
- A draft can be edited through the controlled update API.
- Each create/update writes a local audit event in the same IndexedDB transaction.
- A read-only per-record history view can display those creation/edit events in chronological order, including changed field names but not old/new field values.
- The update API refuses edits when the current internal status is not `draft`.
- There is no public delete, submit, review, approve, return, close or archive API. A separate local correction-proposal register lets a user draft a proposed change linked to an original non-financial record; it never edits that original or records an approval.
- Finance registers remain locked.
- Documents are metadata-only; there is no file upload, file storage, file integrity check or document access-control layer.

This is a draft-record foundation, not a formal approval workflow. Fields such as minutes `approvalStatus`, project `projectStatus`, meeting `meetingStatus` and resolution `resolutionStatus` are user-entered register data. They do not trigger or prove an authenticated decision. In particular, a minutes field containing the word `approved` is not a verified approval.

## 2. Recommended lifecycle — future implementation

Use a separate lifecycle history rather than overloading the existing internal `status` field.

Proposed lifecycle states:

1. **Draft** — editable working record; not an official submission.
2. **Submitted** — a named submitter has requested review; content becomes immutable.
3. **Under review** — assigned reviewer has acknowledged review.
4. **Returned for correction** — reviewer records a reason; the original submission remains preserved.
5. **Approved** — authorised decision-maker records the decision, date and scope.
6. **Completed / closed** — operational work is finished where the register type supports completion.
7. **Superseded / rescinded** — a later formal decision replaces or withdraws a prior record; original remains visible.

Not every register needs every state. For example, a visitor log may only need draft and finalised, while minutes and resolutions need a formal review trail. Workflow profiles must be register-specific and documented.

### Separation of meanings

- Keep system storage state separate from business status and lifecycle state.
- A meeting may be scheduled, held, postponed or cancelled independently of whether its minutes are submitted or approved.
- A project may be planned or in progress independently of whether a progress report is reviewed.
- A resolution may be adopted, in progress or completed, but its adoption must be supported by a linked meeting/minutes record and an explicit decision event.
- Never infer approval from a free-text name, date or status field.

## 3. Proposed event-history model

Before implementation, introduce a versioned, append-only lifecycle event store (proposed name: `recordLifecycleEvents`) with fields:

- event ID and generated event reference
- target register name and target record ID/reference
- event type and from/to lifecycle state
- event date/time
- actor display name and claimed role
- reviewer/decision-maker name and claimed role, when applicable
- decision reason or return/correction instructions
- linked evidence/document record IDs
- event schema version

Events must be written transactionally with the state transition. The application should derive the current lifecycle state from the validated event history, or maintain a cached state that is checked against the event stream. It must reject invalid transitions, repeated approval, self-review where separation is required, and missing decision reasons for return/rejection.

**Important limitation:** until authenticated individual accounts and server-side authorisation exist, actor names and roles entered on this local-only device are claims, not verified identities. The local event history is not tamper-proof. The interim app must not describe this as secure electronic approval or a legally authenticated signature.

## 4. Supporting evidence model

Keep document metadata separate from actual file bytes. A future evidence link should contain:

- evidence/document record ID and reference
- target record ID/reference
- evidence purpose/type (for example: signed minutes, attendance sheet, receipt, quotation, photograph, completion certificate)
- document date and source/issuer where relevant
- confidentiality classification
- whether the evidence is required, supplied, reviewed or missing
- reviewer note and review date, if evidence review is implemented

The current app only stores document metadata. A file name is not proof that a file exists, is authentic, is complete or can be opened. Do not offer a fake upload control or mark evidence as verified until private file storage, file-size/type limits, malware handling, access controls, integrity hashes and backup/restore behavior are designed and tested.

Evidence rules should be conditional by record type. Do not force every record to have an attachment. Where evidence is expected but absent, show **Not supplied / not recorded**, never invent a document or infer that evidence exists.

## 5. Correction and supersession rules

- Never silently overwrite a submitted, reviewed, approved or completed record.
- Draft corrections may use the existing draft-edit path, which records changed field names.
- For a submitted or approved record, create a linked correction proposal containing original record ID/reference, reason, proposed change, supporting evidence and date.
- Review the correction independently.
- On approval, preserve the original and append a supersession/correction event linking both records.
- Never delete the original record or its history through ordinary UI.
- A correction does not automatically reverse a financial transaction; financial correction/reversal remains a separate controlled workflow and is outside the interim preview.

## 6. Proposed transition controls

| Transition | Minimum checks |
|---|---|
| Draft → Submitted | Required fields valid; reference exists; submitter identified; record and evidence list frozen |
| Submitted → Under review | Reviewer assigned; reviewer not the submitter where independent review is required |
| Under review → Returned | Reason and requested corrections required |
| Under review → Approved | authorised decision-maker; decision date; evidence requirements satisfied; no self-approval |
| Approved → Completed | completion evidence/status appropriate to register |
| Approved → Superseded / rescinded | separate decision event, reason and link to replacement/withdrawal decision |

The above are design requirements only. No transition is currently implemented.

## 7. Permissions required before real-world use

A production implementation must enforce permissions on the server, not only by hiding buttons:

- Submitter can prepare and submit their assigned records, but cannot approve their own submission.
- Secretary General can perform designated governance verification/review; this must not grant finance approval.
- Chairperson or another formally delegated decision-maker can approve governance records within the authority granted.
- Treasurer can prepare financial records but cannot verify or approve their own requests.
- Auditor can inspect relevant records and event history without changing or approving them.
- System administrator maintains the software and does not automatically gain governance or financial approval authority.

All roles must be scoped to the correct VDC, with appointment history and revocation. The local preview cannot enforce these guarantees.

## 8. Implementation sequence

1. Register-specific formal workflow profiles and authority matrix remain to be agreed before any official workflow is enabled.
2. The local per-record activity timeline is implemented using existing audit events.
3. A dedicated local correction-proposal register is implemented with an additive version 3 migration; older backup structures are accepted with an empty proposal register.
4. A metadata-only evidence-reference register is implemented, with optional links to document-register entries; actual file storage and verification remain disabled.
5. Browser tests cover correction creation, source preservation, link validation, migration and encrypted backup restoration. The browser suite still needs execution on a real secure-context origin.
6. Formal transition controls, authenticated actors, role enforcement and approval decisions remain out of scope until server-side controls and a genuinely zero-cost hosting plan are proven.
7. Only then consider real VDC data, subject to zero-cost verification and explicit user approval.

## 9. Evidence-reference implementation boundary

A dedicated `evidenceLinks` register records evidence descriptions for eligible non-financial governance and operational records. Each entry stores the target register, target ID and target reference, evidence type/title, optional date/source, confidentiality, notes and an optional link to an existing document-register record. The app displays the reference on the related record and clearly states that no file is uploaded or verified. Evidence links cannot be redirected to a different target through the draft update API. The database and backup restore validate that both the target record and optional document-register entry exist and match.

The database advances additively to version 4. Encrypted backup preview/restore accepts the prior version 3 structure (correction register present, evidence register absent) and the older version 2 structure (both registers absent), adding empty new registers without inventing records. Evidence links are excluded from finance targets. This is metadata and cross-reference only, not document storage, authenticity verification, malware scanning or access control.

## 10. Local correction-proposal boundary

A dedicated `recordCorrections` register stores proposed corrections separately from original records. Each proposal carries the original register, record ID and reference, a required reason, proposed replacement information, preparation date and optional evidence notes. The UI is available from each non-financial record card. Creating a proposal does not alter the original record; the original link cannot be changed through the draft update API. Proposals remain local drafts and have no submission, review, approval or acceptance workflow. Evidence notes are text only; no files are uploaded or verified.

The database schema advances additively to version 3 and creates the new register without deleting or recreating existing stores. Older encrypted backups that predate this register are accepted with an empty correction register; newer backups include proposal records and their original-record links are validated before restore. Finance registers are excluded as correction targets. This is not a financial adjustment or reversal mechanism.

## 11. Local history implementation boundary

The interim preview reuses the existing `auditEvents` store; it does not create a second lifecycle-event store or alter the database version. The per-record history reader filters by both register name and record ID, orders events chronologically and returns only the action, timestamp and changed-field names. The register list displays this as a read-only disclosure.

This history is useful for understanding app-recorded local activity, but it remains editable by someone with access to the browser profile or developer tools. It does not authenticate an actor, establish a formal lifecycle state, prove a meeting decision, or replace a server-side audit trail. Backup restore retains the existing audit events, so the same local history can be displayed after a valid restore.

## 12. Release decision

**Do not enable official submissions, approvals, evidence uploads or real-data fieldwork in the interim preview yet.** The current safe deliverable is a local draft-record system with a read-only activity timeline and separately stored correction proposals. These are demonstration safeguards only; authenticated server-side permissions and tested backup/recovery are still required before official use.

No paid services, new Supabase project, cloud storage, paid API or external subscription is required or authorised by this design.


## 13. Document register improvements — metadata-only

The document register now supports a local version-history disclosure on each document card. A version entry requires a version label and change date, and may include a change summary and file name. The version entry is linked to its parent document record through the database integrity map; create/update and backup restore reject a missing parent. Repeated version labels on the same document are warned against in the user interface. The version history is a register of descriptions, not a file archive, and does not assert which file is current or authentic.

When a user creates a document record, the form checks for possible duplicates using a normalized title, category and compatible document date. It warns before saving a potential match and allows the user to cancel or proceed. This is a cautious metadata comparison only: it cannot compare file contents, detect renamed copies or guarantee that two records refer to the same physical document.

No file upload, attachment storage, preview, malware scanning, cryptographic file hash, document download or confidentiality-based access control is implemented. File-name fields remain descriptive metadata only. These capabilities must wait until storage privacy, per-VDC access control, file type/size limits, malware handling, integrity verification and backup/recovery can be designed and tested.


## 14. Data-integrity review — backup metadata

The restore and encrypted-backup preview validators require every schema-backed record to carry a canonical ISO 8601 UTC creation and update timestamp, with update time not earlier than creation time; the internal storage status must be the currently implemented `draft` value; and every record must carry a correctly prefixed, year-and-sequence register reference unique within its register. This matches the interim app's actual record-creation behavior and avoids treating user-entered business status fields (such as meeting or project status) as system lifecycle state.

The browser integration harness includes synthetic rejection cases for missing register references, unsupported internal status values and non-canonical timestamps. Legacy backup layouts remain supported by adding only the already documented empty newer registers; no record values are invented. Browser execution is still required before these checks can be described as runtime-tested.


## 15. Preserving legacy records without inventing metadata

The backup exporter marks schema-backed records as `legacyRecord: true` in the exported snapshot when one or more system-managed metadata fields are absent. It does not invent a creation date, update date, register reference, status or local-only marker. The backup preview and restore validators allow this explicit legacy marker while validating any metadata fields that are present and continuing to validate the record's business fields. New records remain subject to the complete metadata requirements.

The marker is protected from ordinary add/edit operations. A restored legacy record remains visible and its original business data is preserved, but it is not treated as a fully managed new draft record. This is a compatibility marker, not a statement that the record's historical date or provenance has been verified.


## 16. Chronological dates and audit-history consistency

The schema checks date order only where the meaning of the paired fields is clear: appointment date before term end, adoption date before resolution due date, correspondence date before follow-up, project start before target end, cashbook period start before period end, and maintenance date before next due date. Both values must be present and valid before their order is compared; optional dates remain optional, and no historical date is generated or rewritten.

Encrypted backup preview and restore validate audit-event timestamps as canonical UTC ISO timestamps, reject duplicate audit event IDs, require creation events to match the original record ID/reference/creation time, reject multiple creation events for one record, and require edit events to fall between record creation and its saved update time. Where edit events exist, the latest edit timestamp must match the saved record update time. These checks improve internal consistency but do not make local audit history tamper-proof or establish who performed an action.
