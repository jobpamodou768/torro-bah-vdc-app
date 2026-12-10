# Research local Supabase Auth/RLS integration readiness

Date: 10 December 2026  
Status: readiness assessment and gated test plan only  
Scope: synthetic test identities and disposable local infrastructure

## Executive finding

The repository has a useful PostgreSQL 17 integration harness, but it does not yet provide a complete local Supabase integration environment.

At the inspected PR #78 head:

- PostgreSQL CI starts a disposable PostgreSQL 17 service and applies selected migrations.
- `tests/fixtures/research-postgres-bootstrap.sql` supplies compatibility objects, including a test implementation of `auth.uid()`.
- `tests/research-postgres-real-permission-engine.sql` exercises the VDC role/permission engine against synthetic rows.
- Existing Playwright browser checks are installed and run by the Research project-creation workflow.
- No `supabase/config.toml` is present.
- No `supabase/functions/` Edge Function implementation is present.
- The compatibility database is not the Supabase local stack: it does not run GoTrue, PostgREST, Supabase's actual JWT verification, the Supabase gateway, or production-equivalent Auth/RLS request handling.

Therefore, current PostgreSQL checks are valuable SQL/runtime tests, but they must not be described as completed Supabase Auth/RLS integration or end-to-end response-capture security tests.

## What is currently covered

| Layer | Current evidence | What it does not prove |
|---|---|---|
| SQL migration/runtime | Disposable PostgreSQL 17 workflows apply selected Research migrations and run SQL assertions. | Supabase gateway, Auth, or full production schema behavior. |
| VDC permission logic | Synthetic accounts, roles, memberships and permission rows exercise the permission engine. | Actual JWT issuance/verification or every deployed RLS policy path. |
| Browser | Playwright is installed by an existing workflow for current Research project UI checks. | No respondent capture UI or capture endpoint exists to test. |
| Encryption contract | Node WebCrypto tests exercise synthetic AES-GCM envelope vectors. | Key custody, browser-to-server confidentiality, database enforcement, or production cryptographic readiness. |
| Release guard | Static checks prevent premature response tables/capture calls. | It does not replace integration tests once a reviewed implementation exists. |

## Required local Supabase foundation

Do not add a speculative Supabase configuration or response-capture implementation merely to make a workflow appear complete. First review the whole migration history and establish a disposable local project that can safely apply the repository's actual schema.

When that review is complete, the local integration environment should:

1. Pin a reviewed Supabase CLI version and commit a valid `supabase/config.toml`.
2. Start only disposable local Supabase services in CI; no hosted project URL, service key, production secret, or live VDC account may be used.
3. Apply the complete migration chain from an empty local database, not just a hand-picked subset, and fail on any migration error.
4. Create synthetic Auth users through the local Auth service and obtain real local JWTs. Do not insert fake identities directly into `auth.users` for Auth integration tests.
5. Exercise requests through the local Supabase API gateway as anonymous, authenticated, and service-role callers. Test the real JWT claim and RLS path, not only direct SQL execution as the database owner.
6. Create two synthetic VDC tenants and prove cross-tenant reads and writes are denied, including attempts using a valid user from the wrong VDC.
7. Verify inactive membership, revoked roles, expired assignments, insufficient permissions, and service-role boundaries.
8. Keep service-role credentials inside the disposable CI process; never expose them to browser code or Playwright.
9. Add Edge Function integration only after a separately reviewed function exists. Test authentication, authorization, input limits, error handling, idempotency and privacy-safe logs.
10. Destroy the local stack after the workflow and retain only non-sensitive test results.

## Required test layers once the implementation exists

### A. PostgreSQL behavior and concurrency

Use multiple independent database sessions to test simultaneous identical submissions, idempotency-key reuse with altered payloads, rollback on partial failure, and race conditions involving consent withdrawal, authorization revocation, assignment revocation, instrument replacement and key-version changes.

A single-session SQL test is not evidence of concurrency safety.

### B. Supabase Auth and RLS

Use actual local Auth-issued JWTs and API requests. Verify both allowed and denied paths. Include two-tenant isolation, role changes, disabled accounts, expired assignments, consent withdrawal, and attempts to bypass intended policies through direct REST calls.

### C. Edge/API boundary

No capture Edge Function is currently present. If one is proposed later, review it independently before wiring it into a workflow. It must not accept plaintext protected answers, trust client-supplied identity or permission claims, or log answer bodies and secrets.

### D. Playwright acceptance

Only after an approved capture UI and API exist, use synthetic data to verify mobile and desktop behavior, consent confirmation, authorization failures, duplicate retries, safe error messages, and absence of plaintext protected answers in browser network requests, storage, console output and telemetry.

Playwright is a UI and browser-network acceptance layer; it does not replace database concurrency tests or direct Auth/RLS tests.

## Release gates — all required

- [ ] Supabase configuration and full migration chain reviewed.
- [ ] Fresh local Supabase stack starts and migrates successfully in CI.
- [ ] Synthetic users authenticate through local Auth and receive valid JWTs.
- [ ] Real API-level RLS tests pass for allowed and denied cases.
- [ ] Cross-VDC isolation passes for reads and writes.
- [ ] PostgreSQL multi-session concurrency and idempotency tests pass.
- [ ] Any proposed Edge Function receives separate code and security review.
- [ ] Playwright verifies the approved UI and network privacy properties.
- [ ] Key custody, rotation, recovery and operational responsibilities are independently reviewed.
- [ ] Aggregate-only question handling has a separately approved design; individual answer persistence remains prohibited for that classification.
- [ ] Governance approvals and fieldwork authorization are separately completed before any real-data collection.

## Explicit non-goals of this readiness change

This document does not create respondent/response tables, capture RPCs, Edge Functions, a response UI, an offline queue, encryption application code, or a live Supabase project. It does not authorize fieldwork, respondent-data collection, deployment, or merging prerequisite pull requests.

The existing compatibility harness remains useful and should be retained. Its limits must remain visible until the real local Supabase integration layer is implemented and independently verified.
