-- TEST FIXTURE ONLY. Table shapes and has_vdc_permission body mirror the
-- Finance Preview VDC authorization engine. All rows are synthetic and local.
-- Never load this fixture into a hosted project or treat it as production data.

begin;

create table public.vdcs (
  id uuid primary key,
  name text
);

create table public.permissions (
  id uuid primary key default gen_random_uuid(),
  permission_code text not null unique,
  permission_name text not null,
  description text
);

create table public.roles (
  id uuid primary key,
  role_code text not null unique,
  role_name text not null,
  is_active boolean not null default true
);

create table public.role_permissions (
  id uuid primary key default gen_random_uuid(),
  role_id uuid not null references public.roles(id) on delete cascade,
  permission_id uuid not null references public.permissions(id) on delete cascade,
  unique (role_id, permission_id)
);

create table public.members (
  id uuid primary key,
  full_name text not null,
  status text not null,
  user_id uuid references auth.users(id) on delete restrict,
  vdc_id uuid references public.vdcs(id) on delete restrict
);

create table public.user_accounts (
  id uuid primary key references auth.users(id) on delete cascade,
  member_id uuid references public.members(id) on delete restrict,
  account_status text not null
);

create table public.member_role_assignments (
  id uuid primary key,
  member_id uuid not null references public.members(id) on delete restrict,
  role_id uuid not null references public.roles(id) on delete restrict,
  start_date date not null,
  end_date date,
  is_active boolean not null default true,
  vdc_id uuid references public.vdcs(id) on delete restrict
);

-- Authorization source tables are private to the database function.
revoke all on public.vdcs, public.permissions, public.roles, public.role_permissions,
  public.members, public.user_accounts, public.member_role_assignments
  from public, anon, authenticated;
alter table public.vdcs enable row level security;
alter table public.permissions enable row level security;
alter table public.roles enable row level security;
alter table public.role_permissions enable row level security;
alter table public.members enable row level security;
alter table public.user_accounts enable row level security;
alter table public.member_role_assignments enable row level security;

-- Exact function body inspected from the active Torro Bah Finance Preview project.
-- Runtime tests use synthetic accounts, members, VDCs, roles and assignments.
create or replace function public.has_vdc_permission(requested_permission text, target_vdc_id uuid)
returns boolean
language sql
stable
security definer
set search_path to ''
as $function$
  select exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id = ua.member_id
    join public.member_role_assignments a on a.member_id = m.id
    join public.roles r on r.id = a.role_id
    join public.role_permissions rp on rp.role_id = r.id
    join public.permissions p on p.id = rp.permission_id
    where ua.id = (select auth.uid())
      and ua.account_status = 'active'
      and m.user_id = ua.id
      and m.status = 'approved'
      and m.vdc_id = target_vdc_id
      and a.vdc_id = target_vdc_id
      and a.is_active = true
      and a.start_date <= current_date
      and (a.end_date is null or a.end_date >= current_date)
      and r.is_active = true
      and p.permission_code = requested_permission
  );
$function$;

revoke all on function public.has_vdc_permission(text,uuid) from public, anon, authenticated;
grant execute on function public.has_vdc_permission(text,uuid) to authenticated;

commit;
