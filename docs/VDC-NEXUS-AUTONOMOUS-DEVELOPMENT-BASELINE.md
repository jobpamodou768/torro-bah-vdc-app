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

1. The root README is stale and describes a local-only demonstration prototype. The current root `app.js` contains Supabase client setup and password sign-in code, but the inspected code has no account sign-up flow. Account provisioning must therefore be documented and tested separately from sign-in.
2. The inspected root app still stores officer workspace records in browser `localStorage`. Supabase connectivity in the client does not prove that every module is cloud-backed.
3. The current Android APK workflow copies the `interim-app/` source files and uses an interim package identity. It is not a verified full-system APK pipeline.
4. The current GitHub Actions workflows cover Pages deployment and the interim APK build. A unified automated quality/security test pipeline was not found on the inspected main branch.
5. The main branch has no root `package.json` and no `supabase/config.toml` at the inspected paths. The research branch contains a substantial test suite, including questionnaire, authentication/session, statistical, SQL and permission-engine tests.
6. The main branch has 13 SQL migration files. Two timestamp prefixes are duplicated. The hosted Supabase project's recorded migration history does not match those filenames. Migration history and schema drift must be reconciled before enabling automated migration application.
7. Supabase project inspection found an existing VDC database with membership, role/permission, group, finance, document and membership-card tables. A separate project named "Torro Bah Finance Preview" also exists. The canonical project-to-environment mapping must be documented before further integration.
8. Supabase's read-only security/performance checks reported security warnings, including an anonymously executable SECURITY DEFINER membership-card verification function, broadly executable authenticated SECURITY DEFINER account-approval function, and disabled leaked-password protection. These findings require function-by-function intent and permission review; they are not to be auto-fixed without checking the intended public verification and approval workflows.
9. Several RLS-enabled tables have no policies. This may be an intentional deny-by-default posture; inspect before changing.
10. Feature branches are significantly divergent from main. The research branch and finance-receipts branch in particular must not be merged wholesale. Preserve them and reconcile at file/migration level.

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
