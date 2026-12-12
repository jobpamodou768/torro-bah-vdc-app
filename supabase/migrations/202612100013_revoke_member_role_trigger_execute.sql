-- This function is invoked only by the member_role_assignments trigger.
-- It should not be callable directly through PostgREST or by API roles.
begin;

revoke all on function public.validate_member_role_assignment()
  from public, anon, authenticated;

commit;
