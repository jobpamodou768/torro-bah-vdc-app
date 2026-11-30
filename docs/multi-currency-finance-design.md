# Multi-currency finance design — review baseline

**Date:** 30 November 2026  
**Scope:** design only; no currency constraint or transaction schema has been changed in production.

## Confirmed current schema

Currency is currently recorded on:
- `financial_payment_requests.currency`
- `financial_transactions.currency`
- `financial_delegations.currency` (currently constrained to GMD only)
- `financial_approval_limits.currency`
- `financial_debts.currency`
- `financial_ledger_entries.currency`
- `vdc_bank_accounts.currency`

`vdc_cashbooks` has no currency column. No per-VDC currency settings or exchange-rate table is present in the captured public schema.

The app's payment-request form currently displays GMD and its insert payload does not explicitly send a currency. That is not sufficient for a multi-currency VDC platform.

## Agreed product rule

Each VDC chooses its own main/reporting currency. A VDC may enable additional currencies. Transactions remain recorded in the currency actually used; reports may consolidate values into the VDC's main currency only using an explicit, recorded exchange-rate snapshot. No silent conversion or assumption of GMD.

## Required schema model

1. **Currency catalogue** — ISO 4217 code, display name, minor-unit precision, active flag. Currency codes are validated against this catalogue, not accepted as arbitrary three-letter strings.
2. **VDC currency settings** — one row per VDC, with its selected main currency and configuration metadata.
3. **VDC enabled currencies** — one row per enabled currency per VDC. The main currency must also be enabled. A VDC cannot use a currency that it has not enabled.
4. **VDC exchange rates** — VDC-scoped source/target currency, positive rate, effective timestamp/date, source/reference, creator, and approval/audit metadata. Rate direction must be explicit (one unit of source currency equals rate units of target currency). Historical rates must remain available; no overwriting rates already used by posted transactions.
5. **Cashbook currency** — add a required currency to each cashbook, with a safe default/backfill strategy for existing records. The currency must be enabled for that VDC.
6. **Delegation and approval-limit currencies** — allow any VDC-enabled currency, and validate maximum amounts against the currency of the payment/transaction being authorised. Never compare numeric amounts across different currencies without conversion.
7. **Payment request currency** — require an enabled currency at submission and retain that currency throughout verification/approval.
8. **Transaction and ledger currencies** — source account and transaction currency must match for ordinary income/expense transactions. Each ledger leg retains its own currency and amount.
9. **Cross-currency transfers** — retain source amount/currency and destination amount/currency, plus the exact positive exchange rate and rate record/source used. For same-currency transfers the rate is exactly 1 and destination amount equals source amount. A transfer must post two balanced ledger legs in their respective currencies; never treat the two nominal amounts as directly additive.
10. **Reporting values** — store or deterministically calculate the main-currency equivalent from the exact exchange-rate snapshot used, with rounding based on the target currency's minor units. Preserve original amounts and rates for audit.

## Required validation rules

- Currency must exist in the catalogue and be enabled for the VDC.
- Main currency must be enabled and cannot be disabled while used as the main currency.
- Bank accounts and cashbooks have one fixed currency; opening balance and all posted movements use that currency.
- Payment requests, approval limits, delegations, transactions and ledger entries must use valid enabled currencies.
- An approval/delegation monetary limit must be evaluated in the same currency as the request or by a documented, timestamped conversion rule. No bare numeric cross-currency comparison.
- Exchange-rate rows must be positive, directional, VDC-scoped, effective-dated and immutable once referenced by posted transactions.
- Cross-currency transfers require both currency amounts and a rate snapshot; same-currency transfers must not accept an arbitrary FX rate.
- Receipt snapshots must capture currency and amount so historical receipts remain meaningful.

## Safe implementation order

1. Add and seed the global ISO currency catalogue.
2. Add VDC currency settings and enabled-currency relations; configure existing VDCs with GMD as their initial main/enabled currency without changing any existing financial record.
3. Add effective-dated exchange rates and permissions/RLS.
4. Add currency to cashbooks and safe validation triggers.
5. Replace the GMD-only delegation constraint with a VDC-enabled-currency validation trigger only after the preceding structures exist.
6. Add/validate currency rules for approval limits and payment requests.
7. Add cross-currency transfer snapshot fields and update transaction posting/ledger functions as one atomic change.
8. Update forms, request review, receipts, account setup, exchange-rate management and reports.
9. Test same-currency and cross-currency cases, rounding, disabled currencies, missing rates, historical rates and separation of duties using synthetic preview data.
10. Only after preview tests pass, prepare a separate production migration with explicit backup and rollback planning.

## Explicit non-actions

- No production GMD-only constraint has been removed.
- No existing production amounts or currencies have been changed.
- No exchange rate has been invented or seeded.
- No cross-currency transfer can be enabled until both ledger legs and posting logic are implemented and tested.
