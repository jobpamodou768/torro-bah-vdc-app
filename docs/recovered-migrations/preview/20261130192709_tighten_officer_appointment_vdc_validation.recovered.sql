-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130192709
-- Ledger name: tighten_officer_appointment_vdc_validation
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

drop policy if exists vdc_officer_appointments_insert on public.vdc_officer_appointments;
create policy vdc_officer_appointments_insert on public.vdc_officer_appointments
for insert to authenticated with check (
  public.has_vdc_permission('manage_members',vdc_officer_appointments.vdc_id)
  and appointed_by=(select auth.uid())
  and status='pending'
  and approved_by is null
  and approved_at is null
  and exists (
    select 1 from public.members m
    where m.id=vdc_officer_appointments.member_id
      and m.vdc_id=vdc_officer_appointments.vdc_id
      and m.status='approved'
  )
  and (
    (role_id is not null and exists(
      select 1 from public.roles r
      where r.id=vdc_officer_appointments.role_id
        and r.is_active=true and r.role_code<>'system_admin'
    ))
    or
    (custom_position_id is not null and exists(
      select 1 from public.vdc_custom_positions p
      where p.id=vdc_officer_appointments.custom_position_id
        and p.vdc_id=vdc_officer_appointments.vdc_id
        and p.is_active=true
    ))
  )
);

