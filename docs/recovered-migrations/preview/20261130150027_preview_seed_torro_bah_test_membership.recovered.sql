-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130150027
-- Ledger name: preview_seed_torro_bah_test_membership
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- REDACTED: fixed identifiers and/or personal membership details replaced with placeholders.
-- This redacted copy is intentionally NOT executable; consult the secured hosted ledger for controlled review.

-- Preview-only bootstrap: seed the VDC catalogue and link the already-created Preview auth user.
-- No production auth IDs, passwords, finance records, bank accounts, or live transactions are copied.

insert into public.roles (role_code, role_name, description, is_active) values
('assistant_pro','Assistant Public Relations Officer','Preview role catalogue',true),
('assistant_secretary','Assistant Secretary','Preview role catalogue',true),
('auditor','Auditor','Preview role catalogue',true),
('chairperson','Chairperson','Preview role catalogue',true),
('general_member','General VDC Member','Preview role catalogue',true),
('mobilisation_officer','Mobilisation Officer','Preview role catalogue',true),
('pro','Public Relations Officer','Preview role catalogue',true),
('procurement_officer','Procurement Officer','Preview role catalogue',true),
('project_officer','Project Officer','Preview role catalogue',true),
('restricted_reviewer','Restricted Reviewer','Preview role catalogue',true),
('secretary_general','Secretary General','Preview role catalogue',true),
('system_admin','System Administrator','Preview role catalogue',true),
('treasurer','Treasurer','Preview role catalogue',true),
('vice_chairperson','Vice Chairperson','Preview role catalogue',true),
('welfare_officer','Welfare Officer','Preview role catalogue',true)
on conflict (role_code) do update set role_name=excluded.role_name, is_active=true;

insert into public.permissions (permission_code, permission_name) values
('approve_accounts','Approve User Accounts'),
('approve_group_appointments','Approve Group Appointments'),
('approve_members','Approve Members'),
('approve_payments','Approve Payments'),
('audit_records','Audit Records'),
('create_payment_requests','Create and submit payment requests'),
('manage_accounts','Manage Accounts'),
('manage_delegations','Manage Delegations'),
('manage_documents','Manage Documents'),
('manage_finances','Manage Finances'),
('manage_groups','Manage Groups'),
('manage_members','Manage Members'),
('manage_procurement','Manage Procurement'),
('manage_projects','Manage Projects'),
('manage_roles','Manage Roles'),
('manage_settings','Manage System Settings'),
('manage_welfare','Manage Welfare'),
('reject_payments','Reject Payments'),
('verify_payments','Verify Payments'),
('view_finances','View Finances'),
('view_groups','View Groups'),
('view_members','View Members'),
('view_reports','View Reports')
on conflict (permission_code) do update set permission_name=excluded.permission_name;

insert into public.role_permissions (role_id, permission_id)
select r.id, p.id
from (values
('assistant_pro','view_reports'),
('assistant_secretary','view_groups'),
('assistant_secretary','view_members'),
('assistant_secretary','view_reports'),
('auditor','audit_records'),
('auditor','view_finances'),
('auditor','view_groups'),
('auditor','view_reports'),
('chairperson','approve_accounts'),
('chairperson','approve_group_appointments'),
('chairperson','approve_members'),
('chairperson','approve_payments'),
('chairperson','manage_delegations'),
('chairperson','reject_payments'),
('chairperson','view_finances'),
('chairperson','view_groups'),
('chairperson','view_members'),
('chairperson','view_reports'),
('general_member','view_members'),
('general_member','view_reports'),
('mobilisation_officer','view_members'),
('mobilisation_officer','view_reports'),
('pro','view_reports'),
('procurement_officer','manage_procurement'),
('procurement_officer','view_reports'),
('project_officer','manage_projects'),
('project_officer','view_reports'),
('restricted_reviewer','view_members'),
('restricted_reviewer','view_reports'),
('secretary_general','approve_accounts'),
('secretary_general','approve_members'),
('secretary_general','manage_delegations'),
('secretary_general','manage_documents'),
('secretary_general','manage_groups'),
('secretary_general','manage_members'),
('secretary_general','verify_payments'),
('secretary_general','view_finances'),
('secretary_general','view_groups'),
('secretary_general','view_members'),
('secretary_general','view_reports'),
('system_admin','manage_accounts'),
('system_admin','manage_roles'),
('system_admin','manage_settings'),
('treasurer','create_payment_requests'),
('treasurer','manage_finances'),
('treasurer','view_finances'),
('treasurer','view_reports'),
('vice_chairperson','view_members'),
('vice_chairperson','view_reports'),
('welfare_officer','manage_welfare')
) as x(role_code, permission_code)
join public.roles r on r.role_code=x.role_code
join public.permissions p on p.permission_code=x.permission_code
on conflict (role_id, permission_id) do nothing;

do $$
declare
  v_user_id uuid := '[REDACTED_UUID]';
  v_vdc_id uuid := '[REDACTED_UUID]';
  v_member_id uuid;
begin
  if not exists (select 1 from auth.users where id=v_user_id and email_confirmed_at is not null) then
    raise exception 'Expected confirmed Preview auth user was not found; no membership was linked.';
  end if;

  insert into public.vdcs (id, vdc_code, vdc_name, district, region, country, status)
  values (v_vdc_id, 'TORRO-BAH', 'Torro Bah Village Development Committee',
          'Lower Baddib', 'North Bank Region', 'The Gambia', 'active')
  on conflict (id) do nothing;

  if not exists (select 1 from public.vdcs where id=v_vdc_id and vdc_code='TORRO-BAH') then
    raise exception 'Preview VDC identity conflicts with existing data.';
  end if;

  select id into v_member_id
  from public.members
  where user_id=v_user_id and vdc_id=v_vdc_id
  limit 1;

  if v_member_id is null then
    insert into public.members
      (full_name, email, category, status, membership_id, registration_date, user_id, vdc_id, status_reason, status_changed_at)
    values
      ('[REDACTED_MEMBER_NAME]', '[REDACTED_EMAIL]', 'vdc_executive_member', 'approved',
       '[REDACTED_MEMBERSHIP_NUMBER]', current_date, v_user_id, v_vdc_id,
       'Preview-only test membership linked to the separately created Preview auth account.', now())
    returning id into v_member_id;
  end if;

  insert into public.user_accounts (id, member_id, account_status, approved_at, status_reason)
  values (v_user_id, v_member_id, 'active', now(),
          'Preview-only test account; independently linked to Preview auth user.')
  on conflict (id) do update
    set member_id=excluded.member_id,
        account_status='active',
        approved_at=coalesce(public.user_accounts.approved_at, now()),
        status_reason=excluded.status_reason,
        updated_at=now();

  insert into public.member_role_assignments (member_id, role_id, vdc_id, start_date, is_active, notes)
  select v_member_id, r.id, v_vdc_id, current_date, true, 'Preview-only test role assignment'
  from public.roles r
  where r.role_code in ('secretary_general','system_admin')
    and not exists (
      select 1 from public.member_role_assignments a
      where a.member_id=v_member_id and a.role_id=r.id and a.vdc_id=v_vdc_id
        and a.is_active=true and a.end_date is null
    );

  if not exists (
    select 1 from public.member_role_assignments a
    join public.roles r on r.id=a.role_id
    where a.member_id=v_member_id and a.vdc_id=v_vdc_id
      and a.is_active and r.role_code='secretary_general'
  ) or not exists (
    select 1 from public.member_role_assignments a
    join public.roles r on r.id=a.role_id
    where a.member_id=v_member_id and a.vdc_id=v_vdc_id
      and a.is_active and r.role_code='system_admin'
  ) then
    raise exception 'Preview role assignment validation failed.';
  end if;
end $$;

