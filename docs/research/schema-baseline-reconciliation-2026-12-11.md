# Research schema baseline reconciliation

**Snapshot date:** 2026-12-11  
**Target:** Torro Bah Finance Preview Supabase project  
**Purpose:** Prevent accidental replay of an incomplete repository migration set against the hosted preview or production database.

## Current inventory

Read-only inspection found:

- Preview migration ledger: **96 entries**.
- Repository SQL migration files on the Research development branch: **40 files**.
- Normalized filename/ledger-name matches: **27**.
- Preview ledger entries without a normalized repository filename match: **69**.
- Repository migration files without a normalized preview ledger-name match: **13**.

A normalized name match is only a naming comparison. It does **not** prove that the SQL contents are identical, that the migration was applied exactly as committed, or that the current schema is equivalent to the repository.

Repository-only migration filenames in this snapshot:

- `202612090011_research_admin_authority_enforcement.sql`
- `202612090014_research_instrument_consent_relational_binding.sql`
- `202612100009_research_explicit_offline_upload_deadline.sql`
- `202612100010_research_question_privacy_classification.sql`
- `202612100011_research_question_option_identifiers.sql`
- `202612100012_revoke_research_authority_trigger_execute.sql`
- `202612100013_revoke_member_role_trigger_execute.sql`
- `202612100014_research_consent_null_input_validation.sql`
- `202612100015_research_authority_null_decision_validation.sql`
- `202612100016_research_consent_withdrawal_live_assignment_guard.sql`
- `202612100017_research_consent_assignment_row_lock.sql`
- `202612100018_research_withdrawal_assignment_lock_order.sql`
- `202612100019_research_consent_read_scope_current_authorization.sql`


The preview ledger includes generated baseline batches for public tables, constraints, foreign keys, indexes, functions, RLS policies and triggers, as well as finance, membership, documents, officer workflows and Research migrations. The repository does not contain a complete, ordered reconstruction of those baseline batches.

## Known Research drift

Read-only catalog checks previously confirmed:

- The preview contains 14 Research tables and RLS is enabled on each.
- The Research tables expose authenticated read access in the inspected grants/policies; this catalogue observation is not proof that tenant isolation works correctly under real JWT requests.
- The preview's `research_instruments` table does not yet contain the `content_digest` field expected by later branch migrations.
- The preview's `research_fieldwork_authorizations` table does not yet contain the relational `instrument_id`, `instrument_version` and `instrument_digest` binding fields.
- The preview's `research_participant_consents` table does not yet contain the corresponding relational instrument-binding fields. This means the exact instrument-to-fieldwork-to-consent chain from migration 014 is branch-only.
- The preview still has the full unique constraint on `(vdc_id, study_id, participant_ref)`. The branch migration replaces it with a partial unique index for active agreements, allowing a new consent-history row after a prior agreement is withdrawn. The hosted constraint therefore does not yet support the branch's tested re-consent workflow.
- The hosted consent-capture and withdrawal functions do not yet include the latest assignment-lock and lock-order safeguards present in the development branch.
- The hosted migration ledger currently ends with Research governance/delegation migrations from 2026-12-09; the later consent, privacy, offline-deadline and trigger-ACL migrations in this branch remain repository-only.

These differences are expected because the new migrations have not been deployed. No hosted schema changes were made during this inspection.

## Additional consent-access finding

The read-only hosted policy inspection found:
- The enumerator consent-register SELECT policy allowed reads through any active assignment matching the study and fieldwork authorization, without checking the assignment date window or the authorization's current status/date window. It also did not distinguish consent records recorded by different enumerators assigned to the same fieldwork request.
- The consent-event SELECT policy similarly allowed event reads through an active assignment without checking the assignment dates, current authorization status/dates, or whether the requesting enumerator was the event actor/consent recorder.
- The fieldwork-authorization SELECT policy checked active assignment status and assignment dates, but did not require the authorization itself to remain authorized and within its fieldwork date window.

Development migration `202612100019_research_consent_read_scope_current_authorization.sql` addresses this in the branch by:
- limiting enumerator consent reads to records recorded by that enumerator;
- requiring the enumerator's exact study/authorization assignment to be active and within its date window;
- requiring the linked fieldwork authorization to be authorized and within its date window;
- applying equivalent restrictions to enumerator consent-event reads;
- retaining VDC assignment managers and auditors' VDC-scoped access; and
- restricting enumerator withdrawal to their own consent record, while preserving the VDC manager's ability to record a withdrawal after fieldwork closes.

Synthetic PostgreSQL tests cover two enumerators assigned to the same request, expired/revoked fieldwork, own-record withdrawal, denied cross-enumerator withdrawal and auditor visibility. These changes are branch-only and have not been applied to the hosted preview. The hosted policy/function state must not be described as fixed until a separately approved deployment occurs.

## Safe recovery plan

1. Preserve the current preview database. Do not reset it, replay all repository migrations, or apply the 12 repository-only migrations as a batch.
2. Obtain a canonical schema-only export from a secure, authorised database administration route. The export must include table and column definitions, constraints, indexes, views, functions and their definitions, triggers, policies, grants, sequences, extensions and relevant Storage policies. Exclude table rows, Auth records, secrets, keys, Storage object contents and Vault values.
3. Compare that export against the live catalog and repository migration history. Record each difference as: present in preview only, present in repository only, or definition mismatch.
4. Reconstruct a clean baseline only after every baseline component is accounted for and reviewed. Keep the original preview intact during this work.
5. Build disposable-database migration replay from the recovered baseline, then apply the Research migrations in order and run the PostgreSQL and browser suites.
6. Add genuine Supabase Auth/JWT/PostgREST tests using dedicated synthetic accounts and credentials stored only in protected CI secrets. Do not place credentials in source files, issues, PR comments or chat.
7. Only after those checks pass should a separately reviewed deployment plan be prepared. Deployment, fieldwork activation and respondent-response capture remain separate approval gates.

## Real Supabase Auth/JWT/PostgREST test harness

An isolated local Supabase stack is now configured under `tests/supabase-auth-rls/`. The GitHub Actions workflow `.github/workflows/research-auth-jwt-rls.yml` applies the exact branch migration `202612100019_research_consent_read_scope_current_authorization.sql` to a disposable local Supabase database, creates synthetic Auth users through the local Auth Admin API, signs them in to obtain real JWTs, and tests the policies through PostgREST.

The acceptance test passed on both push and pull-request runs on 2026-12-11. It verifies anonymous table/RPC denial, consent capture through the actual RPC using an approved instrument digest, own-record visibility, cross-enumerator denial, cross-VDC isolation, VDC-scoped manager/auditor access, expired-assignment capture denial, expired/revoked authorization read denial, own-record withdrawal, denial after revocation, manager withdrawal after closure, and auditor visibility. It creates synthetic Auth users through the local Auth Admin API, obtains real JWTs by signing in, and exercises both consent capture and withdrawal through PostgREST with those JWTs. The test fixture uses the same VDC permission-engine function implementation already covered by the PostgreSQL runtime suite, with synthetic members, accounts, roles and permissions.

This is a local disposable stack with a minimal synthetic core schema, not a full export of the hosted core schema. It materially improves Auth/JWT/PostgREST coverage but does not replace canonical schema reconciliation or testing against the actual hosted project configuration.

## Current release boundary

- No respondent-response or answer-capture tables, RPCs, Edge Functions or UI.
- No real respondent data or fieldwork activation.
- No offline queue or synchronization activation.
- No hosted database changes or deployment.
- No PR merge without explicit approval.

## Evidence and limitations

The inventory was collected through read-only Supabase migration/table/catalog queries and GitHub repository file listings on 2026-12-11. The available Supabase connector exposes migration history, table metadata and SQL catalog queries, but not a single canonical `pg_dump --schema-only` export operation. Catalog queries can support a structured reconstruction, but they must not be represented as a complete canonical export until all schema objects and dependencies are reconciled.


## 2026-12-12 fresh read-only catalog verification

A second read-only catalog inspection was completed against the active **Torro Bah Finance Preview** project on 2026-12-12. It queried PostgreSQL metadata only; it did not read application rows, Auth users, secrets, Storage object contents or Vault values, and made no schema or data changes.

### Confirmed current state

- Migration ledger remains at **96 entries**. The latest recorded migration is `20261209173116` (`research_delegate_authority_read_scope`). No later Research migration from the current development branch is recorded in the preview.
- The preview contains **14 Research tables**. RLS is enabled on all 14; `FORCE ROW LEVEL SECURITY` is enabled on **0** of them. This is a catalog fact, not a claim that ordinary application roles can bypass RLS; owner and privileged-role behavior must be considered separately in acceptance.
- The catalog currently exposes **14 Research policies**, **7 distinct Research trigger names**, and **30 Research-related functions** under the query's name filter.
- The three-way instrument binding is still absent from the hosted preview: `research_instruments.content_digest`, the `instrument_id` / `instrument_version` / `instrument_digest` fields on fieldwork authorizations, and the corresponding fields on participant consents were not found. The only matching binding-related column found in that targeted check was `research_instruments.instrument_version`.
- The participant-consent table still has the full unique constraint on `(vdc_id, study_id, participant_ref)`; the active-consent partial unique index needed for the tested withdrawal/re-consent history is not present.
- The preview's migration tail still ends at the 2026-12-09 delegated-authority read-scope migration. Therefore the branch's relational instrument binding, newer consent lock-order, current-authorization read-scope, privacy-classification, offline-deadline and trigger-ACL safeguards remain unapplied to the hosted preview.
- The Storage catalog currently reports seven policies on `storage.objects`. These are baseline objects that must be included in a complete cross-system reconciliation; the focused Research inventory does not certify all Storage bucket and policy behavior.

### Reconciliation conclusion

The new read-only check independently confirms the previously recorded critical Research schema drift. The preview is **not** a safe target for replaying the repository migration set, and the branch migration chain is **not** accepted as a hosted-schema baseline. No attempt was made to repair the migration ledger, add missing columns, change constraints, alter RLS, or apply migrations.

### What remains before a canonical baseline can be accepted

1. A complete schema-only export is still required to capture all public and private schema objects and relevant managed-schema policies/grants in one consistent snapshot, including exact definitions and dependencies. The catalog queries above are targeted verification, not a substitute for that export.
2. The prepared manual-only recovery workflow still requires the owner's explicit approval of the read-only hosted connection method and confirmation that the repository may hold the protected `SUPABASE_DB_URL` secret. No such workflow was created or run.
3. After an authorised export, compare object definitions—not filenames alone—and produce a reviewed, reproducible schema-only baseline before attempting disposable migration replay.
4. Keep respondent-response capture, offline synchronization, fieldwork activation, hosted migration and deployment disabled until their separate release gates pass.



## 2026-12-12 mainline update

The repository's `main` branch now contains 42 SQL migration files (fresh GitHub listing). The hosted preview still reports 96 migration-ledger entries, with latest recorded migration `20261209173116`. The mainline Research safeguards merged in PRs #107–#114 have not been applied to the hosted preview. This includes trigger EXECUTE restrictions, NULL-input validation, consent assignment/authorization lock ordering, fieldwork-revocation acceptance coverage, instrument approval negative tests and enumerator consent-read scoping.

A separate read-only catalog check also confirmed the membership approval trigger:
- Table: `public.membership_applications`
- Enabled trigger: `applications_register_approved_member`
- Event: AFTER UPDATE OF `application_status`
- Function: `public.register_approved_applicant()`
- Function security: SECURITY DEFINER, `search_path=""`

This confirms the PR #10 function replacement is connected to the current hosted approval trigger. The original core table/trigger creation is not represented in the current checked-in migration sequence; it belongs in the canonical baseline recovery rather than being recreated blindly.

No hosted changes were made. The complete schema-only baseline remains outstanding; the preview remains unsafe for wholesale repository migration replay.
