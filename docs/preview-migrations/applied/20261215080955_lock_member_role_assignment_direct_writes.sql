-- Prevent membership managers from directly granting or changing application roles.
-- Built-in role assignments must be created only by the protected officer-appointment
-- approval RPC. Existing assignments and all records are preserved.
begin;

revoke insert, update on table public.member_role_assignments from authenticated;

drop policy if exists role_assignments_vdc_insert
  on public.member_role_assignments;
drop policy if exists role_assignments_vdc_update
  on public.member_role_assignments;

-- Keep authenticated read access subject to the existing VDC-scoped SELECT policy.
-- The SECURITY DEFINER appointment-decision RPC remains the controlled write path.
do $verify$
begin
  if has_table_privilege('authenticated', 'public.member_role_assignments', 'INSERT') then
    raise exception 'Security check failed: authenticated still has INSERT on member_role_assignments';
  end if;
  if has_table_privilege('authenticated', 'public.member_role_assignments', 'UPDATE') then
    raise exception 'Security check failed: authenticated still has UPDATE on member_role_assignments';
  end if;
  if not has_table_privilege('authenticated', 'public.member_role_assignments', 'SELECT') then
    raise exception 'Compatibility check failed: authenticated lost SELECT on member_role_assignments';
  end if;
  if not exists (
    select 1
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname = 'record_officer_appointment_decision'
      and p.prosecdef = true
      and pg_get_userbyid(p.proowner) = 'postgres'
  ) then
    raise exception 'Compatibility check failed: protected officer-appointment decision RPC is missing or not SECURITY DEFINER-owned by postgres';
  end if;
end;
$verify$;

commit;
