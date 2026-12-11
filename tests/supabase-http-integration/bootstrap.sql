-- Minimal local-only PostgREST fixture for the gateway HTTP integration test.
-- This is intentionally not a production schema or a substitute for full VDC RLS tests.
create or replace function public.has_vdc_permission(
  p_permission_code text,
  p_vdc_id uuid
) returns boolean
language sql
stable
as $function$
  select false;
$function$;

revoke all on function public.has_vdc_permission(text, uuid) from public, anon;
grant usage on schema public to authenticated;
grant execute on function public.has_vdc_permission(text, uuid) to authenticated;

notify pgrst, 'reload schema';
