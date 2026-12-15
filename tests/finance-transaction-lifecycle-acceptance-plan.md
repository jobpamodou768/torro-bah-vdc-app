# Finance transaction lifecycle acceptance plan

Date: 15 December 2026  
Branch: `security/lock-member-role-assignment-writes`  
Environment reviewed: Supabase Preview, read-only inspection  
Safety boundary: use disposable PostgreSQL fixtures only. Do not invoke transaction RPCs against existing Preview records, post a Preview transaction, or change production.

## Production RPCs inspected

- `submit_financial_transaction(uuid)`
- `record_financial_transaction_verification(uuid,text,text)`
- `record_financial_transaction_decision(uuid,text,text,uuid)`
- `post_financial_transaction(uuid)`
- `can_post_financial_transaction(uuid)`
- `can_use_financial_transaction_delegation(uuid,uuid,uuid,uuid,text)`

All four lifecycle RPCs inspected are SECURITY DEFINER functions with an empty pinned search_path. This is a code-definition review, not an authenticated runtime acceptance test.

## Observed transaction lifecycle controls

### Submission
- Authenticated actor required; only creator may submit.
- Draft-only; creator must hold `manage_finances`.
- Required positive amount, date and description.
- Source and destination currencies must be enabled for the VDC.
- Source and transfer destination accounts must be active, same-VDC and currency-matched.
- Transfer source and destination must differ.

### Verification
- Only `pending_verification` transactions.
- Verifier must hold `verify_payments` and differ from creator.
- Only one verification-stage decision.
- Rejection requires written comments.
- Verified moves to `pending_approval`; rejected moves to `rejected`.

### Final decision
- Only `pending_approval` transactions.
- Decision maker differs from creator and verifier.
- Only one approval-stage decision.
- Rejection requires written comments.
- Delegated decisions use the transaction-delegation validator; direct decisions use the relevant role permission and approval-limit checks.
- Must test the exact limit/delegation checks and approval audit row at runtime.

### Posting
- Only approved transactions.
- Posting eligibility helper and posting RPC both enforce creator/verifier/approver separation.
- Source and destination currency/account state is revalidated at posting time.
- Writes ledger entries, a unique transaction posting record, and changes transaction status to posted.
- Posting RPC locks the transaction row and rejects an existing posting record. Runtime tests must still verify atomicity and duplicate concurrent attempts.

## Required isolated acceptance matrix

1. Happy path: creator submits; Secretary General verifies; Chairperson approves; eligible poster posts; receipt, approval history, posting record and ledger rows agree.
2. Negative role cases: creator cannot verify/approve/post; verifier cannot approve/post; approver cannot post; Auditor cannot mutate workflow; unrelated member cannot invoke any lifecycle RPC.
3. State sequencing: no verification before submission; no approval before successful verification; no posting before approval; no repeated decisions; no posting twice.
4. Rejection: verification and approval rejection both require written reasons and leave no ledger/posting rows.
5. Account safety: inactive, foreign-VDC, wrong-currency and same-source/destination accounts are rejected at submission and posting.
6. Isolation: user from VDC B cannot read or act on VDC A transaction, approval, receipt, posting or ledger.
7. Posting atomicity: any failure leaves no partial ledger rows, posting record, status update or success receipt.
8. Ledger integrity: authenticated roles cannot insert/update/delete ledger entries or posting records directly; immutable rows remain unchanged.
9. Delegation: only authorised Vice Chairperson delegate; correct VDC, permission, currency, effective dates, amount cap and Chairperson authority; reject expired, future, revoked, wrong-currency, over-limit, wrong-permission, wrong-VDC and self-request cases.
10. Concurrency: two simultaneous post attempts yield exactly one successful posting and one consistent ledger result.

## Hosted runtime acceptance prerequisites

A hosted PostgREST/JWT test requires a specifically authorised disposable Preview test tenant with synthetic accounts, synthetic roles and synthetic transactions. Existing Preview records are not to be used as test fixtures. Until that tenant is explicitly approved and isolated, keep hosted runtime tests as an open release gate and continue with disposable local fixtures.

## Known limitations of existing four-job regression suite

The Assistant Treasurer job reproduces the reviewed eligibility helper in its fixture and stubs `has_vdc_financial_permission`; it is not an execution of the exact production helper or posting RPC. The other three tests cover member identity binding, legacy approval separation and debt write guards. None of the four executes the full new transaction lifecycle or proves authenticated PostgREST/RLS role isolation.


## Source baseline for isolated test implementation — 15 December 2026

Use the successful schema-only Preview export from workflow run #49643028929 as the effective-schema reference:
- full schema artifact ID: `16926879219`;
- application schema + ACL artifact ID: `16928782105`;
- full SQL SHA-256: `e6371606325fc7dd7f2ddd88176953518dbc7131b1c670121427c3f432e312cd`;
- application SQL SHA-256: `c0064209e6f6f1ff2f8fab8b5aaa14dfc4f677b6f8f70ace51d8997b2e9631a2`.

The dump includes the exact effective Preview definitions for all six named lifecycle/eligibility functions and the related public schema. It is schema-only, not a data backup. The initial bulk migration SQL that created the core finance tables/functions/policies/triggers is still not recovered as a discrete source. Nineteen later/supporting historical migrations are preserved separately in the non-executable Markdown archive under `docs/research/recovered-sources/`.

Implementation rule: the CI harness must load or faithfully extract the exact function definitions from this pinned baseline, and must clearly label any stubbed external dependency (such as `auth.uid()` or permission helper). It must not silently replace a production function body with a hand-rewritten equivalent. Build the harness in a disposable PostgreSQL 17 environment and use only synthetic identities, VDCs, accounts and transactions.


## Static schema contract gate

The first current-schema contract gate is now implemented in `tests/finance-preview-schema-contract.sh` and runs after each Preview schema export. Workflow #49644344528 passed all assertions against the current Preview exports. This pins the required lifecycle function definitions, SECURITY DEFINER/search_path posture, separation checks, delegation limits, Assistant Treasurer fallback, posting/ledger constraints, RLS and API grants.

This gate is deliberately not counted as a runtime lifecycle test. The next step is to restore the application-schema dump into a disposable PostgreSQL 17 database with clearly labelled minimal Supabase Auth stubs, seed synthetic users/VDCs/accounts/roles, and execute the actual production RPC definitions through a synthetic role matrix. No Preview transaction or real financial data is to be used.


## First isolated runtime suite result — 15 December 2026

The actual current Preview application schema and six lifecycle/eligibility RPC definitions were restored into a disposable PostgreSQL 17 database. The local fixture uses synthetic records only and is fully rolled back. Minimal local Auth stubs are used; this is not hosted Auth/PostgREST acceptance.

Workflow #49646309036 passed. Runtime coverage currently includes submission, verification, approval, posting, self-verification denial, verifier/approver separation, pre-approval posting denial, Assistant Treasurer fallback allowed when no distinct eligible Treasurer remains, duplicate post rejection, authenticated direct ledger/posting write denial, same-VDC Auditor visibility, cross-VDC Auditor isolation, immutable ledger update/delete and lifecycle receipts.

Next additions to this SQL suite:
- Assistant Treasurer fallback denied when another distinct eligible Treasurer exists;
- valid delegated approval and invalid/expired/revoked/wrong-currency/over-limit delegation cases;
- verification and approval rejection with mandatory written reasons;
- duplicate/concurrent posting and atomicity assertions;
- broader role matrix negative RPC tests.

Hosted Supabase Auth/JWT/PostgREST tests remain separate and require an explicitly approved synthetic Preview tenant. No live Preview or production transaction is used by this local test suite.
