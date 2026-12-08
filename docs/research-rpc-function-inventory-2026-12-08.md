# Research & Statistics RPC inventory — static integration pass

**Date:** 8 December 2026  
**Source:** `feature/research-community-intelligence-foundation`  
**Destination:** `work/research-integration-reconciliation-2026-12-08`  
**Status:** Source-text inventory for review; not a runtime or ACL certification.

## 1. Inventory result

Parsed the four reviewed SQL RPC drafts by function declaration and function-body delimiter. The source scan found **59 function definitions**:

| Draft | Functions |
|---|---:|
| Core research/interview/device/findings/aggregate RPCs | 45 |
| External-statistics lifecycle | 10 |
| External-statistics comparison | 2 |
| Aggregate review/list | 2 |
| **Total** | **59** |

This is the same four-file, 59-function scope recorded in the RPC security review. It does not include all schema/trigger/helper functions counted by the wider PostgreSQL runtime catalog assertion.

## 2. Actor and permission-call classification

- 51 definitions contain a direct `auth.uid()` reference in their body.
- 2 definitions contain a direct `auth.role()` reference.
- 53 definitions contain one or more direct `has_vdc_permission(...)` calls.
- 6 definitions contain neither direct `auth.uid()` nor `auth.role()`.
- 6 definitions contain no direct `has_vdc_permission(...)` call.

The expected non-user-facing exceptions requiring strict ACL review are:

- `research_validate_response_value`: no direct actor lookup; 0 direct permission-helper calls.
- `research_rule_matches`: no direct actor lookup; 0 direct permission-helper calls.
- `research_question_is_visible`: no direct actor lookup; 0 direct permission-helper calls.
- `research_question_is_required_visible`: no direct actor lookup; 0 direct permission-helper calls.
- `research_validate_questionnaire_version`: no direct actor lookup; 1 direct permission-helper calls.
- `research_validate_aggregate_snapshot`: no direct actor lookup; 5 direct permission-helper calls.

The no-direct-permission functions are:

- `research_fail_device_proof`: no direct permission-helper call; actor lookup: auth.role().
- `research_complete_device_proof`: no direct permission-helper call; actor lookup: auth.role().
- `research_validate_response_value`: no direct permission-helper call; actor lookup: none.
- `research_rule_matches`: no direct permission-helper call; actor lookup: none.
- `research_question_is_visible`: no direct permission-helper call; actor lookup: none.
- `research_question_is_required_visible`: no direct permission-helper call; actor lookup: none.

The six known internal/helper or service-only exceptions are `research_rule_matches`, `research_question_is_visible`, `research_question_is_required_visible`, `research_validate_response_value`, `research_complete_device_proof`, `research_fail_device_proof`. The two device-proof completion/failure endpoints must remain service-role-only. The four questionnaire/response logic helpers must not become directly callable by ordinary clients. The remaining user-facing validators that lack a direct actor lookup still require their permission-helper and EXECUTE-grant paths to be checked in the resulting database catalog.

## 3. VDC-parameterised and row-targeted functions

The scan confirms that the RPC set mixes:
- functions receiving an explicit `p_vdc_id`;
- functions receiving a target row ID and deriving the VDC from that row;
- functions receiving both a VDC ID and one or more target IDs.

The third category is particularly sensitive. Every such function must bind the target row's stored `vdc_id` to the supplied VDC before making the permission decision and before changing state. A permission check against a caller-supplied VDC alone is insufficient.

Required adversarial matrix for every dual-ID endpoint:
1. matching VDC and row belonging to that VDC;
2. VDC A with a valid row belonging to VDC B;
3. VDC B with a row belonging to VDC A;
4. nonexistent/guessed row UUID;
5. user authorised only in the other VDC;
6. inactive account, pending/unapproved member, inactive/expired assignment and revoked permission;
7. a row whose state changes concurrently between validation and transition.

The source scan deliberately does not claim these conditions are all satisfied: matching a SQL text pattern is not a substitute for reviewing each function's query, row lock, exception path and transaction behaviour.

## 4. Function names and signatures

### Core interview, questionnaire, privacy, findings and aggregate workflow RPCs (45)

- `research_fail_device_proof(p_challenge_id uuid,p_device_registration_id uuid)`
- `research_complete_device_proof(p_challenge_id uuid,p_device_registration_id uuid)`
- `research_request_device_enrolment(p_vdc_id uuid,p_device_label text,p_platform text,p_public_key_jwk jsonb, p_public_key_fingerprint text,p_proof_signing_public_key_jwk jsonb, p_proof_signing_fingerprint text,p_assurance_level text default 'unverified')`
- `research_approve_device_enrolment(p_device_registration_id uuid,p_approval_reason text)`
- `research_suspend_device_registration(p_device_registration_id uuid,p_suspension_reason text)`
- `research_reactivate_device_registration(p_device_registration_id uuid,p_reactivation_reason text)`
- `research_revoke_device_registration(p_device_registration_id uuid,p_revocation_reason text)`
- `research_create_interview(p_vdc_id uuid, p_study_id uuid, p_questionnaire_version_id uuid, p_assignment_id uuid, p_respondent_type text, p_respondent_roles text[], p_client_submission_id uuid, p_consent_given boolean, p_consent_method text, p_respondent_key uuid default null)`
- `research_create_private_respondent(p_vdc_id uuid,p_study_id uuid,p_questionnaire_version_id uuid, p_client_identity_id uuid,p_respondent_type text, p_identity_ciphertext_base64 text,p_key_version text, p_consent_method text,p_consent_purpose text,p_consent_scope text, p_consent_text_snapshot text)`
- `research_read_private_respondent(p_vdc_id uuid,p_respondent_key uuid,p_access_purpose text)`
- `research_withdraw_respondent_consent(p_vdc_id uuid,p_respondent_key uuid,p_reason text)`
- `research_schedule_respondent_retention(p_vdc_id uuid,p_respondent_key uuid,p_review_at date)`
- `research_anonymise_expired_respondent(p_vdc_id uuid,p_respondent_key uuid,p_reason text)`
- `research_validate_response_value(p_interview_id uuid,p_question_id uuid,p_value jsonb)`
- `research_save_response_batch(p_interview_id uuid, p_expected_revision integer, p_client_batch_id uuid, p_responses jsonb)`
- `research_publish_questionnaire_version(p_version_id uuid)`
- `research_rule_matches(p_interview_id uuid, p_source_question_id uuid, p_operator text, p_comparison_value jsonb)`
- `research_question_is_visible(p_interview_id uuid,p_question_id uuid)`
- `research_question_is_required_visible(p_interview_id uuid,p_question_id uuid)`
- `research_get_question_states(p_interview_id uuid)`
- `research_validate_questionnaire_version(p_version_id uuid)`
- `research_submit_interview(p_interview_id uuid, p_expected_revision integer)`
- `research_start_review(p_interview_id uuid)`
- `research_return_interview(p_interview_id uuid,p_reason text)`
- `research_verify_interview(p_interview_id uuid)`
- `research_create_finding(p_vdc_id uuid,p_study_id uuid,p_title text,p_summary text, p_methodology_note text,p_evidence_reference text)`
- `research_update_finding(p_finding_id uuid,p_title text,p_summary text, p_methodology_note text,p_evidence_reference text)`
- `research_submit_finding(p_finding_id uuid)`
- `research_start_finding_review(p_finding_id uuid)`
- `research_return_finding(p_finding_id uuid,p_reason text)`
- `research_verify_finding(p_finding_id uuid)`
- `research_approve_finding(p_finding_id uuid)`
- `research_review_finding_disclosure(p_finding_id uuid)`
- `research_publish_finding(p_finding_id uuid)`
- `research_reject_finding(p_finding_id uuid,p_reason text)`
- `research_validate_aggregate_snapshot(p_snapshot_id uuid)`
- `research_create_aggregate_snapshot(p_vdc_id uuid,p_study_id uuid,p_questionnaire_version_id uuid, p_snapshot_code text,p_period_start date,p_period_end date, p_methodology text,p_denominator integer,p_aggregate_data jsonb)`
- `research_update_aggregate_snapshot(p_snapshot_id uuid,p_methodology text,p_denominator integer,p_aggregate_data jsonb)`
- `research_review_snapshot_disclosure(p_snapshot_id uuid)`
- `research_approve_aggregate_snapshot(p_snapshot_id uuid)`
- `research_publish_aggregate_snapshot(p_snapshot_id uuid)`
- `research_return_aggregate_snapshot(p_snapshot_id uuid,p_reason text)`
- `research_save_sensitive_response(p_interview_id uuid, p_question_id uuid, p_ciphertext_base64 text, p_key_version text, p_consent_purpose text, p_consent_scope text, p_consent_confirmed boolean)`
- `research_save_encrypted_response(p_interview_id uuid, p_expected_revision integer, p_client_batch_id uuid, p_question_id uuid, p_ciphertext_base64 text, p_key_version text, p_sensitive_consent_confirmed boolean default false, p_consent_purpose text default null, p_consent_scope text default null)`
- `research_read_sensitive_response(p_sensitive_response_id uuid, p_access_purpose text)`

### External-statistics register lifecycle RPCs (10)

- `research_external_register_source(p_vdc_id uuid,p_source_code text,p_publisher text,p_title text,p_source_type text, p_access_classification text,p_source_url text,p_metadata_url text default null, p_terms_summary text default null,p_terms_url text default null, p_update_frequency text default null,p_coverage_notes text default null, p_limitations text default null)`
- `research_external_transition_source(p_vdc_id uuid,p_source_id uuid,p_new_status text,p_reason text default null)`
- `research_external_submit_observation(p_vdc_id uuid,p_source_id uuid,p_indicator_code text,p_indicator_name text, p_indicator_definition text,p_original_value text,p_numeric_value numeric,p_unit text, p_numerator numeric,p_denominator numeric,p_geography_level text, p_source_geography_label text,p_normalized_geography_name text,p_geography_code text, p_reference_period_start date,p_reference_period_end date,p_reference_period_label text, p_release_date date,p_evidence_type text,p_methodology_notes text, p_sample_design_notes text,p_weighting_notes text,p_source_locator text, p_caveats text,p_quality_notes text,p_local_relevance text default 'context_only', p_supersedes_observation_id uuid default null)`
- `research_external_begin_review(p_vdc_id uuid,p_observation_id uuid)`
- `research_external_return_observation(p_vdc_id uuid,p_observation_id uuid,p_reason text)`
- `research_external_complete_review(p_vdc_id uuid,p_observation_id uuid,p_review_notes text)`
- `research_external_approve_observation(p_vdc_id uuid,p_observation_id uuid)`
- `research_external_reject_observation(p_vdc_id uuid,p_observation_id uuid,p_reason text)`
- `research_external_archive_observation(p_vdc_id uuid,p_observation_id uuid,p_reason text)`
- `research_external_update_source_metadata(p_vdc_id uuid,p_source_id uuid,p_publisher text,p_title text,p_source_type text, p_access_classification text,p_source_url text,p_metadata_url text, p_terms_summary text,p_terms_url text,p_update_frequency text, p_coverage_notes text,p_limitations text,p_mark_checked boolean default false)`

### External-statistics comparability RPCs (2)

- `research_external_set_comparison_metadata(p_vdc_id uuid,p_observation_id uuid,p_canonical_unit_code text,p_unit_scale numeric, p_reference_period_type text,p_target_population text,p_methodology_code text)`
- `research_external_check_pairwise_comparability(p_vdc_id uuid,p_left_observation_id uuid,p_right_observation_id uuid)`

### Aggregate review/list RPCs (2)

- `research_list_aggregate_snapshots(p_vdc_id uuid,p_study_id uuid default null,p_status text default null, p_limit integer default 50,p_offset integer default 0)`
- `research_list_snapshot_events(p_vdc_id uuid,p_snapshot_id uuid)`

## 5. Required next engineering checks

1. Build a per-function row-binding matrix for every function accepting both a VDC ID and a row ID. Record the exact SELECT/locking predicate and the permission check that follows it.
2. Verify the effective EXECUTE ACL and owner for every signature in the catalog, including overloads. The intended helper/service-only exceptions must be non-executable by `anon` and ordinary authenticated users.
3. Add systematic runtime tests for cross-VDC ID substitution on every dual-ID endpoint, not only selected study/interview/finding cases.
4. Add role-overlap tests for the interview, finding, external-statistics and aggregate publication state machines.
5. Keep all tests on disposable PostgreSQL/local Supabase. No migration to hosted Preview is authorised by this inventory.

## 6. Safety boundary

This report is a static source inventory. It does not establish runtime correctness, prove the production database matches the source drafts, prove all row/VDC bindings, or close device trust, encryption/key lifecycle, retention, aggregate differencing, frontend integration or VDC governance approvals.

No hosted Supabase database, production schema, existing permission definition, role mapping or deployment was changed.
