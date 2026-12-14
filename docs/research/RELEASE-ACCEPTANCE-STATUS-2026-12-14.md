# Research & Statistics — consolidated release acceptance status

**Snapshot:** 2026-12-14  
**Base:** `main` at `7919f427d7d1fcc83dd91c6d3d6397bfd4c092ed`  
**Status:** Development acceptance evidence collected; not a live-data release approval.

## Purpose

This record groups the existing Research project, instrument, fieldwork, enumerator and consent controls into one release-acceptance view. It avoids creating duplicate projects, duplicate migrations or parallel reviews. The existing Torro Bah preview study `TB-RESEARCH-001` remains the reference UI test case; its approval is not treated as fieldwork authorization.

## Consolidated automated acceptance

The existing workflow `.github/workflows/research-project-creation.yml` already applies the Research migrations in dependency order to a disposable PostgreSQL 17 database and runs the associated runtime tests. It also runs the Chromium/browser contracts and JavaScript syntax checks.

The earlier consolidated PR run recorded here was commit `ff2732386f11aa09718ddd9f8c5ac5f7990fe6a0`. The later current-head verification is recorded in the final section below.

- `postgres-runtime`: passed the migration sequence and tests for project submission/approval/rejection, independent fieldwork authorization and revocation, enumerator assignment and eligibility, instrument registry and independent approval, governance audit/VDC isolation, adaptive questionnaire rules, stable option identifiers, consent read-scope and current authorization, relational instrument binding, upload deadlines and question privacy safeguards.
- `static-and-browser`: passed project contracts, Research shell/browser tests and JavaScript syntax checks. The assignment-only browser test opens the Fieldwork panel before checking its assignment form; the earlier hidden-panel assertion issue is resolved in the tested ancestor.

**Important:** these checks use synthetic fixtures and disposable CI environments; they are not full hosted Auth/JWT/PostgREST acceptance. A separate local Supabase Auth/JWT/PostgREST harness exists for consent capture, withdrawal, current authorization, enumerator isolation and manager/auditor read scope. It uses synthetic accounts and data. Its present scope is limited and does not cover every Research table, RPC and approved role; its workflow path filters did not cause it to run on this PR revision.

## Read-only hosted Preview verification

The active Preview database was inspected without changing the study or authorizing fieldwork:

- `TB-RESEARCH-001` — `Household Water Access Study` — status `approved`.
- Study history contains the submission and approval events. No decision history was edited or deleted.
- No instrument is registered for this study.
- No fieldwork authorization exists for this study.
- The respondent-collection UI continues to state that collection is disabled.
- The device sync-batch table contains zero rows, has RLS enabled and is directly readable only through its restricted authenticated read grant.
- All 31 Research tables have RLS enabled. Eight internal tables have no direct policies and no direct grants to `anon` or `authenticated`.
- All 76 Research-related functions have an empty locked `search_path`; 49 are SECURITY DEFINER, none is executable by `anon`, and 39 are executable by `authenticated` (subject to the function's own checks).
- The Preview migration ledger and repository contain 51 Research/security-related migration entries/files. Forty-nine migration slugs matched directly before this correction; the anonymous-grant hardening migration is present under a different ledger name.
- The repository migration `202612140002_research_question_branch_rules.sql` was applied to Preview as migration `research_question_branch_rules` (ledger version `20261214114441`). The live validator now delegates to the retained base validator and enforces ordered `display_if` rules.
- Read-only function tests against Preview accepted a valid Mason-to-trade branch and rejected both a forward reference and an unknown controlling option. The test used only synthetic JSON; no instrument or response record was created.
- Supabase security lint reported no critical-severity issues. Warning findings include the deliberately public QR membership-card verifier, disabled leaked-password protection (previously deferred without a paid upgrade), and 72 authenticated-executable SECURITY DEFINER functions across the full public schema. The latter is a generic linter finding, not proof that each function is vulnerable; it requires a function-by-function authorization review. Research functions were separately verified to use an empty locked search path. No blanket privilege change was made in response to these warnings.

These are targeted checks, not a complete canonical schema export or full hosted Auth/JWT/PostgREST acceptance.

## Whole-project Preview baseline inventory

A read-only catalog inventory of the active Preview project (vnzqwjzqbijilppzanod, PostgreSQL 17.12) recorded the following structural snapshot:

- Schemas with application/platform objects: public (77 tables), auth (27 tables), storage (10 tables), realtime (3 tables), supabase_migrations (1 table), vault (1 table), plus extensions (2 views), graphql, graphql_public, and private.
- Refreshed repository inventory script output: 122 relations (118 tables, 3 views, 1 partitioned table), 1,373 columns, 777 constraints, 359 indexes, 86 non-internal triggers, 108 policies, 152 public/private functions, 137 catalog types, 4 sequences, 1,539 table-grant entries, 300 default-privilege entries and 5 installed extensions. These counts use the script's documented catalog scope and should not be compared directly with earlier broad catalog totals that used different filters.
- Preview migration ledger: 143 rows after the latest default-privilege correction. Repository main: 74 SQL migration files; the active PR branch contains the additional corrective migration. Direct name comparison is not a reliable parity test because Preview contains a large bootstrap/batched baseline and renamed historical entries.
- A normalization pass found 62 repository migrations with a corresponding Preview ledger name or equivalent slug. Twelve repository filenames needed individual reconciliation: eight already had equivalent Preview ledger entries or live implementation (including approved-member account provisioning); four were genuine gaps and have now been applied from the exact main migration files:
  - 20261214100100_restrict_vdc_officer_authenticated_table_privileges.sql
  - 20261214100300_bind_financial_permissions_to_member_identity.sql
  - 20261214100400_lock_legacy_financial_approval_workflow.sql
  - 20261214100500_lock_financial_debt_direct_writes.sql
- Post-application checks confirmed officer appointment and event tables no longer allow direct authenticated update/insert respectively; officer report workflow retains its intended insert/update scope; the financial permission function now requires members.user_id = user_accounts.id; direct authenticated inserts into financial_approvals are denied while the protected decision RPC remains executable; and authenticated direct update/delete on financial debt records are denied with a locked-search-path trigger enforcing draft-only insertion.
- The account-provisioning trigger was already present in Preview under applications_register_approved_member; no duplicate trigger or backfill was run. Its missing repository filename was therefore treated as a naming/history mismatch, not as a missing live feature.

This catalog snapshot is an inventory, not a canonical DDL export. Supabase's documented canonical export path is supabase db dump --db-url ... -f schema.sql, which requires an authenticated database connection string and CLI environment. The connected database interface used for this review exposes catalog SQL and table metadata but not a raw pg_dump artifact or database password. Therefore the full DDL baseline remains outstanding; no credentials were requested or exposed and no reset/replay was attempted.
## Release gates still outstanding

The following remain separate gates and must not be marked complete merely because CI passes:

1. Obtain a canonical schema-only dump from an authorized CLI environment, then compare the complete DDL (including grants, RLS, policies, triggers, functions, extensions and storage/auth customizations) against the repository. The catalog inventory and migration-history reconciliation are completed as far as the connected interface permits.
2. Full hosted Auth/JWT/PostgREST acceptance across Research tables, RPCs and all approved role/permission combinations.
3. Formal VDC approval of any additional role or permission bundle; no Research Manager bundle is to be invented.
4. Documented ethics review, participant notice, privacy/retention/deletion and disclosure-risk controls.
5. Real-device enrolment, key lifecycle, revocation and recovery drills; signed offline synchronization remains disabled.
6. Any respondent-response persistence/capture implementation and its independent security, consent and privacy acceptance.
7. Separate formal VDC release authorization for live fieldwork and, later, public statistical publication.

## Explicit no-change boundary

This acceptance record does not create another study, questionnaire, instrument, fieldwork request, enumerator assignment or participant record. It does not alter the approved status of `TB-RESEARCH-001`, issue or revoke a fieldwork authorization, deploy an Edge Function, enable respondent collection, activate offline synchronization or publish statistics. One narrowly scoped hosted Preview migration was applied to correct adaptive questionnaire branch validation; this is not a production deployment or fieldwork authorization.

The Chairperson's project approval is only project-level approval. Fieldwork remains separately gated by an independently approved request, approved instrument/version binding, enumerator eligibility and consent safeguards. CI success is not governance authorization.


## Additional anonymous default-privilege reconciliation — 2026-12-14

A complete catalog query identified schema-scoped default ACLs that were not represented by the earlier current-object grant check. Preview had zero direct `anon` grants on public tables, but `postgres` and the Supabase-managed `supabase_admin` owner each retained default grants for future public tables, sequences, and functions.

- Updated the repository hardening migration and runtime test to target the application migration owner, `postgres`, only. The connected Preview database role is not a member of `supabase_admin`, so attempting to alter that managed owner's defaults would fail; no attempt was made to elevate privileges or change managed-role ownership.
- Added and applied `20261214130000_revoke_anon_postgres_public_defaults.sql` to Preview. Preview ledger version: `20261214122057`.
- Verified after application: zero `anon` default ACL entries for `postgres` in schema `public`; zero direct `anon` public-table grants; the intentionally public `verify_vdc_membership_card(text)` function remains executable by `anon`.
- Remaining boundary: `supabase_admin`-owned schema-scoped defaults remain because this project connection cannot administer that managed role. These are not application migration defaults and were left untouched. This limitation remains documented for release review; it is not represented as fully closed.

The catalog inventory is still not a canonical `pg_dump --schema-only` export. No application rows, respondent data, consent records, or fieldwork records were created or changed.


## Hosted Research role/policy ACL matrix — read-only verification (14 Dec 2026)

A fresh read-only Preview catalog audit checked all 31 `public.research_*` tables, their RLS state, direct API-role grants, SELECT policies, and Research SECURITY DEFINER functions. No data rows were read or changed.

- All 31/31 Research tables have RLS enabled.
- Neither `anon` nor `authenticated` has direct table write privileges (INSERT, UPDATE, DELETE) on any Research table. No direct `anon` table privileges were found.
- Every Research table with direct authenticated SELECT access has an explicit SELECT policy. The 23 current SELECT policies use user identity, VDC permission, active enumerator assignment, and/or current authorization scope. The remaining Research tables are not directly exposed through authenticated table SELECT grants.
- Research function inventory: 76 functions; 49 SECURITY DEFINER; zero executable by `anon`; 39 executable by `authenticated`; zero SECURITY DEFINER functions without an empty pinned `search_path`.
- The live permission mapping currently observed is: Secretary General — create research projects, manage governance, instruments, enumerator assignments and indicators, and request fieldwork; Chairperson — approve research projects and instruments, authorize fieldwork and review indicators; Auditor — audit Research history. This is a catalog observation, not formal approval of the role bundle.

**Acceptance boundary:** these checks validate the hosted catalog's current grants and policy definitions, not actual hosted user JWT/PostgREST behavior for every Research role. The existing isolated local Auth/JWT harness exercises consent lifecycle and cross-user/VDC access using synthetic users; it is not a full hosted schema clone. A complete role-by-role hosted acceptance run remains outstanding and must not be inferred from catalog checks or CI success.

No fieldwork authorization, participant consent, instrument, enumerator assignment, respondent or response record was created. The existing study status and fieldwork gate were not changed.


## Reproducible schema-only export path

Added manual workflow `.github/workflows/preview-schema-dump.yml` on this branch. It runs Supabase CLI `db dump` against the Preview database URL stored as the GitHub Actions secret `SUPABASE_DB_URL`, uploads only `preview-schema.sql` as a private-repository workflow artifact, and retains the artifact for seven days. It does not export table data, request or print the connection string, apply migrations, or modify the database.

To use it, an authorized repository administrator must add the Preview database connection string as Actions secret `SUPABASE_DB_URL` (Settings → Secrets and variables → Actions → New repository secret), then run Actions → Export Preview schema-only baseline → Run workflow, selecting this branch. If the secret is absent, the workflow stops with a clear setup error and no database action occurs. Download the artifact and attach it in this conversation for DDL comparison. Treat the connection string as a password: store it only as a GitHub secret and never paste it into chat, issues, source files or workflow logs.

Supabase's CLI dump excludes Supabase-managed internal schemas; this provides the canonical application-schema baseline for repository reconciliation, not a full backup of Auth/Storage internals or project settings.


## Synthetic named-role JWT separation checks — 14 Dec 2026

Expanded the isolated local Auth/JWT/PostgREST consent harness to use the named VDC roles Secretary General, Chairperson and Auditor in its synthetic permission fixture. The test now verifies all 6 observed Secretary General permissions, all 4 observed Chairperson permissions, and the Auditor's observed audit permission through authenticated JWTs, plus cross-role denials for unrelated permissions. The consent lifecycle checks additionally verify that Chairperson's fieldwork-authorization permission alone does not grant consent-register read or consent-withdrawal authority. This is a targeted separation-of-duties check for the consent lifecycle, not approval of the full role bundle and not full coverage of all 31 hosted Research tables or RPCs. The earlier run was superseded when the permission matrix was expanded. All accounts and records are synthetic and created only in the disposable local CI stack; no hosted Preview data or credentials are used.


## Latest consolidated CI result — 14 Dec 2026

**Verified head:** `e7df80b30db9da9dd1ca93c0d210634ae74580d7`  
**Pull request:** [#181](https://github.com/jobpamodou768/torro-bah-vdc-app/pull/181) — draft, open, not merged.

All 10 check runs on this exact head completed successfully:

- CodeQL security analysis.
- Real local Supabase Auth sign-in, JWT identity and PostgREST RLS acceptance for the synthetic named-role and consent-separation harness.
- Officer-vacancy SECURITY DEFINER search-path regression.
- Anonymous public-schema grant regression.
- Approved-member account-provisioning regression.
- Research trigger-function privilege guard.
- Supabase migration-version guard.
- Research project-creation PostgreSQL runtime checks.
- Static/browser acceptance.
- JavaScript/TypeScript analysis.

The previous Auth/JWT run on the parent revision failed because the Chairperson denial assertion was attempted only after the Secretary General test had already withdrawn the same synthetic consent. That made the consent inactive and returned a lifecycle error (HTTP 400) before the permission-denial assertion could be evaluated. The test order was corrected so the Chairperson denial is checked while the consent is still active. The rerun on the verified head passed. This was a test-sequencing correction; the expected authorization denial was retained.

**What this proves:** the listed automated checks pass on the exact commit above in the configured CI environments. It does not prove complete hosted Preview JWT/PostgREST coverage across all 31 Research tables, every RPC, or every formally approved VDC role bundle.

**Still outstanding:** canonical schema-only Preview export and full DDL comparison; full hosted role-by-role Auth/JWT/PostgREST acceptance; formal VDC approval of role/permission bundles; ethics/privacy/retention review; real-device enrolment and recovery drills; respondent capture implementation and independent acceptance; and explicit VDC authorization before live fieldwork or publication.

No live fieldwork or respondent collection was enabled by these tests. No hosted Preview data or credentials were used by the local Auth/JWT harness. PR #181 remains unmerged; merge requires explicit user approval.
