# Account, membership, role and session lifecycle — security contract

Date: 2026-12-16
Repository: jobpamodou768/torro-bah-vdc-app
PR: #186
Environment reviewed: connected Preview, read-only catalog inspection

## 1. Current schema evidence

The Preview catalog confirms:

- `user_accounts.account_status` permits `pending`, `active`, `suspended` and `deactivated`.
- `user_accounts` stores `member_id`, `approved_by`, `approved_at`, `status_reason`, `created_at` and `updated_at`.
- `account_status_history` stores `user_id`, `old_status`, `new_status`, `reason`, `changed_by` and `changed_at`.
- Authenticated users have SELECT only on `user_accounts`; no direct authenticated writes were found.
- `account_status_history` has an authenticated SELECT policy requiring VDC `approve_accounts` or `manage_accounts` permission. The inspected table grants to authenticated did not include direct writes.
- `approve_user_account(uuid)` is postgres-owned SECURITY DEFINER with pinned empty search_path. It rejects self-approval, requires an active approver with approved membership and `approve_accounts` in the same VDC, changes only pending to active, and appends an account-status history row.
- No public-schema controlled suspension/deactivation RPC or `user_accounts` status-history trigger was found in the catalog scan.
- Supabase Auth ban, already-issued JWT, refresh-token, re-login, and signed Storage URL behaviour has not been tested.

No user rows, sessions, tokens, credentials or personal records were read. No live schema or Auth configuration was changed.

## 2. Required lifecycle distinctions

These are separate state changes and must not be conflated.

| Event | Scope | Immediate effect | What remains |
|---|---|---|---|
| Account suspended | Whole user account | Deny all authenticated operational access across every VDC; stop refresh/new sign-in; disable collection/sync and privileged actions | No self-service VDC records or receipts during suspension. Preserve records for authorised officers, audit and a controlled appeal/export process. |
| Account deactivated | Whole user account, normally durable | Same access denial as suspension; revoke/ban Auth identity and active credentials; remove device trust | Historical records remain under VDC control and retention policy; no self-service access. Reactivation requires a new authorised decision. |
| Membership suspended/revoked | One VDC only | Remove that user's permissions and membership-scoped access in that VDC | Other independently approved VDC memberships remain unaffected; account itself remains active. A limited appeal channel may expose only that VDC membership decision. |
| Officer role expired/revoked | One role/assignment in one VDC | Remove that role's permissions, delegation and role-specific workflows immediately | Approved membership remains; member-level rights and other valid VDC roles remain. |
| Delegation revoked/expired | One delegated authority | Stop delegated actions immediately; invalidate outstanding delegated workflow use | Immutable decision/audit history remains visible only to authorised governance/audit roles and the affected parties through a limited appeal route. |
| Device revoked/expired | One device credential and assignment context | Deny new challenges, collection and sync; revoke device/key version; reject queued batches not accepted before revocation | Minimal owner/device history may remain readable only while the account and VDC access policy allow it; never retain active collection capability. |
| Enumerator assignment/fieldwork authorisation ended | One study/assignment | Stop collection and sync for that assignment; reject new submissions; handle in-flight batches under an explicit cutoff rule | Other VDC membership/roles and unrelated studies are unaffected. Consent withdrawal and records-retention duties continue. |

## 3. Default access rule

Adopt immediate revocation for operational data access:

- A suspended or deactivated account must not read finance transactions, ledger, approvals, postings, receipts, VDC documents, member records, officer reports, research metadata, device metadata or private Storage objects through ordinary authenticated access.
- Actor, recipient, creator, applicant, delegated-to and device-owner identity matches are not independent permission grants after global account suspension/deactivation.
- A person may appeal a decision through a separately controlled process. The appeal channel must return only the person's own decision, reason and permitted case status; it must not grant broad VDC table, finance receipt, document or device access.
- A member suspended in one VDC loses that VDC's operational access but does not lose other valid VDC memberships.
- Ending an officer role does not deactivate the account or erase approved membership.
- Revoking a device/delegation/assignment must stop the capability, not merely hide its history.

This is the fail-closed default for the implementation. If a future retention law or formally approved VDC policy requires a personal receipt archive, implement a separate, narrowly scoped archive endpoint with explicit columns, retention period, export logging and no access to ledger evidence or confidential attachments. Do not preserve the existing broad RLS identity exceptions as an accidental archive.

## 4. Authorised transition contract

Add narrowly scoped server-side lifecycle operations, not client-side table writes:

1. `suspend_user_account(target_user_id, reason)`
2. `deactivate_user_account(target_user_id, reason)`
3. `reactivate_user_account(target_user_id, reason)`

Each operation must:

- Require an authenticated actor and an explicit account-management authority policy. Cross-VDC/global account suspension authority must be defined centrally; VDC officers must not be able to globally suspend accounts outside their authority.
- Reject self-suspension, self-deactivation and self-reactivation.
- Require a nonblank, bounded reason and valid state transition.
- Lock the target account row `FOR UPDATE`; recheck actor authority and target state after acquiring the lock.
- Update `account_status`, `status_reason`, `updated_at` atomically with exactly one immutable `account_status_history` event.
- Record actor, target, old/new status, reason and server timestamp. Do not trust client-supplied actor IDs or timestamps.
- Be idempotent only where the documented contract explicitly says so; otherwise reject duplicate/illegal transitions.
- Use SECURITY DEFINER only when necessary, with owner, pinned search_path, fully qualified objects, restricted EXECUTE grants and a reviewed privilege boundary.
- Not rely on client-settable custom GUCs or caller-supplied bypass flags.
- Revoke/ban the Auth identity and refresh sessions through a trusted server-side Auth Admin path. If the Auth operation fails, the database status must still deny access; return an operational alert and retry safely rather than rolling back to active.
- Never expose service-role keys to the browser.

Account status change and Auth ban cannot be assumed to be one atomic transaction across Postgres and Supabase Auth. Implement an outbox/retryable administrative action or equivalent durable state machine, with a fail-closed database status and auditable completion/failure state.

## 5. RLS and Storage policy changes required

- Add active-account predicates to all identity-based operational SELECT branches, including finance creator, creator-linked ledger/approval/posting, receipt actor/recipient, research device owner, delegated-to and other operational identity exceptions.
- Add exact VDC membership checks to all VDC-scoped identity exceptions; do not replace current VDC permission branches with broad user ownership.
- For membership suspension, check the exact target VDC membership state rather than global account state alone.
- For role/delegation/device/assignment revocation, verify the exact active assignment/authority/device/fieldwork status on every RPC and relevant SELECT/INSERT path.
- Storage object reads must be denied when the account or exact VDC membership is inactive. Short signed-URL expiry is required; note that already-issued signed URLs may remain usable until expiry unless the storage provider offers a tested revocation mechanism. Do not claim instant signed-URL revocation without evidence.
- Do not revoke access to VDC-owned audit evidence merely because the individual actor is deactivated; VDC-authorised auditors and governance roles must retain the record.
- Retain immutability and audit trails; account deactivation is not a delete operation.

## 6. Required hosted acceptance matrix

Use synthetic test users, two synthetic VDCs, and disposable records only.

| Test | Expected result |
|---|---|
| Active user reads own permitted VDC records | Allowed only for current VDC permissions |
| Suspended account uses existing access JWT against all listed operational tables and Storage | Denied |
| Suspended account attempts refresh and new sign-in | Denied |
| Deactivated account attempts same operations | Denied |
| Suspended/deactivated account attempts finance creator/receipt actor/recipient exceptions | Denied |
| Account reactivated | Only current approved memberships and active roles restored; expired roles, revoked delegations/devices do not revive |
| Membership suspended in VDC A | VDC A access denied; independent VDC B access remains |
| Membership revoked in VDC A | Same; no access via old creator/receipt/device-owner branches |
| Officer role revoked | Role permissions denied; member rights remain where membership active |
| Delegation revoked during pending workflow | Further delegated decision denied; immutable past decision remains auditable |
| Device revoked with queued offline batch | New challenge/sync denied; batch acceptance follows cutoff rule and cannot bypass revocation |
| Enumerator assignment/fieldwork ends | Collection/sync denied for that assignment; other permissions unaffected |
| Concurrent suspend/reactivate requests | Row lock serialises; exactly one legal state transition/event per accepted operation |
| Auth Admin ban fails after DB suspension | DB/RLS still deny access; durable retry/alert recorded |
| Re-login after reactivation | Fresh session works only after approved reactivation; stale credentials do not regain old privileges |
| Signed URL issued before suspension | Behaviour measured; TTL/revocation limitation documented and bounded |

## 7. Current release decision

This is a design and implementation contract, not evidence that lifecycle controls have been implemented or hosted-tested.

- Confirmed: account status values, account-status history schema, authenticated write restriction, and the existing pending-to-active approval function.
- Not found: controlled suspend/deactivate/reactivate workflow and demonstrated Auth session invalidation.
- Not tested: existing JWT, refresh, new sign-in, signed URL, and role-by-role PostgREST access after each lifecycle event.
- No migration, Auth ban, user status, session, role, membership, device or permission was changed.

**Release status remains blocked.** Implement and test the lifecycle workflow on the PR branch with disposable fixtures first. Keep PR #186 draft and unmerged until hosted Auth/JWT/PostgREST/Storage acceptance and independent review pass.
