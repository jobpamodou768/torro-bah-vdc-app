# Research preview schema inventory and reconciliation findings

**Inspection date:** 2026-12-10  
**Environment:** Torro Bah Finance Preview (read-only inspection)  
**Purpose:** Record a safe schema inventory before attempting a reproducible local Supabase baseline.

## Safety boundary

This document records catalog metadata only. The inspection used read-only catalog queries and Supabase metadata operations. It did not read application records, Auth user records, credentials, tokens, secrets, encryption keys, or storage object contents. No hosted DDL, migration, data write, deployment, or configuration change was made.

This is an inventory, **not** a schema dump, migration baseline, proof of policy correctness, or authorization to apply migrations.

## Confirmed environment facts

- Supabase migration ledger: **96 entries**, from `20261130112921` through `20261209173116`.
- Repository migration folder at the time of the prior audit: **32 SQL files**. The two histories do not correspond one-to-one.
- The repository does not yet contain a complete `supabase/config.toml` and fresh-install migration sequence.
- The preview project has **no deployed Edge Functions**.
- The preview has **no public tables or functions whose names match response, submission, or answer capture** (from the prior read-only catalog check).
- No Research views were returned by the public-schema view inventory query.

## Research table inventory

Fourteen `public.research_*` tables were found:

| Table | Columns | RLS enabled | RLS forced |
|---|---:|---|---|
| research_enumerator_assignment_events | 7 | yes | no |
| research_enumerator_assignments | 14 | yes | no |
| research_fieldwork_authorization_events | 7 | yes | no |
| research_fieldwork_authorizations | 16 | yes | no |
| research_governance_authorities | 18 | yes | no |
| research_governance_authority_events | 7 | yes | no |
| research_governance_decisions | 25 | yes | no |
| research_governance_events | 7 | yes | no |
| research_instrument_events | 7 | yes | no |
| research_instruments | 15 | yes | no |
| research_participant_consent_events | 7 | yes | no |
| research_participant_consents | 16 | yes | no |
| research_studies | 12 | yes | no |
| research_study_events | 7 | yes | no |

The Research tables cover governance decisions and authority, studies, fieldwork authorizations, enumerator assignments, participant consent metadata/history, and instrument registry/history. They do not represent a respondent-answer store.

## Access-control inventory observations

- One SELECT policy was found for each of the 14 Research tables. The policies use VDC permission checks and, where appropriate, enumerator assignment relationships to scope reads.
- No direct INSERT, UPDATE, or DELETE policy was returned for these Research tables.
- The inspected table grants show `authenticated` with SELECT on the Research tables; mutation is routed through narrowly named database functions rather than ordinary authenticated table writes.
- Research event tables have immutability triggers for UPDATE/DELETE.
- Many Research workflow functions are SECURITY DEFINER and use an empty search_path setting. This is a useful hardening pattern, but it is not by itself proof that function bodies, grants, RLS, and tenant checks are correct.
- All 14 Research tables have RLS enabled, but none has FORCE ROW LEVEL SECURITY. Owner/service-role bypass behavior must be accounted for in testing; RLS-enabled does not mean every database role is constrained by RLS.
- The catalog returned no Research views.

### Least-privilege finding requiring review

The trigger function `public.research_governance_authority_event_immutable()` has an ACL that includes EXECUTE for PUBLIC (shown as an empty grantee), `anon`, `authenticated`, `service_role`, and `postgres`. It is a trigger function and should be reviewed for unnecessary direct EXECUTE grants. Do not change the hosted grant as part of this inventory. First compare the relevant repository migration and intended function-privilege allowlist, then add a targeted regression test and migration on a feature branch if the intended policy is confirmed.

Other Research trigger functions in the same catalog query did not show PUBLIC/anon EXECUTE grants. This discrepancy should be investigated before any release.

## Extension metadata caution

The Supabase extension listing includes both installed and available extensions. Only entries with a non-null installed version should be treated as installed. The inventory confirmed installed versions for `pgcrypto`, `uuid-ossp`, and `pg_stat_statements`; the remainder of the listing is not evidence that those extensions are installed.

## What this inventory does not establish

- It does not capture complete DDL for every public table, constraint, index, trigger, function body, grant, storage object, Auth setting, or schema.
- It does not prove that the preview's RLS policies are correct under real Supabase JWT/API execution.
- It does not prove cross-VDC isolation, concurrency safety, key custody, or cryptographic deployment readiness.
- It does not make the 32 repository migrations a complete fresh-install sequence.
- It does not authorize creation of respondent-response tables, submission RPCs, Edge Functions, response UI, offline queues, or fieldwork.

## Required reconciliation sequence

1. Obtain a canonical schema-only export from the preview using a supported Supabase/Postgres export path. Exclude all table data, Auth users, storage objects, secrets, keys, and credentials.
2. Reconcile the 96 applied migration ledger entries against the repository's 32 migration files by version, name, and resulting object definitions. Identify missing foundational migrations, renamed histories, and duplicate/replayed work.
3. Capture complete schema metadata for public and required Supabase-managed schemas: columns, defaults, constraints, indexes, policies, grants, functions and definitions, triggers, views, sequences, enums, extensions, storage buckets/policies, and required roles. Avoid user rows and secret-bearing configuration.
4. Build a clean local Supabase configuration and baseline only from verified source material. Do not invent missing core VDC tables or permission helpers.
5. Run local migrations on a disposable database, then test with actual local Supabase Auth-issued synthetic JWTs and API-level RLS checks using at least two synthetic VDC tenants.
6. Add negative tests for cross-VDC reads/writes, unauthorized RPC execution, immutable audit events, consent withdrawal, fieldwork revocation, and concurrent/replayed actions.
7. Use Playwright for browser acceptance only after the local backend and test fixtures are reproducible.

## Release boundary remains unchanged

No respondent-response tables, answer-capture endpoints, response submission RPCs, response Edge Functions, response UI, offline response queue, or real-data fieldwork activation may be introduced until the relational instrument binding, consent-history, privacy, authorization, key custody, and security prerequisites have been separately reviewed and approved.
