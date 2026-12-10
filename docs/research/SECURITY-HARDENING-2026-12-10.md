# Research Module Security Hardening Record — 10 December 2026

## Scope

This workstream hardens the Research Module's database access posture and browser SDK dependency pinning. All database checks run against a disposable PostgreSQL 17 database with synthetic fixtures and the complete Research Module migration chain. No hosted Supabase project or production records are accessed.

## Findings and corrections

### 1. Metadata rule-set catalogue lacked RLS

The initial security-posture run found that `public.research_indicator_metadata_rule_sets` had no Row Level Security enabled. Its migration had already revoked direct privileges from `PUBLIC`, `anon`, and `authenticated`, and the application reads the catalogue inside protected validation RPCs. Nevertheless, the table was missing the database-level RLS boundary.

Correction: migration `202612100007_research_indicator_rule_set_rls.sql` enables RLS and explicitly retains no direct client grants or read policy. The validation RPCs continue to read it through their SECURITY DEFINER execution context.

### 2. Research authority audit trigger function retained default PUBLIC EXECUTE

The second security-posture run found that `public.research_governance_authority_event_immutable()` retained PostgreSQL's default PUBLIC EXECUTE grant. It is a trigger entry point and does not need to be callable by API roles.

Correction: migration `202612100008_research_trigger_function_execute_restrictions.sql` revokes execution from `PUBLIC`, `anon`, and `authenticated`. PostgreSQL continues to invoke it through its trigger.

### 3. Floating browser SDK version

The main app and preview both loaded Supabase JS using the floating CDN alias `@2`. That allowed the runtime library to change without a repository change or review.

Correction: both pages now pin `@supabase/supabase-js` to `2.120.0`. A Node built-in test fails if either page reintroduces the floating major-version alias. The npm registry listed 2.120.0 as the latest stable v2 release when this work was performed.

## Automated controls added

The disposable PostgreSQL security-posture test checks:

- Every `research_*` table has RLS enabled.
- `anon` has no direct table privileges.
- `authenticated` has no direct table write privileges.
- Any table directly readable by `authenticated` has an explicit SELECT policy.
- Every Research SELECT policy contains an explicit VDC or authenticated-user scope predicate.
- The private metadata rule-set catalogue is not directly readable by `authenticated`.
- Every Research SECURITY DEFINER function has an empty pinned `search_path`.
- No Research function is executable by `anon` or `PUBLIC`.

The CodeQL workflow analyzes JavaScript/TypeScript. The SQL posture test separately checks database catalogues and grants because CodeQL does not validate PostgreSQL RLS configuration. Dependabot is configured to propose weekly GitHub Actions dependency updates.

## CodeQL coverage correction

The first CodeQL run reported a JavaScript parse error in the legacy `preview/app-v69.js` file at the asynchronous reports-panel initializer. The current `preview/index.html` loads `app-v80.js`, and the repository's three HTML entry points do not reference `app-v69.js`; nevertheless, the stale script was corrected by marking the initializer `async`. The security workflow now runs `node --check` against that file. The corrected CodeQL run completed successfully and reported analysis coverage of 95/95 JavaScript files, 12/12 GitHub Actions workflow files, and 3/3 HTML files.

## Validation record

- Disposable PostgreSQL 17 migration-chain run: **passed**.
- RLS, table grants, tenant/user read-policy predicates, SECURITY DEFINER search paths, and function exposure assertions: **passed**.
- Exact Supabase SDK version-pin test: **passed**.
- CodeQL JavaScript/TypeScript analysis: **passed**, with 95/95 JavaScript, 12/12 workflow and 3/3 HTML files analyzed.

## Dependency-audit limitation

No `package.json` or npm lockfile exists in the repository, so an npm dependency-tree audit cannot currently be run against a reproducible installed dependency graph. The directly referenced Supabase browser SDK CDN dependency is pinned and tested. If the project later adopts npm-managed packages, it should add a lockfile and run automated dependency vulnerability checks against that lockfile.

## Explicitly outside this audit

This CI result does not establish the live hosted Supabase project's current state. It does not inspect deployed migration drift, hosted Auth configuration, Storage bucket policies, secrets, production API exposure settings, backup controls, or external infrastructure. Those require a separate read-only review of the actual Supabase project before any production launch or real-data fieldwork.

## Release boundary

This work remains in draft PR #70. It has not been merged or deployed. Real-data fieldwork and publication activation remain disabled.
