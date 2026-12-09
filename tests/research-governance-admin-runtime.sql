-- Administrative governance record and audit hardening acceptance.
-- Synthetic identities only; runs after the governance register migration.
begin;

set local role authenticated;

do $test$
declare
  v_vdc_a uuid := '20000000-0000-4000-8000-000000000002';
  v_vdc_b uuid := '21000000-0000-4000-8000-000000000021';
  v_secretary_a uuid := '10000000-0000-4000-8000-000000000001';
  v_secretary_b uuid := '18000000-0000-4000-8000-000000000018';
  v_unprivileged uuid := '15000000-0000-4000-8000-000000000015';
  v_id uuid;
  v_count integer;
begin
  perform set_config('request.jwt.claim.sub',v_secretary_a::text,true);
  v_id := public.research_governance_record_admin_decision(
    v_vdc_a,
    'ADMIN-RUNTIME-001',
    'Synthetic delegated administrative decision',
    'A test-only operational decision recorded within delegated authority.',
    'Synthetic delegation reference DELEGATION-TEST-001.',
    'Limited to synthetic Research Governance administration in VDC A.',
    'Automated acceptance test only.',
    '["CI-ADMIN-TEST-001"]'::jsonb,
    current_date,
    current_date + 30
  );

  select count(*) into v_count
  from public.research_governance_decisions
  where id=v_id and vdc_id=v_vdc_a
    and decision_class='administrative'
    and status='recorded'
    and proposed_by=v_secretary_a
    and recorded_by=v_secretary_a
    and recorded_at is not null
    and authority_basis like 'Synthetic delegation reference%'
    and decision_scope like 'Limited to synthetic%';
  if v_count<>1 then
    raise exception 'Secretary General administrative record was not stored with its authority scope';
  end if;

  select count(*) into v_count
  from public.research_governance_events
  where decision_id=v_id and vdc_id=v_vdc_a
    and actor_user_id=v_secretary_a
    and event_type='administrative_recorded';
  if v_count<>1 then
    raise exception 'Administrative record audit event was not recorded';
  end if;

  perform set_config('request.jwt.claim.sub',v_unprivileged::text,true);
  begin
    perform public.research_governance_record_admin_decision(
      v_vdc_a,'ADMIN-DENIED-001','Unauthorised admin decision',
      'This synthetic attempt must be denied to an unprivileged user.',
      'No delegated authority exists for this test user.',
      'No operational scope is authorised for this test user.',
      null,'[]'::jsonb,null,null
    );
    raise exception 'Unprivileged user recorded an administrative decision';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub',v_secretary_a::text,true);
  begin
    perform public.research_governance_record_admin_decision(
      v_vdc_b,'ADMIN-CROSS-VDC-001','Cross-VDC admin attempt',
      'A VDC A Secretary General must not record decisions for VDC B.',
      'Synthetic delegation for VDC A only.',
      'Limited to VDC A.',
      null,'[]'::jsonb,null,null
    );
    raise exception 'Secretary General recorded an administrative decision for another VDC';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub',v_secretary_b::text,true);
  begin
    perform public.research_governance_record_admin_decision(
      v_vdc_a,'ADMIN-WRONG-TENANT-001','Wrong tenant admin attempt',
      'A VDC B Secretary General must not record decisions for VDC A.',
      'Synthetic delegation for VDC B only.',
      'Limited to VDC B.',
      null,'[]'::jsonb,null,null
    );
    raise exception 'Secretary General from VDC B recorded a VDC A decision';
  exception when insufficient_privilege then null;
  end;
end
$test$;

reset role;

-- The audit event's VDC must match its decision's VDC at the FK level.
do $tenant_fk$
declare
  v_decision uuid;
begin
  select id into v_decision
  from public.research_governance_decisions
  where decision_code='ADMIN-RUNTIME-001'
    and vdc_id='20000000-0000-4000-8000-000000000002';
  begin
    insert into public.research_governance_events(
      vdc_id,decision_id,actor_user_id,event_type,event_data
    ) values(
      '21000000-0000-4000-8000-000000000021',
      v_decision,
      '10000000-0000-4000-8000-000000000001',
      'updated',
      '{"test":"cross-vdc-link"}'::jsonb
    );
    raise exception 'Cross-VDC governance event linkage was accepted';
  exception when foreign_key_violation then null;
  end;
end
$tenant_fk$;

-- Audit rows cannot be edited or deleted, even by a database owner path.
do $immutable$
declare
  v_event uuid;
begin
  select e.id into v_event
  from public.research_governance_events e
  join public.research_governance_decisions d
    on d.id=e.decision_id and d.vdc_id=e.vdc_id
  where d.decision_code='ADMIN-RUNTIME-001'
    and e.event_type='administrative_recorded';
  begin
    update public.research_governance_events
    set event_data='{"tampered":true}'::jsonb
    where id=v_event;
    raise exception 'Governance audit event update was accepted';
  exception when sqlstate '55000' then null;
  end;
  begin
    delete from public.research_governance_events where id=v_event;
    raise exception 'Governance audit event deletion was accepted';
  exception when sqlstate '55000' then null;
  end;
end
$immutable$;

rollback;
