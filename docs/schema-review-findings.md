# Schema and finance workflow review findings

**Review date:** 30 November 2026  
**Source:** production catalog for `epijlomphuouyrucwcqg`, branch `feature/finance-review-receipts`  
**Disposition:** review only; no migration or application changes made during this review.

## Blocking findings before preview deployment

### 1. Database grants are captured but not reconstructed as a safe allowlist

The draft SQL currently creates tables, constraints, indexes, functions, triggers, RLS and policies, but does not yet include a reviewed executable grant script.

Production table-grant inventory includes broad `anon` privileges (SELECT/INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER) on 18 public tables. Production function ACL inventory includes EXECUTE granted to `PUBLIC` on 19 public functions and to `anon` on 20 public functions. These must not be copied blindly to preview.

**Required:** create an explicit least-privilege grant plan by table/function and role. Start with no unnecessary API grants; grant only the privileges required by the app and its RLS policies. Review every SECURITY DEFINER function individually. Preserve postgres/service_role owner access where required by Supabase platform operation, but do not expose service_role credentials to the client.

### 2. Finance action buttons do not fully match VDC-scoped permissions

In `app.js`, `loadFinanceRequests()` currently calls `has_permission('verify_payments')` and `has_permission('approve_payments')`. The production `has_permission` function checks whether a user has a role with the permission in any VDC; it does not accept the current VDC ID. The UI can therefore show actions for a request in a VDC where the user does not hold that permission. Database-side checks should still reject unauthorised actions, but the UI is misleading and can produce avoidable failures.

The approval branch also displays both **Approve** and **Reject** when `approve_payments` is true, while the database policy/function treats `reject_payments` as a separate permission.

**Required:** query `has_vdc_financial_permission(target_vdc_id, requested_permission)` for the current VDC and check `verify_payments`, `approve_payments`, and `reject_payments` independently. Render the reject action only when `reject_payments` is true. Keep the database RPC as the final authority.

### 3. Receipt table has broader table grants than its intended immutable design

The receipt migration revokes privileges from `anon` and grants SELECT to `authenticated`, but it does not explicitly revoke the default authenticated INSERT/UPDATE/DELETE/TRUNCATE/REFERENCES/TRIGGER privileges. The live catalog currently shows those table privileges on `financial_action_receipts` for `authenticated`. RLS has no mutation policies, so those operations are presently blocked by RLS, but the underlying SQL privilege surface is broader than needed.

**Required:** explicitly revoke all table privileges from `anon` and `authenticated`, then grant only SELECT to `authenticated`. The SECURITY DEFINER receipt triggers, owned by the database owner, remain responsible for inserting receipts. Confirm no client-side insert/update/delete path is required.

## Important design decisions

### 4. Multi-currency conflict in existing schema

The production constraint `financial_delegations.delegation_currency_check` is `CHECK (currency = 'GMD')`. This is inconsistent with the planned multi-currency support if financial delegations and their monetary limits must support a VDC-selected main currency or other currencies.

**Required:** decide whether to replace the fixed GMD check with a supported-currency / VDC currency validation rule before treating the captured schema as the final multi-currency design. Do not silently remove the constraint without an agreed validation model.

### 5. Review dialog does not yet show all identity/history details

The finance request query fetches `requested_by`, `verified_by`, `approved_by`, and `rejected_by`, but the request review and decision review panels do not display the requester/officer names or IDs. The request snapshot receipt stores `requested_by` but does not display the identity. The displayed request details cover financial fields, but do not yet fully identify who submitted or previously acted on the request.

**Required:** add readable actor identity (name and role) to the expanded request review and receipt/history, using secure VDC-scoped lookups. Do not expose unrelated member information.

## Draft migration completeness

- Base table definitions: 32 tables / 348 columns captured.
- Constraints: 185 captured.
- Standalone indexes: 19 captured; constraint-backed indexes are created by their corresponding constraints.
- Policies: 57 captured.
- Triggers: 23 captured.
- Functions: 36 definitions captured and split into manageable SQL files.
- RLS enablement: 32 tables captured.
- Sequence inventory: one sequence exists and must be explicitly created/owned/granted if it is required by the schema. No `nextval(...)` column defaults were found.
- **Missing executable grant/ownership migration:** still required.
- Supabase-managed Auth/Storage schemas must not be cloned. Confirm managed dependencies and extension availability before applying foreign keys/functions.

## Validation status

- Draft files were fetched back from GitHub after creation.
- Production schema extraction was read-only during this review.
- Preview remains empty; no SQL was applied to preview or production.
- No payment request was approved or rejected during this review.
- Finance UI static checks passed earlier, but role-based browser testing is still outstanding.

## Release decision

**Do not merge/deploy the finance UI or apply the schema drafts yet.** Address the VDC-scoped permission UI, separate reject permission, receipt-table least-privilege grants, missing safe grant/ownership migration, and the currency design decision. Then validate the complete preview schema and manually test Treasurer, Secretary General, Chairperson and Auditor accounts using synthetic preview-only data.


## Follow-up corrections applied — 30 November 2026

The following production security and branch corrections were applied after the review:

1. Finance UI permission checks now call `has_vdc_financial_permission(target_vdc_id, requested_permission)` for the current VDC. Verification, approval, and rejection are checked independently; rejection controls are not shown merely because approval is allowed.
2. Finance request review and decision panels now resolve referenced actors to same-VDC member names and active role names, and receipt views show actor and recipient identity. Lookups are limited to actor IDs present in the current VDC's visible requests.
3. `financial_action_receipts` now grants authenticated users SELECT only; anon and authenticated mutation privileges are revoked. Verified with database privilege checks.
4. Anonymous privileges were revoked from all public tables. No public-table RLS policies target anon; all current policies target authenticated.
5. Authenticated table grants were rebuilt from the actual public RLS policy commands. Authenticated users now receive only SELECT/INSERT/UPDATE privileges corresponding to policies; no DELETE or TRUNCATE table privileges are granted. Tables with RLS but no policies remain inaccessible.
6. Membership functions and membership trigger functions now use an empty search_path. Direct EXECUTE was removed from trigger-only SECURITY DEFINER functions. Anonymous EXECUTE was removed from the VDC permission helper; authenticated EXECUTE remains for signed-in authorization checks.
7. Anonymous access to `membership_number_seq` was revoked; authenticated receives USAGE only.

Verification after these changes:
- 0 of 32 public tables have any data privilege for anon.
- Authenticated grants: SELECT on 27 tables, INSERT on 16, UPDATE on 11, DELETE on 0, TRUNCATE on 0.
- Receipt table: authenticated SELECT true; INSERT/UPDATE/DELETE/TRUNCATE false.
- Membership sequence: anon USAGE false; authenticated USAGE true.
- Security Advisor: the previous 4 mutable-search-path warnings and 8 anonymous SECURITY DEFINER execution warnings are no longer present. 14 authenticated-callable SECURITY DEFINER RPC/helper warnings remain; these are the functions still intentionally exposed to signed-in workflows and require continued function-by-function authorization review. Leaked-password protection remains disabled.
- Five RLS-enabled tables have no policies and remain inaccessible to authenticated users: `account_status_history`, `delegations`, `membership_categories`, `membership_status_history`, and `test_table`.

## Still unresolved before preview deployment

- The `financial_delegations` currency constraint remains GMD-only. A correct multi-currency design must cover VDC-selected main currency, enabled currencies, approval limits, delegation limits, payment requests, transactions, bank accounts, and validation triggers together. The constraint has not been loosened in isolation.
- The complete schema replay and explicit object ownership/grant migration must still be validated against the empty preview project.
- The new finance UI and actor-role lookup have not yet passed browser testing. Static/CI validation must be rerun against the latest branch head, followed by role-based testing with synthetic preview-only accounts.
- Production finance requests and statuses were not altered; no payment was approved or rejected by these corrections. The feature branch remains unmerged and undeployed.


## Preview reconstruction completed — 30 November 2026

The empty Supabase preview project has now been reconstructed from the captured production catalog, with no production application rows or Auth users copied. The initial all-in-one constraints migration failed because foreign keys were listed before referenced primary keys; the migration rolled back. It was safely split into core CHECK/PRIMARY KEY/UNIQUE constraints followed by foreign keys, and both phases succeeded.

Preview now matches the captured catalog counts: 32 tables, 348 columns, 185 constraints, 71 indexes, 57 policies, 23 non-internal triggers, 36 functions, and RLS enabled on all 32 public tables. The 5 no-policy tables remain inaccessible. No preview health-advisor findings were reported.

The preview grant checks also match the reviewed least-privilege model: no anonymous table data privileges; authenticated SELECT on 27 tables, INSERT on 16, UPDATE on 11, DELETE/TRUNCATE on none; receipt table SELECT only; authenticated-only membership sequence USAGE. The 14 authenticated-callable SECURITY DEFINER functions remain intentionally granted to authenticated only, with no PUBLIC/anon execution. Security Advisor still flags these 14 because they are SECURITY DEFINER RPCs; they require ongoing code-level authorization review rather than blanket revocation because several are needed by existing workflows and RLS policies.

A detailed preview log is in `docs/schema-capture/preview-reconstruction-log.md`; the multi-currency architecture is in `docs/multi-currency-finance-design.md`.

## Latest finance UI refinement

Receipt history now loads actor/recipient names and active VDC role labels using only the current VDC's member IDs. Receipt detail views show those identities, and duplicate actor/recipient rows in the auto-open receipt were removed. This is code on the feature branch only and still requires browser/role testing.

## Remaining blockers

- The multi-currency schema and UI are designed but not yet implemented. The GMD-only delegation constraint remains unchanged.
- Synthetic preview-only Auth accounts and test records still need to be created for all four finance roles.
- Browser-based end-to-end checks and a fresh CI run against the latest branch head remain outstanding.
- Preview hosting must use a distinct origin and preview Supabase config; the current service-worker scope must not overlap production.
- The feature PR remains draft/unmerged. No production payment request was approved or rejected.


### Secure officer-identity lookup refinement

The first frontend identity lookup used direct member/role table queries, which could be denied by the existing member and role-assignment RLS policies for Treasurer/Auditor. That approach was replaced with `public.get_financial_actor_labels(target_vdc_id, target_user_ids)` on the preview schema. It uses an empty search_path, validates the caller's VDC finance permissions or their actor/recipient relationship to a receipt, and returns only same-VDC actor names and active roles for the requested IDs. The feature-branch UI now uses this RPC; the preview function is granted to authenticated only, not anon or PUBLIC. This adds one SECURITY DEFINER function (15 total Advisor findings on preview) and needs role-based browser verification before production migration.


## Additional verification and PWA safety

- The finance actor lookup was moved to a SECURITY DEFINER RPC with an empty search_path and explicit caller authorization. The app no longer directly queries member/role tables to display finance actor labels.
- A receipt-display bug introduced during that refinement (await used in a non-async function) was caught by source parsing and corrected. Both receipt-opening call sites now await the async identity lookup.
- The current `app.js` parses successfully as an async script; `sw.js` parses successfully; the HTML ID audit reports no duplicate IDs and all required finance controls are present.
- Supabase URL, publishable key and password-reset redirect now come from `config.js`; the application code no longer embeds the production URL/key. Only a publishable key is present, never a service-role key.
- Production PWA cache handling now deletes only its own cache family (and the known legacy v19 cache) and caches only same-origin GET requests. It no longer clears unrelated app caches on the shared GitHub Pages origin.
- A fresh GitHub Actions run for the latest branch head has not yet been observed. The previous automated checks passed on an earlier commit; the workflow now includes regression checks for these additional safeguards.
- The preview app has not been deployed to a separate path/origin and does not yet have its preview-specific `config.js`. No browser tests have been performed.


### Separation-of-duties stage correction

A further review against the database policy and agreed governance caught an important distinction: the Secretary General's `verify_payments` authority includes rejecting a request at the verification stage; the separate `reject_payments` permission is for rejection at the Chairperson's final-approval stage. The UI was corrected accordingly:
- `pending_verification`: both Confirm verification and Reject request require `mayVerifyPayments`.
- `pending_approval`: Confirm approval requires `mayApprovePayments`; Reject request requires the separate `mayRejectPayments`.
A static regression check now enforces this distinction. This preserves the Secretary General's limited permission set and prevents rejection rights at final approval from being inferred from verification or approval rights.


## Latest CI confirmation — 30 November 2026

The latest feature-branch head `eaa6a3ac7354fd0318f09ea504ee2b2ab48040bc` completed GitHub Actions run #157 successfully (run ID `46411383119`). Both the JavaScript syntax step and the finance UI/safeguard validation step passed, including the verification-stage vs final-approval rejection distinction, VDC-scoped permission checks, secure actor-label RPC, environment config, and service-worker cache isolation. This is static validation only; browser/role tests remain outstanding.
