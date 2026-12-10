-- Research Governance Decision Register runtime acceptance.
-- Synthetic identities and records only; disposable PostgreSQL CI database.
begin;

insert into public.permissions(permission_code,permission_name,description)
values
 ('approve_research_projects','Approve Research Projects','Independent Chairperson endorsement/rejection'),
 ('audit_research_history','Audit Research History','Read-only governance history')
on conflict(permission_code) do nothing;

insert into public.role_permissions(role_id,permission_id)
select 'b0000000-0000-4000-8000-000000000012'::uuid,p.id
from public.permissions p where p.permission_code='approve_research_projects'
on conflict do nothing;

insert into public.role_permissions(role_id,permission_id)
select 'b0000000-0000-4000-8000-000000000013'::uuid,p.id
from public.permissions p where p.permission_code='audit_research_history'
on conflict do nothing;

set local role authenticated;

do $test$
declare
  v_a uuid := '20000000-0000-4000-8000-000000000002';
  v_b uuid := '21000000-0000-4000-8000-000000000021';
  v_secretary uuid := '10000000-0000-4000-8000-000000000001';
  v_chair uuid := '12000000-0000-4000-8000-000000000012';
  v_auditor uuid := '14000000-0000-4000-8000-000000000014';
  v_unprivileged uuid := '15000000-0000-4000-8000-000000000015';
  v_other_secretary uuid := '18000000-0000-4000-8000-000000000018';
  v_dual_role uuid := '1a000000-0000-4000-8000-000000000020';
  v_a_decision uuid;
  v_reject_decision uuid;
  v_b_decision uuid;
  v_self_decision uuid;
  v_count integer;
begin
  -- Secretary General can create and submit a proposal in their own VDC.
  perform set_config('request.jwt.claim.sub',v_secretary::text,true);
  v_a_decision := public.research_governance_create(
    v_a,'GOV-RUNTIME-001','Synthetic governance approval test',
    'A synthetic proposal to verify independent Chairperson endorsement.',
    'Automated runtime test only.','["CI-TEST-001"]'::jsonb,null,null
  );
  if v_a_decision is null then raise exception 'Governance draft creation returned no ID'; end if;

  select count(*) into v_count from public.research_governance_decisions
  where id=v_a_decision and vdc_id=v_a and status='draft'
    and proposed_by=v_secretary;
  if v_count<>1 then raise exception 'Secretary General cannot read their saved draft'; end if;

  perform public.research_governance_submit(v_a,v_a_decision);
  select count(*) into v_count from public.research_governance_events
  where decision_id=v_a_decision and actor_user_id=v_secretary
    and event_type='submitted';
  if v_count<>1 then raise exception 'Submission audit event was not recorded'; end if;

  -- A Secretary General cannot exercise Chairperson approval authority.
  begin
    perform public.research_governance_endorse(v_a,v_a_decision,'Unauthorised test endorsement');
    raise exception 'Secretary General endorsed a proposal without Chairperson authority';
  exception when insufficient_privilege then null;
  end;

  -- Chairperson independently endorses the Secretary General proposal.
  perform set_config('request.jwt.claim.sub',v_chair::text,true);
  perform public.research_governance_endorse(v_a,v_a_decision,'Synthetic independent endorsement.');
  select count(*) into v_count from public.research_governance_decisions
  where id=v_a_decision and status='endorsed' and endorsed_by=v_chair
    and endorsement_note='Synthetic independent endorsement.';
  if v_count<>1 then raise exception 'Independent Chairperson endorsement was not retained'; end if;
  select count(*) into v_count from public.research_governance_events
  where decision_id=v_a_decision and actor_user_id=v_chair and event_type='endorsed';
  if v_count<>1 then raise exception 'Endorsement audit event was not recorded'; end if;

  -- Written rejection reason is mandatory and is retained in the event history.
  perform set_config('request.jwt.claim.sub',v_secretary::text,true);
  v_reject_decision := public.research_governance_create(
    v_a,'GOV-RUNTIME-002','Synthetic governance rejection test',
    'A second synthetic proposal to verify the written rejection pathway.',
    'Automated test only.', '[]'::jsonb,null,null
  );
  perform public.research_governance_submit(v_a,v_reject_decision);
  perform set_config('request.jwt.claim.sub',v_chair::text,true);
  begin
    perform public.research_governance_reject(v_a,v_reject_decision,'  ');
    raise exception 'Blank rejection reason was accepted';
  exception when sqlstate '22023' then null;
  end;
  perform public.research_governance_reject(v_a,v_reject_decision,'Insufficient supporting evidence.');
  select count(*) into v_count from public.research_governance_decisions
  where id=v_reject_decision and status='rejected'
    and rejection_reason='Insufficient supporting evidence.';
  if v_count<>1 then raise exception 'Written rejection reason was not retained'; end if;
  select count(*) into v_count from public.research_governance_events
  where decision_id=v_reject_decision and actor_user_id=v_chair
    and event_type='rejected'
    and event_data->>'reason'='Insufficient supporting evidence.';
  if v_count<>1 then raise exception 'Rejection audit event is incomplete'; end if;

  -- A dual-role synthetic account proves that the proposer cannot endorse their own proposal.
  perform set_config('request.jwt.claim.sub',v_dual_role::text,true);
  v_self_decision := public.research_governance_create(
    v_a,'GOV-RUNTIME-003','Synthetic self-endorsement guard test',
    'A synthetic proposal used to verify the proposer and approver separation rule.',
    'Automated edge-case test.', '[]'::jsonb,null,null
  );
  perform public.research_governance_submit(v_a,v_self_decision);
  begin
    perform public.research_governance_endorse(v_a,v_self_decision,'Must be rejected.');
    raise exception 'A proposer holding both test roles endorsed their own proposal';
  exception when insufficient_privilege then null;
  end;
  select count(*) into v_count from public.research_governance_decisions
  where id=v_self_decision and status='submitted' and endorsed_by is null;
  if v_count<>1 then raise exception 'Self-endorsement attempt changed the proposal'; end if;

  -- A second VDC can manage its own record; VDC A cannot act on or read it.
  perform set_config('request.jwt.claim.sub',v_other_secretary::text,true);
  v_b_decision := public.research_governance_create(
    v_b,'GOV-OTHER-001','Synthetic second-VDC decision',
    'A synthetic decision belonging only to the second test VDC.',
    'Tenant isolation test.', '[]'::jsonb,null,null
  );
  perform public.research_governance_submit(v_b,v_b_decision);

  perform set_config('request.jwt.claim.sub',v_chair::text,true);
  begin
    perform public.research_governance_endorse(v_b,v_b_decision,'Cross-VDC attempt');
    raise exception 'Chairperson from VDC A acted on a VDC B proposal';
  exception when insufficient_privilege then null;
  end;

  -- Auditor can read VDC A decisions/events, cannot see VDC B, and cannot write.
  perform set_config('request.jwt.claim.sub',v_auditor::text,true);
  select count(*) into v_count from public.research_governance_decisions
  where id in (v_a_decision,v_reject_decision,v_self_decision);
  if v_count<>3 then raise exception 'Auditor cannot read the complete VDC A decision register'; end if;
  select count(*) into v_count from public.research_governance_decisions where vdc_id=v_b;
  if v_count<>0 then raise exception 'Auditor can see another VDC decision'; end if;
  select count(*) into v_count from public.research_governance_events
  where decision_id in (v_a_decision,v_reject_decision,v_self_decision);
  if v_count<6 then raise exception 'Auditor cannot read the governance event history'; end if;

  begin
    update public.research_governance_decisions set title='Unauthorised auditor edit'
    where id=v_a_decision;
    raise exception 'Auditor directly modified a governance decision';
  exception when insufficient_privilege then null;
  end;
  begin
    insert into public.research_governance_events(vdc_id,decision_id,actor_user_id,event_type)
    values(v_a,v_a_decision,v_auditor,'updated');
    raise exception 'Auditor directly inserted a governance event';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.research_governance_create(
      v_a,'GOV-AUDIT-DENIED','Auditor creation denied',
      'Auditor must have read-only access to the governance register.',
      null,'[]'::jsonb,null,null
    );
    raise exception 'Auditor created a governance proposal';
  exception when insufficient_privilege then null;
  end;

  -- Unprivileged and wrong-VDC accounts cannot create proposals.
  perform set_config('request.jwt.claim.sub',v_unprivileged::text,true);
  begin
    perform public.research_governance_create(
      v_a,'GOV-UNAUTHORISED','Unauthorised proposal',
      'An account without governance permission must be denied.',
      null,'[]'::jsonb,null,null
    );
    raise exception 'Unprivileged account created a governance proposal';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub',v_secretary::text,true);
  begin
    perform public.research_governance_create(
      v_b,'GOV-CROSS-VDC','Cross-VDC proposal attempt',
      'A Secretary General must not create a decision in another VDC.',
      null,'[]'::jsonb,null,null
    );
    raise exception 'Secretary General created a proposal for another VDC';
  exception when insufficient_privilege then null;
  end;
end
$test$;

rollback;
