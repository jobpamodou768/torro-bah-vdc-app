-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261202120910
-- Ledger name: officer_reporting_policy_scope_fix
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

drop policy if exists vdc_officer_reports_insert on public.vdc_officer_reports;
create policy vdc_officer_reports_insert on public.vdc_officer_reports
for insert to authenticated
with check (
  created_by = (select auth.uid())
  and status = 'draft'
  and exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id = ua.member_id
    where ua.id = (select auth.uid())
      and ua.account_status = 'active'
      and m.id = vdc_officer_reports.created_member_id
      and m.user_id = (select auth.uid())
      and m.vdc_id = vdc_officer_reports.vdc_id
      and m.status = 'approved'
  )
  and exists (
    select 1 from public.get_my_vdc_role_codes(vdc_officer_reports.vdc_id) r
    where r.role_code = vdc_officer_reports.created_role_code
      and r.role_code not in ('general_member','restricted_reviewer')
  )
);

drop policy if exists vdc_officer_report_events_select on public.vdc_officer_report_events;
create policy vdc_officer_report_events_select on public.vdc_officer_report_events
for select to authenticated
using (
  exists (
    select 1 from public.vdc_officer_reports r
    where r.id = vdc_officer_report_events.report_id
      and r.vdc_id = vdc_officer_report_events.vdc_id
  )
);

