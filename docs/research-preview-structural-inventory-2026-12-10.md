# Preview public-schema structural inventory — 2026-12-10

## Confirmed structural counts

A read-only catalog inspection of the connected preview project returned:

| Object | Count |
|---|---:|
| Ordinary/partitioned public tables | 60 |
| Public table columns | 684 |
| Public constraints | 414 |
| Public indexes | 148 |
| Unique public indexes | 108 |
| Public triggers | 92 |
| Public RLS policies | 96 |
| Public functions | 103 |
| Public tables with RLS enabled | 60 |
| Public tables with FORCE RLS | 0 |

Constraint breakdown:

| Constraint type | Count |
|---|---:|
| CHECK | 142 |
| FOREIGN KEY | 174 |
| PRIMARY KEY | 59 |
| UNIQUE | 39 |
| Not validated | 0 |

All 60 public tables have RLS enabled, but none have FORCE RLS. This is a structural observation only; it does not establish that each policy is correct or that privileged execution paths are safe.

## Public table inventory

The read-only catalog query returned 60 public tables. All had RLS enabled and FORCE RLS disabled.

| Table | Columns |
|---|---:|
| account_status_history | 7 |
| currency_catalog | 5 |
| delegations | 11 |
| financial_action_receipts | 11 |
| financial_approval_limits | 12 |
| financial_approvals | 11 |
| financial_categories | 7 |
| financial_debt_repayments | 11 |
| financial_debts | 20 |
| financial_delegations | 17 |
| financial_ledger_entries | 12 |
| financial_payment_requests | 28 |
| financial_transaction_action_receipts | 11 |
| financial_transaction_approvals | 11 |
| financial_transaction_postings | 6 |
| financial_transactions | 25 |
| member_role_assignments | 9 |
| members | 24 |
| membership_applications | 17 |
| membership_audit_logs | 9 |
| membership_card_issues | 11 |
| membership_categories | 6 |
| membership_status_history | 7 |
| membership_verifications | 8 |
| permissions | 5 |
| research_enumerator_assignment_events | 7 |
| research_enumerator_assignments | 14 |
| research_fieldwork_authorization_events | 7 |
| research_fieldwork_authorizations | 16 |
| research_governance_authorities | 18 |
| research_governance_authority_events | 7 |
| research_governance_decisions | 25 |
| research_governance_events | 7 |
| research_instrument_events | 7 |
| research_instruments | 15 |
| research_participant_consent_events | 7 |
| research_participant_consents | 16 |
| research_studies | 12 |
| research_study_events | 7 |
| role_permissions | 4 |
| roles | 6 |
| test_table | 1 |
| user_accounts | 8 |
| vdc_bank_accounts | 12 |
| vdc_cashbooks | 10 |
| vdc_currency_settings | 4 |
| vdc_custom_positions | 7 |
| vdc_documents | 14 |
| vdc_enabled_currencies | 7 |
| vdc_exchange_rates | 10 |
| vdc_group_members | 17 |
| vdc_groups | 11 |
| vdc_officer_appointments | 19 |
| vdc_officer_position_applications | 15 |
| vdc_officer_report_events | 10 |
| vdc_officer_reports | 22 |
| vdc_officer_toolkit_records | 8 |
| vdc_officer_vacancies | 15 |
| vdc_officer_vacancy_notifications | 10 |
| vdcs | 8 |

## Research-module scope observation

The preview contains 14 Research tables, as previously recorded in the Research-specific inventory. No response, submission, or answer-capture tables were found in the previous read-only name-based catalog scan. This does not authorise creating any such objects.

## Reproducible inventory query

The companion file `scripts/research-preview-schema-inventory.sql` contains the SELECT-only catalog queries used to reproduce the structural counts and table-level manifest. It deliberately does not read application data, Auth users, Storage objects, secrets, or Vault values.

## Why this is not yet a baseline migration

The counts and table manifest are not sufficient to recreate the database. A reproducible baseline also needs exact table DDL, column types/defaults, sequences/identity behaviour, constraints, indexes, policies, functions, triggers, grants, extension dependencies, and customisations in managed schemas. It also needs verified object ownership and dependency ordering.

The connected SQL interface can inspect metadata but does not provide a canonical `pg_dump`/Supabase CLI export. Current Supabase documentation states that `supabase db pull` uses a local Docker-compatible runtime to diff the remote schema. It also documents capturing custom managed-schema modifications, including Storage policies, through schema-specific pulls. Therefore a phone-only user should not be asked to run this command locally.

## Safe next route

1. Continue collecting bounded, read-only catalog metadata through the connected database interface.
2. Preserve the custom Storage policies and private functions as explicit customisations.
3. Do not turn a partial catalog manifest into an executable baseline migration.
4. If a full canonical export is still required, use a controlled cloud runner with reviewed, short-lived credentials stored as repository/environment secrets—not pasted into chat—and ensure the workflow is read-only. Confirm cost and permissions before enabling such a runner.
5. Build and validate the clean local Supabase environment only after the baseline is complete.

No hosted DDL, migration application, merge, deployment, respondent-response schema, capture endpoint, response UI, offline response queue, or fieldwork activation occurred during this inspection.
