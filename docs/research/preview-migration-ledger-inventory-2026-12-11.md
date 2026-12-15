# Hosted preview migration ledger inventory

**Snapshot date:** 2026-12-11  
**Source:** Read-only Supabase migration-history catalog query.  
**Repository branch:** `feature/research-consent-governance-combined-validation-2026-12-10`

This is a filename reconciliation only. A matching normalized filename does not prove that the SQL contents are identical or that the current schema equals the repository state. An unmatched preview entry does not prove that its effects are absent. Do not replay or reset migrations based on this list.

- Hosted preview migration-ledger entries: **96**
- Repository SQL migration files: **40**
- Normalized filename matches: **27**
- Preview entries without a repository filename match: **69**
- Repository-only migration filenames: **13**

| Preview version | Preview migration name | Repository filename match |
|---|---|---|
| 20261130112921 | preview_create_public_base_tables | No normalized filename match |
| 20261130112941 | preview_add_primary_unique_check_constraints | No normalized filename match |
| 20261130112943 | preview_add_foreign_key_constraints | No normalized filename match |
| 20261130112947 | preview_add_public_indexes | No normalized filename match |
| 20261130112949 | preview_enable_public_rls | No normalized filename match |
| 20261130113016 | preview_create_public_functions_batch_1 | No normalized filename match |
| 20261130113018 | preview_create_public_functions_batch_2 | No normalized filename match |
| 20261130113021 | preview_create_public_functions_batch_3 | No normalized filename match |
| 20261130113022 | preview_create_public_functions_batch_4 | No normalized filename match |
| 20261130113028 | preview_create_public_functions_split_1 | No normalized filename match |
| 20261130113029 | preview_create_public_functions_split_2 | No normalized filename match |
| 20261130113033 | preview_create_public_functions_split_3 | No normalized filename match |
| 20261130113035 | preview_create_public_functions_split_4 | No normalized filename match |
| 20261130113042 | preview_create_public_rls_policies | No normalized filename match |
| 20261130113044 | preview_create_public_triggers | No normalized filename match |
| 20261130113125 | preview_create_membership_sequence | No normalized filename match |
| 20261130113130 | harden_function_execution_and_search_paths | No normalized filename match |
| 20261130113133 | apply_authenticated_table_privilege_allowlist | No normalized filename match |
| 20261130113135 | tighten_financial_action_receipt_privileges | No normalized filename match |
| 20261130113142 | preview_explicit_function_execute_allowlist | No normalized filename match |
| 20261130113450 | secure_financial_actor_labels | No normalized filename match |
| 20261130113835 | harden_financial_actor_lookup_null_permissions | No normalized filename match |
| 20261130113907 | create_membership_number_sequence_if_missing | No normalized filename match |
| 20261130123000 | multi_currency_foundation | No normalized filename match |
| 20261130125625 | add_cross_currency_transfer_snapshots | No normalized filename match |
| 20261130125645 | validate_cross_currency_transfer_snapshots | No normalized filename match |
| 20261130125755 | remove_gmd_only_financial_trigger_checks | No normalized filename match |
| 20261130125820 | make_delegations_and_approvals_currency_aware | No normalized filename match |
| 20261130125844 | support_multicurrency_transaction_submission_and_posting | No normalized filename match |
| 20261130130155 | protect_enabled_currencies_used_by_open_finance | No normalized filename match |
| 20261130131612 | 20261130190000_financial_transaction_action_receipts | No normalized filename match |
| 20261130131630 | 20261130190500_revoke_transaction_receipt_trigger_function_execute | No normalized filename match |
| 20261130133027 | 20261130194000_validate_financial_transaction_currency_precision | No normalized filename match |
| 20261130141025 | allow_verifiers_and_rejectors_to_review_finance_accounts | No normalized filename match |
| 20261130150027 | preview_seed_torro_bah_test_membership | No normalized filename match |
| 20261130161601 | restrict_finance_account_visibility_by_role | No normalized filename match |
| 20261130165705 | tighten_secretary_general_finance_visibility | No normalized filename match |
| 20261130165838 | restrict_financial_documents_from_general_document_access | No normalized filename match |
| 20261130181609 | membership_vdc_security_foundation | No normalized filename match |
| 20261130181653 | membership_workflow_integrity_and_audit | No normalized filename match |
| 20261130181747 | membership_two_officer_verification_workflow | No normalized filename match |
| 20261130183345 | fix_user_accounts_rls_recursion_preview | No normalized filename match |
| 20261130192559 | flexible_officer_positions_and_approval_workflow | No normalized filename match |
| 20261130192709 | tighten_officer_appointment_vdc_validation | No normalized filename match |
| 20261201001346 | add_single_call_vdc_permission_list | No normalized filename match |
| 20261201013551 | standard_member_profiles_private_photos | No normalized filename match |
| 20261201014026 | correct_member_photo_folder_policy | No normalized filename match |
| 20261201022832 | membership_card_issuance_and_public_verification | No normalized filename match |
| 20261201022857 | secure_membership_card_history_access | No normalized filename match |
| 20261201023150 | lock_membership_card_issue_table_direct_access | No normalized filename match |
| 20261201033014 | harden_membership_verification_authorization | No normalized filename match |
| 20261201094601 | secure_group_appointment_submission_and_decisions | No normalized filename match |
| 20261201094727 | require_approved_vdc_members_for_group_appointments | No normalized filename match |
| 20261201094747 | enforce_current_member_status_for_group_approval | No normalized filename match |
| 20261201230416 | add_secure_membership_card_detail_view | No normalized filename match |
| 20261202120848 | officer_reporting_foundation | 202612020001_officer_reporting_foundation.sql |
| 20261202120910 | officer_reporting_policy_scope_fix | No normalized filename match |
| 20261202121125 | officer_reporting_update_scope_hardening | No normalized filename match |
| 20261202121220 | officer_reporting_workflow_separation | 202612020002_officer_reporting_workflow_separation.sql |
| 20261202121339 | officer_reporting_version_snapshots | 202612020003_officer_reporting_version_snapshots.sql |
| 20261202135210 | officer_report_duplicate_guard | 20261202000201_officer_report_duplicate_guard.sql |
| 20261202143509 | require_resubmission_before_review | 20261202000301_require_resubmission_before_review.sql |
| 20261202160137 | shared_officer_toolkit_records_foundation | 202612020004_shared_officer_toolkit_records_foundation.sql |
| 20261202160243 | shared_officer_records_active_account_read_policy | 202612020005_shared_officer_records_active_account_read_policy.sql |
| 20261202161602 | secretary_general_read_only_finance_visibility | 202612020006_secretary_general_read_only_finance_visibility.sql |
| 20261202165155 | officer_vacancies_and_member_applications | 20261202170000_officer_vacancies_and_member_applications.sql |
| 20261202165602 | secure_officer_vacancy_workflow | 20261202173000_secure_officer_vacancy_workflow.sql |
| 20261203011914 | approved_member_vacancy_access_and_notifications | 20261203120000_approved_member_vacancy_access_and_notifications.sql |
| 20261203013619 | 20261203140000_officer_vacancy_filled_notifications | No normalized filename match |
| 20261203013759 | 20261203143000_allow_multiple_vacancy_notice_events | No normalized filename match |
| 20261203150601 | vdc_document_storage_foundation | No normalized filename match |
| 20261203150639 | vdc_document_register_metadata | No normalized filename match |
| 20261203154854 | document_view_only_chairperson | 20261203160000_document_view_only_chairperson.sql |
| 20261203160539 | member_governance_document_access | 20261203180000_member_governance_document_access.sql |
| 20261203203550 | allow_auth_user_deletion_preserve_account_history | No normalized filename match |
| 20261203203803 | preserve_membership_applications_on_auth_user_deletion | No normalized filename match |
| 20261204033354 | allow_secretary_general_transaction_verification_visibility | No normalized filename match |
| 20261204051759 | assistant_treasurer_posting_permissions | No normalized filename match |
| 20261204051903 | refine_posting_eligibility_read_check | No normalized filename match |
| 20261208002616 | harden_security_definer_rpc_execute_privileges | No normalized filename match |
| 20261208003423 | harden_vacancy_rpc_search_paths | No normalized filename match |
| 20261208193854 | research_project_creation | 202612080001_research_project_creation.sql |
| 20261208193858 | research_project_separation_of_duties | 202612080002_research_project_separation_of_duties.sql |
| 20261209023412 | research_governance_decision_register | 202612090001_research_governance_decision_register.sql |
| 20261209024231 | research_governance_read_permission_alignment | 202612090002_research_governance_read_permission_alignment.sql |
| 20261209075550 | research_fieldwork_authorization_gate | 202612090003_research_fieldwork_authorization_gate.sql |
| 20261209075958 | research_fieldwork_revocation | 202612090004_research_fieldwork_revocation.sql |
| 20261209083901 | 202612090005_research_consent_withdrawal_safeguards.sql | 202612090005_research_consent_withdrawal_safeguards.sql |
| 20261209083904 | 202612090006_research_enumerator_assignment_controls.sql | 202612090006_research_enumerator_assignment_controls.sql |
| 20261209085146 | 202612090007_research_assigned_fieldwork_read_scope.sql | 202612090007_research_assigned_fieldwork_read_scope.sql |
| 20261209090349 | 202612090008_research_instrument_registry_approval.sql | 202612090008_research_instrument_registry_approval.sql |
| 20261209091838 | research_instrument_question_labels | 202612090009_research_instrument_question_labels.sql |
| 20261209164251 | research_governance_admin_record_hardening | 202612090010_research_governance_admin_record_hardening.sql |
| 20261209170333 | research_admin_authority_enforcement_202612090011 | No normalized filename match |
| 20261209172121 | research_delegate_capability_scope | 202612090012_research_delegate_capability_scope.sql |
| 20261209173116 | research_delegate_authority_read_scope | 202612090013_research_delegate_authority_read_scope.sql |

## Safe next step

Recover a canonical schema-only baseline through an explicitly approved, read-only process. Compare schema objects and function definitions against the baseline before deciding which repository migrations are safe to apply. Do not apply the incomplete repository migration set wholesale.


## 2026-12-12 repository count refresh

The 2026-12-11 table above is retained as a dated historical snapshot. A fresh GitHub repository listing on 2026-12-12 found **42** SQL migration files on `main`, compared with the 40-file Research development-branch count recorded in the original snapshot. The hosted migration ledger remains at **96** entries and still ends at `20261209173116` (`research_delegate_authority_read_scope`). The newly merged mainline Research migrations are therefore repository-only relative to the currently inspected hosted migration ledger.

This updated count does not change the safety conclusion: filename counts are not schema equivalence, and no migration replay or ledger repair is authorized.


## Fresh Preview ledger refresh — 15 Dec 2026

The historical 11-Dec inventory above is retained unchanged as a dated snapshot. A fresh read-only query on 15-Dec reports **158 hosted ledger entries**, first version `20261130112921`, latest version `20261215200339`. The active security branch now contains **90 SQL migration files**. These totals are not directly comparable as a migration parity score: the Preview ledger contains initial bulk schema/function/policy/trigger baseline entries and manually normalized migration names, while the repository has separately versioned SQL files.

Finance-specific early ledger entries include the original bulk base tables/functions/policies/triggers and the subsequent multi-currency, transfer snapshot, delegation currency, transaction submission/posting, receipt, account visibility and precision changes. The initial bulk SQL bodies are not present in the active branch. Nineteen supporting migration files were recovered from historical branch `feature/finance-review-receipts` and archived (not executable) at `docs/research/recovered-sources/finance-review-receipts-branch-migrations-2026-12-15.md`.

A fresh schema-only export was completed by workflow run #49643028929. Artifacts: full Preview schema `16926879219`; application schemas with ACLs `16928782105`. These represent the effective current schema and are the reference for isolated test construction, not a substitute for missing historical migration bodies. No ledger repair, migration replay, or Preview DDL/DML was performed.
