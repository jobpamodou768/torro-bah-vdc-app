# Research & Statistics — real Supabase Auth/RLS integration test plan

**Status:** implementation plan; no hosted Supabase project is linked or changed.

## Why a separate local project is required

The existing repository's `supabase/migrations/` contains unrelated, pre-existing application migrations. Research SQL remains design drafts under `docs/sql-drafts/`. Starting the CLI from the repository root would mix the research experiment with the existing application migration history. The integration harness must therefore live in its own project directory under `tests/supabase-local/`, with its own generated Supabase CLI configuration and disposable Docker volumes.

The harness must never run `supabase link`, `supabase db push --remote`, `supabase db reset --remote`, or any command with a hosted database URL. Supabase CLI v3 is local-first, but CI must still use a dedicated working directory and must not receive project credentials.

## Required test layers

1. **Real local Auth:** start the local Supabase stack; create synthetic users through the local Auth HTTP API; obtain access tokens issued by the local GoTrue service. Do not fabricate JWT signatures or rely only on `request.jwt.claim.sub` session settings.
2. **Real request context:** send requests through the local PostgREST API with the local publishable/anon API key and each user's issued bearer token. This exercises the Auth JWT claims and PostgREST role switching.
3. **Tenant isolation:** seed two synthetic VDCs and separate synthetic memberships/role assignments. Confirm a user in VDC A cannot read or mutate VDC B rows, including attempts to change a row's `vdc_id`.
4. **Permission checks:** use the repository's actual permission-engine implementation where it can be imported without unrelated application dependencies. If an isolated fixture implementation is unavoidable, label the test as a fixture and do not call it production-function verification.
5. **Direct table access:** assert that anonymous requests cannot access research tables; authenticated requests receive only the explicitly intended direct table privileges; identity/private-answer/batch tables remain RPC-only.
6. **RPC grants and actor checks:** exercise permitted and denied calls using real local Auth tokens. Check unauthenticated calls, missing permissions, wrong-VDC IDs, inactive/pending memberships, expired assignments, and reviewer/approver self-action restrictions.
7. **Append-only records:** verify that direct INSERT/UPDATE/DELETE on event ledgers is denied to API roles and that only approved RPC transitions create events.
8. **Fail-closed configuration:** assert API roles do not have BYPASSRLS, every exposed research table has RLS enabled, and no unexpected view or function exposes protected data.

## Test data and secrets

- All users, VDCs, memberships, studies, observations and answers are synthetic fixtures created inside the disposable local stack.
- Use only the local CLI-generated API keys and local database password. Never add hosted project IDs, personal access tokens, production JWT secrets, or real VDC data to repository files or CI secrets.
- Do not print local service-role keys, JWTs, passwords or full Auth response bodies in CI logs.
- Disable email confirmation only in the isolated local Auth configuration, if required for deterministic signup tests. Never copy that setting into a hosted environment.

## Implementation sequence

1. Create a separate CLI project directory and generate its configuration with `supabase init`; pin and record the tested CLI version in CI.
2. Configure only the local services required for database, Auth and PostgREST. Keep the harness isolated from the root `supabase/migrations/` directory.
3. Add synthetic base-schema fixtures for VDCs, memberships, roles and permission assignments. Prefer the repository's actual permission function source; otherwise document precisely which semantics are represented by the fixture.
4. Apply the Research SQL drafts in dependency order to the local database only. Keep the eligibility-ledger patch's documented submit-RPC integration gap visible; do not imply it is complete unless the patch is integrated and tested.
5. Add a test runner that creates local Auth users, captures tokens in process memory, makes PostgREST requests, and asserts positive and negative outcomes for every layer above.
6. Run the new job alongside the existing disposable PostgreSQL 17 tests. Retain the existing tests as a fast SQL syntax/catalog layer.
7. Review failures and correct the draft or test fixture; never weaken the expected security outcome to make CI green.
8. Update PR #14's verification notes only after the real local Auth/RLS job passes. The PR remains draft until outstanding privacy, encryption, retention, calculation, and independent security-review gates are satisfied.

## Acceptance criteria

The local integration job passes from a clean checkout with no external Supabase account, no hosted credentials, and no manual dashboard setup. It proves actual local Auth-issued JWTs are accepted by PostgREST and that the Research tables/RPCs enforce tenant and permission boundaries. It does **not** prove hosted-project configuration, production key management, device encryption, or independent security review.

## Implementation status — local integration passed (4 December 2026)

The isolated harness is now implemented under `tests/supabase-local/` and runs in the `supabase-auth-rls-integration` GitHub Actions job. It uses Supabase CLI 3.4.0, a separate project configuration, a disposable local Docker stack, local GoTrue/Auth, and the local PostgREST API. The local SMTP container is excluded because email confirmation is disabled only in this test configuration.

**Verified CI run:** [47392087205](https://github.com/jobpamodou768/torro-bah-vdc-app/actions/runs/47392087205) — all three jobs passed: static security checks, disposable PostgreSQL runtime checks, and real local Supabase Auth/RLS integration.

The local integration job successfully:
- Applied all Research SQL drafts in dependency order to the isolated local Supabase database.
- Passed the catalog/grant/RLS assertions against the actual local Supabase Postgres catalog.
- Created three synthetic users through local GoTrue and used real Auth-issued JWTs with PostgREST.
- Confirmed two VDC users each see only their own VDC's studies.
- Rejected direct cross-VDC questionnaire inserts and attempts to change an existing row's `vdc_id`.
- Allowed a permitted user to create a study through the authenticated RPC and verified that the RPC wrote a `study_created` audit event.
- Rejected cross-VDC RPC calls, calls by a user with no VDC permission, and anonymous RPC calls.
- Rejected anonymous direct table reads, direct reads of private respondent identity, and direct writes to the study event ledger.

**Result:** 27/27 local Auth/PostgREST integration tests passed; 0 failed.

**Important limitation:** the local fixture's `public.has_vdc_permission` function uses synthetic per-user/per-VDC permission rows. It is explicitly a test fixture, not the deployed VDC permission engine. The run proves real Supabase Auth JWT handling, PostgREST role switching, Research RLS, grants, and the tested RPC boundaries against that fixture. It does not yet prove production permission-engine parity, membership lifecycle rules, expired assignments, reviewer/approver separation, or every research RPC. Those remain follow-up tests.

The original `tests/research-postgres-assertions.sql` includes compatibility-harness functional scenarios that deliberately set session-scoped test permissions. The local Supabase job therefore uses a separate catalog-only assertion file and then runs the Auth/PostgREST tests; it does not falsely reuse the compatibility-only session fixture.

The stack is created and destroyed inside GitHub Actions. No hosted project credentials are supplied; no `supabase link`, remote database command, migration promotion, merge or deployment is performed. PR #14 remains draft and unmerged.

## Current boundary

This plan itself changes documentation only. No Research SQL has been promoted into `supabase/migrations/`; no live Supabase database, Finance Preview, membership, roles, deployment or data has been changed. Do not collect real community data with the Research prototype.
