-- End-to-end synthetic test for verified VDC administrative authority.
-- Exercises proposal, separation of duties, recording, tenant scope and revocation.
begin;
set local role authenticated;
do $test$
declare
  v_vdc uuid := '20000000-0000-4000-8000-000000000002';
  v_other_vdc uuid := '21000000-0000-4000-8000-000000000021';
  v_sg uuid := '10000000-0000-4000-8000-000000000001';
  v_chair uuid := '12000000-0000-4000-8000-000000000012';
  v_auditor uuid := '14000000-0000-4000-8000-000000000014';
  v_delegate uuid := '1a000000-0000-4000-8000-000000000010';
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

  -- Chairperson, independent from proposer and delegate, approves.
  perform set_config('request.jwt.claim.sub',v_chair::text,true);
  perform public.research_governance_authority_decide(v_vdc,v_authority,true,null);

  -- A valid delegate can record only within the authority's VDC and date window.
  perform set_config('request.jwt.claim.sub',v_delegate::text,true);
  v_decision := public.research_governance_record_admin_decision_v2(
    v_vdc,v_authority,'CI-ADMIN-001','Synthetic authorised record',
    'A synthetic administrative decision used only by automated tests.',
    'No real VDC decision is represented by this record.',
    '["CI-AUTHORITY-TEST"]'::jsonb,current_date,current_date + 1
  );
  select count(*) into v_count from public.research_governance_decisions
  where id=v_decision and vdc_id=v_vdc and decision_class='administrative'
    and recorded_by=v_delegate and status='recorded';
  if v_count<>1 then raise exception 'Verified delegated administrative record was not created'; end if;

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

  select count(*) into v_count from public.research_governance_authority_events
  where authority_id=v_authority and vdc_id=v_vdc
    and event_type in ('proposed','approved','revoked');
  if v_count<>3 then raise exception 'Authority audit trail is incomplete'; end if;
end
$test$;
reset role;
rollback;
