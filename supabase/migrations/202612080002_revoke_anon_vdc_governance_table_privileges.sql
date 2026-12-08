-- Remove direct anonymous table privileges from VDC governance data.
-- RLS policies remain role-scoped to authenticated users; this revocation
-- adds least-privilege protection at the Data API grant layer as well.

begin;

revoke all privileges on table
  public.vdc_custom_positions,
  public.vdc_officer_appointments,
  public.vdc_officer_report_events,
  public.vdc_officer_reports
from anon;

commit;
