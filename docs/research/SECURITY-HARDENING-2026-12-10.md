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
- Authenticated execution of Research `SECURITY DEFINER` functions is restricted to an explicit allowlist of approved RPC names; unexpected privileged functions and missing approved RPC grants fail CI.

The CodeQL workflow analyzes JavaScript/TypeScript. The SQL posture test separately checks database catalogues and grants because CodeQL does not validate PostgreSQL RLS configuration. Dependabot is configured to propose weekly GitHub Actions dependency updates.

## Authenticated Research RPC allowlist and overload hardening — 11 December 2026

The database security test now checks both sides of the authenticated Research `SECURITY DEFINER` RPC boundary:

- An explicit allowlist rejects any unexpected Research privileged function executable by `authenticated`.
- Every allowlisted RPC must exist and be executable by `authenticated`.
- An allowlisted name cannot conceal additional authenticated `SECURITY DEFINER` overloads; overloads are counted and rejected.

The first run of the overload assertion exposed a test-query defect (nested aggregate calls), not an application authorization failure. The query was corrected to aggregate a grouped subquery. The latest run on commit `e93d78a05e12caba4dee8420fec85871d5baaa68` passed on PostgreSQL 17, including the full migration chain, RLS/grant/search-path checks, RPC allowlist and overload assertions, SDK pin check, and JavaScript syntax check.

The indicator catalogue workflow also passed on the same commit. Its successful result validates the catalogue's schema and workflow migrations and their governance, consent, instrument, and source-binding dependencies.

## Expanded source-review observations

- The study, instrument, fieldwork, enumerator, and consent RPC paths reviewed derive the actor from `auth.uid()` and apply the relevant VDC permission or exact active assignment checks.
- Indicator authoring and source-binding RPCs require the VDC-scoped `manage_research_indicators` permission. Indicator review and retirement require `review_research_indicators` and reject actors who also hold the management permission. Validation requires either the management or review capability.
- Enumerator consent recording is constrained to the authenticated enumerator's active assignment for the exact VDC, study, and currently authorised fieldwork record, with the approved study and consent protocol checked.
- The consent-withdrawal channel remains caller-reported, not independently identity-verified, as detailed below.

This is a documented source-review snapshot, not a claim that every Research helper, all 33 non-Research privileged functions, or the hosted Supabase deployment has completed an independent security audit. Real-data collection and publication remain disabled.

## CodeQL coverage correction

The first CodeQL run reported a JavaScript parse error in the legacy `preview/app-v69.js` file at the asynchronous reports-panel initializer. The current `preview/index.html` loads `app-v80.js`, and the repository's three HTML entry points do not reference `app-v69.js`; nevertheless, the stale script was corrected by marking the initializer `async`. The security workflow now runs `node --check` against that file. The corrected CodeQL run completed successfully and reported analysis coverage of 95/95 JavaScript files, 12/12 GitHub Actions workflow files, and 3/3 HTML files.

## Validation record

- Disposable PostgreSQL 17 migration-chain run: **passed**.
- RLS, table grants, tenant/user read-policy predicates, SECURITY DEFINER search paths, and function exposure assertions: **passed**.
- Exact Supabase SDK version-pin test: **passed**.
- CodeQL JavaScript/TypeScript analysis: **passed**, with 95/95 JavaScript, 12/12 workflow and 3/3 HTML files analyzed.

## Dependency-audit limitation

No `package.json` or npm lockfile exists in the repository, so an npm dependency-tree audit cannot currently be run against a reproducible installed dependency graph. The directly referenced Supabase browser SDK CDN dependency is pinned and tested. If the project later adopts npm-managed packages, it should add a lockfile and run automated dependency vulnerability checks against that lockfile.


## Read-only audit of the hosted preview project

The linked `Torro Bah Finance Preview` Supabase project was inspected without changing its schema or settings.

### Research data access

- All 60 public tables currently have RLS enabled.
- All 14 currently deployed Research tables have RLS enabled.
- On each of those 14 Research tables, `anon` has no direct SELECT privilege; `authenticated` has SELECT but no direct INSERT, UPDATE, or DELETE privilege.
- The deployed Research SELECT policies are scoped through VDC permission checks or the assigned enumerator's authenticated user ID and active assignment.
- Research SECURITY DEFINER RPCs use an empty pinned `search_path` and are not executable by `anon`.
- The live `research_governance_authority_event_immutable()` trigger function did retain default execution grants to `PUBLIC` (therefore `anon`) and `authenticated`. It is a non-SECURITY-DEFINER trigger function whose body only raises the append-only protection exception. Migration `202612100008_research_trigger_function_execute_restrictions.sql` removes those unnecessary grants. It has not yet been applied to the hosted project.
- The project currently has no public-schema views. Both Storage buckets inspected (`vdc-documents` and `vdc-member-photos`) are private, with authenticated Storage policies tied to VDC permissions.

### Hosted migration drift

The preview project's migration history currently ends at `20261209173116` (`research_delegate_authority_read_scope`). The following later repository migrations are not recorded in the hosted project:

- `202612090014_research_instrument_consent_relational_binding.sql`
- `202612100001` through `202612100008` (indicator catalogue, validation, rule-set, and security-hardening migrations).

Consequently, the new indicator catalogue and metadata rule-set table are not yet present in the hosted preview schema. The hosted project has not been changed; the migrations must be applied in the correct order only after the feature branch is accepted and the deployment plan is authorised.

### Other Supabase security-advisor findings

These are broader VDC platform/Auth findings, not Research-table RLS failures:

- One anonymous SECURITY DEFINER function is exposed: `verify_vdc_membership_card(text)`. It is the public QR membership-card verification endpoint. The function pins an empty `search_path`, filters by a UUID verification token generated with `gen_random_uuid()`, and returns the limited card-verification fields. Its public disclosure purpose should remain explicitly approved.
- The advisor reports 55 `SECURITY DEFINER` functions executable by `authenticated`. A direct read-only catalogue query confirmed that this total includes 22 Research RPCs and 33 non-Research RPCs. The 22 deployed Research `SECURITY DEFINER` RPCs all have an empty pinned `search_path`, are not executable by `anon` or `PUBLIC`, and are executable by `authenticated` as their intended RPC role; each still requires function-level authorization review. The 33 non-Research functions require a separate function-by-function authorization review. The advisor warning alone does not prove that any individual function is exploitable.
- Leaked-password protection is disabled. The Supabase organization is on the Free plan, and current Supabase documentation states this feature is available on Pro and above. No paid upgrade or Auth setting change was made.
- Four RLS-enabled tables without policies were reported outside the Research tables (`delegations`, `membership_card_issues`, `membership_categories`, and `test_table`). Their intended access model and grants should be reviewed in the broader platform audit.

The currently deployed Research fieldwork-authorization, participant-consent, and enumerator-assignment tables each showed zero rows in this metadata-only check. This is a row-count observation only and does not authorise future data collection.

## Explicitly outside this audit

This CI result does not establish the live hosted Supabase project's current state. It does not inspect deployed migration drift, hosted Auth configuration, Storage bucket policies, secrets, production API exposure settings, backup controls, or external infrastructure. Those require a separate read-only review of the actual Supabase project before any production launch or real-data fieldwork.

## Release boundary

This work remains in draft PR #70. It has not been merged or deployed. Real-data fieldwork and publication activation remain disabled.

## Function-level authorization review — initial findings

A source review of the core study, instrument, fieldwork, enumerator, consent, and delegated-governance RPC paths was performed after the database-wide posture checks. This is an initial review, not a completed approval of all deployed or proposed Research RPCs.

### Controls confirmed in the reviewed paths

- Study creation checks the VDC-scoped creation permission. Study approval and rejection check the VDC-scoped approval permission and prevent the creator from deciding their own submission.
- Instrument creation/submission checks the management permission. Instrument approval checks the separate approval permission, rejects an actor who also has the management permission, and prevents the creator from approving their own instrument.
- Fieldwork requests require the request permission and an approved study. Authorization requires the separate authorization permission and prevents the requester from approving their own request. The relational-binding migration additionally checks the exact approved instrument identity, version, and content digest at request and authorization time.
- Consent recording checks current fieldwork authorization, approved study, exact instrument binding, consent-protocol reference, and an active enumerator assignment (or the narrowly scoped assignment-management permission). The active-agreement uniqueness rule is protected by both an advisory transaction lock and a partial unique index.
- Delegated administrative recording checks the exact VDC, action code, delegate identity, approved authority, date window, independent approver, and active approved VDC membership. The authority lifecycle has separate proposal/decision/revocation events and regression coverage for self-approval, auditor denial, cross-VDC use, and post-revocation use.

### Consent-withdrawal attribution limitation

The withdrawal RPC records the authenticated actor in the append-only consent event, but the `p_channel` value (`participant`, `guardian`, or `authorized_representative`) is supplied by that same caller. The database therefore records the reported source of a withdrawal request; it does not independently authenticate the participant, guardian, or representative who originated it. This must not be presented in the UI or reports as identity-verified proof of who requested withdrawal.

Before real-data fieldwork is enabled, the consent workflow must clearly distinguish:
- the person or channel reported as requesting withdrawal;
- the authenticated officer/enumerator who recorded it; and
- any independent evidence or verification actually captured.

The current actor/event audit is useful traceability, but it does not by itself resolve this attribution limitation. No real-data collection is authorised by this review.

### Remaining review boundary

The initial review does not complete a function-by-function authorization assessment of every Research RPC, every helper invoked by those RPCs, every non-Research permission helper, or the broader 33 non-Research SECURITY DEFINER functions. The complete migration chain still requires controlled integration testing, and the hosted preview remains behind the repository migration head. No hosted database changes were made.
