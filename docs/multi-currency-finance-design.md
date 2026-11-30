# Multi-currency finance design — implementation baseline

**Date:** 30 November 2026  
**Scope:** preview-first design and implementation plan. No production currency constraint, transaction schema, amount, or ledger record has been changed.

## Confirmed current schema

Currency is currently recorded on:
- `financial_payment_requests.currency`
- `financial_transactions.currency`
- `financial_delegations.currency` (currently constrained to GMD only)
- `financial_approval_limits.currency`
- `financial_debts.currency`
- `financial_ledger_entries.currency`
- `vdc_bank_accounts.currency`

`vdc_cashbooks` has no currency column. No per-VDC currency settings, enabled-currency relation, currency catalogue, or exchange-rate table is present in the captured public schema.

The current transaction-posting function:
- checks the source account currency against the transaction currency;
- checks the destination account currency against the same transaction currency;
- assumes GMD for cashbooks because cashbooks have no currency field;
- writes the same amount and currency to both transfer ledger legs.

Therefore, cross-currency transfers cannot safely be enabled by adding form fields alone. The ledger model and posting function must be upgraded together.

The approval-limit protection trigger and delegation validation also contain GMD-specific checks. Removing only the table-level GMD check would not enable safe multi-currency authorisation.

## Agreed product rule

Each VDC chooses its own main/reporting currency. A VDC may enable additional currencies. Transactions remain recorded in the currency actually used; reports may consolidate values into the VDC's main currency only using an explicit, recorded exchange-rate snapshot. No silent conversion or assumption of GMD.

For Torro Bah, GMD remains the initial main currency and initial enabled currency. This is a safe initial configuration, not a permanent platform-wide restriction.

## Required schema model

1. **Currency catalogue** — ISO 4217 code, display name, minor-unit precision, active flag. Currency codes are validated against this catalogue, not accepted as arbitrary three-letter strings.
2. **VDC currency settings** — one row per VDC, with its selected main currency and configuration metadata.
3. **VDC enabled currencies** — one row per enabled currency per VDC. The main currency must also be enabled. A VDC cannot use a currency that it has not enabled.
4. **VDC exchange rates** — VDC-scoped source/target currency, positive rate, effective timestamp/date, source/reference, creator, and approval/audit metadata. Rate direction must be explicit: one unit of source currency equals the stated rate in target currency. Historical rates must remain available; no overwriting rates already used by posted transactions.
5. **Cashbook currency** — add a required currency to each cashbook, with a safe GMD backfill for existing cashbooks in the preview. The currency must be enabled for that VDC.
6. **Delegation and approval-limit currencies** — allow any VDC-enabled currency, and validate maximum amounts against the currency of the payment/transaction being authorised. Never compare numeric amounts across different currencies.
7. **Payment request currency** — require an enabled currency at submission and retain that currency throughout verification/approval and the receipt snapshot.
8. **Transaction and ledger currencies** — source account and transaction currency must match for ordinary income/expense transactions. Each ledger leg retains its own currency and amount.
9. **Cross-currency transfers** — retain source amount/currency and destination amount/currency, plus the exact positive exchange rate and rate record/source used. For same-currency transfers the rate is exactly 1 and destination amount equals source amount. A transfer must post two ledger legs in their respective currencies; never treat the two nominal amounts as directly additive.
10. **Reporting values** — preserve original amounts and rates for audit. Any main-currency equivalent must be calculated from the exact exchange-rate snapshot and rounded using the target currency's minor-unit precision. Do not replace original ledger amounts with converted amounts.

## Required validation rules

- Currency must exist in the catalogue and be enabled for the VDC.
- Main currency must be enabled and cannot be disabled while it is the main currency or while active records depend on it.
- Bank accounts and cashbooks have one fixed currency; opening balance and all posted movements use that account currency.
- Payment requests, approval limits, delegations, transactions, debts and ledger entries must use valid enabled currencies.
- An approval/delegation monetary limit must be evaluated in the same currency as the request or by a documented, timestamped conversion rule. No bare numeric cross-currency comparison.
- Exchange-rate rows must be positive, directional, VDC-scoped, effective-dated and immutable once referenced by posted transactions.
- Cross-currency transfers require both currency amounts and a rate snapshot; same-currency transfers must not accept an arbitrary FX rate.
- A transfer's source and destination ledger legs are separate currency balances. A report must not add their nominal amounts together.
- Receipt snapshots must capture currency and amount so historical receipts remain meaningful.
- All new exposed tables must have RLS enabled, explicit policies, least-privilege grants, and no anonymous access.
- Security-definer functions must use an empty/fixed search path, schema-qualified objects, explicit authentication and VDC-scoped authorisation, and authenticated-only execution where justified.

## Safe implementation order

1. Add and seed the global ISO currency catalogue.
2. Add VDC currency settings and enabled-currency relations; configure existing VDCs with GMD as their initial main/enabled currency without changing any existing financial record.
3. Add effective-dated exchange rates and permissions/RLS.
4. Add currency to cashbooks and safe validation triggers.
5. Replace the GMD-only delegation constraint and GMD-only trigger validation with VDC-enabled-currency validation only after the preceding structures exist.
6. Add/validate currency rules for approval limits, payment requests and debts.
7. Add cross-currency transfer snapshot fields and update transaction validation, posting and ledger functions as one atomic change. Preserve the existing no-self-posting, distinct verifier/approver/poster and immutable-posted-ledger safeguards.
8. Update forms, request review, receipts, account setup, exchange-rate management and reports.
9. Test same-currency and cross-currency cases, rounding, disabled currencies, missing/stale rates, historical rates, transfer reversal, and separation of duties using synthetic preview data.
10. Only after preview tests pass, prepare a separate production migration with explicit backup, rollback and deployment ordering.

## Preview acceptance tests

- Existing GMD bank accounts, cashbooks, requests and transactions retain their original values.
- A VDC can keep GMD as main currency and enable a second test currency without affecting another VDC.
- An unenabled currency is rejected by the database even if a client bypasses the UI.
- A cashbook cannot receive a posting in a currency different from its configured currency.
- A delegation or approval limit cannot be used against a request denominated in another currency unless a separately approved conversion rule exists.
- Same-currency transfers post equal source and destination amounts with rate 1.
- Cross-currency transfers require an enabled currency on each account, a valid effective rate, and an explicit destination amount; the posting creates two correct ledger legs atomically.
- Missing, expired, future-dated, wrong-direction or modified exchange-rate snapshots are rejected.
- A failed second-leg insert rolls back the first leg and the transaction posting as one database transaction.
- Posted ledger entries and the exchange-rate snapshot they reference cannot be edited or deleted.
- Reversal creates a controlled compensating entry; it does not rewrite the original posting.
- Treasurer, Secretary General, Chairperson and Auditor retain their existing distinct permissions and approval stages.

## Explicit non-actions

- No production GMD-only constraint has been removed.
- No existing production amounts or currencies have been changed.
- No exchange rate has been invented or seeded.
- No cross-currency transfer has been enabled.
- No production payment has been approved, rejected or posted as part of this work.

## Preview implementation checkpoint — 30 November 2026

The preview project now has the first database foundation applied:
- `currency_catalog` seeded with an initial set of 15 currencies (GMD, USD, EUR, GBP, XOF, XAF, NGN, GHS, ZAR, CAD, AUD, CNY, JPY, CHF, AED).
- `vdc_currency_settings`, `vdc_enabled_currencies`, and append-only `vdc_exchange_rates` created.
- Cashbooks now have a currency field defaulting to GMD.
- Currency catalogue foreign keys were added to bank accounts, cashbooks, delegations, approval limits, payment requests, transactions, ledger entries and debts.
- Database triggers require a currency to be enabled for its VDC before it can be used on these records; exchange rates require both currencies enabled.
- Main currency cannot be disabled while selected; exchange-rate history is append-only.
- RLS is enabled on all four new tables. Anonymous access is absent. Authenticated grants were checked: catalogue SELECT only; VDC settings and enabled currencies SELECT/INSERT/UPDATE; exchange rates SELECT/INSERT only. No authenticated DELETE/TRUNCATE and no exchange-rate UPDATE.
- Preview currently has no VDC rows, no cashbooks, no delegations and no approval-limit rows, so no live preview records needed conversion.

### Remaining database blockers before non-GMD finance is enabled

The preview database still contains hard-coded GMD-only logic in existing security-definer functions. Inspection identified at least:
- `protect_financial_approval_limits`
- `validate_financial_delegation`
- `validate_delegation_authority`
- `can_use_financial_delegation`
- `can_use_financial_delegation_for_action`
- `can_use_financial_transaction_delegation`
- `validate_financial_approval`
- `record_financial_approval`
- `submit_financial_transaction`
- `post_financial_transaction`
- `record_financial_transaction_decision`

These functions have not yet been changed. The current payment-request and transaction workflows must remain GMD-only until the full function set is revised and tested. Do not describe the app as multi-currency-enabled yet.

The posting function also still assumes GMD for cashbooks and posts the same amount to both transfer ledger legs. Cross-currency transfers remain disabled until source/destination amount fields, exchange-rate snapshot references, currency-aware posting, and atomic two-leg ledger posting are implemented together.

No preview VDC was seeded, no Auth user was created, no exchange rate was entered, and no production object was modified by this checkpoint.

## Preview implementation checkpoint — 30 November 2026, 12:59 UTC

The preview implementation has progressed beyond the initial foundation:

- The currency foundation migration is now ordered before the follow-up preview migrations, and the manually applied foundation is reconciled in preview migration history.
- Cross-currency transfer snapshot fields are present on `financial_transactions`: destination amount/currency, exchange-rate record ID, exact rate, effective timestamp, source and reference.
- Database constraints require transfer destination details. Same-currency transfers require equal amounts and rate 1; cross-currency transfers require a recorded positive rate snapshot.
- A database trigger validates that the destination currency is enabled for the VDC, the referenced rate belongs to the same VDC and has the correct source/target direction, and the destination amount matches the rate rounded to the destination currency's minor-unit precision.
- Approval-limit, delegation and approval validation now compare amounts only within the matching currency. The 11 inspected finance/delegation functions no longer contain GMD-only code paths.
- Transaction submission now reads the currency configured on both bank accounts and cashbooks. Posting writes the source ledger leg using the source amount/currency and the destination leg using the destination amount/currency.
- The preview health advisor currently reports no findings. The security advisor still reports the same 5 RLS-enabled tables without policies (intentional inaccessible tables) and 15 authenticated-callable SECURITY DEFINER functions requiring code-level review; this work did not claim those warnings were resolved.
- The database migrations for this work are committed on `feature/finance-review-receipts` and their version numbers match the preview migration history.

### Still required before enabling non-GMD finance

- Add explicit checks at submission/posting time that source and destination currencies remain enabled, including safe behavior if a VDC disables a currency after a draft was created.
- Review currency disablement rules so open requests, active accounts, delegations and approval limits cannot become stranded.
- Add currency settings, exchange-rate, bank-account/cashbook and transaction UI support.
- Add receipt and reporting display of the transaction currency and immutable FX snapshot.
- Create synthetic preview VDC members/accounts and test the full Treasurer → Secretary General verification → Chairperson approval/rejection → independent posting/audit workflow, including cross-currency rounding, stale/wrong-direction rates, failed ledger-leg rollback and reversals.
- Review all migration files and the preview migration history before any deployment to production.

No VDC or Auth users were added to preview, no real exchange rate was entered, and production remains unchanged. The app is not yet ready to process non-GMD payments or cross-currency transfers.

### Follow-up safety hardening — 30 November 2026, 13:01 UTC

- Currency disablement now fails closed if the currency is the VDC main currency, is used by an active bank account/cashbook, has open payment requests or unposted/awaiting-decision transactions, or has a currently active delegation/approval limit.
- Transaction submission and posting now take a share lock on the VDC's enabled-currency rows and recheck both source and destination currencies. This prevents a currency from being disabled concurrently while the transaction is being submitted or posted.
- These changes are applied to preview and committed as the migration matching preview version `20261130130155`.

## Currency administration UI checkpoint — 30 November 2026, 13:07 UTC

- Added a finance-workspace currency administration panel in `index.html` and `app.js`.
- It reads the active ISO currency catalogue, the VDC's enabled currencies, and the configured main currency.
- Officers without the VDC-scoped `manage_finances` permission can view the available settings but cannot change them.
- Authorised finance officers can enable a currency, set the VDC main currency only from the enabled list, and record directional exchange rates with an effective date/time, source and optional reference.
- Exchange-rate history is displayed read-only; the UI does not offer editing or deletion.
- The existing payment-request form remains explicitly GMD-only for now. This avoids silently switching the live request workflow to another currency before its end-to-end currency handling is implemented.
- GitHub Actions validation run `46425199364` completed successfully after the UI changes. It checked JavaScript syntax, finance UI safeguards, section structure and unique HTML IDs.
- No production deployment, production migration, VDC currency setting, exchange rate or test transaction was created.

### Next implementation items

1. Add currency selection and amount formatting to bank-account and cashbook administration, with database-backed currency validation.
2. Implement transaction creation/review UI for income, expenditure and transfers, including FX quote selection and a visible immutable rate snapshot.
3. Update receipt and report presentation to display source/destination amounts, currencies, rate, source and effective timestamp.
4. Add synthetic preview VDC membership and Auth accounts, then run role-separated browser tests and negative permission tests.

### Bank account and cashbook UI checkpoint — 30 November 2026, 13:12 UTC

- Added bank-account registration with account label, bank name, optional account holder/account number, currency and opening balance/date.
- Added cashbook registration with name, purpose, currency and opening balance/date.
- Currency selectors are populated only from currencies enabled for the current VDC.
- The UI displays registered accounts and cashbooks. Bank account numbers are masked to the last four digits in the list.
- Create controls are permission-gated by the VDC-scoped `manage_finances` permission. The existing database RLS policies and currency-validation triggers remain authoritative.
- The app does not yet provide account editing, deactivation, bank statement import or reconciliation. Those operations are intentionally not exposed until their audit and balance-impact rules are designed.
- GitHub Actions validation run `46425423312` completed successfully after these changes. HTML section balance, unique IDs and the finance UI validation checks passed.

### Transaction interface still to build

- Create and submit income/expense transactions with review-before-submit.
- Add transfer creation only after the UI can show both account currencies, exact FX rate snapshot, source/destination amounts, effective date and source.
- Display transaction details, verification/approval decisions, posting status, ledger legs and audit history.
- Ensure a transaction cannot be edited after submission/decision/posting except through a controlled reversal or correction workflow.
