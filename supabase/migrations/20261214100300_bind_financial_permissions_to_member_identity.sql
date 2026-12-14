-- Bind financial permissions to the same authenticated identity stored on the member.
-- This is defense in depth: user_accounts.id must equal members.user_id.
create or replace function public.has_vdc_financial_permission(
  target_vdc_id uuid,
  requested_permission text
)
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select exists (
    select 1
    from public.user_accounts ua
    join public.members m
      on m.id = ua.member_id
     and m.user_id = ua.id
    join public.member_role_assignments mra
      on mra.member_id = ua.member_id
     and mra.vdc_id = m.vdc_id
    join public.roles r
      on r.id = mra.role_id
    join public.role_permissions rp
      on rp.role_id = r.id
    join public.permissions p
      on p.id = rp.permission_id
    where ua.id = (select auth.uid())
      and ua.account_status = 'active'
      and m.status = 'approved'
      and m.vdc_id = target_vdc_id
      and mra.vdc_id = target_vdc_id
      and mra.is_active = true
      and (mra.start_date is null or mra.start_date <= current_date)
      and (mra.end_date is null or mra.end_date >= current_date)
      and r.is_active = true
      and p.permission_code = requested_permission
  );
$function$;

-- Keep the existing API boundary: authenticated clients and service_role only.
revoke all on function public.has_vdc_financial_permission(uuid, text)
  from public, anon, authenticated;
grant execute on function public.has_vdc_financial_permission(uuid, text)
  to authenticated, service_role;
