# Membership account-provisioning trigger verification

**Date:** 2026-12-12  
**Scope:** Read-only verification of the existing membership approval trigger and regression-test coverage.

## Hosted catalog result

A read-only PostgreSQL catalog query against the Torro Bah Finance Preview project confirmed:

- Table: `public.membership_applications`
- Trigger: `applications_register_approved_member`
- Trigger event: `AFTER UPDATE OF application_status`
- Trigger target: `public.register_approved_applicant()`
- Trigger enabled state: enabled (`tgenabled = 'O'`)
- Function: SECURITY DEFINER
- Function configuration: empty `search_path`

The trigger exists and is enabled in the hosted preview. The PR #10 migration replaces the function body used by this existing trigger; it does not create the trigger.

## Repository/test boundary

The checked-in migration set contains the function-replacement migration but does not contain the original core-schema migration that created `membership_applications` and its trigger. The disposable CI fixture explicitly models the existing table/trigger binding before applying the replacement migration.

The runtime test verifies:
- the expected enabled trigger is attached to the expected table and function;
- approval creates one linked member and one pending user account;
- repeated approval does not duplicate the member or account;
- an approved applicant without a linked Auth user receives a member record but no login account; and
- the provisioning function remains SECURITY DEFINER with an empty `search_path`.

The explicit trigger-binding assertion was added to the runtime test on this branch.

## Safety and limitations

- The hosted inspection queried PostgreSQL catalog metadata only.
- No application rows, Auth users, secrets, Storage objects or Vault values were read.
- No hosted DDL, DML, migration replay, deployment or account activation was performed.
- This confirms the trigger on the current preview project; it does not reconstruct the complete original core-schema migration history.
- Canonical schema-only baseline recovery remains required before the repository can be treated as a complete reproducible database history.
