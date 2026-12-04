-- Real VDC permission-engine integration check.
-- Runs only in the disposable GitHub Actions PostgreSQL database, after the
-- compatibility-harness lifecycle tests. No Supabase project is contacted.
-- The function body below is copied from the read-only inspected Torro Bah
-- Finance Preview implementation (4 Dec 2026); supporting rows are synthetic.

alter table public.permissions
  add column if not exists id uuid default gen_random_uuid();

create unique index if not exists research_test_permissions_id_uidx
  on public.permissions(id);

create table if not exists public.user_accounts (
  id uuid primary key references auth.users(id),
  member_id uuid,
  account_status text not null
);

create table if not exists public.members (
  id uuid primary key,
  user_id uuid references auth.users(id),
  status text,
  vdc_id uuid references public.vdcs(id)
);

create table if not exists public.roles (
  id uuid primary key,
  role_code text not null,
  is_active boolean not null default true
);

create table if not exists public.member_role_assignments (
  id uuid primary key,
  member_id uuid not null references public.members(id),
  role_id uuid not null references public.roles(id),
  vdc_id uuid not null references public.vdcs(id),
  is_active boolean not null default true,
  start_date date not null default current_date,
  end_date date
);

create table if not exists public.role_permissions (
  role_id uuid not null references public.roles(id),
  permission_id uuid not null references public.permissions(id),
  primary key(role_id,permission_id)
);

insert into public.vdcs(id)
values
 ('20000000-0000-4000-8000-000000000002'),
 ('21000000-0000-4000-8000-000000000021')
on conflict do nothing;

insert into auth.users(id) values
 ('10000000-0000-4000-8000-000000000001'),
 ('11000000-0000-4000-8000-000000000011'),
 ('12000000-0000-4000-8000-000000000012'),
 ('14000000-0000-4000-8000-000000000014'),
 ('15000000-0000-4000-8000-000000000015'),
 ('16000000-0000-4000-8000-000000000016'),
 ('17000000-0000-4000-8000-000000000017'),
 ('18000000-0000-4000-8000-000000000018'),
 ('19000000-0000-4000-8000-000000000019')
on conflict do nothing;

insert into public.permissions(id,permission_code,permission_name)
values
 ('a0000000-0000-4000-8000-000000000001','manage_external_statistics','Manage external statistics'),
 ('a0000000-0000-4000-8000-000000000002','review_external_statistics','Review external statistics'),
 ('a0000000-0000-4000-8000-000000000003','approve_external_statistics','Approve external statistics'),
 ('a0000000-0000-4000-8000-000000000004','audit_research_history','Audit research history')
on conflict(permission_code) do update set id=excluded.id;

insert into public.roles(id,role_code,is_active) values
 ('b0000000-0000-4000-8000-000000000001','runtime_manager',true),
 ('b0000000-0000-4000-8000-000000000002','runtime_reviewer',true),
 ('b0000000-0000-4000-8000-000000000003','runtime_approver',true),
 ('b0000000-0000-4000-8000-000000000004','runtime_auditor',true),
 ('b0000000-0000-4000-8000-000000000005','runtime_inactive_role',false)
on conflict do nothing;

insert into public.role_permissions(role_id,permission_id)
select r.id,p.id
from (values
 ('b0000000-0000-4000-8000-000000000001'::uuid,'manage_external_statistics'),
 ('b0000000-0000-4000-8000-000000000002'::uuid,'review_external_statistics'),
 ('b0000000-0000-4000-8000-000000000003'::uuid,'approve_external_statistics'),
 ('b0000000-0000-4000-8000-000000000004'::uuid,'audit_research_history'),
 ('b0000000-0000-4000-8000-000000000005'::uuid,'manage_external_statistics')
) x(role_id,permission_code)
join public.roles r on r.id=x.role_id
join public.permissions p on p.permission_code=x.permission_code
on conflict do nothing;

insert into public.members(id,user_id,status,vdc_id) values
 ('c0000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','approved','20000000-0000-4000-8000-000000000002'),
 ('c0000000-0000-4000-8000-000000000002','11000000-0000-4000-8000-000000000011','approved','20000000-0000-4000-8000-000000000002'),
 ('c0000000-0000-4000-8000-000000000003','12000000-0000-4000-8000-000000000012','approved','20000000-0000-4000-8000-000000000002'),
 ('c0000000-0000-4000-8000-000000000004','14000000-0000-4000-8000-000000000014','approved','20000000-0000-4000-8000-000000000002'),
 ('c0000000-0000-4000-8000-000000000005','15000000-0000-4000-8000-000000000015','approved','20000000-0000-4000-8000-000000000002'),
 ('c0000000-0000-4000-8000-000000000006','16000000-0000-4000-8000-000000000016','approved','20000000-0000-4000-8000-000000000002'),
 ('c0000000-0000-4000-8000-000000000007','17000000-0000-4000-8000-000000000017','approved','20000000-0000-4000-8000-000000000002'),
 ('c0000000-0000-4000-8000-000000000008','18000000-0000-4000-8000-000000000018','approved','21000000-0000-4000-8000-000000000021'),
 ('c0000000-0000-4000-8000-000000000009','19000000-0000-4000-8000-000000000019','approved','20000000-0000-4000-8000-000000000002')
on conflict do nothing;

insert into public.user_accounts(id,member_id,account_status) values
 ('10000000-0000-4000-8000-000000000001','c0000000-0000-4000-8000-000000000001','active'),
 ('11000000-0000-4000-8000-000000000011','c0000000-0000-4000-8000-000000000002','active'),
 ('12000000-0000-4000-8000-000000000012','c0000000-0000-4000-8000-000000000003','active'),
 ('14000000-0000-4000-8000-000000000014','c0000000-0000-4000-8000-000000000004','active'),
 ('15000000-0000-4000-8000-000000000015','c0000000-0000-4000-8000-000000000005','active'),
 ('16000000-0000-4000-8000-000000000016','c0000000-0000-4000-8000-000000000006','pending'),
 ('17000000-0000-4000-8000-000000000017','c0000000-0000-4000-8000-000000000007','active'),
 ('18000000-0000-4000-8000-000000000018','c0000000-0000-4000-8000-000000000008','active'),
 ('19000000-0000-4000-8000-000000000019','c0000000-0000-4000-8000-000000000009','active')
on conflict(id) do update set member_id=excluded.member_id,account_status=excluded.account_status;

insert into public.member_role_assignments(id,member_id,role_id,vdc_id,is_active,start_date,end_date) values
 ('d0000000-0000-4000-8000-000000000001','c0000000-0000-4000-8000-000000000001','b0000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000002',true,current_date,null),
 ('d0000000-0000-4000-8000-000000000002','c0000000-0000-4000-8000-000000000002','b0000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000002',true,current_date,null),
 ('d0000000-0000-4000-8000-000000000003','c0000000-0000-4000-8000-000000000003','b0000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000002',true,current_date,null),
 ('d0000000-0000-4000-8000-000000000004','c0000000-0000-4000-8000-000000000004','b0000000-0000-4000-8000-000000000004','20000000-0000-4000-8000-000000000002',true,current_date,null),
 ('d0000000-0000-4000-8000-000000000006','c0000000-0000-4000-8000-000000000006','b0000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000002',true,current_date,null),
 ('d0000000-0000-4000-8000-000000000007','c0000000-0000-4000-8000-000000000007','b0000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000002',false,current_date,null),
 ('d0000000-0000-4000-8000-000000000008','c0000000-0000-4000-8000-000000000008','b0000000-0000-4000-8000-000000000001','21000000-0000-4000-8000-000000000021',true,current_date,null),
 ('d0000000-0000-4000-8000-000000000009','c0000000-0000-4000-8000-000000000009','b0000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000002',true,current_date-10,current_date-1)
on conflict do nothing;

create or replace function public.has_vdc_permission(requested_permission text,target_vdc_id uuid)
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
      and m.vdc_id=target_vdc_id
      and a.vdc_id=target_vdc_id
      and a.is_active=true
      and a.start_date<=current_date
      and (a.end_date is null or a.end_date>=current_date)
      and r.is_active=true
      and p.permission_code=requested_permission
  );
$function$;

revoke all on function public.has_vdc_permission(text,uuid) from public,anon;
grant execute on function public.has_vdc_permission(text,uuid) to authenticated;
do $permission_acl$
begin
 if has_function_privilege('anon','public.has_vdc_permission(text,uuid)','EXECUTE') then
  raise exception 'Anonymous role can execute permission SECURITY DEFINER function';
 end if;
 if not has_function_privilege('authenticated','public.has_vdc_permission(text,uuid)','EXECUTE') then
  raise exception 'Authenticated role cannot execute permission function';
 end if;
end
$permission_acl$;

do $permission_engine$
declare v_ok boolean;
begin
  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
  if not public.has_vdc_permission('manage_external_statistics','20000000-0000-4000-8000-000000000002') then
    raise exception 'Active approved manager was denied';
  end if;
  if public.has_vdc_permission('manage_external_statistics','21000000-0000-4000-8000-000000000021') then
    raise exception 'Cross-VDC manager access was allowed';
  end if;

  perform set_config('request.jwt.claim.sub','11000000-0000-4000-8000-000000000011',true);
  if not public.has_vdc_permission('review_external_statistics','20000000-0000-4000-8000-000000000002')
     or public.has_vdc_permission('approve_external_statistics','20000000-0000-4000-8000-000000000002') then
    raise exception 'Reviewer permission separation failed';
  end if;

  perform set_config('request.jwt.claim.sub','12000000-0000-4000-8000-000000000012',true);
  if not public.has_vdc_permission('approve_external_statistics','20000000-0000-4000-8000-000000000002') then
    raise exception 'Independent approver permission was denied';
  end if;

  perform set_config('request.jwt.claim.sub','14000000-0000-4000-8000-000000000014',true);
  if not public.has_vdc_permission('audit_research_history','20000000-0000-4000-8000-000000000002')
     or public.has_vdc_permission('manage_external_statistics','20000000-0000-4000-8000-000000000002') then
    raise exception 'Audit-only permission boundary failed';
  end if;

  perform set_config('request.jwt.claim.sub','15000000-0000-4000-8000-000000000015',true);
  if public.has_vdc_permission('manage_external_statistics','20000000-0000-4000-8000-000000000002') then
    raise exception 'Member without a role was authorised';
  end if;

  perform set_config('request.jwt.claim.sub','16000000-0000-4000-8000-000000000016',true);
  if public.has_vdc_permission('manage_external_statistics','20000000-0000-4000-8000-000000000002') then
    raise exception 'Pending account was authorised';
  end if;

  perform set_config('request.jwt.claim.sub','17000000-0000-4000-8000-000000000017',true);
  if public.has_vdc_permission('manage_external_statistics','20000000-0000-4000-8000-000000000002') then
    raise exception 'Inactive role assignment was authorised';
  end if;

  perform set_config('request.jwt.claim.sub','18000000-0000-4000-8000-000000000018',true);
  if public.has_vdc_permission('manage_external_statistics','20000000-0000-4000-8000-000000000002') then
    raise exception 'Wrong-VDC member was authorised';
  end if;

  perform set_config('request.jwt.claim.sub','19000000-0000-4000-8000-000000000019',true);
  if public.has_vdc_permission('manage_external_statistics','20000000-0000-4000-8000-000000000002') then
    raise exception 'Expired role assignment was authorised';
  end if;

  perform set_config('request.jwt.claim.sub','',true);
  if public.has_vdc_permission('manage_external_statistics','20000000-0000-4000-8000-000000000002') then
    raise exception 'Unauthenticated caller was authorised';
  end if;
end
$permission_engine$;

select 'real VDC permission-engine semantics passed against synthetic PostgreSQL fixtures' as result;
