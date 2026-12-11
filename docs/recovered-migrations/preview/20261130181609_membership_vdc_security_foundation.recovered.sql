-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130181609
-- Ledger name: membership_vdc_security_foundation
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

-- Membership foundation hardening for Preview only.
-- Add VDC ownership to applications; there are currently no application rows to backfill.
alter table public.membership_applications
  add column if not exists vdc_id uuid references public.vdcs(id) on delete restrict;
alter table public.membership_applications
  alter column vdc_id set not null;
create index if not exists membership_applications_vdc_status_idx
  on public.membership_applications(vdc_id, application_status, submitted_at desc);
create index if not exists members_vdc_status_idx
  on public.members(vdc_id, status, membership_id);
create index if not exists member_role_assignments_vdc_member_active_idx
  on public.member_role_assignments(vdc_id, member_id, is_active);

-- VDC-aware role check; no hardcoded Torro Bah UUID.
create or replace function public.has_vdc_role(requested_role_code text, target_vdc_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id = ua.member_id
    join public.member_role_assignments a
      on a.member_id = m.id and a.vdc_id = m.vdc_id
    join public.roles r on r.id = a.role_id
    where ua.id = (select auth.uid())
      and ua.account_status = 'active'
      and m.status = 'approved'
      and m.vdc_id = target_vdc_id
      and a.is_active = true
      and (a.start_date is null or a.start_date <= current_date)
      and (a.end_date is null or a.end_date >= current_date)
      and r.is_active = true
      and r.role_code = requested_role_code
  );
$$;

create or replace function public.has_active_vdc_role(requested_role_code text)
returns boolean
language sql stable security definer
set search_path = ''
as $$
  select exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id = ua.member_id
    where ua.id = (select auth.uid())
      and ua.account_status = 'active'
      and m.status = 'approved'
      and public.has_vdc_role(requested_role_code, m.vdc_id)
  );
$$;

-- Member register: row-level VDC scoping, not merely a role-name check.
drop policy if exists authorised_officers_can_view_members on public.members;
drop policy if exists secretary_can_update_members on public.members;
create policy members_vdc_select on public.members
for select to authenticated
using (public.has_vdc_permission('view_members', vdc_id));
create policy members_vdc_update on public.members
for update to authenticated
using (public.has_vdc_permission('manage_members', vdc_id))
with check (public.has_vdc_permission('manage_members', vdc_id));

-- Officer appointments remain Secretary-General managed and VDC scoped.
drop policy if exists officers_can_view_role_assignments on public.member_role_assignments;
drop policy if exists secretary_can_insert_role_assignments on public.member_role_assignments;
drop policy if exists secretary_can_update_role_assignments on public.member_role_assignments;
create policy role_assignments_vdc_select on public.member_role_assignments
for select to authenticated
using (public.has_vdc_permission('view_members', vdc_id));
create policy role_assignments_vdc_insert on public.member_role_assignments
for insert to authenticated
with check (public.has_vdc_permission('manage_members', vdc_id));
create policy role_assignments_vdc_update on public.member_role_assignments
for update to authenticated
using (public.has_vdc_permission('manage_members', vdc_id))
with check (public.has_vdc_permission('manage_members', vdc_id));

-- Applications are permanently tied to the VDC they were submitted to.
drop policy if exists applicants_and_officers_can_view_applications on public.membership_applications;
drop policy if exists applicants_can_submit_own_application on public.membership_applications;
drop policy if exists officers_can_review_applications on public.membership_applications;
create policy membership_applications_scoped_select on public.membership_applications
for select to authenticated
using (
  applicant_user_id = (select auth.uid())
  or public.has_vdc_permission('manage_members', vdc_id)
  or public.has_vdc_permission('approve_members', vdc_id)
);
create policy membership_applications_scoped_insert on public.membership_applications
for insert to authenticated
with check (
  applicant_user_id = (select auth.uid())
  and application_status = 'pending'
  and vdc_id is not null
);
create policy membership_applications_scoped_update on public.membership_applications
for update to authenticated
using (public.has_vdc_permission('approve_members', vdc_id))
with check (public.has_vdc_permission('approve_members', vdc_id));

-- Verification rows must be submitted by the correct officer for that application's VDC.
drop policy if exists officers_can_view_verifications on public.membership_verifications;
drop policy if exists secretary_can_submit_verification on public.membership_verifications;
drop policy if exists chairperson_can_submit_verification on public.membership_verifications;
create policy membership_verifications_scoped_select on public.membership_verifications
for select to authenticated
using (
  exists (
    select 1 from public.membership_applications app
    where app.id = application_id
      and public.has_vdc_permission('approve_members', app.vdc_id)
  )
);
create policy membership_verifications_secretary_insert on public.membership_verifications
for insert to authenticated
with check (
  verified_by = (select auth.uid())
  and officer_role = 'secretary'
  and exists (
    select 1 from public.membership_applications app
    where app.id = application_id
      and public.has_vdc_role('secretary_general', app.vdc_id)
  )
);
create policy membership_verifications_chairperson_insert on public.membership_verifications
for insert to authenticated
with check (
  verified_by = (select auth.uid())
  and officer_role = 'chairperson'
  and exists (
    select 1 from public.membership_applications app
    where app.id = application_id
      and public.has_vdc_role('chairperson', app.vdc_id)
  )
);

-- Read-only status and audit history for authorised VDC officers.
create policy membership_status_history_vdc_select on public.membership_status_history
for select to authenticated
using (
  exists (
    select 1 from public.members m
    where m.id = member_id
      and public.has_vdc_permission('view_members', m.vdc_id)
  )
);
drop policy if exists auditor_can_view_audit_logs on public.membership_audit_logs;
create policy membership_audit_logs_vdc_select on public.membership_audit_logs
for select to authenticated
using (
  exists (
    select 1 from public.members m
    where m.id = member_id
      and (
        public.has_vdc_permission('audit_records', m.vdc_id)
        or public.has_vdc_permission('manage_members', m.vdc_id)
        or public.has_vdc_permission('approve_members', m.vdc_id)
      )
  )
);

-- Chairperson can independently approve/reject pending group appointments.
drop policy if exists vdc_group_members_chairperson_decision on public.vdc_group_members;
create policy vdc_group_members_chairperson_decision on public.vdc_group_members
for update to authenticated
using (
  approval_status = 'pending'
  and public.has_vdc_permission('approve_group_appointments', vdc_id)
)
with check (
  approval_status in ('approved','rejected')
  and approved_by = (select auth.uid())
  and approved_at is not null
  and public.has_vdc_permission('approve_group_appointments', vdc_id)
);

