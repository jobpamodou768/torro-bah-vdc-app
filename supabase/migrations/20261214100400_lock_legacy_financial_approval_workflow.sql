-- Close the legacy payment-request approval bypass.
-- All client decisions must go through record_financial_approval(); the trigger
-- independently enforces request state and verifier/approver separation.
revoke insert on table public.financial_approvals from public, anon, authenticated;
drop policy if exists financial_approvals_insert on public.financial_approvals;

create or replace function public.record_financial_approval(
  p_payment_request_id uuid,
  p_approval_stage text,
  p_decision text,
  p_comments text default null,
  p_delegation_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_request public.financial_payment_requests%rowtype;
  v_approval_id uuid;
  v_delegated boolean;
  v_required_permission text;
begin
  if auth.uid() is null then
    raise exception 'Authentication required.';
  end if;

  select *
    into v_request
  from public.financial_payment_requests
  where id = p_payment_request_id
  for update;

  if not found then
    raise exception 'Payment request not found.';
  end if;

  if v_request.requested_by = auth.uid() then
    raise exception 'You cannot approve your own request.';
  end if;

  if p_decision = 'rejected'
     and nullif(btrim(p_comments), '') is null then
    raise exception 'A written reason is required for rejection.';
  end if;

  v_delegated := p_delegation_id is not null;

  if p_approval_stage = 'verification' then
    if v_request.status <> 'pending_verification'
       or p_decision not in ('verified', 'rejected')
       or v_delegated
       or not public.has_vdc_financial_permission(
         v_request.vdc_id, 'verify_payments'
       ) then
      raise exception 'Verification not authorised or request is not awaiting verification.';
    end if;

  elsif p_approval_stage = 'final_approval' then
    if v_request.status <> 'pending_approval'
       or p_decision not in ('approved', 'rejected') then
      raise exception 'Request is not awaiting final approval.';
    end if;

    if v_request.verified_by is null then
      raise exception 'A separate verification record is required first.';
    end if;
    if v_request.verified_by = auth.uid() then
      raise exception 'The verifier cannot make the final decision on the same request.';
    end if;

    if p_decision = 'approved' then
      v_required_permission := 'approve_payments';
    else
      v_required_permission := 'reject_payments';
    end if;

    if v_delegated then
      if not public.can_use_financial_delegation_for_action(
        v_request.vdc_id, v_request.id, p_delegation_id,
        auth.uid(), v_required_permission
      ) then
        raise exception 'Valid delegation required for this decision.';
      end if;
    else
      if not public.has_vdc_financial_permission(
        v_request.vdc_id, v_required_permission
      ) then
        raise exception 'Required final decision permission is missing.';
      end if;

      if p_decision = 'approved' and not exists (
        select 1
        from public.financial_approval_limits l
        where l.vdc_id = v_request.vdc_id
          and l.approved_by = auth.uid()
          and l.currency = v_request.currency
          and l.maximum_amount >= v_request.amount
          and l.effective_from <= current_date
          and (l.effective_until is null or l.effective_until >= current_date)
      ) then
        raise exception 'No valid approval limit covers this payment.';
      end if;
    end if;
  else
    raise exception 'Invalid approval stage.';
  end if;

  insert into public.financial_approvals (
    vdc_id, payment_request_id, approval_stage, decision, officer_id,
    acted_under_delegation, delegation_id, comments, decision_date
  ) values (
    v_request.vdc_id, v_request.id, p_approval_stage, p_decision, auth.uid(),
    v_delegated, p_delegation_id, p_comments, now()
  )
  returning id into v_approval_id;

  if p_approval_stage = 'verification' then
    if p_decision = 'verified' then
      update public.financial_payment_requests
      set status = 'pending_approval',
          verified_by = auth.uid(),
          verified_at = now(),
          verification_notes = p_comments,
          updated_at = now()
      where id = v_request.id;
    else
      update public.financial_payment_requests
      set status = 'rejected',
          rejected_by = auth.uid(),
          rejected_at = now(),
          rejection_reason = p_comments,
          updated_at = now()
      where id = v_request.id;
    end if;
  else
    if p_decision = 'approved' then
      update public.financial_payment_requests
      set status = 'approved',
          approved_by = auth.uid(),
          approved_at = now(),
          approval_notes = p_comments,
          updated_at = now()
      where id = v_request.id;
    else
      update public.financial_payment_requests
      set status = 'rejected',
          rejected_by = auth.uid(),
          rejected_at = now(),
          rejection_reason = p_comments,
          updated_at = now()
      where id = v_request.id;
    end if;
  end if;

  return v_approval_id;
end;
$function$;

create or replace function public.validate_financial_approval()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_required_permission text;
  v_request_status text;
  v_verified_by uuid;
begin
  if new.officer_id is distinct from auth.uid() then
    raise exception 'Approval officer must be the logged-in user.';
  end if;

  if new.acted_under_delegation is distinct from (new.delegation_id is not null) then
    raise exception 'Delegation details are inconsistent.';
  end if;

  if new.decision = 'rejected'
     and nullif(btrim(new.comments), '') is null then
    raise exception 'A written rejection reason is required.';
  end if;

  select pr.status, pr.verified_by
    into v_request_status, v_verified_by
  from public.financial_payment_requests pr
  where pr.id = new.payment_request_id
    and pr.vdc_id = new.vdc_id
  for update;

  if not found then
    raise exception 'Payment request not found in the specified VDC.';
  end if;

  if new.approval_stage = 'verification' then
    if v_request_status <> 'pending_verification' then
      raise exception 'Only requests awaiting verification may be verified.';
    end if;
    if new.acted_under_delegation
       or not public.has_vdc_financial_permission(new.vdc_id, 'verify_payments')
       or new.decision not in ('verified', 'rejected') then
      raise exception 'Unauthorised verification action.';
    end if;

  elsif new.approval_stage = 'final_approval' then
    if v_request_status <> 'pending_approval' then
      raise exception 'Only verified requests awaiting final approval may receive a final decision.';
    end if;
    if v_verified_by is null then
      raise exception 'A separate verification record is required first.';
    end if;
    if v_verified_by = new.officer_id then
      raise exception 'The verifier cannot make the final decision on the same request.';
    end if;
    if not exists (
      select 1
      from public.financial_approvals a
      where a.payment_request_id = new.payment_request_id
        and a.vdc_id = new.vdc_id
        and a.approval_stage = 'verification'
        and a.decision = 'verified'
        and a.officer_id = v_verified_by
    ) then
      raise exception 'A matching verification approval record is required.';
    end if;

    if new.decision not in ('approved', 'rejected') then
      raise exception 'Invalid final approval decision.';
    end if;

    if new.decision = 'approved' then
      v_required_permission := 'approve_payments';
    else
      v_required_permission := 'reject_payments';
    end if;

    if new.acted_under_delegation then
      if not public.can_use_financial_delegation_for_action(
        new.vdc_id, new.payment_request_id, new.delegation_id,
        new.officer_id, v_required_permission
      ) then
        raise exception 'No valid delegation for this decision.';
      end if;
    else
      if not public.has_vdc_financial_permission(new.vdc_id, v_required_permission) then
        raise exception 'Required final decision permission is missing.';
      end if;

      if new.decision = 'approved' and not exists (
        select 1
        from public.financial_payment_requests pr
        join public.financial_approval_limits l on l.vdc_id = pr.vdc_id
        where pr.id = new.payment_request_id
          and pr.vdc_id = new.vdc_id
          and l.approved_by = new.officer_id
          and l.currency = pr.currency
          and l.maximum_amount >= pr.amount
          and l.effective_from <= current_date
          and (l.effective_until is null or l.effective_until >= current_date)
      ) then
        raise exception 'No valid approval limit in the request currency covers this payment.';
      end if;
    end if;
  else
    raise exception 'Invalid approval stage.';
  end if;

  if exists (
    select 1
    from public.financial_payment_requests pr
    where pr.id = new.payment_request_id
      and pr.vdc_id = new.vdc_id
      and pr.requested_by = new.officer_id
  ) then
    raise exception 'An officer cannot approve their own request.';
  end if;

  return new;
end;
$function$;

-- Keep the RPC callable by authenticated clients; table INSERT is deliberately
-- unavailable to them and is performed only inside the protected definer RPC.
revoke all on function public.record_financial_approval(uuid, text, text, text, uuid)
  from public, anon;
grant execute on function public.record_financial_approval(uuid, text, text, text, uuid)
  to authenticated, service_role;
