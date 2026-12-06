# Backup and recovery — operational safeguards

Status: development guidance for the interim local-only preview

## What is and is not protected

- The encrypted backup is a **full local-data archive**, not a privacy-filtered export. It includes all supported registers, saved field values, privacy-classification labels, correction proposals, evidence-reference metadata, document-version metadata and local audit events. Finance registers are disabled and must be empty; the reserved `syncQueue` and `appMeta` registers must also be empty because this preview has no supported sync-queue or app-metadata payload format. Any names, contact details, notes or confidential narrative entered into supported registers are included in the encrypted archive.
- Classification labels do not exclude records from backup. They are descriptive only and do not provide access control.
- The preview screen displays register counts and export date only; it does not display record names, contact details or narrative field values. This does not mean those values are absent from the encrypted file.
- Finance registers are locked and must remain empty. The backup validator rejects non-empty finance registers.

- Live records are stored in this browser's IndexedDB and are not encrypted at rest by the current app.
- The exported backup file is encrypted using AES-256-GCM. Encryption protects the exported file, not the live IndexedDB records on the device. A passphrase of at least 12 characters is required; the app does not store or recover it.
- There is no automatic cloud backup, cross-device synchronisation, or background backup.
- Exporting a file does not prove that the browser or Android device completed the download. The operator must verify the file in Downloads.
- Restore is allowed only into an empty app database. It does not merge records and must not overwrite existing local data.
- Losing the backup passphrase makes the encrypted backup unrecoverable.

## Recommended manual recovery routine (once browser testing is passed)

1. Open the app while the original device and browser data are still available.
2. Create an encrypted backup using a strong, unique passphrase.
3. Wait for the export feedback, then open Downloads and confirm the `.tbvdcbackup` file exists and has a plausible non-zero size.
4. Copy the encrypted file to a second, separate storage location controlled by the VDC (for example, a separate USB drive or another device). Do not rely on a single phone or one copy.
5. Keep the passphrase separately from the backup file, in a secure place accessible to the authorised custodian. Do not put the passphrase in the filename or in the same unprotected folder.
6. When safe to do so, test the backup by previewing it with the correct passphrase in a separate, empty browser profile/device. Do not test by restoring over the original device.
7. Confirm the previewed register counts and export date. Only treat the backup as useful after a successful test restore and record-count check.
8. Repeat backups after important meetings, resolutions, officer changes and other significant updates, and on a regular schedule agreed by the VDC.

## Lost phone or damaged device

If the original device is unavailable, install/open the same compatible app version on a replacement device or a clean browser profile, select the encrypted backup, enter the passphrase, preview it, and restore only after confirming the target app database is empty. Keep the original backup untouched. After restoration, check key registers and references before continuing work.

## Browser data cleared accidentally

If browser storage has already been cleared, the local records may be permanently lost unless a previously exported backup exists. Reinstalling the PWA does not recreate deleted IndexedDB records. Do not assume that browser sync, app reinstall, or the GitHub repository contains the user's local records.

## Current release blockers

- The app has not yet passed real-browser download, import, restore, Android, offline and device-replacement testing.
- Live IndexedDB remains unencrypted and accessible to someone with access to the browser profile/device.
- The app does not automatically remind the user to back up, track a verified backup date, or verify a downloaded file after browser handoff.
- The 50 MiB cap applies to the final encrypted backup file; the plaintext snapshot is limited to 37 MiB to allow for encryption envelope and Base64 expansion.
- Finance records remain blocked from creation and restore.

Until these gates are passed, this is a recovery design and experimental feature, not a dependable production backup service. Use synthetic test data only. Never share the backup as an ordinary document; anyone who obtains the file and passphrase can decrypt its full contents. Do not enter real or sensitive VDC data and do not clear the browser profile used for any test records you need.

## Interrupted and incomplete downloads

The app can request a browser download but cannot verify that the browser or device completed and saved it. The export message therefore instructs the operator to open Downloads and check that the backup file exists and has a non-zero size. The temporary download URL is retained for 60 seconds to reduce the risk of revoking it before a slower download handoff begins; this does not guarantee completion.

If a backup file is cut off, truncated or altered, AES-GCM authentication should reject it during preview rather than treating it as a valid backup. The browser test harness includes checks for a truncated JSON file, a truncated encrypted payload and a tampered payload. These checks still need to be executed in a real browser. Keep the original file untouched and create a fresh backup if a file fails preview.

## Backup preview relationship checks

The encrypted-backup preview validates the same supported cross-register relationships as restore before presenting counts. This includes officer appointments linked to members, meeting records linked to meetings, project records linked to projects, asset records linked to assets, and document versions linked to their parent documents. A broken relationship is rejected before restoration is attempted.

The current relationship map is mirrored in the database restore validator and encrypted-backup preview validator. It checks document versions → documents; officer appointments → members; agenda items, attendance, minutes and resolutions → meetings; action items → meetings and/or resolutions when those links are supplied; project milestones → projects; progress updates → projects and/or activities when those links are supplied; asset movements and maintenance → assets; and engagements → stakeholders. Correction proposals must point to an eligible original register record and matching reference. Evidence references must point to an eligible target record and matching reference, and any linked document-register record must exist. Version labels must be unique within each document after trimming spaces and ignoring case. These checks validate register references only: they do not prove that a physical document exists or that evidence is genuine.

## Additional restore validation

Restore and encrypted-backup preview now reject audit events that point to missing records, carry a mismatched reference, or name changed fields that are not defined by the target register schema. Reserved `syncQueue` and `appMeta` registers must remain empty in this preview; opaque payloads are rejected rather than silently accepted. These local audit entries still do not prove who performed an action and are not tamper-resistant.

## Restore failure handling

If a restore attempt fails, the app does not display a completion message. It clears the pending preview authorization and requires the backup to be previewed again before another attempt. The operator is instructed to inspect the local registers before retrying. The restore transaction is designed to commit all supported registers together or abort, and it refuses to overwrite any non-empty local register. These are source-level safeguards until the browser integration tests have been executed on supported browsers.


## VDC identity and wrong-VDC protection

New encrypted backups include an identity marker for Torro Bah VDC (Lower Baddib District, North Bank Region, The Gambia). The marker is inside the encrypted snapshot, so the preview checks it only after successful decryption and authentication. The restore layer independently checks the same identity and rejects records explicitly labelled with a different VDC ID.

Backups created before this identity marker was introduced can still be decrypted and previewed for counts, but restoration is blocked because their VDC ownership cannot be confirmed. A structurally valid backup is not, by itself, proof that it belongs to Torro Bah. This protection is specific to this single-VDC interim app; it is not a multi-tenant VDC selector or a substitute for server-side tenant isolation.


## Backup metadata integrity

The encrypted snapshot carries its own export timestamp and source database version. Preview and restore validate both values after decrypting and authenticating the file; the outer file envelope timestamp is not used as proof of when the data was exported. This helps identify the snapshot's own recorded export time, but does not prove that it is the newest backup available or that the device clock was correct when it was created. Compare the date and register counts with the VDC's backup log before restoring.


## Backup rotation and independent backup log

The interim app does not maintain a backup catalogue and cannot tell whether a selected file is the newest available copy. Keep the log outside the app and outside the same device as the records. A paper register is acceptable for this preview; a simple spreadsheet stored separately is also acceptable. Do not store passphrases in the log.

### Minimum operating routine

- Keep at least two verified copies in separate physical locations. Where practical, use two different storage media and keep one copy away from the phone used for data entry.
- Keep three generations where storage permits: the latest backup, the previous known-good backup, and an older recovery copy. Do not delete the previous known-good copy merely because a new export was requested.
- Create a new backup after important meetings, resolutions, officer changes or substantial register updates. If the app is used regularly, set a weekly backup day.
- Verify that the file appears in Downloads, has a non-zero size, and can be previewed with the correct passphrase. A successful preview checks encryption, structure, VDC identity and register counts; it does not prove that all records are correct.
- Periodically test restoration on a separate, empty browser profile or device using synthetic data or a controlled test copy. Never experiment on the only original copy.
- Record each backup attempt. Mark it **verified** only after file presence, file size, successful preview and identity/count checks have been completed. Mark it **restore-tested** only after a separate test restore and record-count check.
- Retain the last known-good backup until a newer copy has passed the same checks. If any copy fails, label it **failed — do not use**, preserve it for investigation if needed, and create a fresh backup from the original device if its records are still available.

### Independent backup log template

| Field | What to record |
|---|---|
| Backup reference | A unique log number, e.g. BK-2026-001 |
| VDC | Torro Bah VDC |
| Export filename | Exact filename including UTC timestamp |
| Export date/time | Timestamp shown in the decrypted preview |
| Source app/database version | Database version shown in preview |
| File size | Exact size shown by file manager |
| Copy locations | Separate physical locations; never record a passphrase |
| Custodian | Person responsible for checking each copy |
| Preview result | Pending / Verified / Failed |
| Restore test date | Date tested on a separate empty profile/device |
| Restore test result | Pending / Passed / Failed |
| Notes | Issues, replacement copy, or retention decision |

### Suggested rotation

Keep the newest three successful generations where practical. When a new backup has passed preview and a separate restore test, it may replace the oldest generation. Do not delete or overwrite the previous known-good copy before the replacement passes. This is a manual process; the app does not automatically rotate, retain, monitor or verify copies.
