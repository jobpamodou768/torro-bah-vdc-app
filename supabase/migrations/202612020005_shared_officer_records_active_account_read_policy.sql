-- Ensure shared Officer Toolkit records are visible only to active,
-- approved members of the same VDC, including the record creator.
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
