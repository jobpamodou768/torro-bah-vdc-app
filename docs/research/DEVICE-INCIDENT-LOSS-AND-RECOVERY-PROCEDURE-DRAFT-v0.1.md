# Research Device Incident, Loss and Recovery Procedure — Draft v0.1

**Status:** operational procedure for VDC review and approval  
**Scope:** Torro Bah VDC Research & Statistics device registrations and encrypted offline queue  
**Release boundary:** this procedure does not authorise respondent-data collection, fieldwork, deployment or a change to existing governance authority.

## 1. Purpose

Provide a controlled response when a research device is lost, stolen, damaged, suspected compromised, shared unexpectedly, or appears to have lost its local encrypted data. The procedure protects participants, prevents unauthorised sync, preserves evidence and makes the limits of recovery explicit.

This is a draft for review by the VDC's authorised governance officers. The VDC must approve its responsible officers, reporting channels, response deadlines and retention periods before operational use.

## 2. Non-negotiable safeguards

1. Do not ask anyone to disclose a password, private key, recovery phrase or device unlock code to an officer or support person.
2. Do not copy private CryptoKeys, decrypt a queue manually, bypass device approval, or weaken encryption to recover data.
3. Do not reactivate a lost, stolen or suspected-compromised device merely because it is later found. Keep it revoked until an authorised review determines whether it may be safely re-enrolled.
4. Do not treat a local queue count as proof that all records were synchronised. Only a verified server receipt is evidence of accepted sync.
5. Do not delete or reset browser storage, uninstall the PWA, clear site data, or factory-reset a device while unsynchronised records may remain, unless containment requires it and the incident authority records the consequence.
6. Never put participant names, contact details, answers, consent evidence or other direct identifiers in incident tickets, ordinary email, chat or screenshots.
7. No one may approve their own replacement-device request or key-rotation successor. Independent approval remains mandatory.
8. A device incident does not grant fieldwork permission. Collection remains subject to the existing study, instrument, assignment, consent and fieldwork authorisation controls.

## 3. Incident categories

| Category | Examples | Immediate posture |
|---|---|---|
| Lost or stolen | Device cannot be located; theft suspected | Treat as compromised; request prompt revocation |
| Suspected compromise | Malware, unauthorised access, device shared, unusual account activity | Stop use; isolate from networks where safe; revoke |
| Damaged or inaccessible | Device will not boot or browser profile cannot be opened | Preserve device; do not reset or repair in a way that wipes storage |
| Missing local key | Queue exists but the corresponding key record is missing | Fail closed; do not generate a replacement key for that queue |
| Browser-profile/storage loss | IndexedDB or the browser profile has been cleared or evicted | Treat local-only unsynchronised data as potentially unrecoverable |
| Sync uncertainty | Request timed out or receipt not visible | Use the supported receipt-recovery flow; do not manually resubmit or delete queue data |

## 4. Immediate response

The device user or reporting officer should:

1. Stop research work on the affected device.
2. Record the incident time, device label/ID if known, assigned officer, study reference and a short non-identifying description.
3. Report through the VDC-approved incident channel to the designated device manager and Secretary General. For suspected participant exposure, escalate immediately to the VDC authority designated for privacy/ethics incidents.
4. If the device is online and still accessible, sign out or lock the Research workspace using the normal controls. Do not attempt to inspect participant answers.
5. Do not attempt repeated unlocks, key regeneration, database repair, browser reset or reinstall.
6. Preserve the device and any relevant non-sensitive system information. Do not take screenshots that reveal participant records.

If theft or active compromise is suspected, the designated authorised device manager should promptly revoke the device registration through the approved administrative workflow. Revocation prevents future authorised sync; it does not remotely erase data already stored on the device.

## 5. Triage and evidence

The incident manager records only the minimum information required:

- incident reference and report time;
- device registration ID and assigned user, where known;
- VDC and study reference (not participant identity);
- incident category and suspected exposure window;
- last known successful server receipt reference/time, if available;
- approximate queue count/status as shown by the application, if safely accessible;
- revocation decision, decision-maker and timestamp;
- whether the device may have been physically accessed by another person;
- recovery/replacement decision and independent approver;
- final disposition and closure authority.

Do not infer that unsent records were accepted. Distinguish:
- **server accepted:** a valid, verifiable server receipt exists;
- **locally queued:** encrypted item exists but no accepted receipt has been verified;
- **unknown:** device or storage is inaccessible and the state cannot be established.

## 6. Unsynchronised data and recovery limits

The offline queue is encrypted and bound to non-extractable browser-held key material. This design intentionally avoids plaintext key escrow.

- If the original browser profile and its required key material remain intact, the supported application may be able to resume sync after the device and user are re-authenticated and all server-side permissions remain valid.
- If a queue item was accepted by the server but the response was lost, use the application's signed receipt-recovery path. Do not send a new batch ID or manually recreate the original batch.
- If encrypted queue rows remain but the matching local key is missing, the application must fail closed. Do not mint a replacement key for the same queued ciphertext.
- If the browser profile, IndexedDB database or device is permanently lost before sync acceptance, the encrypted local-only records may be unrecoverable. Do not promise recovery and do not bypass encryption.
- If a record is confirmed accepted on the server, use the authorised server-side record and receipt under the applicable access controls. A receipt does not by itself establish that a study is ready for analysis or publication.

The VDC's authorised governance body must decide whether a missing unsynchronised record can be recollected under a newly authorised fieldwork process. Do not silently reconstruct, guess or fabricate participant answers.

## 7. Replacement device

A replacement device must be treated as a new device, not a clone of the lost device:

1. Confirm the old device's revocation status.
2. Confirm the user's account, VDC membership, current study assignment, fieldwork authorisation and collection permission independently.
3. Enrol the replacement device using fresh signing and agreement keys.
4. Require proof of possession and independent device-manager approval.
5. Do not copy private keys or local IndexedDB databases from another device.
6. Reconcile accepted server receipts and the incident's known unsynchronised/unknown items before any new collection is considered.
7. Keep collection disabled until the normal governance and fieldwork gates independently permit it.

## 8. Closure checklist

An incident may be closed only when the authorised incident manager records:

- [ ] affected device status and revocation decision;
- [ ] whether any participant information may have been exposed;
- [ ] last verified server receipt and unresolved local/unknown queue state;
- [ ] preservation or lawful disposition of the original device;
- [ ] replacement-device approval, if applicable;
- [ ] decision on any missing data, made by the authorised VDC authority;
- [ ] required privacy/ethics escalation and follow-up;
- [ ] corrective actions, responsible officers and due dates;
- [ ] closure approval by an officer other than the person whose device or action is under review, where practicable.

## 9. Required operational readiness before adoption

Before this procedure is approved for use, the VDC should identify and document:

- primary and alternate device managers;
- incident reporting channel and after-hours escalation;
- who may request and who may approve device revocation;
- privacy/ethics incident lead and notification obligations;
- approved incident log location and access restrictions;
- retention and secure disposal rules for incident records;
- training for enumerators and device managers;
- supervised drills for lost device, revoked device, interrupted sync, lost browser profile and replacement enrolment.

These are governance choices for the VDC to approve; this draft does not assign new powers or change existing roles.

## 10. Approval record

| Approval item | To be completed by the VDC |
|---|---|
| Reviewing authority | |
| Approved by | |
| Approval date | |
| Effective date | |
| Primary device manager | |
| Alternate device manager | |
| Privacy/ethics incident lead | |
| Next review date | |
| Resolution/minute reference | |

**Important:** This is a draft operating procedure. It does not prove that physical Android recovery drills or live Supabase integration have passed. The Research module remains a development-only system; real respondent data and fieldwork remain disabled pending separate technical, ethical and governance acceptance.
