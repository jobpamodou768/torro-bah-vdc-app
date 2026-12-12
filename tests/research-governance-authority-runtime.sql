-- End-to-end synthetic test for verified VDC administrative authority.
-- Exercises proposal, separation of duties, recording, tenant scope and revocation.
begin;
-- Give synthetic actors only the permissions required for this test.
insert into public.permissions(permission_code,permission_name,description)
values
 ('manage_delegations','Manage delegations','Synthetic test permission'),
 ('manage_research_governance','Manage Research Governance Register','Synthetic test permission')
on conflict(permission_code) do nothing;

insert into public.roles(id,role_code,is_active) values
 ('b0000000-0000-4000-8000-000000000006','runtime_delegate',true)
on conflict(id) do nothing;

insert into public.role_permissions(role_id,permission_id)
select r.id,p.id
from (values
 ('b0000000-0000-4000-8000-000000000001'::uuid,'manage_delegations'),
 ('b0000000-0000-4000-8000-000000000003'::uuid,'manage_delegations')
) x(role_id,permission_code)
join public.roles r on r.id=x.role_id
join public.permissions p on p.permission_code=x.permission_code
on conflict do nothing;

insert into auth.users(id) values
 ('1a000000-0000-4000-8000-000000000011')
on conflict do nothing;
insert into public.members(id,user_id,status,vdc_id) values
 ('c0000000-0000-4000-8000-000000000011','1a000000-0000-4000-8000-000000000011','approved','20000000-0000-4000-8000-000000000002')
on conflict(id) do nothing;
insert into public.user_accounts(id,member_id,account_status) values
 ('1a000000-0000-4000-8000-000000000011','c0000000-0000-4000-8000-000000000011','active')
on conflict(id) do update set account_status='active';
insert into public.member_role_assignments(id,member_id,role_id,vdc_id,is_active,start_date,end_date) values
 ('d0000000-0000-4000-8000-000000000017','c0000000-0000-4000-8000-000000000011','b0000000-0000-4000-8000-000000000006','20000000-0000-4000-8000-000000000002',true,current_date,null)
on conflict(id) do nothing;

set local role authenticated;
do $test$
declare
  v_vdc uuid := '20000000-0000-4000-8000-000000000002';
  v_other_vdc uuid := '21000000-0000-4000-8000-000000000021';
  v_sg uuid := '10000000-0000-4000-8000-000000000001';
  v_chair uuid := '12000000-0000-4000-8000-000000000012';
  v_auditor uuid := '14000000-0000-4000-8000-000000000014';
  v_delegate uuid := '1a000000-0000-4000-8000-000000000011';
  v_authority uuid;
  v_decision uuid;
  v_denied boolean;
  v_count integer;
begin
  -- Secretary General proposes a narrowly-scoped authority for a distinct delegate.
  perform set_config('request.jwt.claim.sub',v_sg::text,true);
  v_authority := public.research_governance_authority_propose(
    v_vdc,v_delegate,'CI-AUTH-001',
    'Synthetic authority basis for automated acceptance testing only.',
    'Only record synthetic Research Governance administrative test entries.',
    current_date,current_date + 5
  );

  -- The proposer and delegate cannot approve their own authority.
  v_denied := false;
  begin
    perform public.research_governance_authority_decide(v_vdc,v_authority,true,null);
  exception when insufficient_privilege then v_denied := true;
  end;
  if not v_denied then raise exception 'Proposer approved own delegation'; end if;

  perform set_config('request.jwt.claim.sub',v_delegate::text,true);
  v_denied := false;
  begin
    perform public.research_governance_authority_decide(v_vdc,v_authority,true,null);
  exception when insufficient_privilege then v_denied := true;
  end;
  if not v_denied then raise exception 'Delegate approved own authority'; end if;

  -- Auditor has read-only research history and cannot propose authority.
  perform set_config('request.jwt.claim.sub',v_auditor::text,true);
  v_denied := false;
  begin
    perform public.research_governance_authority_propose(
      v_vdc,v_delegate,'CI-AUTH-AUDIT',
      'Auditor must not create delegated authority in this test.',
      'No authority to propose delegation.',
      current_date,current_date + 5
    );
  exception when insufficient_privilege then v_denied := true;
  end;
  if not v_denied then raise exception 'Auditor proposed delegated authority'; end if;

  -- NULL is not a rejection decision and must not create a rejected record without a reason.
  perform set_config('request.jwt.claim.sub',v_chair::text,true);
  v_denied := false;
  begin
    perform public.research_governance_authority_decide(v_vdc,v_authority,null,null);
  exception when sqlstate '22023' then v_denied := true;
  end;
  if not v_denied then raise exception 'NULL authority decision was accepted'; end if;

  -- A failed NULL decision must leave the proposal pending and create no event.
  select count(*) into v_count from public.research_governance_authorities
  where id=v_authority and status='pending_approval' and rejection_reason is null;
  if v_count<>1 then raise exception 'NULL decision changed authority state'; end if;
  select count(*) into v_count from public.research_governance_authority_events
  where authority_id=v_authority and event_type in ('approved','rejected');
  if v_count<>0 then raise exception 'NULL decision created an approval/rejection event'; end if;

  -- Chairperson, independent from proposer and delegate, approves.
  perform set_config('request.jwt.claim.sub',v_chair::text,true);
  perform public.research_governance_authority_decide(v_vdc,v_authority,true,null);

  -- The delegate has no broad governance permission; the approved authority alone
  -- grants this one administrative capability within the VDC and date window.
  perform set_config('request.jwt.claim.sub',v_delegate::text,true);
  -- The disposable permission-engine fixture uses a session-level synthetic
  -- permission list; clear the prior Chairperson permissions when switching actors.
  perform set_config('app.test_allowed_permissions','',true);
  if public.has_vdc_permission('manage_research_governance',v_vdc) then
    raise exception 'Delegate unexpectedly has broad governance permission';
  end if;
  v_decision := public.research_governance_record_admin_decision_v2(
    v_vdc,v_authority,'CI-ADMIN-001','Synthetic authorised record',
    'A synthetic administrative decision used only by automated tests.',
    'No real VDC decision is represented by this record.',
    '["CI-AUTHORITY-TEST"]'::jsonb,current_date,current_date + 1
  );
  -- The delegate is intentionally not granted governance-history read access;
  -- RLS must hide the row from this actor. A returned non-null ID confirms the
  -- SECURITY DEFINER write path completed; Auditor visibility is tested separately.
  if v_decision is null then
    raise exception 'Verified delegated administrative record returned no identifier';
  end if;

  -- Cross-VDC attempt is rejected even when the authority ID is known.
  v_denied := false;
  begin
    perform public.research_governance_record_admin_decision_v2(
      v_other_vdc,v_authority,'CI-CROSS-001','Cross-VDC attempt',
      'This must fail because the authority belongs to another VDC.',
      null,'[]'::jsonb,null,null
    );
  exception when insufficient_privilege then v_denied := true;
  end;
  if not v_denied then raise exception 'Cross-VDC administrative record was accepted'; end if;

  -- Chairperson revokes the authority; subsequent recording must fail.
  perform set_config('request.jwt.claim.sub',v_chair::text,true);
  perform public.research_governance_authority_revoke(
    v_vdc,v_authority,'Synthetic revocation for automated test.'
  );
  perform set_config('request.jwt.claim.sub',v_delegate::text,true);
  v_denied := false;
  begin
    perform public.research_governance_record_admin_decision_v2(
      v_vdc,v_authority,'CI-AFTER-REVOKE','Attempt after revocation',
      'This attempt must be rejected because authority was revoked.',
      null,'[]'::jsonb,null,null
    );
  exception when insufficient_privilege then v_denied := true;
  end;
  if not v_denied then raise exception 'Revoked authority was still usable'; end if;

  -- Auditor, not the delegate, verifies the immutable authority history.
  perform set_config('request.jwt.claim.sub',v_auditor::text,true);
  select count(*) into v_count from public.research_governance_authority_events
  where authority_id=v_authority and vdc_id=v_vdc
    and event_type in ('proposed','approved','revoked');
  if v_count<>3 then raise exception 'Authority audit trail is incomplete'; end if;
end
$test$;
reset role;
rollback;
