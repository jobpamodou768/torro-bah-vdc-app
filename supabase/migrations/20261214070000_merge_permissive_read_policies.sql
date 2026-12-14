-- Merge equivalent SELECT policy branches without changing effective access.
begin;

drop policy if exists members_select_own_linked_record on public.members;
drop policy if exists members_vdc_select on public.members;
create policy members_vdc_select
on public.members
as permissive
for select
to authenticated
using (
  has_vdc_permission('view_members'::text, vdc_id)
  or exists (
    select 1
    from public.user_accounts ua
    where ua.id = (select auth.uid())
      and ua.member_id = members.id
      and ua.account_status = 'active'::text
  )
);

drop policy if exists "Users can view own account" on public.user_accounts;
drop policy if exists authorised_officers_can_view_pending_accounts on public.user_accounts;
create policy authorised_officers_can_view_pending_accounts
on public.user_accounts
as permissive
for select
to authenticated
using (
  id = (select auth.uid())
  or (
    account_status = 'pending'::text
    and can_view_pending_user_account(member_id)
  )
);

commit;
