# Officer-report workflow protection remediation — implementation and test status

Date: 2026-12-16
Repository: jobpamodou768/torro-bah-vdc-app
Branch: finance/runtime-verification-mainline
PR: #186

## Work completed on the PR branch

A new migration has been added:

`supabase/migrations/20261216100000_protect_vdc_officer_report_workflow_fields.sql`

It implements:
- Revoke table-wide UPDATE from PUBLIC, anon and authenticated.
- Grant authenticated UPDATE only on `report_title`, `report_type`, `reporting_period_type`, `period_start`, `period_end` and `report_data`.
- Add a SECURITY INVOKER BEFORE INSERT/UPDATE trigger.
- Require direct inserts to be signed-in author-created, initial draft records with no submission or reviewer metadata.
- Prevent direct author/service-role mutation of report identity, VDC, creator, creator role, confidentiality, status, submission timestamp, reviewer IDs/timestamps/notes and creation timestamp; direct deletion is also blocked except through trusted postgres administration.
- Permit author content edits only while the report remains draft or needs clarification; update `updated_at` in the trigger.
- Preserve the three existing postgres-owned SECURITY DEFINER workflow RPCs as the only trusted transition writers: submit, resubmit and review.
- Fail migration preflight unless those three functions remain postgres-owned SECURITY DEFINER functions with pinned search_path and no additional directly detected public-schema function writer exists.

The trusted execution distinction relies on PostgreSQL's `current_user`: direct authenticated/service-role table writes do not execute as postgres, while the three existing SECURITY DEFINER RPCs do because their owner is postgres. The migration preflight verifies their ownership. This assumption must be rechecked whenever workflow functions are replaced or ownership changes.

## Tests added

- `tests/officer-report-protection-fixture.sql`: minimal disposable schema, roles, RLS policies and stub workflow RPCs.
- `tests/officer-report-protection-structural-acceptance.sql`: asserts table-wide UPDATE is absent, only six content columns are updateable by authenticated, protected columns are not updateable, the protection trigger exists and is SECURITY INVOKER, and all three trusted RPCs remain postgres-owned SECURITY DEFINER functions.
- `tests/officer-report-protection-runtime.sql`: exercises author content edits, denial of direct confidentiality/status/reviewer changes, rejection of forged reviewer metadata on INSERT, submit/review/clarification/resubmit transitions through stub SECURITY DEFINER functions, post-submission edit denial, and service-role direct mutation and deletion denial.
- `tests/officer-report-protection-runtime.sh`: runs the fixture, migration and tests in disposable PostgreSQL, then statically verifies the active preview editor writes only the six allowed content fields.
- `preview/app-v80.js`: the report editor no longer sends `confidentiality` or client-generated `updated_at` in direct UPDATE requests; classification is locked while editing and re-enabled for a new draft. The database trigger now maintains `updated_at`.
- `preview/index.html`: cache-bust version updated to load the corrected app script.
- `.github/workflows/finance-security-regression.yml`: adds a dedicated PostgreSQL 17 job and triggers for this migration/test set.

## Evidence limits

The new test fixture is deliberately minimal and uses stub workflow functions. It tests the PostgreSQL grant/trigger trust boundary and basic RLS interaction, but does not prove the complete Preview schema, actual UI save behaviour, actual RPC role/transition logic, confidential report SELECT policy, hosted PostgREST/JWT behaviour or concurrent review semantics.

GitHub Actions run #49756905485 passed the final disposable PostgreSQL 17 officer-report protection regression, including the delete-denial trigger, service-role direct mutation/deletion denial, and UI content-only contract checks. The officer-report job completed successfully. Run #49755988243 had passed the earlier database-only test; run #49756709853 exposed a test-script extraction issue, which was corrected before the final successful run.

## Deployment status and safety

- Migration is committed to the PR branch only.
- It has NOT been applied to Supabase Preview or production.
- No live report, grant, policy, trigger, function, role or record was changed.
- Do not apply the migration until disposable tests pass, full schema compatibility is checked, UI save flows are verified, and explicit deployment authorisation is obtained.
- Keep PR #186 draft and unmerged pending hosted acceptance and independent review.
