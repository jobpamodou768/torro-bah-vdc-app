-- Narrow direct API-role privileges for VDC officer workflow tables.
-- RLS policies remain the row-level authority. Protected RPCs perform decisions,
-- report state transitions, and the SECURITY DEFINER trigger appends event history.
begin;

revoke all privileges on table
  public.vdc_custom_positions,
  public.vdc_officer_appointments,
  public.vdc_officer_reports,
  public.vdc_officer_report_events
from anon, authenticated;

grant select, insert on table public.vdc_custom_positions to authenticated;
grant select, insert on table public.vdc_officer_appointments to authenticated;
grant select, insert, update on table public.vdc_officer_reports to authenticated;
grant select on table public.vdc_officer_report_events to authenticated;

commit;
