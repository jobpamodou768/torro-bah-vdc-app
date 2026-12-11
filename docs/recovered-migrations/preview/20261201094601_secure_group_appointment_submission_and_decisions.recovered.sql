-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261201094601
-- Ledger name: secure_group_appointment_submission_and_decisions
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

-- Group appointments must be created under the authenticated Secretary General's
-- own identity. Decisions are made only through the permission-checked RPC.
drop policy if exists vdc_group_members_secretary_insert on public.vdc_group_members;
create policy vdc_group_members_secretary_insert
on public.vdc_group_members
for insert
to authenticated
with check (
  approval_status = 'pending'
  and approved_by is null
  and approved_at is null
  and appointed_by = (select auth.uid())
  and has_vdc_permission('manage_groups', vdc_id)
);

-- Prevent direct table updates from bypassing the decision RPC's
-- independent-approver, written-reason, and pending-state checks.
drop policy if exists vdc_group_members_chairperson_decision on public.vdc_group_members;
drop policy if exists vdc_group_members_secretary_update on public.vdc_group_members;
revoke update on table public.vdc_group_members from authenticated;

