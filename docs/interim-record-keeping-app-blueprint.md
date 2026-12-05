# Torro Bah VDC Interim Record-Keeping App
## Zero-cost implementation blueprint — v0.1

**Status:** Design baseline; implementation not yet started  
**Target:** Torro Bah VDC, Lower Baddib District, North Bank Region, The Gambia  
**Repository:** `jobpamodou768/torro-bah-vdc-app`  
**Working branch:** `interim/torro-bah-record-keeping-app`  
**Preservation branch:** `preservation/complete-system-baseline-2026-12-05`

## 1. Purpose and separation

This is a practical, interim record-keeping application for Torro Bah VDC. It is additional to—not a replacement for—the complete multi-VDC VDC Management System.

All interim implementation work must remain on the interim branch and in clearly separated paths. Do not merge interim work into the complete system, alter its database, change its Supabase projects, or modify its research, membership, finance, or security workflows without a separate review and explicit approval.

The preservation branch is a source-code reference, not a verified database backup or immutable archive. Database export, backup verification, and restoration testing remain outstanding for the existing projects.

## 2. Non-negotiable cost rule

The user requires **zero charges**.

- Do not create a paid project, database, hosting service, subscription, API account, or other billable resource.
- Do not upgrade any existing account or project.
- Do not enable a trial that can automatically convert to a paid service.
- Before using any external free tier, verify its current limits, expiry rules, data retention, and whether a payment method is required.
- If a proposed service could incur charges, do not activate it. Explain the risk and seek explicit permission; default is not to use it.
- Do not store sensitive VDC records in the public GitHub repository.

The first implementation milestone may be a static, installable PWA with local encrypted storage and manual encrypted backup/restore. Shared multi-device synchronisation is a separate capability and must not be falsely represented as available until a free, secure backend has been verified and tested.

## 3. Functional modules

1. **Membership and officers:** member register, officer appointments, role history, active/inactive status, contact details with restricted visibility.
2. **Meetings:** meeting schedule, type, venue, agenda, attendance, apologies, minutes, attachments, and approval state.
3. **Resolutions and decisions:** resolution number, originating meeting, exact decision text, responsible person/group, due date, status, evidence, and closure.
4. **Correspondence:** incoming/outgoing reference, date, sender/recipient, subject, category, responsible officer, follow-up date, status, and document link.
5. **Documents:** document register, category, reference, version, date, linked record, confidentiality classification, and access rule.
6. **Projects and activities:** project/activity register, purpose, location, responsible officer/group, dates, milestones, approved budget where applicable, progress updates, issues, and completion evidence. Unknown values remain blank or marked “not recorded”; never invent them.
7. **Finance (basic interim records):** income, expenditure, receipts, vouchers, cashbook, balances, supporting documents, verification and approval history.
8. **Assets and property:** asset identifier, description, acquisition date/source/value if known, location, condition, custodian, movement/maintenance history, and disposal record.
9. **Visitors and stakeholders:** visitor log and stakeholder directory with contact details restricted to authorised users; record purpose and follow-up only where appropriate.
10. **Reports:** meeting summaries, attendance, decisions/action points, correspondence, project/activity, asset, and finance reports, with date filters and printable/exportable formats.

## 4. Roles and access principles

Access is assigned to named, approved users. A job title alone must not silently grant extra permissions. The Chairperson and Secretary General administer appointments according to VDC authority; the system administrator maintains the software but must not automatically gain authority to approve financial transactions.

| Role | Default access |
|---|---|
| Chairperson | Oversight; review/approve decisions and authorised records; approve/reject finance requests within approved limits |
| Secretary General | Membership and governance records; create meetings/minutes/resolutions/correspondence; independently verify finance records |
| Assistant Secretary | Assigned secretarial records and meeting support |
| Treasurer | Prepare income/expenditure entries, cashbook and payment requests; attach evidence; cannot self-verify or self-approve |
| Assistant Treasurer | Assigned preparation and recordkeeping; no independent approval unless separately and formally authorised |
| Auditor | Read-only access to relevant financial and audit records; record audit findings; no preparation or approval of transactions |
| PRO / Assistant PRO | Approved public communications and communication records; no confidential finance or membership access by default |
| Organisers / committee officers | Access only to assigned activities, tasks, or committee records |
| Ordinary approved member | Only records explicitly designated as member-accessible |
| System administrator | Technical configuration and support; privileged access must be logged and must not bypass business approval controls |

Apply least privilege. Sensitive personal, financial, disciplinary, and confidential internal documents must be restricted. Record access changes and administrative actions in an audit history.

## 5. Financial separation of duties

Preserve the approved control model:

1. Treasurer prepares and submits.
2. Secretary General independently verifies.
3. Chairperson approves or rejects.
4. Auditor independently audits.

The Secretary General receives verification authority only—not approval or rejection authority. Assistant Treasurer must not bypass this control. A rejection requires a reason. Approved, posted, or reversed financial entries must not be silently edited or deleted; corrections must be recorded as traceable adjustments/reversals. No role may approve its own request.

The interim interface may simplify data entry, but it must not weaken these controls. If the selected storage design cannot enforce these rules reliably across users, finance workflows must remain draft/manual and clearly labelled until proper enforcement exists.

## 6. Core record model

Each record should carry a stable ID, VDC identifier, record type, human-readable reference where applicable, created/updated timestamps, creator, current status, and audit events.

Proposed linked entities:

- `vdc_profile`
- `users`, `roles`, `user_role_assignments`
- `members`, `officer_appointments`, `committees`
- `meetings`, `meeting_agenda_items`, `attendance`, `minutes`
- `resolutions`, `action_items`, `action_updates`
- `correspondence`
- `documents`, `document_versions`, `document_access_rules`
- `projects`, `project_milestones`, `activities`, `progress_updates`
- `financial_entries`, `payment_requests`, `financial_verifications`, `financial_approvals`, `cashbook_periods`
- `assets`, `asset_movements`, `asset_maintenance`
- `visitors`, `stakeholders`, `engagements`
- `audit_events`, `backup_manifests`, `sync_operations`

Records must use explicit relationships rather than being stored only as unrelated free-text documents. Deletion should be restricted; use archive/void/correction workflows with history where legally and operationally appropriate.

## 7. Offline-first and backup design

### Initial local mode

- Installable PWA with responsive phone-first layout.
- IndexedDB for structured local records; do not use localStorage as the primary database.
- Explicit “Saved on this device” and “Not yet backed up” indicators.
- Drafts remain editable; approved/closed records follow controlled correction workflows.
- Encrypt backup exports with a user-held passphrase using browser cryptography. Never embed a secret key in source code.
- Provide export, import, restore preview, duplicate detection, and a post-restore integrity summary.
- Warn users that clearing browser data, losing the device, or uninstalling/resetting the browser can destroy local records unless an external backup exists.

### Synchronisation gate

Do not claim multi-user cloud sync in local-only mode. Before enabling sync, verify a genuinely free provider and document quotas, payment requirements, availability, data location, access controls, backup/export capability, and account recovery. Sync must include conflict detection, immutable operation IDs, retry-safe writes, and a visible unresolved-conflict queue. Do not silently overwrite a newer record.

### Security boundary

A local-only PWA cannot enforce trustworthy per-user permissions against someone with access to the same unlocked device/browser profile. Encryption at rest protects exported backups and can reduce exposure, but does not replace authenticated server-side access control for shared multi-user operation. Do not put real sensitive records into a prototype until its security limitations are accepted and documented.

## 8. Navigation and user experience

Phone-first navigation with separate pages/tabs:

- Dashboard
- Members & Officers
- Meetings
- Decisions & Actions
- Correspondence
- Documents
- Projects & Activities
- Finance
- Assets
- Visitors & Stakeholders
- Reports
- Backup, Restore & Settings

Use full-width record cards on phones, searchable registers, clear status labels, confirmation screens for consequential actions, and printable reports. Avoid long mixed pages and horizontal scrolling. Show the signed-in user's name, role, and access status. Never show a success message until the save operation has actually completed.

## 9. Implementation sequence and acceptance gates

**Stage A — Foundation**
- Separate interim source directory and app shell.
- Navigation, responsive design, manifest/service worker review.
- No live data, no cloud credentials, no database changes.

**Stage B — Record definitions**
- Define validation, required/optional fields, reference numbering, relationships, and statuses for each module.
- Review permissions and sensitive fields.
- Build sample data clearly marked as synthetic test data.

**Stage C — Local data layer**
- IndexedDB schema and migrations.
- Save/reload, validation, export/import, encrypted backup/restore.
- Device-loss and recovery warnings.

**Stage D — Module implementation**
- Governance and record registers first.
- Documents and projects next.
- Finance only after separation-of-duties tests pass.
- Assets and visitors/stakeholders.
- Reports and print layouts.

**Stage E — Security and quality tests**
- Role visibility and denied-action tests.
- No self-approval tests.
- Offline/reload/restart tests.
- Backup corruption, wrong-password, restore, duplicate and conflict tests.
- Mobile layout, accessibility, and browser compatibility.
- No real field data until tests and governance review are complete.

**Stage F — Free sync evaluation**
- Compare only genuinely free options.
- No project creation or service activation without checking cost and user approval.
- If no secure zero-cost option meets requirements, retain local encrypted mode and explain the limitation.

## 10. Out of scope until separately approved

- Connecting to either existing Supabase project.
- Importing real member, finance, research, or personal data.
- Collecting community research data.
- Public access to confidential records.
- Paid services or payment-card registration.
- Merging interim work into the complete system.
- Treating a Git branch as a database backup.

## 11. Current baseline

At the time this blueprint is introduced, the interim branch points to the same source baseline as the preservation branch (commit `43c2f743046a485dada93ea92ee48ebab593f323`). This is a branch-level source-code reference only. This blueprint is the first interim-specific design artifact; no database or deployment changes are authorised by it.
