-- Disposable PostgreSQL compatibility harness only.
-- Not a replacement for Supabase Auth, RLS or production permission integration.
do $$ begin create role anon nologin; exception when duplicate_object then null; end $$;
do $$ begin create role authenticated nologin; exception when duplicate_object then null; end $$;
do $$ begin create role service_role nologin bypassrls; exception when duplicate_object then null; end $$;
create schema if not exists auth;
create table if not exists auth.users (id uuid primary key);
create table if not exists auth.sessions (
  id uuid primary key,
  user_id uuid not null references auth.users(id) on delete cascade
);
create or replace function auth.uid()
returns uuid language sql stable
as $function$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$function$;
grant usage on schema auth to anon, authenticated;
grant execute on function auth.uid() to anon, authenticated;
create or replace function auth.role()
returns text language sql stable
as $function$
  select nullif(current_setting('request.jwt.claim.role', true), '')
$function$;
grant execute on function auth.role() to anon, authenticated, service_role;
create or replace function auth.jwt()
returns jsonb language sql stable
as $function$
  select coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb
    || jsonb_build_object(
      'session_id',
      coalesce(nullif(current_setting('app.test_session_id',true),'')::uuid, md5('research-test-session:' || coalesce(nullif(current_setting('request.jwt.claim.sub',true),''),'anonymous'))::uuid),
      'role',coalesce(nullif(current_setting('request.jwt.claim.role',true),''), nullif(current_setting('request.jwt.claims',true),'')::jsonb->>'role')
    )
$function$;
grant execute on function auth.jwt() to anon, authenticated, service_role;
create table if not exists public.vdcs (id uuid primary key);
create table if not exists public.members (
  id uuid primary key,
  full_name text,
  status text not null,
  user_id uuid references auth.users(id),
  vdc_id uuid references public.vdcs(id)
);
create table if not exists public.user_accounts (
  id uuid primary key references auth.users(id),
  member_id uuid references public.members(id),
  account_status text not null
);
create table if not exists public.permissions (
  permission_code text primary key,
  permission_name text not null,
  description text
);
create or replace function public.has_vdc_permission(p_permission_code text, p_vdc_id uuid)
returns boolean language sql stable security definer set search_path = ''
as $function$
  select p_vdc_id::text = coalesce(current_setting('app.test_allowed_vdc', true), '')
    and p_permission_code = any(string_to_array(
      coalesce(current_setting('app.test_allowed_permissions', true), ''), ','))
$function$;
