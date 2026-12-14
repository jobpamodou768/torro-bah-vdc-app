-- Least-privilege authenticated table grants for VDC officer workflows.
-- RLS remains the row/operation authorization boundary; SQL privileges are
-- narrowed to the operations actually supported by the current policies/UI.
-- service_role and owner privileges are deliberately left unchanged.

begin;

revoke all privileges on table
  public.vdc_custom_positions,
  public.vdc_officer_appointments,
  public.vdc_officer_report_events,
  public.vdc_officer_reports
from anon, authenticated;

-- Custom positions: list and create VDC-scoped position definitions. No current UI update path exists.
grant select, insert on table public.vdc_custom_positions to authenticated;

-- Officer appointments: list and submit pending appointment requests.
-- Approval/rejection is performed through the authorised SECURITY DEFINER workflow.
grant select, insert on table public.vdc_officer_appointments to authenticated;

-- Officer reports: authors create/update drafts; submission and review use RPCs.
grant select, insert, update on table public.vdc_officer_reports to authenticated;

-- Report event history is append-only through the SECURITY DEFINER trigger.
grant select on table public.vdc_officer_report_events to authenticated;

commit;
