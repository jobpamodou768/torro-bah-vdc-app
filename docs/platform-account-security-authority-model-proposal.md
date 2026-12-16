# Proposed platform-wide account authority model

Status: design proposal for review; no authority or permission has been granted by this document.
Date: 2026-12-16

## Governing principle

A VDC controls its own membership, officer appointments, delegations, VDC records and VDC-level access decisions. The software operator controls platform account security and service integrity. These powers must remain separate.

A VDC Chairperson, Secretary General, System Administrator or other VDC officer must not be able to globally suspend or deactivate a person's platform account merely because of a dispute, role change or membership decision in that VDC.

## Recommended authority separation

### A. VDC-controlled decisions

Authorised officers under that VDC's approved governance rules may:
- approve, reject, suspend or revoke membership in their own VDC;
- appoint, end or suspend officer assignments in their own VDC;
- create, amend or revoke delegations in their own VDC;
- approve, suspend or revoke devices and enumerator assignments for their own VDC research activities.

These actions must not change the person's global platform account status or affect unrelated VDC memberships.

### B. Platform security administration

A separately defined Platform Security Administrator role may:
- place a temporary global security hold when there is credible account compromise, credential abuse, automated attack, legal restriction or serious platform-wide misuse;
- revoke platform sessions/refresh credentials through a trusted server-side Auth Admin path;
- investigate and record the incident without gaining permission to browse the user's VDC business records;
- restore the account after the hold is resolved, subject to current VDC membership/role states.

A global hold must require a reason, incident/reference number, actor, server timestamp, scope, evidence reference and review deadline. The user should receive a safe notice unless doing so would create a documented security or legal risk.

### C. Permanent deactivation

Permanent deactivation is a high-impact platform action. Recommended controls:
- use a distinct workflow from temporary suspension;
- require a documented basis and a second review by another authorised platform-level administrator where the platform has more than one;
- where there is only one platform owner/administrator, record that fact and require a delayed finalisation or an independent documented review path rather than inventing a second approver;
- preserve all VDC-owned records and audit evidence;
- provide a controlled appeal/review process;
- make reactivation an explicit new decision, not an automatic expiry of a timer.

This is not a VDC governance decision and must not be triggered by ending a VDC role or membership.

## Recommended emergency and appeal rules

- A credible account compromise may justify immediate temporary suspension by an authorised platform security administrator.
- Temporary suspension must have a review deadline and must not silently become permanent deactivation.
- Affected users may request review through a limited platform support/appeal channel.
- Appeal access returns only their own account status, reason where safe, and case progress. It does not restore access to finance receipts, VDC documents, reports, device metadata or other VDC records.
- VDC membership/role appeals remain with the relevant VDC governance process.
- All platform-level actions are append-only audited and independently reviewable.

## Separation from the software owner's business role

Owning the software business does not automatically confer permission to read VDC-owned records. Platform security administration should operate on account security metadata and service integrity only. VDC data access requires a separate, authorised support or legal process, logged and scoped to the minimum necessary.

## Implementation gates

Before adding any platform-wide account lifecycle RPC:
1. Confirm the platform-level administrator appointment and recovery model.
2. Define who can place a temporary hold, who can permanently deactivate, and who can review an appeal.
3. Define notice, review deadlines, evidence retention and legal exception handling.
4. Define the trusted Auth Admin execution environment and outbox/retry mechanism.
5. Test global account hold separately from VDC membership/role/device revocation.
6. Keep all actions disabled until those authorities and tests are approved.

No database migration, account status, Auth user, session, role, permission, VDC membership or record was changed by this proposal.
