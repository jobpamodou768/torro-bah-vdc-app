# Local data layer — development notes and test plan

## Current implementation

The interim app now loads `interim-app/db.js`, which creates a browser IndexedDB database named `torro-bah-interim-records` at schema version 2.

The initial object stores cover:
- Members, officer appointments and committees
- Meetings, agenda items, attendance and minutes
- Resolutions and action items
- Correspondence, documents and document versions
- Projects, milestones, activities and progress updates
- Financial entries, payment requests, verifications, approvals and cashbook periods
- Assets, asset movements and maintenance
- Visitors, stakeholders and engagements
- Local audit events, a future sync queue and app metadata

The current API is exposed as `window.TBRecords`:
- `open()` — open or initialise the database
- `status()` — return database version, stores and explicit local-only/encryption/sync flags
- `addRecord(storeName, record)` — add a draft and a corresponding audit event in one transaction
- `getRecord(storeName, id)` — fetch a record
- `listRecords(storeName, options)` — list records, optionally filtered by status or VDC ID
- `updateDraft(storeName, id, changes)` — update a draft-like record and append an audit event
- `listAuditEvents(limit)` — read recent audit events

## Security limitations — important

This is a browser-local data foundation, not a secure multi-user database.

- IndexedDB is not encrypted by this module. The status API explicitly reports `encrypted: false`.
- Client-side checks are useful safeguards against accidental edits, but a user controlling the browser can bypass them. They are not server-enforced authorisation.
- Local audit events are not tamper-proof; someone with browser developer tools or device access can alter local browser data.
- There is no sign-in, multi-device sync, cloud backup, or access-control enforcement yet.
- Do not enter real personal, confidential, membership, research, or financial records.
- The finance edit lock in this client module is a preliminary guard only. The complete approval workflow requires independently enforced permissions and transaction rules before live finance use.

## Browser verification checklist

Run these checks in a clean test browser profile after serving the app over localhost or HTTPS:

1. Open the app and confirm the developer console has no script or IndexedDB errors.
2. In the console, run `await TBRecords.status()`; confirm version 2, expected stores, `mode: "local-only"`, `encrypted: false`, and `syncEnabled: false`.
3. Add a clearly synthetic member record with `await TBRecords.addRecord("members", {displayName:"SYNTHETIC TEST ONLY", vdcId:"TB-TEST"})`.
4. Fetch it by ID with `await TBRecords.getRecord("members", id)`; verify the record is returned.
5. List it with `await TBRecords.listRecords("members", {vdcId:"TB-TEST"})`.
6. Update a non-identity field with `await TBRecords.updateDraft("members", id, {notes:"Edited synthetic test"})`; verify updatedAt changes.
7. Confirm create and update actions appear in `await TBRecords.listAuditEvents()`.
8. Try to change `status` through updateDraft; it must reject the operation.
9. Try an unsupported/protected store such as `auditEvents` with addRecord; it must reject the operation.
10. Reload the page and confirm the synthetic record persists on that same browser profile.
11. Use browser offline mode and reload; verify the app shell and database module are cached. This tests shell availability, not cross-device sync.
12. Clear the synthetic test data only after confirming no real records were entered.

These are test instructions, not test results. Runtime browser tests have not yet been performed in this development session.

## Next implementation gates

1. Add schema validation and per-module field definitions.
2. Build forms and register screens that use this API.
3. Implement encrypted backup export/import with restore preview and integrity checks.
4. Add tests for database upgrades, malformed records, interrupted writes and restore failures.
5. Evaluate a truly free sync service only after checking current charges, quotas and access-control guarantees. Do not activate any service without the user's explicit approval.


## Additional checks for the register form stage

The app now has schema-driven local forms for Members, Meetings, Resolutions, Correspondence, Documents, Projects, Assets and Visitors. Finance entry remains deliberately disabled. The form layer uses `TBValidation`, and the database repeats validation before accepting a write.

Before marking this stage tested, manually verify in a browser:

- Each enabled register displays the fields and required markers defined in `interim-app/schemas.js`.
- Empty required fields are blocked.
- Over-length text and invalid choice values are rejected.
- Valid dates save; impossible calendar dates (for example, 31 February) are rejected.
- Negative and non-numeric amounts are rejected where numeric fields exist.
- A valid test record saves and appears in the local register list after refresh.
- Invalid records are not written and do not create a success message.
- Finance displays no data-entry form.
- The service worker installs and caches `schemas.js`; after an app update, the v4 cache is used.
- The app remains usable after a reload with network disabled, subject to browser service-worker support.

**Test status:** The actual `schemas.js` source was executed in an isolated JavaScript runtime and 17 schema/database-integrity assertions passed, including valid/invalid dates, required fields, choice validation, text length, negative amounts, whitespace-only required values, rejection of unknown/system fields, and finance workflow-field separation. A dependency-free Node test file is also committed at `tests/interim-schema-validation.test.js`, but that exact Node command has not been run under Node. Browser/IndexedDB form persistence, Android-device, offline, security and restore checks remain unexecuted. Continue using synthetic test entries only.


## Additional integrity hardening

The generic create operation now rejects caller-supplied system metadata (ID, timestamps, storage flags, VDC ID and generated reference). The schema validator rejects unknown/protected fields and treats whitespace-only required text as empty. Finance workflow state is represented as `workflowStatus` in the schema, separate from the database's internal draft status. This is still client-side local protection, not an enforceable finance approval workflow.


## Encrypted backup and restore implementation (experimental)

A browser-side backup module has been added. It uses PBKDF2-HMAC-SHA-256 (600,000 iterations) to derive an AES-256-GCM key from a passphrase of at least 12 characters. Each backup uses a fresh random 16-byte salt and 12-byte IV. The passphrase is not saved by the app. The encrypted envelope contains the ciphertext and cryptographic parameters; the complete local snapshot is encrypted.

Restore has two stages:
1. Decrypt and validate the selected file, showing a preview without changing local data.
2. Restore only if every local object store is empty. Existing local records are never overwritten by this restore path. Duplicate IDs and malformed store structures are rejected.

Important limits:
- This encrypts exported backup files; it does not encrypt the live IndexedDB database at rest.
- Losing the passphrase means the backup cannot be recovered.
- No merge/overwrite workflow is provided.
- Encryption, file handling, large-backup performance, interrupted restore, and empty-device restore have not yet been browser-tested. Treat this implementation as experimental; do not rely on it as the only copy of important records.
- Browser cryptography requires a secure context (HTTPS or localhost).


## Current validation results (2026-12-05)

- Schema validation: 17 assertions passed against the current schema source in an isolated JavaScript runtime.
- Backup cryptography: a local Node.js smoke harness using synthetic records passed encrypted export/preview/restore handoff, wrong-passphrase rejection, tampered-ciphertext rejection and minimum-passphrase checks.
- The committed scripts are `tests/interim-schema-validation.test.js` and `tests/interim-backup-crypto.test.js`.
- These checks do not prove IndexedDB restore atomicity, real browser file-download behaviour, PWA offline operation, or Android compatibility. Those remain mandatory manual/browser integration tests.


## Browser integration harness and draft-update correction

A disposable native-browser integration test page is available at `tests/interim-browser-integration.html`. It exercises the actual app modules in a browser with IndexedDB and Web Crypto, including record create/read/list/update, audit events, protected metadata, encrypted backup preview, wrong-passphrase and tamper rejection, restore into an empty database, populated-device restore refusal, duplicate IDs and transaction rollback after a structured-clone failure.

**Safety:** the harness deletes the database named `torro-bah-interim-records` before and after its run. Use only a fresh, disposable browser profile on localhost or HTTPS. Never run it in a profile containing any records you need.

A code-review defect was found and corrected in `interim-app/db.js`: `updateDraft` previously passed system-managed metadata into the business-field schema validator, which would reject ordinary updates. It now validates only business fields and rejects attempts to change IDs, timestamps, internal status, VDC ownership metadata, or storage flags.

The browser harness has been committed but has **not yet been executed** in this development environment. Browser persistence, real file download, offline service-worker behaviour and Android compatibility remain unverified.


## Local browser execution attempt — 2026-12-05

The browser integration harness was prepared and reviewed against the current database API. An attempt was made to execute it using the locally installed Chromium browser with a local test server and Playwright. The execution environment blocked navigation to both the local HTTP test page and file URL (browser returned `ERR_BLOCKED_BY_ADMINISTRATOR`). Running the page in an isolated `about:blank` context also denied IndexedDB access because that context has an opaque origin. Therefore **no actual browser IndexedDB integration result is claimed**.

The Node encrypted-backup smoke test was rerun and passed for the available local test module: encryption/decryption round trip, preview, wrong-passphrase rejection, ciphertext tamper rejection, restore handoff, and minimum passphrase validation. That local test uses a synthetic storage stub and a previously staged copy of the backup module; it is not a browser integration test and does not verify the latest app UI or browser file download.

### Required next execution

Run `tests/interim-browser-integration.html` from the interim branch on a trusted local HTTPS/localhost development server in a **fresh disposable browser profile**. The test deletes the database `torro-bah-interim-records` before and after execution. Do not use a profile containing any data to preserve. Capture the final pass/fail output, fix any failures, and rerun before enabling real-data use.

Still outstanding: browser persistence across an ordinary refresh, real encrypted backup file download/import, offline service-worker operation, Android browser compatibility, and end-to-end security/access controls. Finance entry remains disabled.


## Additional backup UI review

A static review found that changing the selected backup file or passphrase after a successful preview could leave the previous preview eligible for restoration. The backup UI now invalidates the pending preview whenever the file or passphrase changes, and it checks for changes that occur while asynchronous decryption/validation is running. This prevents a stale preview from being restored accidentally. Source-level checks confirm these guards are present; browser interaction testing is still pending.


## PWA shell review — 2026-12-05

A static review improved the service worker and install metadata:

- The shell cache is now versioned as `torro-bah-interim-shell-v7`; the cached asset list includes the app icon.
- Installation waits for the complete app-shell cache to be populated before activating the new worker.
- Old caches with the `torro-bah-interim-shell-` prefix are removed during activation.
- Same-origin app-shell requests use the cache first. Offline navigation requests that do not match a cached URL fall back to the cached `index.html`; unavailable shell assets return an explicit HTTP 503 response instead of an unhandled network failure.
- Non-GET requests and requests to other origins are not intercepted.
- A scalable Torro Bah VDC SVG icon is now referenced in the PWA manifest.

These are source-level changes only. The service worker has **not** been installed or exercised in a real browser after these changes. Confirm install, update, offline navigation, asset availability and Android home-screen appearance on localhost/HTTPS before treating PWA behaviour as tested. The SVG icon's rendering and installability must also be checked on target Android browsers.


## Finance write-path hardening — 2026-12-05

A further static review found that hiding the finance form was not enough: the local database API still exposed create and update methods for finance stores, and the previous preliminary lock inspected the internal draft status rather than the separate workflow status. The interim data layer now blocks create and update operations for all finance registers: financial entries, payment requests, verifications, approvals and cashbook periods. Restore also refuses a snapshot containing finance records. This is a preview-stage safety restriction, not a replacement for the complete system's independently enforced finance workflow.

The browser integration harness now includes synthetic checks for blocked finance create, update and restore paths. These tests are committed but have **not** yet been run in a real browser. Finance remains unavailable in the interim app until the complete separation-of-duties controls are implemented and tested.


## Backup and restore boundary review — 2026-12-05

Further static review strengthened the restore boundary:

- The database restore API now independently validates business fields for every schema-backed register before opening the write transaction. This prevents callers from bypassing the encrypted-backup preview and inserting malformed records through the exposed restore method.
- The encrypted backup module limits generated plaintext snapshots to 50 MB and rejects imported serialized backup content larger than approximately 51 MB before JSON parsing and cryptographic work.
- The browser integration harness now includes a synthetic invalid-schema restore test.

These changes are source-reviewed only. They do not establish that backup/restore works in a real browser, that local IndexedDB is encrypted, or that records are protected from other scripts or users with access to the same browser profile. Full browser integration remains a release gate.


The backup import screen also checks the selected file's reported size before reading its contents into memory. This complements the encrypted backup module's own serialized-input limit; both are still awaiting browser verification.

The encrypted-backup preview now also rejects a backup containing finance records, rather than allowing a preview to appear successful only for the database restore step to refuse it. This keeps the preview message consistent with the interim finance lock.


## Test-harness correction — 2026-12-05

Review of the rollback test found that its earlier synthetic failure used an unsupported business field, which caused schema validation to reject the snapshot before the IndexedDB transaction started. That did not exercise transaction rollback. The test now places a non-cloneable function in a synthetic audit-event record, a store without a business schema, so the failure should occur during the multi-store write after earlier store writes have been queued. The test then checks that the earlier member write was rolled back. This correction makes the test meaningful in design, but it remains unexecuted in a real browser.


## Linked-record integrity — 2026-12-05

The local data layer now checks selected record relationships on create and draft update, and validates those relationships independently before restoring a snapshot.

Enforced links:
- Officer appointment → existing member
- Agenda item, attendance, minutes, resolution → existing meeting
- Action item → existing meeting and/or resolution when those optional IDs are supplied
- Project milestone → existing project
- Progress update → existing project and/or activity when those optional IDs are supplied
- Asset movement and maintenance → existing asset
- Stakeholder engagement → existing stakeholder

The browser integration harness now includes negative tests for creating an officer appointment with a nonexistent member and restoring a snapshot with a broken meeting reference.

Limitations: this is client-side IndexedDB integrity, not a server-enforced constraint or multi-user security boundary. Optional links may remain blank. Generic document linkedRecordId is not type-constrained because it can refer to several record types. Deletion/cascade behavior is not yet implemented; there is currently no public delete operation. The new browser tests have not run because the current execution environment blocks local browser access. No pass is claimed.


## Record editability and reference numbering — 2026-12-05

- Draft editing now checks the record status before validation and checks it again inside the write transaction. Records whose internal status is not `draft` cannot be changed through `updateDraft`.
- New records receive a register reference using the schema prefix, UTC calendar year and six-digit sequence (for example, `MTG-2026-000001`). The next number is derived from existing references in that register inside the same IndexedDB read-write transaction, so simultaneous local creates are serialized by IndexedDB and restored references are considered.
- Create audit events now include the generated reference.
- Browser integration coverage was added for the generated meeting reference, rejection of editing a submitted record, and continuation of numbering after backup restore.

Audit limitations remain important: the browser-local audit store is not tamper-proof, has no authenticated actor identity, and can be modified by someone with access to the browser profile or developer tools. There is no submission/approval workflow or immutable correction/reversal workflow in this interim preview. The public data API exposes no delete operation, but this does not prevent direct local database manipulation. Browser execution is still pending; these are implemented safeguards and test cases, not verified runtime passes.


## Backup metadata and reference integrity — 2026-12-05

Both encrypted-backup preview validation and the database restore boundary now validate system metadata on schema-backed records: parseable creation/update timestamps, update time not preceding creation time, a nonblank bounded internal status, `localOnly: true`, and a string VDC identifier when present. Where a register reference exists, it must match that register's prefix/year/six-digit format and must be unique within that register. Missing references remain allowed for older local records created before automatic numbering was introduced; newly created records receive references.

The browser integration harness now includes restore rejection cases for duplicate register references and malformed update timestamps. These checks have not yet been executed in a real browser. This is local-file consistency validation, not authentication or proof that a record's status is authorised.


## Non-destructive IndexedDB upgrade — 2026-12-05

The local database schema version is now 2. The version-2 upgrade is additive: it keeps existing object stores and their records, creates any missing registers, and adds any missing non-unique lookup indexes (vdcId, status, createdAt, updatedAt, reference). It does not delete or recreate existing stores. The PWA shell cache was advanced to v8 so clients do not keep using a cached pre-migration database module.

The browser integration harness now seeds a synthetic version-1 database containing a legacy member record and an intentionally incomplete index set, then opens the current app and checks that the database upgrades to version 2, retains the legacy record, creates all 30 registers and repairs the expected indexes. This is a committed test case only; the browser runtime remains unexecuted in this environment. Future structural changes must use explicit, versioned, additive migrations. Never drop/recreate a register to change its structure.


## Backup file-size consistency correction — 2026-12-05

A review found that the previous export limit applied to plaintext snapshot size (50 MiB), while the import limit applied to the serialized encrypted file (approximately 51 MiB). Base64 encoding expands ciphertext, so a backup could be successfully exported and then rejected by the app's own import size guard.

The limits are now aligned around the actual encrypted backup file:
- Maximum serialized encrypted backup file: 50 MiB on both export and import.
- Maximum plaintext snapshot before encryption: 37 MiB, leaving room for Base64 expansion and JSON envelope overhead.
- Export checks the final serialized encrypted file size before returning it.
- Import rejects serialized files over 50 MiB in the cryptographic module; the file picker also checks the selected file size before reading it into memory.

This fixes the source-level limit mismatch. It does not prove that large-file encryption, Android memory use, browser downloads, or restore work in a real browser. The Node crypto smoke test and native-browser integration suite must be rerun against the latest committed source when an executable environment is available.