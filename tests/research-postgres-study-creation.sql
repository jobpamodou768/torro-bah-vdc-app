-- Runtime acceptance for Research project creation and independent approval.
-- Synthetic fixture only; runs in disposable CI PostgreSQL.
begin;

insert into public.permissions(permission_code, permission_name, description)
values
 ('create_research_projects','Create Research Projects','Create and submit projects'),
 ('approve_research_projects','Approve Research Projects','Independently approve projects'),
 ('audit_research_history','Audit Research History','Read-only research audit access')
on conflict (permission_code) do nothing;

insert into public.role_permissions(role_id, permission_id)
select 'b0000000-0000-4000-8000-000000000001'::uuid, p.id
from public.permissions p where p.permission_code='create_research_projects'
on conflict do nothing;
insert into public.role_permissions(role_id, permission_id)
select 'b0000000-0000-4000-8000-000000000003'::uuid, p.id
from public.permissions p where p.permission_code='approve_research_projects'
on conflict do nothing;
insert into public.role_permissions(role_id, permission_id)
select 'b0000000-0000-4000-8000-000000000004'::uuid, p.id
from public.permissions p where p.permission_code='audit_research_history'
on conflict do nothing;

do $test$
declare
  v_vdc uuid := '20000000-0000-4000-8000-000000000002';
  v_other_vdc uuid := '21000000-0000-4000-8000-000000000021';
  v_manager uuid := '10000000-0000-4000-8000-000000000001';
  v_approver uuid := '12000000-0000-4000-8000-000000000012';
  v_auditor uuid := '14000000-0000-4000-8000-000000000014';
  v_unprivileged uuid := '15000000-0000-4000-8000-000000000015';
  v_study uuid;
  v_self_study uuid;\n  v_reject_study uuid;
  v_count integer;
begin
  perform set_config('request.jwt.claim.sub', v_manager::text, true);
  v_study := public.research_create_study(
    v_vdc, 'TB-RESEARCH-001',
    'Synthetic household water access study',
    'Measure household access to reliable and affordable water using synthetic test records only.',
    'Structured household survey', date '2026-12-10', date '2027-01-10'
  );
  if v_study is null then raise exception 'Study creation returned no identifier'; end if;

  select count(*) into v_count
  from public.research_studies
  where id=v_study and vdc_id=v_vdc
    and study_code='TB-RESEARCH-001'
    and title='Synthetic household water access study'
    and status='pending_approval' and created_by=v_manager;
  if v_count <> 1 then raise exception 'Created project fields or pending status are incorrect'; end if;

  select count(*) into v_count
  from public.research_study_events
  where study_id=v_study and vdc_id=v_vdc
    and actor_user_id=v_manager and event_type='study_submitted';
  if v_count <> 1 then raise exception 'Project submission event was not recorded'; end if;

  perform 1 from public.research_list_studies(v_vdc) where id=v_study;
  if not found then raise exception 'Authorised creator cannot list the submitted project'; end if;

  begin
    perform public.research_create_study(
      v_vdc, 'TB-RESEARCH-001', 'Duplicate project code',
      'This duplicate code must be rejected by the database unique constraint.',
      null, null, null
    );
    raise exception 'Duplicate project code was accepted';
  exception when unique_violation then null;
  end;

  begin
    perform public.research_create_study(
      v_vdc, 'bad code!', 'Invalid code project',
      'This invalid project code must be rejected by input validation.',
      null, null, null
    );
    raise exception 'Invalid project code was accepted';
  exception when sqlstate '22023' then null;
  end;

  begin
    perform public.research_create_study(
      v_vdc, 'TB-RESEARCH-DATE', 'Invalid date project',
      'The end date is earlier than the start date and must be rejected.',
      null, date '2027-02-01', date '2027-01-01'
    );
    raise exception 'Invalid date range was accepted';
  exception when sqlstate '22023' then null;
  end;

  perform set_config('request.jwt.claim.sub', v_approver::text, true);
  perform 1 from public.research_list_studies(v_vdc) where id=v_study;
  if not found then raise exception 'Chairperson approver cannot view submitted project'; end if;
  if public.research_approve_study(v_vdc, v_study) <> v_study then
    raise exception 'Independent project approval returned the wrong identifier';
  end if;

  select count(*) into v_count from public.research_studies
  where id=v_study and status='approved';
  if v_count <> 1 then raise exception 'Project was not moved to approved status'; end if;
  select count(*) into v_count from public.research_study_events
  where study_id=v_study and actor_user_id=v_approver and event_type='study_approved';
  if v_count <> 1 then raise exception 'Independent approval event was not recorded'; end if;

  perform set_config('request.jwt.claim.sub', v_manager::text, true);
  v_reject_study := public.research_create_study(
    v_vdc, 'TB-RESEARCH-REJECT', 'Project rejection test',
    'Synthetic test for written reasons on rejected project submissions.',
    null, null, null
  );
  perform set_config('request.jwt.claim.sub', v_approver::text, true);
  perform public.research_reject_study(v_vdc, v_reject_study, 'Insufficient methodology detail.');
  select count(*) into v_count from public.research_studies
  where id=v_reject_study and status='rejected';
  if v_count <> 1 then raise exception 'Project was not moved to rejected status'; end if;
  select count(*) into v_count from public.research_study_events
  where study_id=v_reject_study and actor_user_id=v_approver
    and event_type='study_rejected'
    and event_data->>'reason'='Insufficient methodology detail.';
  if v_count <> 1 then raise exception 'Written rejection reason was not recorded'; end if;

  perform set_config('request.jwt.claim.sub', v_manager::text, true);
  v_self_study := public.research_create_study(
    v_vdc, 'TB-RESEARCH-SELF', 'Self approval test',
    'Synthetic test that prevents a creator from approving their own submission.',
    null, null, null
  );
  insert into public.role_permissions(role_id, permission_id)
  select 'b0000000-0000-4000-8000-000000000001'::uuid, id
  from public.permissions where permission_code='approve_research_projects'
  on conflict do nothing;
  begin
    perform public.research_approve_study(v_vdc, v_self_study);
    raise exception 'Project creator approved their own project';
  exception when insufficient_privilege then null;
  end;

  begin
    update public.research_study_events set event_data='{"tampered":true}'::jsonb
    where study_id=v_study;
    raise exception 'Project event history was mutable';
  exception when sqlstate '55000' then null;
  end;
  select count(*) into v_count from public.research_study_events
  where study_id=v_study and event_type='study_approved';
  if v_count <> 1 then raise exception 'Immutable project event history changed'; end if;

  perform set_config('request.jwt.claim.sub', v_auditor::text, true);
  perform 1 from public.research_list_studies(v_vdc) where id=v_study;
  if not found then raise exception 'Auditor cannot read project register'; end if;
  begin
    perform public.research_create_study(
      v_vdc, 'TB-RESEARCH-AUDIT', 'Auditor creation denied',
      'Auditor access is read-only and must not allow project creation.',
      null, null, null
    );
    raise exception 'Auditor created a research project';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub', v_unprivileged::text, true);
  begin
    perform public.research_create_study(
      v_vdc, 'TB-RESEARCH-DENIED', 'Unauthorised project',
      'An account without project creation permission must be blocked.',
      null, null, null
    );
    raise exception 'Unauthorised account created a project';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub', v_manager::text, true);
  begin
    perform public.research_create_study(
      v_other_vdc, 'TB-CROSS-VDC', 'Cross-VDC project',
      'A manager of one VDC must not create projects in another VDC.',
      null, null, null
    );
    raise exception 'Cross-VDC project creation was allowed';
  exception when insufficient_privilege then null;
  end;
end
$test$;

rollback;
