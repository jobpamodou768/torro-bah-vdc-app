# VDC Nexus — Autonomous Development Foundation

**Audit date:** 2026-12-07  
**Status:** Baseline inspection; no production changes made  
**Product name:** VDC Nexus (provisional working name; subject to name/domain clearance)

## Purpose

Build the existing multi-VDC management product forward without restarting, losing prior work, or treating the Torro Bah workspace as the product itself. Torro Bah remains the first configured VDC workspace, with its own identity and branding.

## Development governance

- Preserve the existing interim app branch independently. Do not merge it into the full system or modify it as part of this initiative.
- Preserve all existing feature, research, diagnostic, and documentation branches until their contents have been inventoried and reconciled.
- Do not merge divergent branches wholesale. Compare file-level changes, identify dependencies, then selectively port and test.
- Do not apply migrations, reset databases, create Supabase projects/branches, delete data, or change live authentication settings without explicit approval.
- Use existing GitHub and Supabase connections first. Prefer GitHub Actions for hosted automation so local computer installation is not a prerequisite.
- Keep production releases behind verified tests and an explicit release decision.
- Never use real confidential, personal, membership, research, or financial data in preview fixtures.

## Repository baseline

- Repository: `jobpamodou768/torro-bah-vdc-app`
- Default branch: `main`
- Audited main commit: `1ad41085f05e5aa12e0e51d2307d53e67467dcad`
- A separate interim app branch exists: `interim/torro-bah-record-keeping-app` (preserved).
- A substantial research branch exists: `feature/research-community-intelligence-foundation`.
- Additional finance, documents, governance, officer-reporting, security, diagnostics, and preservation branches exist.

## Initial findings

1. The root README describes an old local-only prototype and is stale relative to the actual preview application. The live preview entrypoint is `preview/index.html`, which loads `preview/config-v51.js` and `preview/app-v80.js`; the root `app.js` is not the active preview application.
2. The active preview client points to the Supabase project named `Torro Bah Finance Preview` (`vnzqwjzqbijilppzanod`). Its active application uses Supabase password sign-in and a browser-local Officer Toolkit draft cache with a cloud record path. No self-service sign-up flow was found in the active app. Account provisioning must be documented and tested separately from sign-in.
3. The active app's auth-state listener handles password recovery but the inspected version does not centrally lock the workspace on an external `SIGNED_OUT` event. A separate research branch contains a regression-tested central session-lock improvement; it should be reviewed and selectively ported.
4. The active preview service worker `preview/sw-v95.js` caches successful same-origin GET responses beyond a strict static asset allowlist. The research branch contains a tighter explicit-static-path allowlist and regression tests. This is a security hardening candidate for selective integration.
5. The current Android APK workflow copies `interim-app/` source files and uses an interim package identity. It is not a verified full-system APK pipeline. The Pages workflow preserves the repository root and the existing `/preview/` route.
6. The main branch has no root `package.json` and no `supabase/config.toml` at the inspected paths. The research branch contains a substantial test suite, including questionnaire, authentication/session, statistical, SQL and permission-engine tests, plus a GitHub Actions workflow that uses disposable PostgreSQL and local Supabase services.
7. The main branch has 13 SQL migration files, including duplicate timestamp prefixes. Two active Supabase projects exist: the generic project (`epijlomphuouyrucwcqg`) and `Torro Bah Finance Preview` (`vnzqwjzqbijilppzanod`). The active preview points to the latter, whose hosted migration ledger is much larger than the checked-in main migration set. Do not run `db push`, reset, or migration repair until exact project/environment ownership and migration history are reconciled.
8. Read-only Supabase advisor checks reported security warnings in both projects. The Finance Preview project has multiple SECURITY DEFINER functions executable by `anon`, including permission/helper and trigger-like functions. Some may be intended for internal triggers, but exposure via RPC must be reviewed individually. The generic project also has a public membership-card verification function and a broadly executable account-approval function. Leaked-password protection is disabled in the generic project. No automatic permission changes were made.
9. All listed public tables in both projects have RLS enabled. The presence of RLS without policies may be an intentional deny-by-default posture; inspect before changing.
10. The repository contains 29 named branches in the inventory snapshot. Many feature branches diverge significantly from main. The research branch is identical to `preservation/complete-system-baseline-2026-12-05`; neither should be merged blindly. Reconcile changes at file/migration/test level.

## Toolchain plan

### GitHub
- Source of truth for code, review branches, pull requests, and change history.
- Use a dedicated integration branch for toolchain and baseline work.
- Require pull-request checks before any production merge.

### Supabase CLI
- Introduce only after a local/CI config and migration-history reconciliation plan is approved.
- Run local or ephemeral validation only. Never link or push to the hosted production project as part of routine CI.

### Playwright
- Add end-to-end smoke, responsive/mobile, authentication, role-permission, membership and finance workflow tests in stages.
- Use synthetic fixtures only. Tests must not post real transactions or alter real member records.

### GitHub Actions
- Run static checks and tests on pull requests and relevant pushes.
- Keep the existing Pages and APK workflows separate until the full-system Android packaging source is verified.
- Publish build artifacts only after the correct full-system build has passed.

## Non-negotiable governance and finance rules

- Treasurer prepares and submits financial requests.
- Secretary General independently verifies; does not approve or reject payments.
- Chairperson approves or rejects; rejection requires a reason.
- Auditor independently audits.
- Assistant Treasurer may assist but cannot post unless explicitly authorised.
- Enforce separation of duties and prevent self-approval.
- Preserve immutable decision, audit, appointment, and financial histories.

## Required status vocabulary

Every module must be reported separately as:
- **Designed**
- **Implemented**
- **Connected**
- **Tested**
- **Released**

Do not label a module complete merely because its interface or database tables exist.

## Next work sequence

1. Complete branch and commit inventory, including all preservation and feature branches.
2. Map each existing feature to its implementation, migration, tests, and environment.
3. Reconcile Supabase projects and migration history without modifying hosted data.
4. Establish safe local/CI Supabase validation.
5. Add Playwright smoke and mobile checks, then workflow and permission tests.
6. Integrate existing work selectively and produce a verified full-system web and Android release pipeline.
