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
