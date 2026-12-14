\set ON_ERROR_STOP on

create role anon;
create role authenticated;
create role service_role;

create schema auth;
create or replace function auth.uid()
returns uuid
language sql stable
as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;

create table public.user_accounts (
  id uuid primary key,
  member_id uuid not null,
  account_status text not null
);
create table public.members (
  id uuid primary key,
  user_id uuid,
  status text not null,
  vdc_id uuid not null
);
create table public.member_role_assignments (
  member_id uuid not null,
  vdc_id uuid not null,
  role_id uuid not null,
  is_active boolean not null,
  start_date date,
  end_date date
);
create table public.roles (id uuid primary key, is_active boolean not null);
create table public.role_permissions (role_id uuid not null, permission_id uuid not null);
create table public.permissions (id uuid primary key, permission_code text not null);

-- The fixture function allows CREATE OR REPLACE to model the hosted upgrade.
create function public.has_vdc_financial_permission(uuid,text)
returns boolean language sql stable security definer set search_path to ''
as $$ select false $$;

\i supabase/migrations/20261214100300_bind_financial_permissions_to_member_identity.sql

insert into public.roles values ('10000000-0000-0000-0000-000000000001',true);
insert into public.permissions values ('10000000-0000-0000-0000-000000000002','manage_finances');
insert into public.role_permissions values
('10000000-0000-0000-0000-000000000001','10000000-0000-0000-0000-000000000002');

-- Correctly linked active account: financial permission is granted.
insert into public.members values
('20000000-0000-0000-0000-000000000001',
 '30000000-0000-0000-0000-000000000001',
 'approved','40000000-0000-0000-0000-000000000001');
insert into public.user_accounts values
('30000000-0000-0000-0000-000000000001',
 '20000000-0000-0000-0000-000000000001','active');
insert into public.member_role_assignments values
('20000000-0000-0000-0000-000000000001',
 '40000000-0000-0000-0000-000000000001',
 '10000000-0000-0000-0000-000000000001',true,current_date,null);

-- Mismatched account/member identity must never confer financial permission.
insert into public.members values
('20000000-0000-0000-0000-000000000002',
 '50000000-0000-0000-0000-000000000002',
 'approved','40000000-0000-0000-0000-000000000001');
insert into public.user_accounts values
('50000000-0000-0000-0000-000000000001',
 '20000000-0000-0000-0000-000000000002','active');
insert into public.member_role_assignments values
('20000000-0000-0000-0000-000000000002',
 '40000000-0000-0000-0000-000000000001',
 '10000000-0000-0000-0000-000000000001',true,current_date,null);

do $$
begin
  perform set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000001',false);
  if not public.has_vdc_financial_permission(
    '40000000-0000-0000-0000-000000000001','manage_finances'
  ) then
    raise exception 'FAIL: correctly linked active member was denied';
  end if;

  perform set_config('request.jwt.claim.sub','50000000-0000-0000-0000-000000000001',false);
  if public.has_vdc_financial_permission(
    '40000000-0000-0000-0000-000000000001','manage_finances'
  ) then
    raise exception 'FAIL: mismatched account/member identity received finance permission';
  end if;

  if has_function_privilege('anon',
       'public.has_vdc_financial_permission(uuid,text)','EXECUTE') then
    raise exception 'FAIL: anon can execute finance permission helper';
  end if;
  if not has_function_privilege('authenticated',
       'public.has_vdc_financial_permission(uuid,text)','EXECUTE') then
    raise exception 'FAIL: authenticated execution grant was not preserved';
  end if;
  if not has_function_privilege('service_role',
       'public.has_vdc_financial_permission(uuid,text)','EXECUTE') then
    raise exception 'FAIL: service_role execution grant was not preserved';
  end if;
end $$;

select 'PASS: finance permission requires matching account/member identity and preserves intended grants' as result;
