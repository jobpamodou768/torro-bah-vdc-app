-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130125755
-- Ledger name: remove_gmd_only_financial_trigger_checks
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

begin;

create or replace function public.protect_financial_approval_limits()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'UPDATE' or tg_op = 'DELETE' then
    raise exception 'Approval limits cannot be edited or deleted. Record a new formal resolution.';
  end if;
  if new.recorded_by is distinct from auth.uid() then
    raise exception 'The recording officer must be the logged-in user.';
  end if;
  if not exists (
       select 1 from public.vdc_enabled_currencies ec
       where ec.vdc_id = new.vdc_id
         and ec.currency_code = new.currency
         and ec.is_enabled = true
     )
     or new.maximum_amount <= 0
     or new.resolution_date > new.effective_from
     or btrim(coalesce(new.resolution_reference, '')) = ''
     or btrim(coalesce(new.decision_summary, '')) = '' then
    raise exception 'Invalid financial approval limit, currency or resolution details.';
  end if;
  if not exists (
    select 1
    from public.members m
    join public.user_accounts ua on ua.member_id = m.id
    join public.member_role_assignments mra on mra.member_id = m.id and mra.vdc_id = m.vdc_id
    join public.roles r on r.id = mra.role_id
    join public.role_permissions rp on rp.role_id = r.id
    join public.permissions p on p.id = rp.permission_id
    where m.user_id = new.approved_by
      and m.vdc_id = new.vdc_id
      and m.status = 'approved'
      and ua.account_status = 'active'
      and mra.is_active = true
      and mra.start_date <= new.effective_from
      and (mra.end_date is null or mra.end_date >= new.effective_from)
      and r.role_code = 'chairperson'
      and p.permission_code = 'approve_payments'
  ) then
    raise exception 'The approving officer must be an active, authorised Chairperson of this VDC.';
  end if;
  return new;
end;
$$;

create or replace function public.validate_delegation_authority()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.delegated_permission = 'approve_payments' then
    if new.maximum_amount is null or new.maximum_amount <= 0
       or not exists (
         select 1 from public.financial_approval_limits l
         where l.vdc_id = new.vdc_id
           and l.resolution_reference = new.authority_reference
           and l.approved_by = new.delegating_officer
           and l.currency = new.currency
           and l.maximum_amount >= new.maximum_amount
           and l.resolution_date <= new.start_date
           and l.effective_from <= new.start_date
           and (l.effective_until is null or l.effective_until >= new.end_date)
       ) then
      raise exception 'Approval delegation requires valid Chairperson-approved monetary authority in the same currency.';
    end if;
  elsif new.delegated_permission = 'reject_payments' then
    if new.maximum_amount is not null
       or nullif(btrim(coalesce(new.authority_reference, '')), '') is null then
      raise exception 'Rejection delegation requires no monetary limit and a written authority reference.';
    end if;
  else
    raise exception 'Unsupported delegation permission.';
  end if;
  return new;
end;
$$;

create or replace function public.validate_financial_delegation()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if tg_op = 'INSERT' then
    if new.recorded_by is distinct from auth.uid()
       or new.status is distinct from 'active'
       or new.delegated_permission not in ('approve_payments','reject_payments')
       or not exists (
         select 1 from public.vdc_enabled_currencies ec
         where ec.vdc_id = new.vdc_id
           and ec.currency_code = new.currency
           and ec.is_enabled = true
       )
       or new.start_date is null
       or new.end_date is null
       or new.end_date < new.start_date
       or new.delegating_officer = new.delegated_officer
       or nullif(btrim(coalesce(new.delegation_reason,'')), '') is null
       or nullif(btrim(coalesce(new.authority_reference,'')), '') is null
       or (new.delegated_permission = 'approve_payments' and (new.maximum_amount is null or new.maximum_amount <= 0))
       or (new.delegated_permission = 'reject_payments' and new.maximum_amount is not null) then
      raise exception 'Invalid delegation details or currency.';
    end if;
    if not public.has_vdc_financial_permission(new.vdc_id, 'approve_payments') then
      raise exception 'Chairperson approval permission required.';
    end if;
    if not exists (
      select 1
      from public.members m
      join public.user_accounts ua on ua.member_id = m.id
      join public.member_role_assignments a on a.member_id = m.id and a.vdc_id = m.vdc_id
      join public.roles r on r.id = a.role_id
      join public.role_permissions rp on rp.role_id = r.id
      join public.permissions p on p.id = rp.permission_id
      where m.user_id = new.delegating_officer
        and m.vdc_id = new.vdc_id
        and m.status = 'approved'
        and ua.account_status = 'active'
        and a.is_active = true
        and a.start_date <= current_date
        and (a.end_date is null or a.end_date >= current_date)
        and r.role_code = 'chairperson'
        and p.permission_code = new.delegated_permission
    ) then
      raise exception 'Chairperson is not authorised for this permission.';
    end if;
    if not exists (
      select 1
      from public.members m
      join public.user_accounts ua on ua.member_id = m.id
      join public.member_role_assignments a on a.member_id = m.id and a.vdc_id = m.vdc_id
      join public.roles r on r.id = a.role_id
      where m.user_id = new.delegated_officer
        and m.vdc_id = new.vdc_id
        and m.status = 'approved'
        and ua.account_status = 'active'
        and a.is_active = true
        and a.start_date <= new.start_date
        and (a.end_date is null or a.end_date >= new.end_date)
        and r.role_code = 'vice_chairperson'
    ) then
      raise exception 'Delegate must be an active Vice Chairperson.';
    end if;
    if exists (
      select 1 from public.financial_delegations d
      where d.vdc_id = new.vdc_id
        and d.delegated_officer = new.delegated_officer
        and d.delegated_permission = new.delegated_permission
        and d.status = 'active'
        and d.start_date <= new.end_date
        and d.end_date >= new.start_date
    ) then
      raise exception 'Overlapping active delegation for this permission.';
    end if;
    return new;
  elsif tg_op = 'UPDATE' then
    if old.status <> 'active'
       or new.status <> 'revoked'
       or new.revoked_by is distinct from auth.uid()
       or nullif(btrim(coalesce(new.revocation_reason,'')), '') is null
       or new.vdc_id is distinct from old.vdc_id
       or new.delegating_officer is distinct from old.delegating_officer
       or new.delegated_officer is distinct from old.delegated_officer
       or new.delegation_reason is distinct from old.delegation_reason
       or new.authority_reference is distinct from old.authority_reference
       or new.start_date is distinct from old.start_date
       or new.end_date is distinct from old.end_date
       or new.recorded_by is distinct from old.recorded_by
       or new.delegated_permission is distinct from old.delegated_permission
       or new.maximum_amount is distinct from old.maximum_amount
       or new.currency is distinct from old.currency then
      raise exception 'Only a controlled delegation revocation is permitted.';
    end if;
    new.revoked_at := coalesce(new.revoked_at, now());
    return new;
  end if;
  raise exception 'Unsupported delegation operation.';
end;
$$;

create or replace function public.validate_financial_approval()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_required_permission text;
begin
  if new.officer_id is distinct from auth.uid() then
    raise exception 'Approval officer must be the logged-in user.';
  end if;
  if new.acted_under_delegation is distinct from (new.delegation_id is not null) then
    raise exception 'Delegation details are inconsistent.';
  end if;
  if new.decision = 'rejected' and nullif(btrim(new.comments), '') is null then
    raise exception 'A written rejection reason is required.';
  end if;

  if new.approval_stage = 'verification' then
    if new.acted_under_delegation
       or not public.has_vdc_financial_permission(new.vdc_id, 'verify_payments')
       or new.decision not in ('verified', 'rejected') then
      raise exception 'Unauthorised verification action.';
    end if;
  elsif new.approval_stage = 'final_approval' then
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
    select 1 from public.financial_payment_requests pr
    where pr.id = new.payment_request_id
      and pr.vdc_id = new.vdc_id
      and pr.requested_by = new.officer_id
  ) then
    raise exception 'An officer cannot approve their own request.';
  end if;
  return new;
end;
$$;

commit;

