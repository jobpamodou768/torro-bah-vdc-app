-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261202160243
-- Ledger name: shared_officer_records_active_account_read_policy
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

drop policy if exists vdc_officer_toolkit_records_select on public.vdc_officer_toolkit_records;
create policy vdc_officer_toolkit_records_select
on public.vdc_officer_toolkit_records
for select to authenticated
using (
  exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id = ua.member_id
    where ua.id = (select auth.uid())
      and ua.account_status = 'active'
      and m.user_id = ua.id
      and m.status = 'approved'
      and m.vdc_id = vdc_officer_toolkit_records.vdc_id
      and (
        vdc_officer_toolkit_records.created_by = (select auth.uid())
        or exists (
          select 1 from public.get_my_vdc_role_codes(vdc_officer_toolkit_records.vdc_id) r
          where r.role_code in ('secretary_general','chairperson','auditor')
        )
      )
  )
);

