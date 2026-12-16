# Supabase Migration Recovery Register

**Recovered:** 2026-12-07, read-only from the two connected project migration ledgers.

## Recovery result

- Preview ledger: 79 entries; 78 contain a SQL statement payload; 1 has `statements = NULL`.
- Generic project ledger: 13 entries; all 13 contain a SQL statement payload.
- Total SQL snapshots recovered: 91.
- Snapshots with redactions: 4 (fixed VDC/auth identifiers and/or personal membership details).
- Missing SQL payloads: 1.
- No SQL was executed during recovery. No hosted schema, data, settings or migration history was changed.

All recovered files are archival references, not a runnable migration chain. Each file has a warning header. Redacted files are deliberately non-executable. Do not copy these into `supabase/migrations/` or replay them.

## Root migration candidate comparison

Of the 13 current root migration files, the 13 semantically named Preview ledger entries were compared with the statement text stored in the Preview migration history:

| Ledger version | Ledger name | Current root migration file | Comparison |
|---|---|---|---|
| `20261202120848` | `officer_reporting_foundation` | `202612020001_officer_reporting_foundation.sql` | source differs |
| `20261202121220` | `officer_reporting_workflow_separation` | `202612020002_officer_reporting_workflow_separation.sql` | exact |
| `20261202121339` | `officer_reporting_version_snapshots` | `202612020003_officer_reporting_version_snapshots.sql` | exact |
| `20261202135210` | `officer_report_duplicate_guard` | `202612020002_officer_report_duplicate_guard.sql` | exact |
| `20261202143509` | `require_resubmission_before_review` | `202612020003_require_resubmission_before_review.sql` | exact |
| `20261202160137` | `shared_officer_toolkit_records_foundation` | `202612020004_shared_officer_toolkit_records_foundation.sql` | source differs |
| `20261202160243` | `shared_officer_records_active_account_read_policy` | `202612020005_shared_officer_records_active_account_read_policy.sql` | source differs |
| `20261202161602` | `secretary_general_read_only_finance_visibility` | `202612020006_secretary_general_read_only_finance_visibility.sql` | source differs |
| `20261202165155` | `officer_vacancies_and_member_applications` | `20261202170000_officer_vacancies_and_member_applications.sql` | source differs |
| `20261202165602` | `secure_officer_vacancy_workflow` | `20261202173000_secure_officer_vacancy_workflow.sql` | exact |
| `20261203011914` | `approved_member_vacancy_access_and_notifications` | `20261203120000_approved_member_vacancy_access_and_notifications.sql` | exact |
| `20261203154854` | `document_view_only_chairperson` | `20261203160000_document_view_only_chairperson.sql` | exact |
| `20261203160539` | `member_governance_document_access` | `20261203180000_member_governance_document_access.sql` | source differs |

Five current root files match their ledger statement text exactly. Eight do not. The recovered ledger snapshots preserve the SQL that was actually recorded as applied, so the repository versions must not automatically be treated as the applied originals.

## Complete ledger inventory

| Project | Version | Recorded name | Recovery status |
|---|---|---|---|
| preview | `20261130112921` | `preview_create_public_base_tables` | recovered statement |
| preview | `20261130112941` | `preview_add_primary_unique_check_constraints` | recovered statement |
| preview | `20261130112943` | `preview_add_foreign_key_constraints` | recovered statement |
| preview | `20261130112947` | `preview_add_public_indexes` | recovered statement |
| preview | `20261130112949` | `preview_enable_public_rls` | recovered statement |
| preview | `20261130113016` | `preview_create_public_functions_batch_1` | recovered statement |
| preview | `20261130113018` | `preview_create_public_functions_batch_2` | recovered with redactions |
| preview | `20261130113021` | `preview_create_public_functions_batch_3` | recovered statement |
| preview | `20261130113022` | `preview_create_public_functions_batch_4` | recovered statement |
| preview | `20261130113028` | `preview_create_public_functions_split_1` | recovered statement |
| preview | `20261130113029` | `preview_create_public_functions_split_2` | recovered statement |
| preview | `20261130113033` | `preview_create_public_functions_split_3` | recovered statement |
| preview | `20261130113035` | `preview_create_public_functions_split_4` | recovered statement |
| preview | `20261130113042` | `preview_create_public_rls_policies` | recovered statement |
| preview | `20261130113044` | `preview_create_public_triggers` | recovered statement |
| preview | `20261130113125` | `preview_create_membership_sequence` | recovered statement |
| preview | `20261130113130` | `harden_function_execution_and_search_paths` | recovered statement |
| preview | `20261130113133` | `apply_authenticated_table_privilege_allowlist` | recovered statement |
| preview | `20261130113135` | `tighten_financial_action_receipt_privileges` | recovered statement |
| preview | `20261130113142` | `preview_explicit_function_execute_allowlist` | recovered statement |
| preview | `20261130113450` | `secure_financial_actor_labels` | recovered statement |
| preview | `20261130113835` | `harden_financial_actor_lookup_null_permissions` | recovered statement |
| preview | `20261130113907` | `create_membership_number_sequence_if_missing` | recovered statement |
| preview | `20261130123000` | `multi_currency_foundation` | missing SQL payload |
| preview | `20261130125625` | `add_cross_currency_transfer_snapshots` | recovered statement |
| preview | `20261130125645` | `validate_cross_currency_transfer_snapshots` | recovered statement |
| preview | `20261130125755` | `remove_gmd_only_financial_trigger_checks` | recovered statement |
| preview | `20261130125820` | `make_delegations_and_approvals_currency_aware` | recovered statement |
| preview | `20261130125844` | `support_multicurrency_transaction_submission_and_posting` | recovered statement |
| preview | `20261130130155` | `protect_enabled_currencies_used_by_open_finance` | recovered statement |
| preview | `20261130131612` | `20261130190000_financial_transaction_action_receipts` | recovered statement |
| preview | `20261130131630` | `20261130190500_revoke_transaction_receipt_trigger_function_execute` | recovered statement |
| preview | `20261130133027` | `20261130194000_validate_financial_transaction_currency_precision` | recovered statement |
| preview | `20261130141025` | `allow_verifiers_and_rejectors_to_review_finance_accounts` | recovered statement |
| preview | `20261130150027` | `preview_seed_torro_bah_test_membership` | recovered with redactions |
| preview | `20261130161601` | `restrict_finance_account_visibility_by_role` | recovered statement |
| preview | `20261130165705` | `tighten_secretary_general_finance_visibility` | recovered statement |
| preview | `20261130165838` | `restrict_financial_documents_from_general_document_access` | recovered statement |
| preview | `20261130181609` | `membership_vdc_security_foundation` | recovered statement |
| preview | `20261130181653` | `membership_workflow_integrity_and_audit` | recovered statement |
| preview | `20261130181747` | `membership_two_officer_verification_workflow` | recovered statement |
| preview | `20261130183345` | `fix_user_accounts_rls_recursion_preview` | recovered statement |
| preview | `20261130192559` | `flexible_officer_positions_and_approval_workflow` | recovered statement |
| preview | `20261130192709` | `tighten_officer_appointment_vdc_validation` | recovered statement |
| preview | `20261201001346` | `add_single_call_vdc_permission_list` | recovered statement |
| preview | `20261201013551` | `standard_member_profiles_private_photos` | recovered statement |
| preview | `20261201014026` | `correct_member_photo_folder_policy` | recovered statement |
| preview | `20261201022832` | `membership_card_issuance_and_public_verification` | recovered statement |
| preview | `20261201022857` | `secure_membership_card_history_access` | recovered statement |
| preview | `20261201023150` | `lock_membership_card_issue_table_direct_access` | recovered statement |
| preview | `20261201033014` | `harden_membership_verification_authorization` | recovered statement |
| preview | `20261201094601` | `secure_group_appointment_submission_and_decisions` | recovered statement |
| preview | `20261201094727` | `require_approved_vdc_members_for_group_appointments` | recovered statement |
| preview | `20261201094747` | `enforce_current_member_status_for_group_approval` | recovered statement |
| preview | `20261201230416` | `add_secure_membership_card_detail_view` | recovered statement |
| preview | `20261202120848` | `officer_reporting_foundation` | recovered statement |
| preview | `20261202120910` | `officer_reporting_policy_scope_fix` | recovered statement |
| preview | `20261202121125` | `officer_reporting_update_scope_hardening` | recovered statement |
| preview | `20261202121220` | `officer_reporting_workflow_separation` | recovered statement |
| preview | `20261202121339` | `officer_reporting_version_snapshots` | recovered statement |
| preview | `20261202135210` | `officer_report_duplicate_guard` | recovered statement |
| preview | `20261202143509` | `require_resubmission_before_review` | recovered statement |
| preview | `20261202160137` | `shared_officer_toolkit_records_foundation` | recovered statement |
| preview | `20261202160243` | `shared_officer_records_active_account_read_policy` | recovered statement |
| preview | `20261202161602` | `secretary_general_read_only_finance_visibility` | recovered statement |
| preview | `20261202165155` | `officer_vacancies_and_member_applications` | recovered statement |
| preview | `20261202165602` | `secure_officer_vacancy_workflow` | recovered statement |
| preview | `20261203011914` | `approved_member_vacancy_access_and_notifications` | recovered statement |
| preview | `20261203013619` | `20261203140000_officer_vacancy_filled_notifications` | recovered statement |
| preview | `20261203013759` | `20261203143000_allow_multiple_vacancy_notice_events` | recovered statement |
| preview | `20261203150601` | `vdc_document_storage_foundation` | recovered statement |
| preview | `20261203150639` | `vdc_document_register_metadata` | recovered statement |
| preview | `20261203154854` | `document_view_only_chairperson` | recovered statement |
| preview | `20261203160539` | `member_governance_document_access` | recovered statement |
| preview | `20261203203550` | `allow_auth_user_deletion_preserve_account_history` | recovered statement |
| preview | `20261203203803` | `preserve_membership_applications_on_auth_user_deletion` | recovered statement |
| preview | `20261204033354` | `allow_secretary_general_transaction_verification_visibility` | recovered statement |
| preview | `20261204051759` | `assistant_treasurer_posting_permissions` | recovered with redactions |
| preview | `20261204051903` | `refine_posting_eligibility_read_check` | recovered statement |
| generic | `20261130102043` | `financial_action_receipts` | recovered statement |
| generic | `20261130104529` | `enable_rls_on_unused_test_table` | recovered statement |
| generic | `20261130111727` | `tighten_financial_action_receipt_privileges` | recovered statement |
| generic | `20261130111918` | `harden_membership_function_search_paths` | recovered statement |
| generic | `20261130111944` | `harden_trigger_functions_and_vdc_permission_helper` | recovered statement |
| generic | `20261130112042` | `restrict_membership_sequence_access` | recovered statement |
| generic | `20261130112135` | `revoke_anonymous_public_table_access` | recovered statement |
| generic | `20261130112203` | `apply_authenticated_table_privilege_allowlist` | recovered statement |
| generic | `20261201205708` | `repair_membership_profiles_and_cards` | recovered with redactions |
| generic | `20261201205834` | `harden_membership_card_issue_rpc` | recovered statement |
| generic | `20261201210005` | `tighten_membership_card_history_rpc` | recovered statement |
| generic | `20261201210448` | `scope_membership_application_access_by_vdc` | recovered statement |
| generic | `20261201232419` | `fix_membership_card_history_issue_id` | recovered statement |

### Detail on the eight non-exact root candidates

A second comparison removed SQL comments and normalized whitespace:

- Seven of the eight non-exact candidates become text-identical after that normalization. Their differences are comments/formatting only.
- One candidate, `officer_reporting_foundation` (ledger version `20261202120848`), still differs structurally. The ledger snapshot includes explicit DROP POLICY/trigger guards and several unqualified outer-column references where the current root file uses qualified references. This requires focused review of the policy expressions; do not assume equivalence merely because both versions created the same named objects.

### Missing currency migration — catalog evidence only

The missing `20261130123000 multi_currency_foundation` statement has a documented schema-footprint note at `docs/recovered-migrations/preview/20261130123000_multi_currency_foundation.missing-source.md`. The current Preview catalog contains four RLS-enabled currency tables and related validation functions/triggers. A subsequent recovered migration references `currency_catalog` and `vdc_exchange_rates`, corroborating that those objects predate it. The catalog is a later state and cannot attribute every current object to the missing migration.

### Follow-up evidence for the officer-report policy difference

The structurally different initial officer-report foundation snapshot is followed in the same Preview ledger by:

- `20261202120910 officer_reporting_policy_scope_fix`
- `20261202121125 officer_reporting_update_scope_hardening`

Their recovered statements explicitly drop and recreate the affected INSERT, event SELECT and draft UPDATE policies using qualified outer-table references. A read-only inspection of the current live `pg_policies` definitions shows those three policies use the qualified references from the follow-up fixes. This supports the sequence: initial policy definitions, then scope corrections, then current policy state.

This is stronger provenance evidence than the initial filename comparison. It does not prove that every other database object is free of later manual changes, but the identified policy-scope discrepancy appears to have been corrected by recorded follow-up migrations.

##  Historical branch source mapping — Finance and initial schema

A preserved branch, `feature/finance-review-receipts` (reviewed head `6abc38397b1ebaa517ddd4a41cfbb257e20bcc5a`), contains 19 historical migration files. Eighteen map by migration name to SQL-bearing ledger entries across the two projects; the nineteenth is the same-version/name candidate for the Preview entry whose ledger statement payload is null.

### Historical migration-file comparison

| Project | Ledger version | Ledger name | Historical branch file | Source blob SHA | Comparison |
|---|---|---|---|---|---|
| Generic | `20261130102043` | `financial_action_receipts` | `20261130102000_financial_action_receipts.sql` | `98815963750ea5efd2a327c4c713b7f5c00bfdf0` | Same after comments/whitespace normalization |
| Generic | `20261130111727` | `tighten_financial_action_receipt_privileges` | `20261130113000_tighten_financial_action_receipt_privileges.sql` | `c937396170f10f3cbfc89a0183e53bddbc44268e` | Same after comments/whitespace normalization |
| Preview | `20261130113907` | `create_membership_number_sequence_if_missing` | `20261130113500_create_membership_number_sequence.sql` | `8160992dde812516760307f2feaef94f59d3731b` | Exact |
| Preview | `20261130113130` | `harden_function_execution_and_search_paths` | `20261130114000_harden_function_execution_and_search_paths.sql` | `2fd93bdf67897185163e3a1d41a9219184ece14a` | Exact |
| Preview | `20261130113133` | `apply_authenticated_table_privilege_allowlist` | `20261130115000_apply_authenticated_table_privilege_allowlist.sql` | `97732e709bb31724a1a44a4d8fba28e834febe7f` | Exact |
| Preview | `20261130113142` | `preview_explicit_function_execute_allowlist` | `20261130120000_explicit_function_execute_allowlist.sql` | `a96e47ba2af4abc016e99a23a904629d1f7f89b5` | Same after comments/whitespace normalization |
| Preview | `20261130113450` | `secure_financial_actor_labels` | `20261130121000_secure_financial_actor_labels.sql` | `8ce081c1140e3097106f111ac6cf425ff169f431` | Structural difference; review required |
| Preview | `20261130123000` | `multi_currency_foundation` | `20261130123000_multi_currency_foundation.sql` | `cb372683c2ffdeed5fc20daae74e43ea8ca89b24` | Historical candidate only; ledger payload is NULL |
| Preview | `20261130125625` | `add_cross_currency_transfer_snapshots` | `20261130125625_add_cross_currency_transfer_snapshots.sql` | `08a49eb1d1349091d31cdf693492ad54dec86b0f` | Same after comments/whitespace normalization |
| Preview | `20261130125645` | `validate_cross_currency_transfer_snapshots` | `20261130125645_validate_cross_currency_transfer_snapshots.sql` | `1590e39670c38c3c4644ee80542d763a84050f59` | Same after comments/whitespace normalization |
| Preview | `20261130125755` | `remove_gmd_only_financial_trigger_checks` | `20261130125755_remove_gmd_only_financial_trigger_checks.sql` | `5efa155b78d8e65b3d19caade5558d48866c4104` | Structural difference; review required |
| Preview | `20261130125820` | `make_delegations_and_approvals_currency_aware` | `20261130125820_make_delegations_and_approvals_currency_aware.sql` | `46df32eea832d163b29d3d856c74802f33b25f33` | Structural difference; review required |
| Preview | `20261130125844` | `support_multicurrency_transaction_submission_and_posting` | `20261130125844_support_multicurrency_transaction_submission_and_posting.sql` | `c60a15d2d623fb9930cf20321dddfc862b30faab` | Structural difference; review required |
| Preview | `20261130130155` | `protect_enabled_currencies_used_by_open_finance` | `20261130130155_protect_enabled_currencies_used_by_open_finance.sql` | `2a25b823126798d3f4602a41c1e81e1b5d739145` | Same after comments/whitespace normalization |
| Preview | `20261130141025` | `allow_verifiers_and_rejectors_to_review_finance_accounts` | `20261130142000_allow_verifiers_and_rejectors_to_review_finance_accounts.sql` | `a84b6ae677741a042aa9179eb2a1558e68d12e6e` | Exact |
| Preview | `20261130131612` | `20261130190000_financial_transaction_action_receipts` | `20261130190000_financial_transaction_action_receipts.sql` | `f38e4b057fa1eced38a2780dc0ffff58ec2b581b` | Exact |
| Preview | `20261130131630` | `20261130190500_revoke_transaction_receipt_trigger_function_execute` | `20261130190500_revoke_transaction_receipt_trigger_function_execute.sql` | `dbffea8f222b1998f58b99a54847a24abe9a6f8c` | Exact |
| Preview | `20261130133027` | `20261130194000_validate_financial_transaction_currency_precision` | `20261130194000_validate_financial_transaction_currency_precision.sql` | `462b700c6d1534dc31ffaac9176b6626a8672034` | Exact |
| Preview | `20261130161601` | `restrict_finance_account_visibility_by_role` | `20261130202000_restrict_finance_account_visibility_by_role.sql` | `5509cb968730c4f0ad302c8ee4ebc32a9943ab48` | Same after comments/whitespace normalization |

The table contains **7 exact matches, 7 comment/format-normalized matches and 4 structural differences** among the 18 SQL-bearing candidates. The currency foundation is a separate same-name/same-version historical candidate, not a ledger-recovered statement. The four structural differences are not assumed equivalent; they need targeted comparison against current function definitions, constraints, policies and later migrations.

### Initial schema-capture evidence on the same branch

The same historical branch contains `docs/schema-capture/` drafts. Comparison against the first Preview ledger entries found that 13 ledger statements normalize identically (after removing comments and whitespace) to these catalog-capture files:

- base public tables;
- public indexes;
- public RLS policies;
- public triggers;
- RLS enablement;
- functions batch 1–4;
- functions split 1–4.

The two ledger constraint migrations (`preview_add_primary_unique_check_constraints` and `preview_add_foreign_key_constraints`) are separate, while the branch has one combined `02-constraints-draft.sql`. The combined draft does not normalize identically to the two ledger statements joined together, so it is supporting catalog evidence rather than an exact source match.

These schema-capture files are explicitly labelled draft/catalog-capture artifacts, not canonical migration files. They must not be replayed. The 13 normalized matches materially strengthen source corroboration for the initial schema and function batches, but do not replace a full current-schema and permission review.

## Redaction notes

- `preview/20261130113018_preview_create_public_functions_batch_2.recovered.sql`: fixed VDC UUID redacted.
- `preview/20261130150027_preview_seed_torro_bah_test_membership.recovered.sql`: auth/VDC UUIDs, member name, email and membership number redacted.
- `preview/20261204051759_assistant_treasurer_posting_permissions.recovered.sql`: fixed VDC UUID and membership number redacted.
- `generic/20261201205708_repair_membership_profiles_and_cards.recovered.sql`: fixed VDC UUID redacted.

One Preview entry, `20261130123000 multi_currency_foundation`, has no stored statement payload. It needs separate schema-footprint reconstruction and must remain labelled reconstructed/unverified unless another exact source is found.

## Safety and provenance

- Source is the `statements[1]` field in `supabase_migrations.schema_migrations` for the project reference shown in each file.
- The SQL statement text was preserved as returned except for the four explicitly redacted snapshots.
- The migration ledger's `rollback` field was null for the reviewed entries; no rollback scripts were recovered.
- The Preview and Generic projects are separate environments; do not combine their migration histories.
- Recovery does not establish that the current database still has only the effects of its original migrations. Later migrations, manual SQL, and drift may have changed objects.
- Before any future migration-chain reconstruction, compare recovered statements against live schema definitions, grants, policies, triggers, constraints, storage policies, functions and data effects. Recovered scripts are evidence, not instructions to replay.


## Follow-up review — historical structural differences

**Review date:** 2026-12-08  
**Scope:** Four historical Preview migration/source-candidate differences, plus a read-only check of the current Preview catalog and function definitions. No SQL was executed against the database and no hosted object was changed.

### 1. `secure_financial_actor_labels` — later recorded null-safety correction

The historical branch candidate wraps the OR-chain that determines `finance_reviewer` in `COALESCE(..., false)`; the first recorded ledger version does not. This is a meaningful null-semantics difference and the historical candidate must not be substituted for the original ledger statement.

The next recorded Preview migration, `20261130113835 harden_financial_actor_lookup_null_permissions`, explicitly replaces the function with the null-safe `COALESCE(..., false)` version. A read-only inspection of the current live function confirms that null-safe behavior is present. The current live function also recognises `view_finances`, which is additional later evolution beyond the recovered 20261130113835 statement.

**Assessment:** The initial discrepancy is explained by a recorded follow-up correction. Current live state is later than both the initial statement and the null-safety correction. Keep all historical snapshots intact; do not replace the initial ledger statement with the candidate.

### 2. `remove_gmd_only_financial_trigger_checks` — equivalent expression forms

A token-level comparison found only these expression-form differences between the recovered ledger statement and historical branch candidate:

- `tg_op = 'UPDATE' OR tg_op = 'DELETE'` versus `tg_op IN ('UPDATE','DELETE')`;
- boolean predicates written as `column = true` versus the equivalent boolean expression `column`;
- formatting and statement-terminator differences.

No different table, column, permission code, role check, or business-rule predicate was identified in the comparison.

**Assessment:** The identified differences are equivalent SQL expression forms; no behavioral divergence was identified in this pair. The ledger snapshot remains the authoritative record of what was applied.

### 3. `make_delegations_and_approvals_currency_aware` — diagnostic wording only

The five token differences are limited to exception-message wording used when a guarded text replacement does not produce the expected function definition. The actual replacement patterns and replacement expressions are otherwise the same; the only additional difference is a statement terminator.

**Assessment:** No change to the intended currency-matching predicates or function targets was identified. Treat the branch file as a corroborating historical candidate, not as a replacement for the recorded statement.

### 4. `support_multicurrency_transaction_submission_and_posting` — statement terminators only

Token-level comparison found only two semicolon differences. No identifiers, conditions, permission checks, data writes, or transaction-flow tokens differ between the recovered ledger statement and the historical branch candidate.

**Assessment:** No behavioral difference was identified in the compared SQL bodies. The ledger snapshot remains authoritative.

### 5. Missing `multi_currency_foundation` payload — candidate remains unverified

The preserved historical branch contains a same-version/name `multi_currency_foundation` SQL file. The current Preview catalog independently confirms the presence of `currency_catalog`, `vdc_currency_settings`, `vdc_enabled_currencies`, and `vdc_exchange_rates`; all four tables currently have RLS enabled. Read-only catalog inspection also confirms current authenticated policies and related validation/immutability triggers across the currency and financial tables. Subsequent recorded currency migrations reference the currency catalogue and exchange-rate objects.

This is strong corroboration that the historical file belongs to the relevant currency-foundation work, but the hosted ledger row has a NULL statement payload. The current catalog is a post-migration state and cannot prove the exact original SQL or attribute every present-day policy/trigger to that initial migration.

**Assessment:** Keep the historical SQL labelled **candidate only — not proven exact**. Do not recreate the missing ledger payload, promote the candidate to canonical migration history, or replay it.

### Current Preview catalog cross-check

Read-only inspection confirmed:

- The four currency-model tables exist and have RLS enabled.
- Authenticated policies currently exist for currency catalogue read, VDC currency settings read/insert/update, enabled-currency read/insert/update, and exchange-rate read/insert.
- Current validation/immutability triggers exist for currency configuration, enabled-currency state, exchange rates, bank accounts, cashbooks, approval limits, delegations, payment requests, transactions, ledger entries and debts.
- Current transaction submission/posting functions contain later enabled-currency checks and posting eligibility controls; the live posting function also checks for an existing posting and delegates eligibility to `can_post_financial_transaction`. These are later live-state safeguards and must not be attributed to the earlier recovered multicurrency migration alone.

This review is provenance analysis, not a full security certification. The Preview and Generic projects remain separate. All recovered SQL remains archival evidence only; no migrations were applied, no data or settings were changed, and no release or merge was performed.


## Repository-wide original-source search — reachable branch inventory

**Search date:** 2026-12-08  
**Scope:** Recursive Git tree inspection of all 32 currently reachable repository branches, looking for SQL files across the full tree (not only `supabase/migrations/`). Repeated copies of the same file on descendant/preservation branches were not counted as independent sources.

### Source-bearing SQL locations found

- `feature/finance-review-receipts`: 19 historical migration files, including the 18 candidates already mapped in this register and the separate same-version/name currency-foundation candidate. It also contains the 13 initial schema/function catalog-capture drafts used for corroboration.
- `main` and its descendants: the same 13 current root migration files are repeated across many branches; these are not additional independent historical sources.
- `fix/approved-member-account-provisioning`: one later approved-member account-provisioning migration, unrelated to the earlier 2026-11-30 generic ledger sequence.
- `research-statistics-foundation`: two later research/statistics migrations, unrelated to the earlier finance/membership ledger sequence.
- Research branches also contain SQL drafts and test fixtures; these are not original sources for the earlier hosted migration ledger and remain non-executable drafts/fixtures.
- The migration-recovery branch contains the recovered archival snapshots themselves and the security-definer draft; these are not original source files.

### Generic project — original source status

All 13 Generic ledger SQL payloads remain recovered and archived. The repository-wide scan did not reveal additional original migration files beyond the two historical branch candidates already mapped in the register (`financial_action_receipts` and `tighten_financial_action_receipt_privileges`). The other 11 Generic statements have no matching original source file in the currently reachable branch trees. Their exact applied SQL remains available as ledger-recovered snapshots, but their original authoring files are unlocated.

### Preview project — remaining source status

The scan did not reveal another independent historical migration source set beyond the finance-review branch, current 13-file root set, and the later feature-specific SQL already inventoried. The 78 SQL-bearing Preview ledger statements remain preserved in the recovery archive; the single NULL-payload currency entry remains a candidate-only case. The repository-wide scan is evidence only about currently reachable branches: it cannot rule out deleted/unreachable Git objects, local-only files, or SQL applied directly in the Supabase SQL editor.

**Disposition:** Do not invent missing source files or convert recovered snapshots into a replayable migration chain. Where no original source exists in reachable Git history, keep the ledger snapshot as the authoritative record of applied SQL and mark original-source provenance as unavailable. Keep the two hosted Supabase project histories separate.


## Supplementary ledger recovery — 2026-12-16

A fresh read-only export of the current hosted migration ledgers was completed on 2026-12-16 and preserved in the separate archival bundle files below. These are **Markdown evidence bundles with fenced SQL**, not migration files. They must not be executed or replayed.

| Project | Previously archived | New supplement | Current ledger total | SQL payload status |
|---|---:|---:|---:|---|
| Main | 13 | 1 | 14 | All 14 entries have one stored SQL statement payload |
| Preview | 79 ledger entries (78 SQL payloads; 1 NULL) | 79 | 158 | 157 SQL payloads; the same one currency-foundation entry remains NULL |

Supplement bundles:
- [Preview part 1](recovered-migrations/supplement-2026-12-16/preview-part-01.md)
- [Preview part 2](recovered-migrations/supplement-2026-12-16/preview-part-02.md)
- [Preview part 3](recovered-migrations/supplement-2026-12-16/preview-part-03.md)
- [Preview part 4](recovered-migrations/supplement-2026-12-16/preview-part-04.md)
- [Main part 1](recovered-migrations/supplement-2026-12-16/main-part-01.md)

The 80 newly archived statement payloads total approximately 491,402 characters. A conservative automated scan found no private-key blocks, JWT-shaped tokens, credential assignments, quoted email addresses, phone numbers, quoted UUID literals, or direct seed inserts into user/member identity tables. One match was manually inspected and confirmed to be an INSERT inside the membership-verification function body, not a seeded personal record. This scan is a screening control, not a guarantee that every possible sensitive value has been detected; review remains required before any public release.

The supplemental export closes the **SQL payload preservation gap** for all current Main entries and all Preview entries except the one historical NULL payload. It does not establish that the repository's root migrations form a correct replayable chain, prove equivalence with current schema, or authorize any deployment. Keep both project histories separate. No hosted migration or data change was made.
