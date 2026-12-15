# Migration source recovery map — 15 December 2026

## Canonical archival recovery reference

- Repository: `jobpamodou768/torro-bah-vdc-app`
- Recovery branch: `automation/migration-source-recovery`
- Reviewed commit: `074dc0ee819a3c67bf79ee2589f03304c631a168`
- Recovery register: [VDC-NEXUS-MIGRATION-RECOVERY-REGISTER.md](https://github.com/jobpamodou768/torro-bah-vdc-app/blob/074dc0ee819a3c67bf79ee2589f03304c631a168/docs/VDC-NEXUS-MIGRATION-RECOVERY-REGISTER.md)
- Archive README: [recovered-migrations/README.md](https://github.com/jobpamodou768/torro-bah-vdc-app/blob/074dc0ee819a3c67bf79ee2589f03304c631a168/docs/recovered-migrations/README.md)
- [Recovered Preview SQL archive](https://github.com/jobpamodou768/torro-bah-vdc-app/tree/074dc0ee819a3c67bf79ee2589f03304c631a168/docs/recovered-migrations/preview)

The register records 79 Preview ledger entries (78 with SQL payloads; one missing) and 13 Generic entries (all with SQL payloads), totalling 91 archived SQL snapshots. Four files contain deliberate redactions. The recovered SQL files are archival evidence only, not a canonical/replayable migration chain. They must not be copied into `supabase/migrations` or executed.

## Finance lifecycle and initial schema evidence

The following files are particularly relevant to reconstructing the current finance test fixture:

- `20261130112921_preview_create_public_base_tables.recovered.sql` — initial public table definitions, including the base finance tables.
- `20261130113016_preview_create_public_functions_batch_1.recovered.sql`
- `20261130113018_preview_create_public_functions_batch_2.recovered.sql` — contains a deliberate fixed-VDC UUID redaction; archival only.
- `20261130113021_preview_create_public_functions_batch_3.recovered.sql`
- `20261130113022_preview_create_public_functions_batch_4.recovered.sql`
- `20261130113028_preview_create_public_functions_split_1.recovered.sql`
- `20261130113029_preview_create_public_functions_split_2.recovered.sql`
- `20261130113033_preview_create_public_functions_split_3.recovered.sql`
- `20261130113035_preview_create_public_functions_split_4.recovered.sql`
- `20261130113042_preview_create_public_rls_policies.recovered.sql`
- `20261130113044_preview_create_public_triggers.recovered.sql`
- `20261130113135_tighten_financial_action_receipt_privileges.recovered.sql`
- `20261130113450_secure_financial_actor_labels.recovered.sql`
- `20261130113835_harden_financial_actor_lookup_null_permissions.recovered.sql`
- `20261130161601_restrict_finance_account_visibility_by_role.recovered.sql`
- `20261130165705_tighten_secretary_general_finance_visibility.recovered.sql`
- `20261130165838_restrict_financial_documents_from_general_document_access.recovered.sql`
- `20261204051759_assistant_treasurer_posting_permissions.recovered.sql` — contains a deliberate fixed-VDC/member identifier redaction; archival only.
- `20261204051903_refine_posting_eligibility_read_check.recovered.sql`

The recovery register reports 13 initial schema-capture files normalize identically to the corresponding Preview ledger statements. The two separate constraint-ledger entries do not exactly match the single combined constraint draft. Always use the individual recovered ledger statements and the register's comparison notes; do not treat a combined draft as an exact source.

## Historical feature-branch finance migrations

The historical branch `feature/finance-review-receipts`, reviewed at commit `6abc38397b1ebaa517ddd4a41cfbb257e20bcc5a`, contains 19 supporting migration files. The recovery register compares 18 SQL-bearing candidates with ledger entries: seven exact, seven identical after comment/whitespace normalization, and four structural differences requiring focused review. The remaining same-version/name currency-foundation file is only a candidate because its Preview ledger row has no SQL statement payload.

A convenience archive was copied into the active security branch at:
`docs/research/recovered-sources/finance-review-receipts-branch-migrations-2026-12-15.md`

Do not rely on the convenience archive alone; use the recovery register's per-file comparison and follow-up review.

## One known missing Preview SQL payload

- Ledger version/name: `20261130123000 / multi_currency_foundation`
- Ledger statement payload: `NULL`
- Same-version/name historical candidate: `feature/finance-review-receipts` file `20261130123000_multi_currency_foundation.sql`
- Candidate blob SHA: `cb372683c2ffdeed5fc20daae74e43ea8ca89b24`

The candidate is not proven to be the exact applied SQL. The current schema and later migrations corroborate its currency model but cannot attribute every current object to that migration. Keep it labelled candidate/unverified; do not replay it.

## Current Preview state versus historical recovery archive

A fresh read-only Preview query on 15 December reports 158 migration-ledger entries, latest `20261215200339`. The recovery branch covers the initial 79 Preview entries and 13 Generic entries as recorded on 7 December; it does not cover every subsequent Preview migration. The active security branch contains 90 SQL migration files.

A fresh schema-only export was completed by workflow #49643028929:
- full schema artifact: `16926879219`;
- application schema + ACL artifact: `16928782105`.

The dump is the effective current Preview schema, including current finance RPCs, tables, constraints, policies and triggers. It is not a data backup and is not the original historical migration source. Use it together with recovered ledger statements and the current migration ledger to build the disposable finance test harness.

## Safe implementation sequence

1. Use the recovered initial table/function/policy/trigger statements to understand the original database foundation.
2. Apply the register's redaction and source-difference warnings; never execute the archive files.
3. Compare the historical migration statements with the current Preview schema dump and the current 158-entry ledger.
4. Use the current schema dump to pin the exact current lifecycle RPC definitions and related table/constraint/trigger definitions.
5. Build the isolated PostgreSQL 17 fixture with synthetic VDCs, identities, accounts and transactions. Stub only external Supabase runtime dependencies and explicitly label each stub.
6. Test the exact production function bodies and all role/VDC/ledger/delegation cases from `tests/finance-transaction-lifecycle-acceptance-plan.md`.
7. Keep hosted Auth/PostgREST acceptance separate; it requires an explicitly approved isolated synthetic Preview tenant.
8. Never replay recovered migrations, edit the Preview migration ledger, or deploy to production as part of this recovery/testing work.
