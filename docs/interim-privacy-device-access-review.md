# Privacy, device access and permissions review

Review date: 2026-12-05
Branch: `interim/torro-bah-record-keeping-app`

## 1. Current security reality

The interim app is a local-only browser preview. It has no user accounts, sign-in, session management, device lock, role assignments, record-level permissions, server-side authorisation, or encryption at rest. Records are held in IndexedDB in the browser profile.

Anyone who can access the same unlocked device and browser profile may be able to open the app and inspect or change local records. A person with browser developer tools or access to the device profile may also bypass client-side checks or alter local storage. The existing audit events do not identify an authenticated actor and are not tamper-proof.

Therefore the current app cannot safely provide separate access to the Chairperson, Secretary General, Treasurer, Auditor, Assistant Secretary, PRO, Organisers or ordinary members. Hiding controls in the interface would not solve this.

## 2. Two distinct operating modes

### Mode A — restricted single-device demonstration

Permitted only for synthetic test records and demonstrations. Use a personally controlled device protected by its operating-system PIN/password and automatic screen lock. Keep the device physically secure. Do not share the unlocked browser profile. Do not enter real membership, contact, visitor, finance, research, disciplinary or confidential records. Keep verified encrypted backups separate from the device, but remember that backup encryption does not encrypt the live database.

This mode is not an approved production operating mode for VDC records.

### Mode B — authenticated multi-user VDC operation

Before this mode is enabled, the app needs an authenticated identity for each officer, server-side role and permission checks on every protected read/write operation, per-VDC data isolation, session expiry and revocation, secure account recovery, protected document delivery, server-side audit events, and tested backup/restore. Client-side UI visibility must only mirror server permissions; it must never be the security boundary.

Do not connect the interim app to either existing Supabase project or create a new hosted project as part of this review. A future backend choice must first be proven genuinely zero-cost, with quotas, expiry, payment-method requirements, storage limits, recovery and security reviewed. No paid-capable service may be activated without explicit user approval.

## 3. Proposed permission model for a future shared system

Use named user accounts and explicit permission assignments, not job-title assumptions alone. Apply least privilege and deny access by default. A VDC user must only access the VDCs to which they are assigned. Revoking an appointment or account must remove access promptly without deleting the historical records created by that person.

| Role | Intended default permissions |
|---|---|
| Chairperson | Governance oversight and authorised review; finance approval/rejection only within delegated limits |
| Secretary General | Membership and governance administration; independent finance verification, not finance approval |
| Assistant Secretary | Assigned secretarial and meeting work |
| Treasurer | Prepare and submit financial records; no self-verification or self-approval |
| Assistant Treasurer | Assigned preparation support; no independent approval unless separately authorised |
| Auditor | Read-only access to relevant finance and audit records; record audit findings |
| PRO / Assistant PRO | Approved public communications; no default access to confidential membership or finance |
| Organisers / committee officers | Only assigned group, activity and task records |
| Ordinary approved member | Only content explicitly approved for member access |
| System administrator | Technical maintenance; no automatic governance or finance approval rights |

Permissions must be granular enough to distinguish view, create, edit-draft, submit, verify, approve, reject, export, manage users and administer system settings. Sensitive fields and documents need their own access rules. Administrative access and permission changes must be logged.

## 4. Confidentiality classification

Every future document and sensitive record should have a classification such as:

- Public: approved for general public release.
- Member: available to authenticated members where the VDC has approved access.
- Internal: available only to assigned VDC officers or committees.
- Confidential: named authorised officers only, with access logged.
- Restricted financial: only officers whose role requires access for preparation, verification, approval or audit.

Do not assume a document is public because it concerns a community project. Personal contact details, identity records, disciplinary matters, private correspondence and financial evidence need tighter access.

## 5. Required technical controls before multi-user release

1. Individual accounts; no shared officer password.
2. Secure sign-in, session expiry, sign-out and account/session revocation.
3. Server-side authorisation for every record and file request.
4. Tenant/VDC isolation enforced by database policies and tested with negative cross-VDC tests.
5. Least-privilege role and permission assignments with effective dates and appointment history.
6. Strong account recovery that does not allow an unauthorised officer to take over another account.
7. Protected document storage; private files must not be exposed through guessable or public URLs.
8. Server-side audit events with actor identity, action, target, timestamp and relevant before/after evidence; audit access itself restricted.
9. Encryption in transit and provider-supported encryption at rest, plus safe key and backup management.
10. Tested backup, restore, account revocation, device loss, incident response and data export.
11. Finance separation-of-duties tests: preparer cannot verify or approve own request; Secretary General verifies only; Chairperson approves/rejects; Auditor audits independently.
12. Accessibility and low-connectivity behaviour tested without bypassing security when offline.

## 6. Device and privacy guidance for the current preview

- Keep the phone protected with a strong screen PIN/password and automatic screen lock.
- Do not leave the device unlocked or share its browser profile with another officer.
- Do not use public/shared phones or public computers for this preview.
- Do not enter real personal or confidential VDC information.
- Do not assume uninstalling the PWA deletes or securely erases IndexedDB; browser storage lifecycle depends on the browser and device.
- Do not clear browser data until a separate backup has been created and successfully tested.
- If the device is lost, assume local records may be accessible to whoever can unlock or extract the browser profile; the current app has no remote sign-out or remote wipe.

## 7. Decision and release gate

Keep the interim preview local-only and synthetic-data-only. Do not add a fake PIN screen, local role switcher or client-only access rules and call them security. Do not enable real multi-officer use until a zero-cost backend has been verified and server-side identity, authorisation, tenant isolation and audit controls have passed tests.

Finance entry remains disabled in the interim app. The complete VDC Management System remains separate and must not be merged with this branch or connected to its existing database projects by this review.

## 8. Outstanding verification

This review is based on source inspection and design. No penetration test, account/session test, server authorisation test, device-loss test or multi-user security test has been run. No real VDC data should be entered.

## 9. Interim classification labels — metadata only

The interim document, correspondence and evidence-reference registers use five descriptive labels:

- **Public** — intended for public release only after the VDC has separately confirmed that release is appropriate.
- **Member** — intended for authenticated member access in a future system; the current preview cannot limit viewing to members.
- **Internal** — intended for assigned officers or committees in a future system.
- **Confidential** — intended for specifically authorised people in a future system.
- **Restricted** — a high-sensitivity warning label. Do not use the interim preview to store restricted financial material or other sensitive content.

These labels describe intended handling; they do not grant, deny or restrict access. The current app has no user accounts, identity verification, role-based permissions, per-record access checks or protected document storage. Anyone who can access the browser profile may view locally stored records. The labels are not a substitute for encryption at rest or server-side authorisation.

The document and correspondence forms display a privacy warning. Evidence references also warn users not to enter confidential details. Record cards display the classification label with an explicit notice that it does not restrict access. Existing values remain valid; the new `member` value is additive.

### Required future enforcement

Before real confidential documents or member-only records are entered, implement and test authenticated individual accounts, VDC-scoped server-side authorisation, record- and file-level permissions, private object storage, secure file delivery, access/download audit events, revocation, encryption and backup recovery. Test that unauthorised users cannot read records or files by changing URLs, IDs or API requests. The interim preview must remain synthetic-data-only until those controls are available and independently verified.


## 10. Personal and governance register warnings

The interim app now adds a privacy warning when entering records in the members, officer appointments, attendance, minutes, resolutions, visitors, stakeholders, engagements, documents and correspondence registers. The warning explains that this preview must use synthetic test data only and that labels do not restrict access.

The members, officer appointments, attendance, minutes, resolutions, visitors, stakeholders and engagements registers also carry an optional **Privacy classification label** with the same five values: Public, Member, Internal, Confidential and Restricted. Document, correspondence and evidence-reference records retain their existing classification field. Saved record cards show the classification with an explicit notice that it is not an access restriction.

The classification is descriptive metadata only. It does not encrypt records, hide fields, enforce role access or prevent export. Do not enter real names, telephone numbers, private meeting matters, visitor contacts, stakeholder contacts or sensitive narratives into this interim preview. This work does not enable real-data use.
