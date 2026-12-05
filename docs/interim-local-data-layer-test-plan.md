# Local data layer — development notes and test plan

## Current implementation

The interim app now loads `interim-app/db.js`, which creates a browser IndexedDB database named `torro-bah-interim-records` at schema version 1.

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
2. In the console, run `await TBRecords.status()`; confirm version 1, expected stores, `mode: "local-only"`, `encrypted: false`, and `syncEnabled: false`.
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
