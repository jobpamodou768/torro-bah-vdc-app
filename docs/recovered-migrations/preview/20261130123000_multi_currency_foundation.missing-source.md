# Missing SQL payload — preview / 20261130123000

- Recorded migration name: `multi_currency_foundation`
- Project reference: `vnzqwjzqbijilppzanod`
- The hosted `supabase_migrations.schema_migrations` row has a null `statements` value.
- No original SQL text is available from this migration-history row. The current schema may corroborate effects, but cannot establish the exact original SQL.
- Do not invent a replacement or mark a reconstructed script as the original migration.

## Current schema footprint (read-only corroboration, not recovered source)

The Finance Preview catalog currently contains four currency-model tables, all with RLS enabled and FORCE RLS disabled:

- `currency_catalog`: currency code, name, minor unit, active flag and creation timestamp.
- `vdc_currency_settings`: one VDC's main currency, updater and timestamp.
- `vdc_enabled_currencies`: enabled/disabled currency state and actor/timestamps.
- `vdc_exchange_rates`: VDC, source/target currencies, rate, source/reference, effective time and recorder.

Current authenticated policies found:
- `currency_catalog`: SELECT.
- `vdc_currency_settings`: SELECT, INSERT, UPDATE.
- `vdc_enabled_currencies`: SELECT, INSERT, UPDATE.
- `vdc_exchange_rates`: SELECT, INSERT.

Current related validation/immutability functions include `validate_vdc_currency_configuration`, `validate_vdc_enabled_currency_row`, `prevent_disabling_vdc_main_currency`, `validate_vdc_exchange_rate_currencies`, `prevent_exchange_rate_mutation` and `validate_record_vdc_currency`. Related triggers are present on the currency tables and financial transactions.

The next ledger entry, `20261130125625 add_cross_currency_transfer_snapshots`, has a stored SQL statement that adds transfer snapshot columns and foreign keys referencing `currency_catalog` and `vdc_exchange_rates`. This corroborates that at least those referenced objects existed before that later migration.

**Important limitation:** the catalog is the state after all subsequent migrations. It cannot prove which constraints, policies, functions or triggers were created by `multi_currency_foundation` itself versus later migrations. This is a schema-footprint note, not reconstructed original SQL. Do not create or apply a replacement until independent source evidence is found and the full dependency history is reviewed.

## Historical source candidate found (not proven identical)

A historical branch contains a same-version, same-name candidate file:

- Branch: `feature/finance-review-receipts`
- Reviewed branch head: `6abc38397b1ebaa517ddd4a41cfbb257e20bcc5a`
- Candidate path: `supabase/migrations/20261130123000_multi_currency_foundation.sql`
- Candidate blob SHA: `cb372683c2ffdeed5fc20daae74e43ea8ca89b24`
- Candidate file commit: `61009aebb47cb42fd80a2d10075784495d6c6191`

The candidate is preserved separately as `20261130123000_multi_currency_foundation.candidate.sql`. It creates the currency catalogue, per-VDC currency settings/enabled currencies, exchange-rate history, related validation/immutability triggers, RLS policies and client grants.

The source commit is dated after the ledger version timestamp, and the hosted ledger row has no stored statement payload. The live schema and later migration dependencies corroborate the candidate's currency model, but this is **not proof** that the candidate text is exactly what was applied. Keep the candidate separate from recovered ledger statements and do not replay it.
