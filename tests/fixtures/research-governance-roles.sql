-- Synthetic role assignments for the Research Governance runtime test.
-- Must run before the governance migration so its Secretary General grant is applied.
insert into public.roles(id,role_code,is_active) values
 ('b0000000-0000-4000-8000-000000000011','secretary_general',true),
 ('b0000000-0000-4000-8000-000000000012','chairperson',true),
 ('b0000000-0000-4000-8000-000000000013','auditor',true)
on conflict do nothing;

insert into auth.users(id) values
 ('1a000000-0000-4000-8000-000000000010')
on conflict do nothing;

insert into public.members(id,user_id,status,vdc_id) values
 ('c0000000-0000-4000-8000-000000000010',
  '1a000000-0000-4000-8000-000000000010','approved',
  '20000000-0000-4000-8000-000000000002')
on conflict do nothing;

insert into public.user_accounts(id,member_id,account_status) values
 ('1a000000-0000-4000-8000-000000000010',
  'c0000000-0000-4000-8000-000000000010','active')
on conflict(id) do nothing;

insert into public.member_role_assignments(id,member_id,role_id,vdc_id,is_active,start_date,end_date) values
 ('d0000000-0000-4000-8000-000000000011',
  'c0000000-0000-4000-8000-000000000001',
  'b0000000-0000-4000-8000-000000000011',
  '20000000-0000-4000-8000-000000000002',true,current_date,null),
 ('d0000000-0000-4000-8000-000000000012',
  'c0000000-0000-4000-8000-000000000003',
  'b0000000-0000-4000-8000-000000000012',
  '20000000-0000-4000-8000-000000000002',true,current_date,null),
 ('d0000000-0000-4000-8000-000000000013',
  'c0000000-0000-4000-8000-000000000004',
  'b0000000-0000-4000-8000-000000000013',
  '20000000-0000-4000-8000-000000000002',true,current_date,null),
 ('d0000000-0000-4000-8000-000000000014',
  'c0000000-0000-4000-8000-000000000008',
  'b0000000-0000-4000-8000-000000000011',
  '21000000-0000-4000-8000-000000000021',true,current_date,null)
 -- The enumerator is an approved member but deliberately has no governance role.
on conflict do nothing;

-- Separate synthetic dual-role account for self-approval tests.
-- The enumerator account remains role-free and cannot inherit governance powers.
insert into auth.users(id) values
 ('1a000000-0000-4000-8000-000000000030')
on conflict do nothing;

insert into public.members(id,user_id,status,vdc_id) values
 ('c0000000-0000-4000-8000-000000000030',
  '1a000000-0000-4000-8000-000000000030','approved',
  '20000000-0000-4000-8000-000000000002')
on conflict do nothing;

insert into public.user_accounts(id,member_id,account_status) values
 ('1a000000-0000-4000-8000-000000000030',
  'c0000000-0000-4000-8000-000000000030','active')
on conflict(id) do update set member_id=excluded.member_id,account_status=excluded.account_status;

insert into public.member_role_assignments(id,member_id,role_id,vdc_id,is_active,start_date,end_date) values
 ('d0000000-0000-4000-8000-000000000030',
  'c0000000-0000-4000-8000-000000000030',
  'b0000000-0000-4000-8000-000000000011',
  '20000000-0000-4000-8000-000000000002',true,current_date,null),
 ('d0000000-0000-4000-8000-000000000031',
  'c0000000-0000-4000-8000-000000000030',
  'b0000000-0000-4000-8000-000000000012',
  '20000000-0000-4000-8000-000000000002',true,current_date,null)
on conflict do nothing;
