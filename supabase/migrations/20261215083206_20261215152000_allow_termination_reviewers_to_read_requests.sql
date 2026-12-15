-- Allow independent appointment approvers to review termination requests.
-- Requesters retain access to their own requests; member viewers and appointment approvers
-- may review requests scoped to their VDC. No direct write grants are added.

drop policy if exists vdc_officer_termination_requests_select on public.vdc_officer_termination_requests;
create policy vdc_officer_termination_requests_select
on public.vdc_officer_termination_requests
for select to authenticated
using (
 requested_by = (select auth.uid())
 or public.has_vdc_permission('view_members',vdc_id)
 or public.has_vdc_permission('approve_members',vdc_id)
);
