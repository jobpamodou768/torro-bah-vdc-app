-- Require an active account for personal VDC application/request/notification reads.
-- Pending membership applicants are not required to have approved membership yet:
-- they retain their own application while their platform account remains active.
-- Existing VDC officer permission branches remain unchanged and permission-gated.

alter policy membership_applications_scoped_select
on public.membership_applications
using (
  (
    (
      applicant_user_id = (select auth.uid())
      or submitted_by = (select auth.uid())
    )
    and exists (
      select 1
      from public.user_accounts ua
      where ua.id = (select auth.uid())
        and ua.account_status = 'active'
    )
  )
  or has_vdc_permission('manage_members', vdc_id)
  or has_vdc_permission('approve_members', vdc_id)
);

alter policy vdc_officer_position_applications_select
on public.vdc_officer_position_applications
using (
  (
    applicant_user_id = (select auth.uid())
    and private.is_approved_vdc_member(vdc_id)
  )
  or has_vdc_permission('manage_members', vdc_id)
  or has_vdc_permission('approve_members', vdc_id)
);

alter policy vdc_officer_termination_requests_select
on public.vdc_officer_termination_requests
using (
  (
    requested_by = (select auth.uid())
    and private.is_approved_vdc_member(vdc_id)
  )
  or has_vdc_permission('view_members', vdc_id)
  or has_vdc_permission('approve_members', vdc_id)
);

alter policy vdc_officer_vacancy_notifications_select_own
on public.vdc_officer_vacancy_notifications
using (
  user_id = (select auth.uid())
  and private.is_approved_vdc_member(vdc_id)
);
