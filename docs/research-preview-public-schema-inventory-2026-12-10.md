# Full public-schema inventory supplement

**Inspection date:** 2026-12-10  
**Environment:** Torro Bah Finance Preview  
**Method:** Read-only PostgreSQL catalog queries; no application rows or secret values read.

This supplements `research-preview-schema-inventory-2026-12-10.md`. It expands the inventory from the Research tables to the complete public-schema object counts.

## Public schema footprint

| Object | Count |
|---|---:|
| Ordinary tables | 60 |
| Sequences | 2 |
| Views | 0 |
| Materialized views | 0 |
| Foreign tables | 0 |
| Public functions | 103 |
| SECURITY DEFINER public functions | 83 |
| RLS policies | 96 |
| Tables covered by at least one RLS policy | 56 |
| Tables with RLS enabled | 60 |
| Tables with FORCE ROW LEVEL SECURITY | 0 |

All 60 ordinary public tables have RLS enabled. None has FORCE ROW LEVEL SECURITY. This is a catalog-level observation, not proof that every policy or function is correct. Owner and service-role bypasses remain relevant to threat modelling and tests.

The 4 tables without a public policy must be individually reviewed for intentional exposure, inaccessible-by-grant design, or missing policy coverage. Do not infer that absence of a policy means public access: effective access also depends on table grants, role membership, and RLS state.

## Public table families observed

The 60 tables include:
- Core VDC and identity: `vdcs`, `members`, `user_accounts`, roles, permissions, role permissions, member role assignments.
- Membership lifecycle: applications, verification, status history, audit logs, card issues, categories.
- Officer and governance workflows: delegations, custom positions, appointments, position applications, vacancies, notifications, officer reports/events/toolkit records.
- Finance: bank accounts, cashbooks, currency settings/catalogue, enabled currencies, exchange rates, categories, transactions, approvals, postings, ledger entries, debts/repayments, payment requests, action receipts.
- Research: the 14 tables documented in the companion inventory.
- A table named `test_table`, which requires provenance and purpose review before a clean baseline is approved.

## Other schemas observed

The catalog lists the following non-system schemas: `auth`, `extensions`, `graphql`, `graphql_public`, `pgbouncer`, `private`, `public`, `realtime`, `storage`, `supabase_migrations`, and `vault`, in addition to temporary schemas created by active sessions.

The existence of a schema does not establish that it contains user data or that it should be exported. In particular:
- Do not export or inspect secret values from `vault`.
- Do not export Auth user rows, tokens, credentials, or identity data.
- Do not export Storage object contents.
- Managed schemas require careful treatment. The standard CLI dump excludes Supabase-managed schemas such as `auth` and `storage`; custom triggers or policies on managed objects may need separate, schema-only reconciliation.
- `private`, `extensions`, `graphql`, `graphql_public`, and `realtime` should be reviewed for project-owned objects before deciding whether they belong in a portable baseline.

## Function inventory caution

The 83 SECURITY DEFINER functions require a systematic privilege and code review. The count does not imply all are unsafe. For each function, the baseline review should record:
- identity arguments and return type;
- SECURITY DEFINER status;
- fixed/empty search_path;
- EXECUTE grants for PUBLIC, anon, authenticated, service_role and owner;
- whether the function is callable as a PostgREST RPC;
- authorization checks, VDC binding, and separation-of-duties checks;
- whether it is trigger-only and therefore should not be directly executable by API roles.

The trigger-function ACL issue documented in the companion inventory is a specific example. PR #83 proposes a narrow fix and static guard, but it is not yet runtime-tested against a clean local Supabase instance.

## Reconciliation implications

A complete baseline is larger than the Research subsystem: 60 public tables and 103 public functions are present, along with 96 policies and non-public schemas. The repository's 32 migration files cannot be assumed to reconstruct this state. The schema-only CLI export and per-object migration reconciliation remain required.

Do not convert the current inventory into a synthetic baseline by hand. Preserve the export as an immutable reference artifact, compare it with repository migrations, and only then construct a reproducible migration chain in a disposable local environment.

## No deployment authorization

This supplement records metadata only. It does not authorize hosted DDL, applying migrations, changing grants, changing RLS policies, creating respondent-response structures, enabling response capture, or activating real-data fieldwork.
