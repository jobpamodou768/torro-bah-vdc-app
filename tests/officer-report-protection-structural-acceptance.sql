-- Structural acceptance checks for the officer-report protection migration.
-- Run only against a disposable PostgreSQL database after applying the migration.
-- This script performs catalog assertions only; behavioural/RLS/PostgREST cases are
-- specified in tests/security-audit-batch-10-officer-report-remediation-contract.md.

do $test$
declare
  v_table oid := 'public.vdc_officer_reports'::regclass;
  v_trigger_count integer;
  v_workflow_count integer;
  v_trigger_is_definer boolean;
  v_col text;
  v_allowed text[] := array[
    'report_title',
    'report_type',
    'reporting_period_type',
    'period_start',
    'period_end',
    'report_data'
  ];
  v_forbidden text[] := array[
    'id',
    'vdc_id',
    'created_by',
    'created_member_id',
    'created_role_code',
    'confidentiality',
    'status',
    'submitted_at',
    'secretary_reviewed_by',
    'secretary_reviewed_at',
    'secretary_review_notes',
    'chair_reviewed_by',
    'chair_reviewed_at',
    'chair_review_notes',
    'created_at',
    'updated_at'
  ];
begin
  if has_table_privilege('authenticated', v_table, 'UPDATE') then
    raise exception 'FAIL: authenticated still has table-wide UPDATE';
  end if;

  foreach v_col in array v_allowed loop
    if not has_column_privilege('authenticated', v_table, v_col, 'UPDATE') then
      raise exception 'FAIL: authenticated cannot update allowed content column %', v_col;
    end if;
  end loop;

  foreach v_col in array v_forbidden loop
    if has_column_privilege('authenticated', v_table, v_col, 'UPDATE') then
      raise exception 'FAIL: authenticated can update protected column %', v_col;
    end if;
  end loop;

  select count(*) into v_trigger_count
  from pg_trigger
  where tgrelid = v_table
    and tgname = 'trg_protect_vdc_officer_report_mutations'
    and not tgisinternal
    and (tgtype & 1) = 1 -- row trigger
    and (tgtype & 2) = 2 -- before trigger
    and (tgtype & 4) = 4 -- insert
    and (tgtype & 16) = 16 -- update
    and (tgtype & 8) = 8; -- delete

  if v_trigger_count <> 1 then
    raise exception 'FAIL: expected one BEFORE INSERT OR UPDATE OR DELETE protection trigger; found %', v_trigger_count;
  end if;

  select p.prosecdef into v_trigger_is_definer
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname = 'protect_vdc_officer_report_mutations'
    and pg_get_function_identity_arguments(p.oid) = '';

  if v_trigger_is_definer is distinct from false then
    raise exception 'FAIL: protection trigger function must be SECURITY INVOKER';
  end if;

  select count(*) into v_workflow_count
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  join pg_roles r on r.oid = p.proowner
  where n.nspname = 'public'
    and r.rolname = 'postgres'
    and p.prosecdef
    and (
      (p.proname = 'submit_vdc_officer_report'
        and pg_get_function_identity_arguments(p.oid) = 'p_report_id uuid')
      or
      (p.proname = 'resubmit_vdc_officer_report'
        and pg_get_function_identity_arguments(p.oid) = 'p_report_id uuid')
      or
      (p.proname = 'review_vdc_officer_report'
        and pg_get_function_identity_arguments(p.oid) =
          'p_report_id uuid, p_decision text, p_comments text')
    );

  if v_workflow_count <> 3 then
    raise exception 'FAIL: expected three postgres-owned SECURITY DEFINER workflow RPCs; found %', v_workflow_count;
  end if;

  raise notice 'PASS: officer-report column grants, protection trigger and trusted workflow ownership are structurally correct';
end;
$test$;
