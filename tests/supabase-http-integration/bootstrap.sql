-- Minimal local-only PostgREST fixture for the gateway HTTP integration test.
-- This is intentionally not a production schema or a substitute for full VDC RLS tests.

 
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

-- Minimal copy of the real VDC permission-engine contract for Auth/PostgREST
-- integration. Synthetic rows are inserted by the Deno test through service_role.
create table public.vdcs (id uuid primary key);
create table public.permissions (id uuid primary key, permission_code text not null unique);
create table public.user_accounts (id uuid primary key, member_id uuid, account_status text not null);
create table public.members (id uuid primary key, user_id uuid not null, status text not null, vdc_id uuid not null);
create table public.roles (id uuid primary key, role_code text not null, is_active boolean not null default true);
create table public.member_role_assignments (
  id uuid primary key, member_id uuid not null, role_id uuid not null, vdc_id uuid not null,
  is_active boolean not null default true, start_date date not null default current_date, end_date date
);
create table public.role_permissions (
  role_id uuid not null, permission_id uuid not null, primary key(role_id,permission_id)
);
alter table public.vdcs enable row level security;
alter table public.permissions enable row level security;
alter table public.user_accounts enable row level security;
alter table public.members enable row level security;
alter table public.roles enable row level security;
alter table public.member_role_assignments enable row level security;
alter table public.role_permissions enable row level security;
grant select, insert, update, delete on public.vdcs, public.permissions, public.user_accounts,
  public.members, public.roles, public.member_role_assignments, public.role_permissions to service_role;

create or replace function public.has_vdc_permission(p_permission_code text,p_vdc_id uuid)
returns boolean
language sql stable security definer
set search_path to ''
as $function$
  select exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id=ua.member_id
    join public.member_role_assignments a on a.member_id=m.id
    join public.roles r on r.id=a.role_id
    join public.role_permissions rp on rp.role_id=r.id
    join public.permissions p on p.id=rp.permission_id
    where ua.id=(select auth.uid())
      and ua.account_status='active'
      and m.user_id=ua.id
      and m.status='approved'
      and m.vdc_id=p_vdc_id
      and a.vdc_id=p_vdc_id
      and a.is_active=true
      and a.start_date<=current_date
      and (a.end_date is null or a.end_date>=current_date)
      and r.is_active=true
      and p.permission_code=p_permission_code
  );
$function$;
grant usage on schema public to authenticated;
revoke all on function public.has_vdc_permission(text,uuid) from public,anon;
grant execute on function public.has_vdc_permission(text,uuid) to authenticated;

notify pgrst, 'reload schema';
