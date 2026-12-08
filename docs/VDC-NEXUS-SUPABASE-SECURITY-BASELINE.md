# VDC Nexus — Supabase Security and Governance Baseline

**Audit date:** 2026-12-07  
**Environment inspected:** Active Preview project `Torro Bah Finance Preview` (`vnzqwjzqbijilppzanod`)  
**Method:** Read-only catalog, role-permission and Supabase advisor inspection. No penetration test and no changes to hosted schema, data, privileges or Auth settings.

## 1. Tenant and table foundation

- The active Preview project contains the VDC parent table `public.vdcs` and shared member, account, role, permission and assignment tables.
- Membership, finance, officer reporting, vacancy/notification, document, currency and receipt tables are present.
- Every public table returned by the current table inventory has Row Level Security enabled.
- RLS being enabled is not proof that every policy is correct. Policies, table grants, views, storage buckets, RPCs and foreign-key tenant boundaries must be tested separately.
- A few RLS-enabled tables have no policies. This can be a deliberate deny-by-default posture; do not add broad policies merely to silence an advisor.

## 2. Finance role mapping — observed in hosted Preview

The current role-permission mapping for the core finance permissions matches the approved separation-of-duties design:

| VDC role | Observed finance permissions |
|---|---|
| Treasurer | `create_payment_requests`, `manage_finances` |
| Secretary General | `verify_payments` |
| Chairperson | `approve_payments`, `reject_payments` |
| Auditor | `audit_records` |
| Assistant Treasurer | `post_financial_transactions` |

No additional core finance permissions were returned for these roles in the inspected mapping.

### Relevant database enforcement observed

- `record_financial_approval` requires an authenticated actor and prevents the requester from deciding their own request.
- Its verification stage requires `verify_payments`, accepts verification-stage decisions only, and disallows delegation.
- Its final-approval stage separately requires `approve_payments` for approval or `reject_payments` for rejection; rejection requires a written reason.
- `record_financial_transaction_verification` requires authentication, a pending-verification transaction, a different actor from the creator, and `verify_payments`.
- `record_financial_transaction_decision` selects `approve_payments` or `reject_payments` based on the decision.
- `can_post_financial_transaction` and `post_financial_transaction` require an approved, not-yet-posted transaction and recorded independent verification and approval. The creator, verifier and approver are disqualified from posting.
- Assistant Treasurer posting is permission-gated and conditionally allowed only when an eligible Treasurer is not available under the function's current rules. It is not a general posting bypass.

**Assessment:** The inspected permission mapping and key payment-request/transaction functions align with the agreed role separation at source level. This is not yet proof that every UI path, delegation edge case, RLS policy or real-user workflow passes. Add dedicated multi-user tests before release.

## 3. Account approval function

The inspected `approve_user_account(uuid)` function:
- requires authentication;
- prevents self-approval;
- requires an active account and approved membership for the approver;
- requires the target account to be pending and linked to approved membership;
- requires approver and target to belong to the same VDC;
- checks `approve_accounts` permission;
- records the status transition in account history.

The function is executable by `authenticated`, not by `anon`, in the inspected Preview project. Continue to test direct RPC calls with wrong-VDC and wrong-role users; never rely on hiding UI buttons.

## 4. SECURITY DEFINER function execution exposure

The Preview advisor currently reports 12 public-executable SECURITY DEFINER functions. Catalog inspection confirmed all 12 have `EXECUTE` available to `anon` through inherited/default grants.

### Five trigger functions

These are attached to database triggers and return the PostgreSQL `trigger` type:

- `log_vdc_officer_report_event()`
- `notify_members_when_officer_vacancy_filled()`
- `prevent_duplicate_vdc_officer_report()`
- `record_member_status_history()`
- `validate_officer_appointment_vacancy_link()`

They are not ordinary callable RPC functions. Their anonymous EXECUTE grant is unnecessary exposure and should be removed after confirming trigger behaviour in an isolated database.

### Six authenticated-context functions

- `can_view_pending_user_account(uuid)`
- `has_vdc_role(text, uuid)`
- `is_approved_vdc_member(uuid)`
- `resubmit_vdc_officer_report(uuid)`
- `review_vdc_officer_report(uuid, text, text)`
- `submit_vdc_officer_report(uuid)`

Source inspection shows these rely on the authenticated actor, VDC membership/permission, report ownership or workflow state. Anonymous calls should not be needed. Their current bodies fail closed when `auth.uid()` is null or no authorised actor can be resolved, but they should not be exposed as public endpoints.

### One potentially intentional public endpoint

- `verify_vdc_membership_card(text)`

The application has a public membership-card verification page, so anonymous execution may be intentional. However, the function returns the VDC name, member full name, membership number, membership status, verification status and issue timestamp to a caller holding the token. Review token entropy/unguessability, rate limiting, information minimisation and the VDC's approval of this disclosure before retaining public access.

### Recommended remediation — draft only

1. Revoke default `PUBLIC`/anonymous EXECUTE on the 11 non-public functions.
2. Explicitly grant only the required user-facing RPC functions to `authenticated`.
3. Keep trigger functions callable by no API role unless local trigger-runtime tests prove a different requirement; verify existing triggers continue to fire after ACL tightening.
4. Retain anonymous EXECUTE on membership-card verification only if its privacy and token controls are approved.
5. Test the exact grant matrix using anon, authenticated users from two VDCs, and service-role/backend execution where required.
6. Re-run Supabase advisors and inspect the resulting ACL catalog after the change.

No revocations or grants have been applied to the hosted project.


### 4.1 Exact ACL and trigger attachment recheck

A subsequent catalog query confirmed 12 SECURITY DEFINER functions with anonymous EXECUTE in the active Preview project. All are owned by `postgres` and have an empty `search_path` setting.

The ACL shapes are not all identical:

- Five trigger-bound functions have an explicit `PUBLIC` EXECUTE entry as well as `anon` and `authenticated` entries.
- Six authenticated-context helper/RPC functions have `anon` and `authenticated` EXECUTE entries but no explicit `PUBLIC` entry in their ACL.
- `verify_vdc_membership_card(text)` has `anon` and `authenticated` EXECUTE entries for the public QR-verification flow.

The five trigger-bound functions and their observed attachments are:

| Function | Observed trigger |
|---|---|
| `log_vdc_officer_report_event()` | `vdc_officer_reports.trg_log_vdc_officer_report_event` |
| `notify_members_when_officer_vacancy_filled()` | `vdc_officer_appointments.notify_members_when_officer_vacancy_filled` |
| `prevent_duplicate_vdc_officer_report()` | `vdc_officer_reports.trg_prevent_duplicate_vdc_officer_report` |
| `record_member_status_history()` | `members.members_record_status_history` |
| `validate_officer_appointment_vacancy_link()` | `vdc_officer_appointments.validate_officer_appointment_vacancy_link` |

The three report RPCs `submit_vdc_officer_report(uuid)`, `resubmit_vdc_officer_report(uuid)` and `review_vdc_officer_report(uuid,text,text)` are called by the active preview client. The `can_view_pending_user_account(uuid)` helper is referenced by the `user_accounts` SELECT policy, and `is_approved_vdc_member(uuid)` is referenced by the `vdc_documents` SELECT policy. The separate private-schema approved-member helper is referenced by vacancy/application policies. Do not remove authenticated EXECUTE from a helper used by an RLS policy without replacing the access path and testing it.

The current `verify_vdc_membership_card(text)` function returns card serial, VDC name, member full name, membership number, membership status, verification status and issue timestamp. The `membership_card_issues.verification_token` column is a UUID with `gen_random_uuid()` as its default, which provides a non-sequential token. This supports an unguessable-token design, but does not by itself establish rate limiting or justify every returned field. The separate authenticated card-detail RPC is permission-gated and returns additional private card details; keep that distinct from anonymous verification.

**Remediation implication:** do not issue a blanket `REVOKE EXECUTE ON ALL FUNCTIONS` or revoke authenticated access from all six helper/RPC functions. Draft a signature-by-signature allowlist: remove API-role execution from the five trigger functions; remove anonymous execution from the six helper/RPC functions while preserving authenticated access only where direct RPC or RLS evaluation requires it; and retain anonymous execution for card verification only after privacy and abuse controls are accepted. Test trigger firing and every affected RLS policy in an isolated clone before any hosted change.


### 4.2 Likely source of the anonymous grants

The checked-in officer-report foundation migration explicitly revokes EXECUTE from `PUBLIC` on the three report RPCs, then grants EXECUTE to `authenticated`. It does **not** explicitly revoke EXECUTE from the `anon` role. The current hosted ACLs show `anon=X` as a direct grant on those RPCs, so revoking only `PUBLIC` is insufficient for the ACL shape present in this project.

The checked-in public approved-member helper migration likewise revokes from `PUBLIC` and grants to `authenticated`, but does not explicitly revoke `anon`. The Preview catalog still shows an explicit anonymous grant on the helper.

This is a concrete source-level hardening gap: for Supabase API roles, explicitly revoke from `anon` as well as `PUBLIC` when a function is not intended to be anonymously callable. The separate draft SQL allowlist in `docs/sql-drafts/preview-security-definer-execute-allowlist.draft.sql` records a signature-specific remediation proposal. It has not been applied or promoted into the root migration chain.


### 4.3 The generic project uses a different membership-card verification model

The generic Supabase project has only one SECURITY DEFINER function with anonymous EXECUTE in the inspected catalog: `verify_vdc_membership_card(text)`. Its current definition looks up a SHA-256 hash of the supplied token and rejects tokens outside a 32–256 character length range. The active Finance Preview project instead stores a UUID verification token with a `gen_random_uuid()` default and compares its text form directly.

The function return columns and card table model also differ between projects. This is further evidence that the two projects are not interchangeable environments. Do not copy the Preview ACL migration or card-verification changes to the generic project without a separate schema and privacy review.

## 5. Other advisor findings

The current Preview advisor also reports:
- Leaked-password protection disabled.
- Multiple permissive policies on `members` and `user_accounts`.
- RLS enabled without policies on selected tables.
- Unindexed foreign keys and unused indexes.

Treat these as separate review tasks. Multiple permissive policies may be intentional combinations, but their combined effect must be tested. Performance warnings should be prioritised after access correctness. Do not add indexes or policies automatically without examining query and access requirements.

The generic Supabase project (`epijlomphuouyrucwcqg`) has its own separate advisor findings, including an anonymous membership-card verification function, authenticated account-approval execution and disabled leaked-password protection. Do not assume the two projects share identical schema or configuration.

## 6. Release gates

- [ ] Confirm the canonical development and production Supabase projects.
- [ ] Reconcile checked-in migrations against both hosted migration ledgers.
- [ ] Test finance roles and separation of duties with synthetic users across two VDCs.
- [ ] Test all public and authenticated SECURITY DEFINER function ACLs.
- [ ] Test trigger execution after any ACL changes.
- [ ] Review membership-card verification data disclosure and token generation.
- [ ] Decide and enable leaked-password protection after auth compatibility review.
- [ ] Test all RLS policies, grants, views and storage paths with positive and negative cases.
- [ ] Obtain independent security review before production release.

## 7. Explicit exclusions

This audit did not:
- change any Supabase project, migration, table, row, grant, policy, Auth setting or key;
- access member names, email addresses, passwords, or real research responses;
- post or alter financial transactions;
- enable research collection or grant research permissions;
- certify the application as production-ready.


### 4.4 Authenticated SECURITY DEFINER surface — follow-up review (2026-12-08)

The current Supabase security advisor also reports **38 SECURITY DEFINER functions executable by `authenticated`** in Preview. This count includes the 12 functions already discussed above; it is not 38 additional functions and is not, by itself, proof of a vulnerability. Many are intentional authenticated RPCs or RLS helpers. The correct control is a signature-by-signature allowlist, not a blanket revoke.

A fresh read-only ACL query confirmed that all 38 are owned by `postgres`; 12 are also executable by `anon`. Six functions have an explicit `PUBLIC` EXECUTE ACL entry: the five trigger functions listed in section 4.1 and `has_vdc_role(text, uuid)`. This corrects the earlier subsection 4.1 classification: `has_vdc_role` also has an explicit PUBLIC grant.

#### Confirmed authenticated callsites

Inspection of the active `preview/app-v80.js` confirmed direct client use of the core authenticated RPCs, including account approval, group-appointment decisions, finance account/actor labels, current-user permissions/role codes, membership-card details/history/issuance, finance approval/verification/decision/submission/posting, membership verification, officer appointment decisions, vacancy publication, officer-position application review, and officer-report submission/review. These functions must retain authenticated EXECUTE while their own server-side permission and tenant checks are independently tested.

#### Confirmed RLS-policy callsites

Read-only `pg_policies` inspection confirmed these helpers are used directly in policies and therefore require an authenticated execution path unless the policies are deliberately rewritten and re-tested:

- `can_view_pending_user_account(uuid)` — `user_accounts` SELECT policy.
- `is_approved_vdc_member(uuid)` — `vdc_documents` SELECT policy.
- `has_vdc_permission(text, uuid)` — membership, group, account-history, vacancy, and related VDC-scoped policies.
- `has_vdc_financial_permission(uuid, text)` — finance, documents, currency, and financial-evidence policies.
- `can_use_financial_delegation_for_action(uuid, uuid, uuid, uuid, text)` — `financial_approvals` INSERT policy.

Do not revoke authenticated EXECUTE from these helpers without first changing the policy path and testing positive and negative cases.

#### Internal helpers with no direct client or RLS callsite found

The source and policy scan found no direct call from the active preview client or RLS policies for:

- `can_use_financial_delegation(uuid, uuid, uuid, uuid)`;
- `can_use_financial_transaction_delegation(uuid, uuid, uuid, uuid, text)`;
- `has_active_vdc_role(text)`;
- `has_vdc_role(text, uuid)`.

The transaction-delegation helper is called by the SECURITY DEFINER transaction-decision function; `has_vdc_role` is called by the SECURITY DEFINER membership-verification function (and the active-role helper). Those nested calls execute in the SECURITY DEFINER owner's context. The current draft allowlist has therefore been extended to revoke API-role EXECUTE from these internal-only helpers while retaining owner execution. This is still a draft recommendation and must be verified in an isolated Supabase environment before any hosted change.

#### Updated disposition

- Preserve authenticated EXECUTE for user-facing RPCs and helpers directly referenced by RLS.
- Remove API-role EXECUTE from trigger-only functions.
- Remove anonymous EXECUTE from authenticated-only RPCs/helpers.
- Remove authenticated and anonymous EXECUTE from internal-only helpers with no direct client/RLS callsite.
- Keep public card verification as a deliberate, separately reviewed disclosure endpoint only if the VDC accepts the returned member fields and rate-limit/abuse controls are demonstrated.

No grants or revocations were applied to either hosted Supabase project. The updated SQL remains at `docs/sql-drafts/preview-security-definer-execute-allowlist.draft.sql` and is not executable release material.


### 4.5 Generic project — separate account-approval and card-verification review (2026-12-08)

A separate read-only inspection of `jobpamodou768's Project` (`epijlomphuouyrucwcqg`) confirmed its own advisor shape: one anonymous-executable SECURITY DEFINER function (`verify_vdc_membership_card(text)`) and 17 authenticated-executable SECURITY DEFINER functions. This project must not inherit Preview ACL assumptions.

The Generic `approve_user_account(uuid)` function is authenticated-only and does require a signed-in actor, prevents self-approval, checks `approve_accounts`, enforces that the approver and target are in the same VDC, and requires the target account to be pending with an approved membership. However, its approver lookup checks that the account is active but does not also require the approver's membership status to be approved. Its `has_permission(text)` helper checks active account and active role assignment but does not include an approved-member status predicate or a VDC argument. A read-only inspection of `has_active_vdc_role(text)` also found a hard-coded VDC UUID.

**Assessment:** These are concrete differences from the active Preview implementation, whose account-approval function explicitly requires the approver's membership to be approved and uses a VDC-scoped permission check. Before the Generic project is considered a reusable multi-VDC baseline, test stale/inactive membership with retained active role assignments, then redesign account approval around explicit VDC-scoped permission and approved-member status. Remove hard-coded VDC identifiers from reusable permission helpers. No changes were made.

The Generic card-verification function is a separate model: it accepts a 32–256 character token, hashes the supplied token with SHA-256, and compares the hash to the stored `token_hash`. It returns verification status, VDC name, member name, membership number, membership status, card serial and issue timestamp. This differs from Preview's UUID-token model and should remain a separate privacy/ACL review.


### 4.6 Critical-severity check

A fresh Supabase security-advisor query on 2026-12-08 returned **zero critical-severity security findings** for both hosted projects. This does not clear the warning-level ACL, leaked-password-protection, policy-composition, or privacy findings documented above; those remain open review items.


### 4.7 Draft ACL contract test result

The signature-specific ACL proposal was exercised against a disposable PostgreSQL 17 database using synthetic function/table stubs. The test applies the draft SQL, verifies anonymous/authenticated/service-role grants for the targeted functions, checks that the required RLS/client helpers remain callable by authenticated, checks nested SECURITY DEFINER calls to internal-only helpers, and confirms all five trigger functions still fire after API-role EXECUTE is revoked.

The first run exposed a test assertion using the wrong `review_vdc_officer_report` signature. That assertion was corrected. The corrected push and pull-request workflow runs both passed on 2026-12-08. The separate VDC Nexus browser/security workflow also passed, including mobile viewport tests.

**Limit:** This is an ACL contract test with synthetic stubs, not a replay of the complete Preview schema or the actual hosted function bodies. It does not authorise a hosted privilege change. The next gate is an isolated local-Supabase integration test using the recovered Preview schema/functions and synthetic cross-VDC users, before any production migration is considered.
