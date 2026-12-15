-- Bind approval-limit attribution to the authenticated Chairperson.
-- The UI already records approved_by and recorded_by as the signed-in Chairperson.
-- This prevents a Chairperson from attributing the limit to a different Chairperson.

create or replace function public.protect_financial_approval_limits()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if tg_op = 'UPDATE' or tg_op = 'DELETE' then
    raise exception 'Approval limits cannot be edited or deleted. Record a new formal resolution.';
  end if;

  if new.recorded_by is distinct from auth.uid() then
    raise exception 'The recording officer must be the logged-in user.';
  end if;

  if new.approved_by is distinct from auth.uid() then
    raise exception 'The approving Chairperson must be the logged-in user recording this approval limit.';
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
$function$;
