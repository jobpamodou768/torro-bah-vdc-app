-- Align the legacy global permission helper with active VDC membership.
-- This helper is used for UI visibility; sensitive actions must continue to use
-- VDC-scoped authorization in their server-side RPCs.

create or replace function public.has_permission(requested_permission text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.user_accounts ua
    join public.members m
      on m.id = ua.member_id
     and m.user_id = ua.id
    join public.member_role_assignments mra
      on mra.member_id = m.id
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
      and mra.is_active = true
      and mra.start_date <= current_date
      and (mra.end_date is null or mra.end_date >= current_date)
      and r.is_active = true
      and p.permission_code = requested_permission
  );
$function$;
