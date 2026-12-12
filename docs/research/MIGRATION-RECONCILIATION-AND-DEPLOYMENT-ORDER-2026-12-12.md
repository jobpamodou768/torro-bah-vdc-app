# Research and VDC migration reconciliation — 12 December 2026

## Purpose and safety boundary

This record separates repository migrations from what is actually deployed in the intended hosted Preview project. It is a deployment-planning aid, not approval to apply migrations.

Target: **Torro Bah Finance Preview**, Supabase project `vnzqwjzqbijilppzanod`.

The latest hosted inspection was read-only. The migration ledger's latest entry is `20261209173116` (`research_delegate_authority_read_scope`). The 13 ledger entries at/after 9 December are listed below. No hosted DDL/DML, migration-ledger edits, respondent data access, fieldwork, or publication activation occurred.

## What the Preview ledger confirms

The 13 recent applied entries are:
- `20261209023412` research governance decision register
- `20261209024231` research governance read permission alignment
- `20261209075550` research fieldwork authorization gate
- `20261209075958` research fieldwork revocation
- `20261209083901` consent withdrawal safeguards
- `20261209083904` enumerator assignment controls
- `20261209085146` assigned fieldwork read scope
- `20261209090349` instrument registry approval
- `20261209091838` instrument question labels
- `20261209164251` governance admin record hardening
- `20261209170333` admin authority enforcement
- `20261209172121` delegate capability scope
- `20261209173116` delegate authority read scope

The Preview ledger uses timestamp-like versions and some normalized names that differ from repository filenames. **Do not infer equivalence from similar names alone.** The canonical migration body and resulting schema must be compared before marking a migration as applied or reconciling history.

## Migration groups that remain outside the observed Preview ledger

### A. Consent, instrument and question safeguards already on main

Repository files `202612090014` and `202612100009`–`202612100019` are not represented by the observed Preview ledger entries:
- relational binding of approved instruments to consent/authorization;
- explicit offline-upload deadline;
- question privacy classification and stable option identifiers;
- trigger-only function EXECUTE revocations;
- null-input validation for consent and authority decisions;
- live-assignment checks and row locking around consent withdrawal;
- deterministic withdrawal/assignment lock ordering;
- current-authorization read-scope enforcement.

These are related but not interchangeable. Review their SQL preconditions, RPC signatures, triggers, RLS, grants and runtime tests as one ordered consent/governance batch. In particular, concurrency changes in `100016`–`100018` must be reviewed together, not cherry-picked.

### B. Indicator catalogue is still on a stacked feature branch

PR #69 (indicator session reliability) and PR #70 (security hardening/catalogue) are drafts stacked on older feature branches, not mainline PRs. A comparison found the PR #69 base branch diverged from main (240 commits ahead / 29 behind at audit time). Do not merge or rebase the entire branch stack blindly.

The catalogue migrations are split across that stack:
- PR #69 branch: `202612100001_research_indicator_catalogue_schema.sql` and `202612100003`–`202612100006` indicator metadata/retirement/history/rule-set migrations.
- PR #70: `202612100002_research_indicator_catalogue_workflow.sql`, `202612100007_research_indicator_rule_set_rls.sql`, and `202612100008_research_trigger_function_execute_restrictions.sql`.

The catalogue workflow depends on its schema and preceding catalogue migrations. Porting only PR #70's workflow migration is unsafe. Port the catalogue as a complete dependency chain, including UI/session reliability and security tests, onto a fresh mainline branch after resolving API/schema conflicts.

PR #70's `100008` also revokes EXECUTE on `research_governance_authority_event_immutable()`. This overlaps the newer mainline `202612100012_revoke_research_authority_trigger_execute.sql`. Retain one canonical authority-trigger revocation in the final deployment plan; do not apply both as independent steps. Mainline `202612100013` additionally restricts `validate_member_role_assignment()`.

### C. Device enrolment and key lifecycle

PRs #116–#118 are closed and their changes are on main:
- #116: device persistence/enrolment/approval/key lifecycle migrations and PostgreSQL runtime tests;
- #117: isolated P-256 device-enrolment Edge Function;
- #118: local Supabase Auth/PostgREST enrolment integration tests.

The device migration files on main are `202612110001`, `202612110002`, and `202612110006`–`202612110009`. Preview currently has no `research_device%` tables, so this is not deployed there. Keep the database foundation, enrolment RPC, manager RLS alignment, challenge key-version, key registry and activation steps in dependency order. The Edge Function remains dormant until separately deployed and authorized. No signed offline sync acceptance or respondent-response capture is included in these merged PRs.

### D. VDC anonymous privilege hardening and officer search-path

PRs #127/#128 are drafts:
- #127 revokes existing anon privileges on four public VDC tables/sequences/functions and removes anon public-schema defaults for future objects.
- #128 removes global default PUBLIC EXECUTE for functions created by `postgres` and `supabase_admin`. This is cross-schema, not limited to public; it requires independent review of Supabase-managed function-creation dependencies and future grants.
- The intentionally public membership-card QR verification RPC remains an explicit exception.
- PR #129 renames the colliding officer search-path migration to `202612100020` and adds migration-version CI protection.

Do not apply PR #128's global default change until its cross-schema compatibility implications are independently reviewed.

## Required order before any Preview deployment

1. **Repository integrity:** merge/reconcile the unique migration-version correction only after its review; verify the full migration directory and the remote ledger use unique, canonical versions.
2. **Baseline reconciliation:** obtain/compare a canonical schema-only baseline and inspect every migration against the actual Preview objects. The ledger's normalized names are not proof of equivalent SQL.
3. **Governance/consent batch:** relational instrument binding, question/privacy metadata, consent validation and concurrency/read-scope safeguards; run PostgreSQL and real local Supabase Auth/RLS tests.
4. **Indicator catalogue batch:** first port PR #69/#70's complete schema → metadata/rules → workflow/history/RLS chain to mainline; reconcile duplicate trigger revocation; run browser, PostgreSQL, session/VDC isolation and CodeQL checks.
5. **Device foundation batch:** apply device persistence before enrolment RPC and subsequent RLS/key lifecycle migrations; run PostgreSQL and local Auth/PostgREST integration tests. Keep gateway deployment separate.
6. **VDC anonymous privilege batch:** apply #127 only after its full catalog/runtime review; evaluate #128's global cross-schema default change separately with a compatibility inventory.
7. **Post-deployment verification:** re-run catalog, RLS, ACL, SECURITY DEFINER search_path, cross-VDC isolation, Auth/RPC and workflow acceptance checks; compare the resulting schema and migration ledger.
8. **Separate release authorization:** only a distinct governance decision can authorize hosted activation, real respondent data, fieldwork, offline collection, or publication.

## Current blockers — do not silently waive

- No independent reviewer has approved PRs #69, #70, #127, #128 or #129.
- PR #69/#70 branch stack is materially diverged from main and must be ported/reconciled, not merged wholesale.
- The hosted Preview migration ledger and repository migration filenames use differing version/name conventions; exact schema/body reconciliation remains necessary.
- The latest Preview has not received the post-9-Dec migration batches.
- PR #128 changes global function defaults across schemas and needs platform compatibility review.
- No real respondent data, fieldwork, publication, hosted migration or Edge Function deployment is authorized by this record.

## Verification record

- Preview target verified: `vnzqwjzqbijilppzanod`.
- Latest read-only migration ledger query: 13 entries from 9 December; final version `20261209173116`.
- Preview catalog: 60 public tables with RLS enabled; 14 Research tables with RLS enabled; no Research device tables.
- PR #116–#118 tests passed on their respective commits; they are closed and on main.
- PR #127 and #128 latest relevant runtime/privilege workflows passed; both remain draft.
- PR #129 migration-version guard and three other relevant workflows passed on its recorded head; it remains draft pending review.
