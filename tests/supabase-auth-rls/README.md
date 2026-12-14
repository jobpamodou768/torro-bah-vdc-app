# Local Supabase Auth/JWT/RLS acceptance harness

This test harness runs only against a disposable local Supabase stack in GitHub Actions. It does not use the hosted preview project's URL, keys, database password or service-role secret.

## What it tests

1. Starts local Supabase Auth, PostgREST and PostgreSQL.
2. Creates synthetic Auth users through the local Auth Admin API and signs them in to obtain real JWTs.
3. Builds a minimal synthetic VDC schema using the same VDC permission-engine function implementation covered by the PostgreSQL runtime suite.
4. Applies the exact mainline assignment-eligibility, consent-capture row-lock, withdrawal lock-order and current-consent read-scope migrations (202612100016 through 202612100019).
5. Calls the real consent-capture and withdrawal RPCs through PostgREST.
6. Verifies anonymous access denial, current-assignment and approved-instrument checks, assignment/authorization lock ordering, own-record consent visibility, cross-enumerator and cross-VDC isolation, revoked/expired fieldwork denial, manager withdrawal after closure and Auditor visibility.
7. Verifies role separation using named VDC roles in the synthetic fixture: Secretary General can manage the consent register, Auditor retains audit visibility, and Chairperson's fieldwork-authorization permission alone does not grant consent-register read or withdrawal access.
8. Stops and discards the local stack.

## Important boundary

The fixture is deliberately minimal. It proves that the consent migrations work with real Supabase Auth JWTs and PostgREST behavior; it is not a full clone of the hosted VDC schema and does not prove that every hosted table, policy or RPC is equivalent. Canonical hosted schema reconciliation and broader role-by-role integration tests remain separate release gates.

Never point this workflow at a hosted or production Supabase project. Do not add hosted project credentials to this test harness.


## 2026-12-12 mainline port

This harness is now run from a fresh mainline-based pull request and applies all four consent lifecycle migrations in order. It is complementary to the PostgreSQL 17 runtime suite: this one validates real GoTrue JWT identity and PostgREST RLS behavior against a disposable local Supabase stack.

The named-role assertions are intentionally limited to the permission paths needed by this consent lifecycle test. They do not approve or validate the complete Research permission bundle, and they do not replace hosted JWT/PostgREST testing across all Research tables and RPCs.
