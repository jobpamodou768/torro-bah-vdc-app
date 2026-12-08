-- Runtime acceptance for the first Research Project Management requirement:
-- create a research project/study through the permission-gated RPC.
-- Synthetic fixture only; this file runs in disposable CI PostgreSQL.
begin;

insert into public.permissions(permission_code, permission_name, description)
values ('manage_research','Manage Research','Create and manage research studies')
on conflict (permission_code) do nothing;

insert into public.role_permissions(role_id, permission_id)
select 'b0000000-0000-4000-8000-000000000001'::uuid, p.id
from public.permissions p
where p.permission_code='manage_research'
on conflict do nothing;

do $test$
declare
  v_vdc uuid := '20000000-0000-4000-8000-000000000002';
  v_other_vdc uuid := '21000000-0000-4000-8000-000000000021';
  v_manager uuid := '10000000-0000-4000-8000-000000000001';
  v_unprivileged uuid := '15000000-0000-4000-8000-000000000015';
  v_study uuid;
  v_count integer;
begin
  perform set_config('request.jwt.claim.sub', v_manager::text, true);

  v_study := public.research_create_study(
    v_vdc, 'TB-RESEARCH-001',
    'Synthetic household water access study',
    'Measure household access to reliable and affordable water using synthetic test records only.',
    'Structured household survey',
    date '2026-12-10',
    date '2027-01-10'
  );

  if v_study is null then raise exception 'Study creation returned no identifier'; end if;

  select count(*) into v_count
  from public.research_studies
  where id=v_study and vdc_id=v_vdc
    and study_code='TB-RESEARCH-001'
    and title='Synthetic household water access study'
    and status='draft'
    and created_by=v_manager;
  if v_count <> 1 then raise exception 'Created study fields or tenant scope are incorrect'; end if;

  select count(*) into v_count
  from public.research_study_events
  where study_id=v_study and vdc_id=v_vdc
    and actor_user_id=v_manager and event_type='study_created';
  if v_count <> 1 then raise exception 'Study creation event was not recorded'; end if;

  perform 1 from public.research_list_studies(v_vdc) where id=v_study;
  if not found then raise exception 'Authorised manager cannot list the created study'; end if;

  begin
    perform public.research_create_study(
      v_vdc, 'TB-RESEARCH-001', 'Duplicate study code',
      'This duplicate code must be rejected by the database unique constraint.',
      null, null, null
    );
    raise exception 'Duplicate study code was accepted';
  exception when unique_violation then
    null;
  end;

  begin
    perform public.research_create_study(
      v_vdc, 'bad code!', 'Invalid code study',
      'This invalid study code must be rejected by input validation.',
      null, null, null
    );
    raise exception 'Invalid study code was accepted';
  exception when sqlstate '22023' then
    null;
  end;

  begin
    perform public.research_create_study(
      v_vdc, 'TB-RESEARCH-DATE', 'Invalid date study',
      'The end date is earlier than the start date and must be rejected.',
      null, date '2027-02-01', date '2027-01-01'
    );
    raise exception 'Invalid date range was accepted';
  exception when sqlstate '22023' then
    null;
  end;

  begin
    update public.research_study_events
    set event_data='{"tampered":true}'::jsonb
    where study_id=v_study;
    raise exception 'Study event history was mutable';
  exception when sqlstate '55000' then
    null;
  end;

  select count(*) into v_count
  from public.research_study_events
  where study_id=v_study and event_type='study_created'
    and event_data->>'title'='Synthetic household water access study';
  if v_count <> 1 then raise exception 'Study event history changed after mutation attempt'; end if;

  perform set_config('request.jwt.claim.sub', v_unprivileged::text, true);
  begin
    perform public.research_create_study(
      v_vdc, 'TB-RESEARCH-DENIED', 'Unauthorised study',
      'An account without research management permission must not create studies.',
      null, null, null
    );
    raise exception 'Unauthorised account created a study';
  exception when insufficient_privilege then
    null;
  end;

  perform set_config('request.jwt.claim.sub', v_manager::text, true);
  begin
    perform public.research_create_study(
      v_other_vdc, 'TB-CROSS-VDC', 'Cross-VDC study',
      'A manager of one VDC must not create studies in another VDC.',
      null, null, null
    );
    raise exception 'Cross-VDC study creation was allowed';
  exception when insufficient_privilege then
    null;
  end;
end
$test$;

rollback;
