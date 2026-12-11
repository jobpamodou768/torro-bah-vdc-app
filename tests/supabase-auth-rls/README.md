# Local Supabase Auth/JWT/RLS acceptance harness

This test harness runs only against a disposable local Supabase stack in GitHub Actions. It does not use the hosted preview project's URL, keys, database password or service-role secret.

## What it tests

1. Starts local Supabase Auth, PostgREST and PostgreSQL.
2. Creates synthetic Auth users through the local Auth Admin API and signs them in to obtain real JWTs.
3. Builds a minimal synthetic VDC schema using the same VDC permission-engine function implementation covered by the PostgreSQL runtime suite.
4. Applies the exact branch consent-capture and consent-read/withdrawal migrations.
5. Calls the real consent-capture and withdrawal RPCs through PostgREST.
6. Verifies anonymous access denial, current-assignment and approved-instrument checks, own-record consent visibility, cross-enumerator and cross-VDC isolation, revoked/expired fieldwork denial, manager withdrawal after closure and auditor visibility.
7. Stops and discards the local stack.

## Important boundary

The fixture is deliberately minimal. It proves that the consent migrations work with real Supabase Auth JWTs and PostgREST behavior; it is not a full clone of the hosted VDC schema and does not prove that every hosted table, policy or RPC is equivalent. Canonical hosted schema reconciliation and broader role-by-role integration tests remain separate release gates.

Never point this workflow at a hosted or production Supabase project. Do not add hosted project credentials to this test harness.
