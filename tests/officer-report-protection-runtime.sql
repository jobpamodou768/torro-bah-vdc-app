\set ON_ERROR_STOP on

-- Create a draft as its authenticated author.
select set_config('request.jwt.claim.sub', '10000000-0000-0000-0000-000000000001', false);
set role authenticated;

insert into public.vdc_officer_reports (
  id, vdc_id, report_title, report_type, reporting_period_type,
  period_start, period_end, report_data, created_by, created_member_id,
  created_role_code
) values (
  '20000000-0000-0000-0000-000000000001',
  '30000000-0000-0000-0000-000000000001',
  'Initial report', 'activity', 'monthly',
  date '2026-12-01', date '2026-12-31', '{"summary":"draft"}'::jsonb,
  '10000000-0000-0000-0000-000000000001',
  '40000000-0000-0000-0000-000000000001',
  'secretary_general'
);

-- Allowed content edit in draft.
update public.vdc_officer_reports
set report_title = 'Edited draft',
    report_data = '{"summary":"edited"}'::jsonb
where id = '20000000-0000-0000-0000-000000000001';

-- Direct confidentiality mutation must fail at the column privilege boundary.
do $test$
begin
  begin
    update public.vdc_officer_reports
    set confidentiality = 'confidential'
    where id = '20000000-0000-0000-0000-000000000001';
    raise exception 'FAIL: authenticated author changed confidentiality';
  exception
    when insufficient_privilege then
      raise notice 'PASS: authenticated author cannot update confidentiality';
  end;
end;
$test$;

-- Direct reviewer-metadata mutation must fail at the column privilege boundary.
do $test$
begin
  begin
    update public.vdc_officer_reports
    set secretary_reviewed_by = '10000000-0000-0000-0000-000000000002'
    where id = '20000000-0000-0000-0000-000000000001';
    raise exception 'FAIL: authenticated author forged reviewer identity';
  exception
    when insufficient_privilege then
      raise notice 'PASS: authenticated author cannot update reviewer identity';
  end;
end;
$test$;

-- Direct status mutation must fail at the column privilege boundary.
do $test$
begin
  begin
    update public.vdc_officer_reports
    set status = 'acknowledged'
    where id = '20000000-0000-0000-0000-000000000001';
    raise exception 'FAIL: authenticated author changed report status';
  exception
    when insufficient_privilege then
      raise notice 'PASS: authenticated author cannot update report status';
  end;
end;
$test$;

-- INSERT is still column-granted, so the trigger must reject forged workflow metadata.
do $test$
declare
  v_denied boolean := false;
begin
  begin
    insert into public.vdc_officer_reports (
      id, vdc_id, report_title, report_type, reporting_period_type,
      period_start, period_end, created_by, created_member_id,
      created_role_code, secretary_reviewed_by
    ) values (
      '20000000-0000-0000-0000-000000000002',
      '30000000-0000-0000-0000-000000000001',
      'Forged report', 'activity', 'monthly',
      date '2026-12-01', date '2026-12-31',
      '10000000-0000-0000-0000-000000000001',
      '40000000-0000-0000-0000-000000000001',
      'secretary_general',
      '10000000-0000-0000-0000-000000000002'
    );
  exception when others then
    v_denied := true;
  end;

  if not v_denied then
    raise exception 'FAIL: forged reviewer metadata was accepted on INSERT';
  end if;
  raise notice 'PASS: INSERT trigger rejects forged reviewer metadata';
end;
$test$;

-- Trusted submit RPC changes workflow fields through its postgres-owned definer context.
select public.submit_vdc_officer_report(
  '20000000-0000-0000-0000-000000000001'
);

-- A distinct Secretary General reviewer requests clarification.
select set_config('request.jwt.claim.sub', '10000000-0000-0000-0000-000000000002', false);
select public.review_vdc_officer_report(
  '20000000-0000-0000-0000-000000000001',
  'needs_clarification',
  'Please add supporting detail.'
);

-- Author may edit content after clarification, but still cannot alter review metadata.
select set_config('request.jwt.claim.sub', '10000000-0000-0000-0000-000000000001', false);
update public.vdc_officer_reports
set report_data = '{"summary":"clarification supplied"}'::jsonb
where id = '20000000-0000-0000-0000-000000000001';

select public.resubmit_vdc_officer_report(
  '20000000-0000-0000-0000-000000000001'
);

-- Content edits after submission must affect zero rows under the author RLS policy.
do $test$
declare
  v_rows integer;
begin
  update public.vdc_officer_reports
  set report_title = 'Must not change after submission'
  where id = '20000000-0000-0000-0000-000000000001';
  get diagnostics v_rows = row_count;
  if v_rows <> 0 then
    raise exception 'FAIL: author edited a submitted report';
  end if;
  raise notice 'PASS: author cannot edit submitted report';
end;
$test$;

-- A distinct Secretary General review transition is permitted through the RPC.
select set_config('request.jwt.claim.sub', '10000000-0000-0000-0000-000000000002', false);
select public.review_vdc_officer_report(
  '20000000-0000-0000-0000-000000000001',
  'reviewed',
  'Reviewed.'
);

-- Service-role direct writes are not trusted workflow writes and must be rejected by the trigger.
reset role;
set role service_role;
select set_config('request.jwt.claim.sub', '10000000-0000-0000-0000-000000000003', false);

do $test$
declare
  v_denied boolean := false;
begin
  begin
    update public.vdc_officer_reports
    set confidentiality = 'standard'
    where id = '20000000-0000-0000-0000-000000000001';
  exception when others then
    v_denied := true;
  end;

  if not v_denied then
    raise exception 'FAIL: service_role direct mutation bypassed officer-report protection';
  end if;
  raise notice 'PASS: service_role direct mutation cannot alter protected report fields';
end;
$test$;

do $test$
declare
  v_denied boolean := false;
begin
  begin
    delete from public.vdc_officer_reports
    where id = '20000000-0000-0000-0000-000000000001';
  exception when others then
    v_denied := true;
  end;

  if not v_denied then
    raise exception 'FAIL: service_role deleted an officer report directly';
  end if;
  raise notice 'PASS: service_role direct deletion is blocked';
end;
$test$;

reset role;
select 'PASS: officer-report protection mutation regression fixture completed' as result;
