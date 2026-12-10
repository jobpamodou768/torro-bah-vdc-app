# Research: canonical preview schema baseline recovery

Date: 10 December 2026  
Status: read-only environment inventory and recovery plan  
No hosted database changes were made.

## Executive finding

The connected Supabase project named **Torro Bah Finance Preview** is the best currently identified reference environment for reconstructing the VDC platform's existing database baseline. It is already populated with the core VDC schema and the Research governance/fieldwork foundation.

Read-only inspection found:

- 96 migration-history entries in the preview project.
- The GitHub repository contains only 32 SQL files under `supabase/migrations/`.
- The repository has no `supabase/config.toml`.
- The repository's checked-in migration set is not a complete fresh-install history: its early officer/report/document migrations refer to core tables and permission helpers that are not created by the 32 checked-in files.
- The preview project contains the VDC membership, roles, permissions, finance, document, officer and Research tables needed by the current feature set.
- The preview project has no deployed Edge Functions.
- A read-only catalog query found no public table or function with a name matching response, submission or answer. This supports the current boundary that response capture has not been deployed there.

The preview project has therefore been used as a read-only reference only. No migration, SQL mutation, deployment, branch creation, or data change was performed.

## Why the 32-file repository migration set is insufficient

The first officer-report migration creates report tables but immediately references pre-existing objects such as:

- `public.vdcs`
- `public.members`
- `public.user_accounts`
- `public.get_my_vdc_permissions(...)`
- `public.get_my_vdc_role_codes(...)`
- Supabase Auth roles and `auth.users`

Other checked-in migrations depend on existing roles, permissions, document tables, storage objects and finance permission functions. Those foundational objects are not created by the current 32-file repository migration set.

The existing PostgreSQL compatibility fixture creates only a deliberately limited test subset. It is useful for selected migration/runtime tests, but it is not a substitute for the actual VDC baseline.

## What the preview environment currently establishes

The preview project has 96 migration-history entries, including the base public schema, constraints, indexes, RLS, core functions, permission/security hardening, membership, finance, documents, officer reporting, and Research governance/fieldwork history through the delegate-authority read-scope migration.

The Research schema inventory includes governance decisions and events, studies and events, fieldwork authorizations and events, participant consent metadata and events, enumerator assignments and events, questionnaire instruments and events, and governance authority records and events. These tables had RLS enabled in the inspected table listing.

A read-only catalog query returned no matching public tables or functions for response, submission or answer capture. The preview project also returned no deployed Edge Functions.

This is not a full security assessment. RLS enabled does not by itself prove that each policy is correct, and the preview database is not a substitute for a clean disposable environment.

## Migration-history mismatch

The repository's 32 SQL files and the preview project's 96 applied migration records are not a matching, complete sequence. Several feature migrations exist in both places under different version/name histories. Applying the repository's files wholesale to the preview project or a new database without a reconciled migration ledger could replay changes, collide with existing objects, or produce a schema that differs from the hosted preview.

The duplicate version identifiers in the repository were corrected separately in PR #80. That correction makes the checked-in versions unique; it does not reconstruct the missing baseline or prove the whole history can be replayed from zero.

## Safe recovery sequence

1. Treat the preview database as read-only reference material during this recovery phase.
2. Obtain an authoritative schema-only export of the preview project, including tables, constraints, indexes, functions, triggers, RLS policies, grants, extensions, storage buckets/policies and relevant Auth configuration. Exclude all application rows, user identities, secrets and production credentials.
3. Independently compare the export against the 96-entry applied migration ledger and the current GitHub files. Identify which checked-in SQL files are already represented by applied migrations and which are later branch-only changes.
4. Build a canonical migration baseline in a separate disposable local Supabase project, using the actual Supabase CLI and version-pinned configuration. Do not fabricate base tables or permission functions from the partial PostgreSQL fixture.
5. Apply the canonical baseline to an empty local database and verify a clean reset.
6. Apply the pending reviewed Research migrations in dependency order, including the PR #73–#80 stack only after their prerequisites and review conditions are satisfied.
7. Run local Auth-issued JWT and API-level RLS tests with synthetic users from two VDCs. Verify allowed and denied reads/writes, membership revocation, role expiry, consent withdrawal, and authorization changes.
8. Run multi-session PostgreSQL concurrency tests and Playwright browser/network acceptance only after the corresponding implementation exists.
9. Compare the resulting local schema to the read-only preview reference. Explain every intentional difference before any deployment decision.

## Release boundaries

- No respondent-response or answer tables.
- No response submission RPCs or Edge Functions.
- No response UI or offline queue.
- No production or hosted schema changes.
- No real respondent data, fieldwork activation or data collection.
- No migration replay against the preview project during baseline recovery.

## Completion criteria

A clean local Supabase reset is considered proven only when the canonical schema-only baseline and all approved migrations apply successfully to an empty disposable local stack, actual local Auth users receive valid JWTs, API-level RLS tests pass across VDC boundaries, and the resulting schema is reconciled with the preview reference.

Until then, the existing PostgreSQL compatibility workflows remain partial tests and must not be described as full Supabase integration.
