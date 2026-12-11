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

 
create table public.research_device_registrations (
  id uuid primary key,
  user_id uuid not null,
  status text not null,
  key_version integer not null
);
create table public.research_device_key_versions (
  device_registration_id uuid not null,
  user_id uuid not null,
  key_version integer not null,
  status text not null,
  primary key (device_registration_id, key_version)
);
alter table public.research_device_registrations enable row level security;
alter table public.research_device_key_versions enable row level security;
grant usage on schema public to service_role;
grant select, insert, update on public.research_device_registrations to service_role;
grant select, insert, update on public.research_device_key_versions to service_role;

notify pgrst, 'reload schema';
