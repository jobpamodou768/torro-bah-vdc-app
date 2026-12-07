-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130181653
-- Ledger name: membership_workflow_integrity_and_audit
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

-- Ensure approved applications become members of the selected VDC.
create or replace function public.register_approved_applicant()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.application_status = 'approved'
     and old.application_status is distinct from 'approved' then
    insert into public.members (
      full_name, phone, email, category, status,
      residential_status, current_residence, registration_date,
      source_application_id, vdc_id, user_id
    )
    values (
      new.full_name, new.phone, new.email, new.category, 'approved',
      new.residential_status, new.current_residence, current_date,
      new.id, new.vdc_id, new.applicant_user_id
    )
    on conflict (source_application_id)
      where source_application_id is not null
      do nothing;
  end if;
  return new;
end;
$$;

-- Remove the redundant second trigger; the first already checks every insert/update.
drop trigger if exists applications_require_two_verifications_on_update
  on public.membership_applications;

-- Record every membership status transition in an append-only history table.
create or replace function public.record_member_status_history()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.status is distinct from old.status then
    new.status_changed_at := now();
    insert into public.membership_status_history
      (member_id, old_status, new_status, reason, changed_by)
    values
      (new.id, old.status, new.status, new.status_reason, auth.uid());
  end if;
  return new;
end;
$$;
drop trigger if exists members_record_status_history on public.members;
create trigger members_record_status_history
before update of status on public.members
for each row execute function public.record_member_status_history();

-- Account approval is VDC-scoped, records who approved it and when, and writes history.
create or replace function public.approve_user_account(target_user_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  approver_vdc uuid;
  target_vdc uuid;
  old_status text;
begin
  if auth.uid() is null then
    raise exception 'Sign-in required';
  end if;
  if auth.uid() = target_user_id then
    raise exception 'You cannot approve your own account';
  end if;

  select m.vdc_id into approver_vdc
  from public.user_accounts ua
  join public.members m on m.id = ua.member_id
  where ua.id = auth.uid() and ua.account_status = 'active'
    and m.status = 'approved';

  select m.vdc_id, ua.account_status into target_vdc, old_status
  from public.user_accounts ua
  join public.members m on m.id = ua.member_id
  where ua.id = target_user_id
    and ua.account_status = 'pending'
    and m.status = 'approved';

  if approver_vdc is null or target_vdc is null then
    raise exception 'Approver or approved applicant membership not found';
  end if;
  if approver_vdc <> target_vdc
     or not public.has_vdc_permission('approve_accounts', target_vdc) then
    raise exception 'You are not authorised to approve accounts in this VDC';
  end if;

  update public.user_accounts
  set account_status = 'active',
      approved_by = auth.uid(),
      approved_at = now(),
      updated_at = now(),
      status_reason = 'Account approved'
  where id = target_user_id and account_status = 'pending';

  if not found then
    raise exception 'Account not found or not pending';
  end if;

  insert into public.account_status_history
    (user_id, old_status, new_status, reason, changed_by)
  values
    (target_user_id, old_status, 'active', 'Account approved', auth.uid());

  return true;
end;
$$;

-- Pending account lists must never cross VDC boundaries.
drop policy if exists authorised_officers_can_view_pending_accounts on public.user_accounts;
create policy authorised_officers_can_view_pending_accounts on public.user_accounts
for select to authenticated
using (
  id = (select auth.uid())
  or (
    account_status = 'pending'
    and exists (
      select 1
      from public.members m
      where m.id = user_accounts.member_id
        and public.has_vdc_permission('approve_accounts', m.vdc_id)
    )
  )
);

create policy account_status_history_vdc_select on public.account_status_history
for select to authenticated
using (
  exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id = ua.member_id
    where ua.id = user_id
      and (
        public.has_vdc_permission('approve_accounts', m.vdc_id)
        or public.has_vdc_permission('manage_accounts', m.vdc_id)
      )
  )
);

-- Prevent cross-VDC appointments and privilege escalation through role assignment.
create or replace function public.validate_member_role_assignment()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  target_member_vdc uuid;
  target_role_code text;
begin
  select vdc_id into target_member_vdc
  from public.members where id = new.member_id;
  if target_member_vdc is null or target_member_vdc <> new.vdc_id then
    raise exception 'Member and role appointment VDC do not match';
  end if;

  select role_code into target_role_code
  from public.roles where id = new.role_id and is_active = true;
  if target_role_code is null then
    raise exception 'An active VDC role must be selected';
  end if;

  if target_role_code = 'system_admin'
     and not public.has_vdc_permission('manage_roles', new.vdc_id) then
    raise exception 'Only an authorised role administrator can assign System Administrator';
  end if;

  return new;
end;
$$;
drop trigger if exists validate_member_role_assignment_scope on public.member_role_assignments;
create trigger validate_member_role_assignment_scope
before insert or update on public.member_role_assignments
for each row execute function public.validate_member_role_assignment();

create unique index if not exists member_role_assignments_one_active_role_idx
on public.member_role_assignments(member_id, role_id, vdc_id)
where is_active = true;

