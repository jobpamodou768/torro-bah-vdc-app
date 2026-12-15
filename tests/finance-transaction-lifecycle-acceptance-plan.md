# Finance transaction lifecycle acceptance record

Date: 15 December 2026  
Branch: `finance/runtime-verification-mainline`  
Pull request: #186 — open, draft, unmerged  
Environment: read-only Supabase Preview inspection + disposable PostgreSQL 17 CI  
Safety boundary: no hosted transaction RPCs invoked against existing Preview records; all synthetic runtime fixtures are rolled back; no production financial data changed.

## Current result

**Disposable PostgreSQL 17 finance runtime suite: PASS.**  
**Hosted Supabase Auth/JWT/PostgREST acceptance: NOT RUN — isolated hosted test branch would incur a charge and was not authorised.**  
**Independent review: outstanding.**  
**Release approval: not granted.**

Latest successful full workflow: #49658955432, commit `ce5ea5c5bdc7ddd2747d59dd5c28a0c578ed84cf`.

The workflow exports the current Preview schema, checks the schema contract, restores the application schema into a disposable PostgreSQL 17 database, and runs:
- `tests/finance-transaction-lifecycle-runtime.sql`
- `tests/finance-posting-lifecycle.integration.sql`
- `tests/finance-posting-concurrency-runtime.sh`

The CI job log confirms:
- Finance transaction lifecycle runtime: PASS; synthetic local fixture rolled back.
- Synthetic posting lifecycle: PASS.
- Two-session concurrent posting: PASS; one success, one guarded rejection, exactly one ledger entry, posting record and posted receipt.
- Schema restore smoke test: PASS.

## Runtime coverage demonstrated

Using the restored Preview application schema and synthetic identities, VDCs, accounts and transactions:

- Creator submission, Secretary General verification, Chairperson approval and eligible posting.
- Creator/verifier/approver separation and pre-approval posting denial.
- Assistant Treasurer fallback denied while a distinct eligible Treasurer exists, and permitted when no distinct eligible Treasurer remains.
- Duplicate posting rejection.
- Valid delegated approval and delegated rejection; audit record includes delegated actor and delegation ID.
- Expired, revoked, wrong-currency and over-limit approval delegations rejected.
- Verification and approval rejections require written reasons; rejected transactions create no ledger or posting rows.
- Posting failure caused by an inactive cashbook leaves the transaction approved and creates no posting or ledger rows.
- Direct authenticated ledger/posting writes denied; ledger update/delete immutability enforced.
- Same-VDC Auditor visibility and cross-VDC Auditor read isolation.
- Lifecycle action receipts and consistency of posted transaction, ledger and posting records.
- Genuine two-session concurrent posting race: exactly one session succeeds and one is rejected; one ledger row, posting row and posted receipt remain.

These are meaningful database runtime tests against the restored schema. They are not proof of the hosted Supabase Auth or PostgREST request path.

## Static schema contract

The schema contract checks the effective Preview definitions for the six finance lifecycle/eligibility functions, including:
- SECURITY DEFINER functions with an empty pinned search_path.
- Required lifecycle sequencing and actor separation.
- Delegation constraints and Assistant Treasurer fallback.
- Finance RLS, unique posting/ledger constraints and immutability triggers.
- Function EXECUTE ACLs and no direct authenticated writes to ledger/posting tables.

The schema-only export is not a data backup. The disposable restore uses minimal local Supabase Auth stubs and synthetic data only.

## Preview security inspection — read-only

The existing Torro Bah Finance Preview project was confirmed active on PostgreSQL 17. Read-only inspection found RLS enabled on all 15 finance-related tables returned by the targeted table review. The legacy `public.delegations` table has RLS enabled but no policies; its intended use and direct-access posture should remain under review rather than adding broad policies.

Supabase security checks also report:
- 74 SECURITY DEFINER functions executable by authenticated users. Several are intended application RPCs; this is not proof that all are vulnerable. Their caller checks and grants require a deliberate function-by-function review, not blanket revocation.
- One SECURITY DEFINER membership-card verification RPC executable by anon. Its current return fields include member full name and membership number; confirm that this public disclosure is appropriate for the intended QR verification experience.
- Leaked-password protection is disabled in Supabase Auth; enablement remains a separate security configuration task requiring an authorised settings change.
- Additional RLS-enabled/no-policy findings exist outside the finance transaction tables and should be triaged separately.

No settings, policies, functions, keys, user records or financial records were changed during this inspection.

## Remaining release gates

1. Hosted Auth/JWT/PostgREST/RLS acceptance in a disposable synthetic-only Supabase environment. This was not run because the isolated branch has a quoted hourly cost and the user declined it due to lack of a payment card.
2. Independent review of PR #186.
3. Resolve or explicitly accept the Preview security findings listed above, including public membership-card data disclosure and Auth leaked-password protection.
4. Recheck all required CI checks and PR state before any release decision.

## Safety and release rule

PR #186 must remain open, draft and unmerged until the outstanding gates are resolved. Do not invoke finance RPCs against existing Preview transactions, do not use real VDC financial records as test fixtures, and do not weaken access controls to make a test pass.
