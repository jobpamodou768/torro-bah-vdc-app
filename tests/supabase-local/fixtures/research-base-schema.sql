-- TEST FIXTURE ONLY. This is not the production VDC permission engine.
-- It provides explicit per-user, per-VDC permissions for exercising real
-- Supabase Auth JWT claims, PostgREST role switching and Research RLS policies.
-- Never load this fixture into a hosted project.

begin;

create table public.vdcs (
  id uuid primary key,
  name text not null
);

create table public.permissions (
  permission_code text primary key,
  permission_name text not null,
  description text
);

create table public.research_test_user_permissions (
  user_id uuid not null references auth.users(id) on delete cascade,
  vdc_id uuid not null references public.vdcs(id) on delete cascade,
  permission_code text not null references public.permissions(permission_code) on delete cascade,
  is_active boolean not null default true,
  valid_until timestamptz,
  primary key (user_id, vdc_id, permission_code)
);

revoke all on public.research_test_user_permissions from public, anon, authenticated;
alter table public.research_test_user_permissions enable row level security;

create or replace function public.has_vdc_permission(p_permission_code text, p_vdc_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.research_test_user_permissions p
    where p.user_id = (select auth.uid())
      and p.vdc_id = p_vdc_id
      and p.permission_code = p_permission_code
      and p.is_active
      and (p.valid_until is null or p.valid_until > now())
  );
$function$;


commit;
