# Production database schema capture — inspection record

Date: 2026-11-30  
Production project: `epijlomphuouyrucwcqg`  
Preview project: `vnzqwjzqbijilppzanod`  
Repository branch: `feature/finance-review-receipts`

## Scope and safety

This capture is catalog-only. No application table rows, member records, auth users, payment requests, approvals, receipts, bank details, or other financial records were exported. No DDL was applied to either project during this capture.

The repeatable read-only extraction queries are in [production-schema-capture.sql](./production-schema-capture.sql).

## Confirmed production inventory

| Object | Count |
|---|---:|
| Public tables | 32 |
| RLS policies | 57 |
| Non-internal triggers | 23 |
| Public-schema functions | 36 |
| Indexes | 71 |
| Constraints | 185 |

RLS is enabled on all 32 public tables. The current policy inventory includes five tables with no policies: `account_status_history`, `delegations`, `membership_categories`, `membership_status_history`, and the empty `test_table`. The `test_table` RLS flag was enabled and verified separately; it has no application policies and no application dependencies.

## Public table inventory

- Identity/governance: `vdcs`, `members`, `user_accounts`, `account_status_history`, `membership_applications`, `membership_categories`, `membership_status_history`, `membership_verifications`, `membership_audit_logs`, `roles`, `permissions`, `role_permissions`, `member_role_assignments`, `delegations`
- VDC groups: `vdc_groups`, `vdc_group_members`
- Finance: `financial_categories`, `financial_payment_requests`, `financial_approvals`, `financial_approval_limits`, `financial_delegations`, `financial_transactions`, `financial_transaction_approvals`, `financial_transaction_postings`, `financial_ledger_entries`, `financial_debts`, `financial_debt_repayments`, `vdc_bank_accounts`, `vdc_cashbooks`, `financial_action_receipts`
- Documents/testing: `vdc_documents`, `test_table`

The column inventory, including data types, nullability, and defaults, has been queried from `pg_catalog`. Constraints, indexes, policies, trigger definitions, function definitions/security settings, grants, extensions, sequences, and view definitions are covered by the read-only capture script.

## Important reconstruction limitations

- The repository migration history does not contain the full history of the production schema; many production objects were created through earlier direct SQL changes.
- Supabase's generated TypeScript database types were also generated from production as a secondary cross-check. Those types are useful for client typing but are not a replacement for executable DDL.
- The current capture is an inspection baseline, not yet a complete, replayable schema migration. In particular, function bodies, all constraints/policies, grants, and dependencies must be staged and dependency-ordered before applying to the empty preview project.
- Supabase-managed `auth` objects and platform configuration must not be recreated as ordinary public-schema DDL. Auth user data must not be copied.
- The preview project remains empty and separate. Do not point the app at production during preview testing.

## Next controlled steps

1. Export the catalog result sets in manageable batches and preserve their exact definitions in version control.
2. Build dependency-ordered schema migrations, reviewing security-definer functions and grants before application.
3. Apply migrations only to the empty preview project.
4. Compare preview catalog counts/definitions against production before any app testing.
5. Keep production untouched and keep PR #3 unmerged until role-based browser tests pass.


## Exact catalog definition capture — 30 November 2026

The following read-only catalog result sets have now been exported from production and committed to this feature branch. These are schema metadata/definitions only; no member rows, user records, auth credentials, payment requests, or financial transaction rows were exported.

- `docs/schema-capture/columns-batch-1.txt` through `columns-batch-4.txt`: complete public table column metadata, defaults, nullability, identity/generated attributes, partitioned across four result batches.
- `docs/schema-capture/constraints.txt`: constraint definitions and validation state.
- `docs/schema-capture/indexes.txt`: index definitions, including partial/expression indexes.
- `docs/schema-capture/policies.txt`: RLS policy definitions.
- `docs/schema-capture/triggers.txt`: non-internal public trigger definitions and target functions.
- `docs/schema-capture/functions-batch-01.txt` through `functions-batch-06.txt`: public function definitions and signatures, exported in six batches.
- `docs/schema-capture/grants-sequences-types-views.txt`: role grants, sequence metadata, public types, installed extensions, and views/materialized views inventory.

All exported files were fetched back from the branch to verify that GitHub stored them. This confirms the catalog extraction is preserved in version control; it does **not** yet mean the preview database has been reconstructed or that these extracts are directly replayable migrations. Next steps are to review dependencies, role/grant assumptions, extension availability, auth/storage dependencies, and function ownership/security settings, then produce ordered migrations and validate them against the empty preview project.


## Completeness cross-check and dependency capture

A fresh production catalog count cross-check returned: 348 table columns, 185 constraints, 71 indexes, 57 policies, 23 non-internal public triggers, 36 public functions, 719 table/sequence grant rows, 1 sequence, 32 public types (including composite row types), 5 installed extensions, and no public views or materialized views. The four column batches and structural export files are committed separately to avoid truncation of large result sets.

Additional metadata captures now include:

- `docs/schema-capture/function-security-acl.txt`: function owner, SECURITY DEFINER flag, function-level settings and effective EXECUTE ACLs.
- `docs/schema-capture/table-ownership-rls.txt`: relation ownership, RLS/FORCE RLS state and relation options.
- `docs/schema-capture/foreign-schema-dependencies.txt`: catalog-visible view/rewrite dependencies from public objects into other schemas.
- `docs/schema-capture/foreign-key-targets.txt`: exact foreign-key target relationships and definitions.

The preview project was rechecked as ACTIVE_HEALTHY and still has zero public relations. No schema has been applied to preview. The migration reconstruction must still account for Supabase-managed auth/storage schemas and platform-level configuration without attempting to clone managed internals or copy auth/storage user data. Function body references that PostgreSQL does not record as catalog dependencies require manual review before migration execution.


## Draft SQL reconstruction artifacts

Catalog-derived draft SQL is now committed under `docs/schema-capture/`:

- `01-create-tables-draft.sql`: 32 public table definitions / 348 columns, without constraints or data.
- `02-constraints-draft.sql`: 185 exact constraints, including foreign keys; intended only after all base tables exist.
- `03-indexes-draft.sql`: 19 standalone indexes; constraint-backed indexes are intentionally omitted because primary/unique constraints create them.
- `04-policies-draft.sql`: 57 RLS policy definitions; helper functions and RLS enablement must exist first.
- `05-triggers-draft.sql`: 23 public trigger definitions; trigger functions must exist first.
- `06-functions-batch-1.sql` through `06-functions-batch-4.sql`, plus `06-functions-split-1.sql` through `06-functions-split-4.sql`: all 36 function definitions in replayable SQL form, split to avoid tool size limits.
- `07-enable-rls-draft.sql`: RLS enablement statements for all 32 public tables.

These files are explicitly drafts, not approved deployment migrations. Table/constraint/policy/trigger/function ordering and privilege hardening still need a final dependency review. Exact production function ACLs are preserved separately, but broad EXECUTE grants are not blindly replayed. No draft SQL has been run against preview or production.
