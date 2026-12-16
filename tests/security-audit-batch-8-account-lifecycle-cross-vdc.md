# Security audit batch 8 — account lifecycle and cross-VDC access

Date: 2026-12-16
Environment: Torro Bah Finance Preview (read-only catalog inspection)
Branch: `finance/runtime-verification-mainline`

## Scope

Grouped review of account suspension/deactivation controls, authenticated table grants, selected cross-VDC read policies, and current PR validation state. No live rows were queried or changed. No migration, policy, grant, Auth user, token, or session was changed.

## Account lifecycle findings

- `user_accounts.account_status` is constrained to `pending`, `active`, `suspended`, or `deactivated`.
- Authenticated has SELECT only on `user_accounts`; no authenticated INSERT, UPDATE, or DELETE grant was found. The row-level SELECT policy permits a user to read their own account row, or authorised officers to view pending accounts through `can_view_pending_user_account`.
- In the public schema, the only function source found containing `UPDATE public.user_accounts` is `approve_user_account(target_user_id)`, which performs the pending-to-active approval transition. No public-schema account suspension/deactivation RPC or corresponding public account-status update function was identified by this catalog scan.
- `service_role` and `postgres` have table UPDATE privileges. This permits trusted server/admin operations but does not itself demonstrate a controlled suspension/deactivation workflow.
- No trigger was found on `user_accounts` for account status history/session revocation. Member status history triggers exist on `members`, not on `user_accounts`.
- This is a lifecycle completeness gap, not evidence that a user can directly deactivate another account. The hosted Auth ban/session/refresh-token behaviour is untested.

### Required design and acceptance tests

1. Provide an auditable, authorised account suspension/deactivation workflow with actor, reason, timestamp, target account, VDC scope and before/after status.
2. Define the policy for immediate loss of all VDC access versus any narrowly retained personal receipt/archive access. Apply the same rule consistently across finance, documents, reports, membership, research, storage and receipts.
3. Ensure deactivation/suspension invalidates or blocks existing access tokens and refresh sessions according to a documented, tested policy; test token already issued, refresh, new sign-in, and reactivation.
4. Test role changes, membership suspension, and account deactivation separately; they are distinct lifecycle events.
5. Ensure administrative/service-role paths also create immutable status-history/audit evidence and cannot silently bypass VDC ownership rules.

## Cross-VDC and deactivated-owner policy observations

- Core permission-based read paths for member administration, officer reports, documents and research use VDC-scoped permission/member helpers. The reviewed permission helpers require an active account, approved membership and matching VDC/active assignment. Cross-VDC access still requires hosted JWT/PostgREST acceptance.
- `financial_transactions` SELECT includes a creator-identity exception (`created_by = auth.uid()`) in addition to VDC finance-permission branches. Similar creator-linked exceptions exist for ledger entries, transaction approvals and postings.
- These identity-only branches do not independently assert active account and approved membership. A deactivated user holding a still-valid JWT may therefore retain access to their own finance-linked rows through these branches. This is a confirmed policy-expression gap; hosted exploitation with a valid JWT was not attempted.
- The same concern must be checked for action receipts and any other actor/recipient identity exceptions. The previously inspected receipt policy includes actor/recipient identity visibility.
- Officer report SELECT requires VDC `view_reports` permission and applies confidentiality restrictions. The known report UPDATE draft policy still allows the creator to update all granted columns while status is `draft` or `needs_clarification`; reviewer metadata and confidentiality are not column-protected. This remains a separate high-priority integrity/confidentiality blocker from Batch 4.
- Document SELECT is VDC permission- or approved-member-scoped, including category-specific governance and finance evidence rules. Research study/device reads are VDC permission- or exact-owner-scoped. No live user or research records were read.

## Current PR validation snapshot

- PR #186 is open, draft, unmerged; latest observed head: `b1ed82146a55afddd119cae03987ad77c649e48a`.
- PR metadata now reports `mergeable: true` (previously false). This is only GitHub's mergeability calculation, not approval to merge.
- Six pull-request workflow runs on that head completed successfully: public membership-card privacy regression, officer-vacancy SECURITY DEFINER search_path regression, approved-member account-provisioning regression, Supabase migration-version guard, research trigger privilege guard, and CodeQL security analysis.
- Combined commit status endpoint returned no status entries. Hosted Auth/JWT/PostgREST/RLS acceptance and independent review remain outstanding.
- The public QR privacy migration is still not applied to Preview; Preview must not be described as fixed until the migration is explicitly authorised, applied, and hosted response/UI are verified.
- No paid Supabase branch has been created.

## Severity and release decision

| Finding | Severity | Evidence | Release effect |
|---|---|---|---|
| Public QR response still exposes member name and membership number in Preview | Critical privacy blocker | Live function/grant catalog; branch regression passes only for intended migration behaviour | Block release until authorised deployment and hosted verification |
| Officer report author can alter reviewer metadata/confidentiality through broad UPDATE grant/policy | High integrity/confidentiality blocker | Live RLS policy and table grant inspection | Block release until column/workflow protection and runtime tests |
| Finance creator/receipt identity exceptions lack an independent active-account check | High access-control gap | Live policy-expression inspection; JWT exploitation untested | Block release pending consistent policy decision and hosted tests |
| No public controlled account suspend/deactivate RPC found; status changes depend on trusted service/admin path | Medium lifecycle completeness gap | Live function/grant/constraint/trigger catalog | Define and test auditable lifecycle and session invalidation |
| Hosted Auth/JWT/PostgREST/RLS and cross-VDC runtime acceptance not performed | High assurance gap | Explicitly unavailable test environment | Block production release |
| Research respondent ingestion/offline sync/publication not operational | Critical scope/release blocker for real-data research | Prior schema/gateway inspection | Do not authorise real-data fieldwork or public research publication |

**Decision:** Keep PR #186 in draft. Do not merge or deploy. Disposable PostgreSQL finance tests and passing GitHub workflows are valuable evidence, but they do not replace hosted authentication/RLS tests or remediation of the confirmed privacy, report-integrity and deactivated-owner access gaps.
