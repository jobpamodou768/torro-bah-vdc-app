# Hosted schema baseline observations — 16 December 2026

## Purpose

This note records read-only observations from the connected Main NEXUS and Preview Supabase projects and the successful Preview schema export artifact. It is a targeted security/deployment baseline, **not** a complete schema reconciliation and not authorisation to deploy.

## Project migration ledgers

| Project | Project ref | Recorded migrations | Latest recorded version |
|---|---|---:|---|
| Main NEXUS | `epijlomphuouyrucwcqg` | 14 | `20261216111053` — `optimise_auth_rls_initplan_policies` |
| Preview | `vnzqwjzqbijilppzanod` | 158 | `20261215200339` — `research_device_enrolment_collect_permission` |

The migration ledgers are materially different. They must remain separate; do not copy, backfill, or mark migrations applied across projects merely to make the version lists look alike.

A successful current Preview full schema-only export was produced by workflow run `49825256663` on 16 December 2026 (artifact `torro-bah-preview-schema-only-current`, 136,552 bytes; seven-day private artifact retention). It was downloaded and inspected; the SQL dump contains the hosted schema DDL, including functions, triggers, RLS policies and grants. The earlier Preview application-schema export from run `49658955432` remains available as a historical comparison point. The same workflow's Main export job correctly stopped because repository Actions secret `SUPABASE_MAIN_DB_URL` is not configured; no connection string was exposed. Main is still accessible for read-only catalog queries through the connected Supabase integration, so an initial live catalog inventory was also captured.

## Membership-card QR findings

### Main NEXUS

Read-only live catalog inspection confirms:

- Main uses `public.vdc_membership_cards` and stores a SHA-256 token digest in `token_hash`.
- `issue_vdc_membership_card(uuid,text)` generates 32 random bytes, returns the 64-character hexadecimal token once, and stores its SHA-256 digest.
- The public `verify_vdc_membership_card(text)` still returns VDC name, member name, membership number, membership status, card serial and issue timestamp, in addition to a verification status.
- Anonymous execution is granted.
- `public.financial_approval_limits` has RLS enabled and currently contains zero rows. Both `recorded_by` and `approved_by` are already NOT NULL. The proposed distinct-officer check therefore has no existing rows to reject or rewrite; this is a read-only preflight, not a migration application.

The Main validity-only verifier proposal in this branch is therefore a real privacy reduction. Its timestamp `20261216120000` follows the current Main ledger version `20261216111053`, subject to the complete migration-chain and deployment checks.

A read-only Main catalog inventory confirms 33 public tables, all 33 with RLS enabled; 40 application functions across `public`/`private`; 64 policies; 34 non-internal triggers; and 5 installed extensions. This catalog inventory is useful evidence but is not a substitute for the full `pg_dump` artifact or complete function-definition/ACL comparison.

### Preview

Read-only live catalog inspection confirms:

- Preview uses `public.membership_card_issues` with a plaintext UUID `verification_token`; the `token_hash` column is absent.
- The current issuance RPC returns that UUID token.
- `get_vdc_membership_card_details(uuid)` permits both `manage_members` and `audit_records`, and currently returns the raw UUID token to both.
- The public verifier returns card serial, VDC name, member name, membership number, validity and issue timestamp. Anonymous execution is granted.

A historical migration-ledger entry named `20261214055401_minimise_public_membership_card_verification` is present. The corresponding repository SQL file, `supabase/migrations/20261214050000_minimise_public_membership_card_verification.sql`, still returns card identity fields. It removed a separate internal membership-status field, but it did **not** reduce the public response to validity only. Its comment describing “card identity and validity fields” is consistent with the actual identity-bearing response. This is a gap in the earlier privacy design/name, not evidence that the migration failed to execute.

The Preview proposals in this branch address two separate issues:

1. `202612160003` introduces high-entropy random tokens stored only as SHA-256 hashes for newly issued cards, preserves legacy UUID verification, and prevents audit-only users from retrieving QR credentials.
2. `202612160004` changes the anonymous verifier to return only `VALID` or `NOT VALID`, with the same generic invalid result for unknown, malformed, replaced, revoked and non-approved cards.

The updated Preview client `preview/app-v80.js` and entrypoint `preview/index.html` are included in this branch. The client must use the one-time token returned by the issuance RPC; it must not expect a later card-details call to recover a new hashed token. It must also display only the validity result from the public verifier. The branch includes static and isolated PostgreSQL regression tests for these contracts. This remains unmerged and undeployed.

## Other Preview RPC findings

- `get_financial_account_labels(uuid)` is a VDC-scoped, read-only SECURITY DEFINER RPC. Its current permission predicate includes finance management/view, audit, approve and reject permissions, but omits `verify_payments`. The Preview proposal `202612160005` adds only that permission to the RPC predicate; it does not grant direct bank/cashbook table access or expose account numbers, balances or credentials.
- `review_vdc_officer_report(uuid,text,text)` currently accepts `needs_clarification` with empty or whitespace comments. The Preview proposal `202612160002` rejects that case while preserving the Secretary General then Chairperson review sequence, same-author exclusion and reviewer separation.

## Migration ordering correction required

The Main ledger's latest version is `20261216111053`. The Main financial approval-limit proposal currently uses `202612160001`, which sorts **before** that live version. Do not apply it under that timestamp. After the canonical Main baseline and dependency review are complete, assign it a new, unique version later than the current Main head and update its tests/workflow references consistently.

The Main verifier proposal `20261216120000` is later than the current Main head. The Preview proposals `202612160002` through `202612160005` are later than the current Preview head `20261215200339`, but they remain Preview-only and must be tested/applied in their documented dependency order.

## Safety and deployment status

- All database inspection in this note was read-only.
- No hosted migration was applied.
- No membership, finance, research or officer-report record was changed.
- No role or table permission was widened.
- PR #187 remains draft and unmerged.
- No production deployment is authorised by this note.

## Remaining baseline work

1. Obtain the full Main NEXUS schema-only export. The automated workflow is committed and runs successfully for Preview; the Main job requires the missing repository Actions secret `SUPABASE_MAIN_DB_URL` containing the Main direct database connection string. Retain the export as a short-lived private workflow artifact, not a public repository file. In parallel, continue using the connected Supabase catalog interface for read-only Main metadata checks.
2. Reconcile Main and Preview independently: migration ledger, table/column definitions, constraints, indexes, functions and signatures, triggers, RLS policies, grants, default privileges, extensions and storage policies.
3. Compare the exported live definitions with the corresponding repository migration chain and identify out-of-band changes, missing files and duplicate/renamed versions.
4. Correct the Main approval-limit migration version only after the canonical Main chain is established.
5. Run the PR's PostgreSQL 17 and static client regressions, then complete hosted JWT/PostgREST/RLS and cross-VDC acceptance. Keep all proposals unmerged and undeployed until those gates pass.


## Follow-up hosted catalog checks — 16 December 2026

A second read-only pass confirmed the following project-specific counts directly from the live catalogs (application schemas `public` and `private`, unless stated otherwise):

| Check | Main NEXUS | Preview |
|---|---:|---:|
| Application tables | 33 | 78 |
| Tables with RLS enabled | 33 | 78 |
| Application functions | 40 | 154 |
| Application policies | 59 | 100 |
| Non-internal application triggers | 23 | 74 |
| SECURITY DEFINER functions | 28 | 114 |
| SECURITY DEFINER functions without a function-level `search_path` | 0 | 0 |

All reviewed SECURITY DEFINER functions in both projects have an explicitly configured function-level `search_path` set to the empty path. This is a useful hardening signal, but does not replace review of function bodies, ownership, execute grants, or runtime behavior.

Neither project has an anonymous/public RLS policy on its `public` or `private` application tables in this catalog check. In each project, the only SECURITY DEFINER function found executable by the `anon` role in those schemas is the intended public `verify_vdc_membership_card(text)` RPC. It is also executable by `authenticated`. Preserve this as the narrow public verification surface; the proposed Main and Preview changes reduce the returned data, not the intended ability to verify a card.

The current Main/Preview application policy counts above exclude Storage policies; the earlier Main inventory count of 64 included the broader policy inventory. These scopes must not be mixed when comparing counts.

## Repository workflow cleanup

The redundant `.github/workflows/main-schema-dump.yml` workflow was removed from the remediation branch. It duplicated the Main export and expected a different secret name (`MAIN_SUPABASE_DB_URL`) from the unified Main/Preview workflow (`SUPABASE_MAIN_DB_URL`). The unified workflow remains the single source for the paired schema-only exports. No database or user data was changed by this repository cleanup.


## Direct table-grant review — 16 December 2026

A further read-only privilege check found **no direct table-level SELECT, INSERT, UPDATE or DELETE grants to `anon`** on any `public`/`private` application table in either project.

The `authenticated` role does have direct table privileges on selected application tables in both projects. Every such table was confirmed to have RLS enabled. The granted operations differ by table and by project; therefore the existence of a table grant is not, by itself, proof that every authenticated user can perform that operation. The RLS policy predicates and the actual user/VDC JWT context determine the permitted rows and actions. Conversely, RLS being enabled is not proof that every policy is correct.

None of the application tables in this check has `FORCE ROW LEVEL SECURITY` enabled. This is recorded as a review item rather than automatically changed: table owners and SECURITY DEFINER routines can have different RLS behavior, and forcing RLS without reviewing function ownership, service workflows and privileged operations could break legitimate workflows or still fail to provide the intended boundary.

**Required acceptance before release:** exercise each sensitive table and RPC using real authenticated JWTs for at least two distinct VDCs and each relevant role, including anonymous, ordinary member, Treasurer, Secretary General, Chairperson, Auditor and authorised research/device roles. Verify allowed and denied SELECT/INSERT/UPDATE/DELETE paths, direct PostgREST access, RPC execution, cross-VDC isolation and audit receipts. Static catalog checks alone cannot establish these runtime guarantees.


## Fresh paired export attempt and complete anonymous EXECUTE inventory — 16 December 2026

Workflow run `49828477641` (run 9) was executed from the updated remediation branch:
- Preview full schema-only export **passed** and uploaded artifact `torro-bah-preview-schema-only-current`, artifact ID `17014107050`, size 136,545 bytes (seven-day retention).
- The downloaded SQL is PostgreSQL 17.12 schema output, 1,301,449 bytes, SHA-256 `fba70a5aa11f37e9335ae556cc9a2713dfcc119177bfb138e3a5c3edc0f6a272`. The full dump includes managed Supabase schemas as well as application schemas; it must not be treated as an application-only migration script.
- Main export again failed before connecting because Actions environment variable `MAIN_DATABASE_URL` was empty: repository secret `SUPABASE_MAIN_DB_URL` remains unconfigured. No connection string was exposed.

A broader catalog query enumerated **all** functions in `public`/`private` executable by `anon`, not only SECURITY DEFINER functions:
- Preview: only `public.verify_vdc_membership_card(text)` (SECURITY DEFINER), the intended public verifier.
- Main: `public.verify_vdc_membership_card(text)` (SECURITY DEFINER), plus 11 non-SECURITY-DEFINER trigger functions: `assign_membership_id`, `check_membership_verification`, `protect_debt_repayment_history`, `protect_financial_ledger_entry`, `protect_financial_transaction`, `protect_membership_id`, `protect_new_payment_request`, `protect_verification_decision`, `validate_financial_debt_repayment`, `validate_payment_request_member`, and `validate_vdc_group_member_scope`. Each of those 11 is attached to one or more database triggers (12 trigger attachments total) and is not itself a callable public RPC endpoint by virtue of that grant. This is a privilege-hygiene finding: consider revoking `EXECUTE` from `PUBLIC`/anon on trigger-only functions in a separately tested migration, while preserving trigger execution. Do not change hosted grants until a regression test confirms trigger operations continue to work and the exact grant model is reviewed.
- No anonymous table-level SELECT/INSERT/UPDATE/DELETE grants were found in either project's application schemas.

The following branch checks on this same PR head completed successfully: Preview finance account-label permission regression, migration-version guard, approved-member account provisioning regression, officer vacancy SECURITY DEFINER search_path regression, membership-card QR token security, research statistical indicator catalogue workflow and UI, research trigger-function privilege guard, research project creation release checks, security remediation SQL regressions, and CodeQL. These are repository CI results, not hosted JWT/RLS acceptance.

No hosted migration, grant change, row update, or role mapping was performed.


## Unconditional authenticated policies reviewed — 16 December 2026

The only application-schema RLS policies in either live project whose predicate is literally `true` are:
- `public.permissions`: authenticated SELECT.
- `public.role_permissions`: authenticated SELECT.

The tables contain permission catalogue metadata only (IDs, permission codes/names/descriptions, role and permission IDs, and grant timestamps); they do not contain membership, financial, participant or other VDC operational records. Current row counts are Main 24 permissions / 51 role-permission mappings, Preview 42 / 66. The policies are therefore intentional catalogue visibility for signed-in clients, not unrestricted access to private operational data. No unconditional INSERT/UPDATE/DELETE policy was found by this exact-predicate check. This remains subject to JWT and cross-VDC runtime acceptance.


## Main trigger-only function ACL remediation proposal — 16 December 2026

A focused comparison of live trigger-function ACLs found that Preview already restricts its trigger-only functions to the database owner/service role. Main has 11 trigger-only functions whose ACLs still include PUBLIC, anon and authenticated EXECUTE. These are not intended RPCs; they are attached to existing membership, finance and group-integrity triggers.

Added Main-only proposal migration:
`supabase/migrations/20261216130000_revoke_main_trigger_only_function_execute.sql`
It revokes EXECUTE from PUBLIC, anon and authenticated on exactly those 11 zero-argument trigger functions. It does not drop/recreate triggers, alter trigger bodies, change table grants, or alter service_role's existing explicit EXECUTE grants. It is ordered after the known Main migration head and the already proposed Main approval-limit migration timestamp.

Added isolated PostgreSQL 17 runtime test and workflow:
- `tests/main-trigger-only-function-acl-runtime.sql`
- `.github/workflows/main-trigger-only-function-acl.yml`

The runtime test creates all 11 trigger functions and triggers, applies the migration, asserts PUBLIC/anon/authenticated cannot execute them while service_role retains its grant, and performs an authenticated insert to prove all 11 existing trigger hooks still fire. This is isolated synthetic CI only; no hosted grant changes have been made. Hosted application remains blocked on the canonical Main schema export and full migration reconciliation.


## Latest remediation batch CI and Preview baseline stability — 16 December 2026

On PR head `2cf141513fef0d01a73ca031276548e017b64be4`:
- Main trigger-only ACL isolated PostgreSQL 17 regression passed (run `49830592858`). It verified all 11 functions lose PUBLIC/anon/authenticated EXECUTE, preserve service_role EXECUTE, retain their 11 trigger attachments, and still execute all trigger hooks during an authenticated insert.
- The consolidated finance approval-limit + Main trigger ACL SQL regression passed (run `49830592961`).
- Migration version guard passed (run `49830592756`).
- Membership QR security, including Preview token hardening and Main public-verifier privacy runtime tests, passed (run `49830592887`).
- Research trigger-function privilege guard passed (run `49830592779`).
- Officer-vacancy SECURITY DEFINER search_path regression passed (run `49830592750`).
- Research project-creation static/browser and PostgreSQL runtime checks passed (run `49830592754`).
- Research indicator catalogue PostgreSQL runtime passed (run `49830592794`).
- Research indicator catalogue Playwright UI passed (run `49830592869`).
- Approved-member account provisioning regression passed (run `49830592921`).
- CodeQL passed (run `49830592808`).

The Preview schema-only export from run `49830592796` passed and produced artifact `17015698818` (136,549 bytes; SHA-256 `f1c1afb4ac48a7ebd119375930cc0eb2fd558046136e9b7070eb64d07234ebfc`). Comparing its SQL with the preceding Preview export shows identical 24,997-line content except for the generated pg_dump `\\restrict`/`\\unrestrict` nonce. The Preview schema therefore remained unchanged between these two exports. The SQL file SHA-256 is `8920f40fc565a0365d19cbe628394811b254f17c9e1530559c0a5a0f2433d186`.

Main schema export in the same run remains blocked before connection because `SUPABASE_MAIN_DB_URL` is still absent. This is not evidence of a Main database failure. No hosted SQL, grants, role mappings or data were changed.


## Migration-ledger to repository-source inventory — 16 December 2026

A read-only comparison was made against the live `supabase_migrations.schema_migrations` ledgers and the SQL files present in the PR head tree (`0ea7c240b08024a7926b289b92fe1b077bcfe4cb`). Matching used normalized migration names (removing filename timestamp prefixes); this is a source-inventory check, not proof that a similarly named file has identical SQL.

**Preview**
- Live ledger: 158 entries.
- Repository: 77 files under `supabase/migrations/`.
- 74 ledger entries have a matching normalized migration filename.
- 84 ledger entries have no matching migration source filename in the current tree.
- The unmatched set includes the original Preview baseline/batched schema build (16 entries) and a number of later applied migrations, including officer/reporting, document, finance, membership and December 15 security changes. Two applied December 15 migrations are retained under `docs/preview-migrations/applied/`, but many other ledger entries still have no matching source file in the current tree.
- Two Main remediation proposals are present under `supabase/migrations/` but are not applied (`202612160001...` and `20261216130000...`). In addition, four Preview proposals under `docs/preview-migrations/` and one Main proposal under `docs/main-migrations/` are not applied. The two `docs/preview-migrations/applied/` files are retained copies of already-applied migrations. None of these proposal files should be treated as part of the hosted applied chain.

**Main**
- Live ledger: 14 entries.
- No Main ledger entry has an exact normalized filename match among current `supabase/migrations/` and `docs/main-migrations/` files.
- This is a clear Main migration-source provenance gap. Some repository migrations may be functionally related under different names (for example the RLS init-plan optimization), but that must be established by comparing SQL definitions and live catalog state—not by guessing from names.

**Interpretation and required action**
The live schema-only exports are valuable snapshots of current definitions, but they do not replace the historical migration source chain. Do not regenerate migrations from the live schema and mark them as if they were the original applied history. Preserve the ledgers, recover the missing original SQL from repository history/backups/CI artifacts where possible, and build a separately reviewed, forward-only reconciliation plan for each project. Until that provenance and definition reconciliation is complete, migration deployment and PR merge remain blocked.

Latest PR head `0ea7c240b08024a7926b289b92fe1b077bcfe4cb` keeps PR #187 open and draft. The isolated Main trigger-only function ACL regression and the other reported security/regression workflows passed; the schema export workflow still fails only on the missing Main Actions secret. No hosted database was changed.
