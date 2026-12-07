# Interim Torro Bah VDC app — release-readiness checklist

Status: **NOT APPROVED FOR REAL VDC DATA OR OPERATION**

Branch: `interim/torro-bah-record-keeping-app`

This checklist applies only to the standalone interim record-keeping PWA in `interim-app/`. It does not approve, replace or describe the complete multi-VDC VDC Management System or its research branch.

## 1. Current source-level review

| Area | Current finding | Release status |
|---|---|---|
| Register coverage | 33 local object stores are defined, including handovers; finance and reserved stores remain locked/empty | Source reviewed |\n| Torro Bah identity | Official crest is used for the interim app icon, header and printable aggregate reports | Source reviewed; Android launcher display pending |
| Record validation | Schema validation and protected system metadata are implemented | Source reviewed |
| Cross-register integrity | Supported parent/child links are checked during create/update and restore | Source reviewed |
| Draft editing | Only records with internal `draft` status can be edited through the draft API | Source reviewed |
| Local activity history | Create/edit events are stored transactionally with record changes | Source reviewed; not tamper-proof |
| Database upgrades | Version 5 migration is additive and repairs missing indexes without intentionally replacing existing stores | Source reviewed; browser migration test pending |
| Backup structure | Exports and previews account for all 33 stores; finance and reserved stores must be empty | Source reviewed |
| Historical backup layouts | Version 2 and 3 layouts have compatibility paths that add newer registers empty | Populated synthetic tests added; browser execution pending |
| Restore safeguards | Restore requires an empty database, validates identity, metadata and links, and uses one multi-store transaction | Source reviewed; browser execution pending |
| Encrypted export | AES-256-GCM with PBKDF2-HMAC-SHA-256 key derivation is implemented | Browser/device testing pending |
| Offline app shell | Service worker cache is version 34 and includes the official Torro Bah crest | Source reviewed; offline device test pending |
| Finance | Finance data entry and finance restore are blocked | Locked; not a finance module release |
| User access/security | No user accounts, sign-in, server-side permissions, per-user access or encryption at rest | Blocking |
| Files/evidence | Document and evidence registers hold metadata only; no file upload or authenticity verification | Blocking for document workflow |
| Synchronisation | No cloud sync or multi-device conflict handling | Not implemented |

## 2. Required tests before any pilot

- [ ] Execute the browser integration harness on a supported HTTPS or localhost origin in a **fresh disposable browser profile**.
- [ ] Confirm the harness completes all phases, including populated version-2, version-3 and prior version-4 historical backup restore scenarios.
- [ ] Confirm the test harness removes only its disposable test database at completion. Never run it in a profile containing records that must be kept.
- [ ] Test encrypted backup creation, actual file download, non-zero file size, preview, wrong passphrase, tampered file and interrupted/truncated file.
- [ ] Test restore on a separate empty browser profile and compare record counts, key fields, IDs, references and linked-record relationships.
- [ ] Test restore failure/transaction rollback and confirm no partial records remain.
- [ ] Test migration from representative older IndexedDB versions with populated synthetic records and confirm all existing records/indexes remain.
- [ ] Test on the supported Android browser/device matrix, including app installation, relaunch, storage persistence, offline shell and recovery after device/browser restart.
- [ ] Test the handover register create/list/validation path using synthetic records.\n- [ ] Test small-screen layout, keyboard navigation, readable error messages and all save/validation feedback.
- [ ] Verify that no finance write or restore path is available and that the interface consistently describes finance as locked.

**Execution note:** source syntax checks are not browser tests. Until the boxes above are completed and results recorded, no browser, Android, encrypted-file round-trip or real-world recovery claim may be made.

## 3. Security and governance release blockers

The following are mandatory before real membership, personal, governance-confidential, research or financial records are entered:

- [ ] Individual authenticated accounts and secure session expiry/revocation.
- [ ] Server-side authorisation on every protected read and write; client-side hiding is not sufficient.
- [ ] Per-VDC tenant isolation with negative cross-VDC access tests.
- [ ] Appointment history and least-privilege role/permission assignment.
- [ ] Secure account recovery and administrator safeguards.
- [ ] Encryption in transit and at rest, including protected document storage.
- [ ] Server-side audit history that records authenticated actors and cannot be silently changed by ordinary users.
- [ ] Tested backup/restore, recovery and device-replacement procedures.
- [ ] Formal workflow and separation-of-duties tests before submissions, verification, approvals or rejection are enabled.
- [ ] Privacy review, retention rules, operator guidance and VDC approval for the intended data use.

The present local audit history is not tamper-proof and does not authenticate the person using the device. Privacy classification labels are descriptive only and do not restrict access.

## 4. Zero-cost and service constraints

No paid-capable service, paid API, subscription, trial-to-paid resource, hosted CI service with possible charges, new Supabase project or billable cloud resource is approved by this checklist. Any future hosting/backend proposal must first document its free-tier limits, payment-method requirements, expiry behavior, storage/bandwidth caps, backup/export options and the risk of accidental billing. Obtain explicit approval before activating anything that could incur a charge.

## 5. Repository and deployment caution

The repository's root `README.md` describes an older prototype and its localStorage-based design. It is not an authoritative guide to this interim app. The interim PWA source is under `interim-app/`; use the branch named above and verify the deployed URL and commit before testing. Do not assume that a root/default-branch deployment is the current interim app.

The interim app is separate from the full multi-VDC system and research foundation. Do not merge, replace or discard that work as part of an interim release.

## 6. Release decision

**Current decision: development preview only.**

The source-level safeguards and expanded synthetic historical-backup test cases are useful progress, but the browser integration suite has not yet been executed. The live IndexedDB is unencrypted, shared-device access is not controlled, finance is locked, document files are not stored, and multi-user/server security is absent.

Use synthetic data only. Do not collect real VDC records, conduct real-data fieldwork, rely on this app as the official VDC record, or treat its local statuses as formal approvals. Do not clear browser storage or reset a device containing test records that must be retained until a separate backup has been verified.

Review this checklist again after browser/device tests and after every material security, storage, migration or workflow change.
