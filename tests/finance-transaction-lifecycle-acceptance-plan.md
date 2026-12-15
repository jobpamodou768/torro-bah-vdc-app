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
