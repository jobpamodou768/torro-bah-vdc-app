# Research & Statistics test-harness security review — 8 December 2026

**Branch:** `work/research-integration-reconciliation-2026-12-08`  
**Reviewed source:** `feature/research-community-intelligence-foundation`  
**Status:** Bounded review of test architecture and selected authorization fixtures. Not a production security sign-off.

## 1. Purpose

This review distinguishes the disposable PostgreSQL compatibility tests from the local Supabase Auth/PostgREST tests. It checks whether test-only authorization shortcuts are isolated from application execution and records the limits of the evidence.

## 2. Disposable PostgreSQL compatibility harness

The file `tests/fixtures/research-postgres-bootstrap.sql` creates local compatibility roles and minimal Auth/VDC tables. Its initial `public.has_vdc_permission(text, uuid)` stub authorizes by reading two custom settings:

- `app.test_allowed_vdc`
- `app.test_allowed_permissions`

The PostgreSQL assertion script sets those values in synthetic test sessions. This is a deliberately simplified test double; it is **not** the Preview permission engine and must never be deployed or used by the application.

The later workflow step `tests/research-postgres-real-permission-engine.sql` replaces the stub with a copy of the inspected Preview permission function and synthetic authorization tables. It tests active approved members, tenant mismatch, reviewer/approver separation, audit-only access, no-role users, pending accounts, inactive assignments, wrong-VDC assignments and expired assignments.

**Boundary:** this improves confidence in the permission function's expected semantics, but remains a synthetic PostgreSQL reproduction. It does not execute the hosted Preview function, its actual schema, live role mappings or production grants.

## 3. Local Supabase Auth/RLS harness

The separate `tests/supabase-local` job starts a disposable Supabase stack, installs a synthetic VDC authorization fixture, applies the SQL drafts locally, creates users through GoTrue signup, and sends requests through PostgREST using the returned access tokens.

The local fixture's `has_vdc_permission` body mirrors the inspected Preview implementation and does not use the compatibility harness's `app.test_allowed_*` settings. Fixture seeding is performed through the local database URL by the test runner; ordinary test-user requests use Auth-issued JWTs.

This is the stronger integration layer for validating actual Supabase Auth, RLS and PostgREST behaviour. It still tests a fresh local database with synthetic schema and records, not the hosted Preview project. It also does not prove behaviour of unimplemented client-side encryption, key custody, offline storage, exports, device proof service, or all production deployment settings.

## 4. Confirmed positive controls

- The custom-GUC permission stub is located in the disposable PostgreSQL bootstrap fixture, not in the application SQL drafts reviewed.
- The workflow has a later test step that replaces the stub with the inspected VDC permission-engine logic before its dedicated permission-semantic assertions.
- The local Supabase integration suite obtains JWTs from GoTrue and calls PostgREST; it does not rely on client-supplied actor IDs for the request identity.
- The local fixture's permission helper derives the actor from `auth.uid()`, checks active account and approved membership, binds membership and assignment to the target VDC, checks assignment dates and activity, checks active role, and then checks the permission code.
- The fixture comments explicitly mark its schema and rows as test-only and synthetic.

## 5. Remaining test-hardening work

1. Add a source-level guard that rejects references to `app.test_allowed_permissions` and `app.test_allowed_vdc` outside the disposable PostgreSQL fixture/assertion paths. This protects against accidental copying of the test bypass into application SQL or hosted migrations.
2. Add an explicit test that the local Supabase permission helper is not replaceable or bypassable by an authenticated request, and that ordinary API roles cannot write authorization tables.
3. Expand the guessed-UUID / cross-VDC matrix systematically across every tenant-scoped resource and every RPC that accepts both a VDC ID and a row ID.
4. Exercise simultaneous and overlapping permissions for every workflow stage, including returned/resubmitted cycles and concurrent transitions.
5. Preserve the exact function signature, owner, SECURITY DEFINER flag, search path and effective EXECUTE ACL inventory as machine-readable CI evidence.
6. Compare the local fixture schema/function against the read-only Preview catalog before each migration proposal; a copied function body can become stale when Preview authorization changes.
7. Keep the compatibility test-double result, the mirrored permission-engine result and the local Supabase integration result reported separately. Do not collapse them into a claim that hosted production authorization has been tested.

## 6. Release position

The inspected test architecture provides useful layered evidence and no reviewed test-only custom-GUC shortcut was found in the local Supabase application-request path. The compatibility harness intentionally contains a permissive test double; that shortcut is confined to disposable test setup and must remain so.

This review does **not** close the previously recorded P0/P1 blockers: application key lifecycle, trusted device proof and revocation, VDC-approved retention/holds, server-derived aggregate pipeline, repeated-query differencing policy and enforcement, all-resource tenant-isolation testing, independent workflow separation review, or production function ACL/ownership validation.

No hosted Supabase database, production schema, live VDC permission, role assignment, or application deployment was changed.
