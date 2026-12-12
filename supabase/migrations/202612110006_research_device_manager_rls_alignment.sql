-- Separate device oversight reads from enumerator assignment management.
-- The enumerator can still read their own device; device managers and auditors
-- retain VDC-scoped oversight without inheriting assignment-management rights.
begin;

drop policy if exists research_device_registrations_read on public.research_device_registrations;
create policy research_device_registrations_read
 on public.research_device_registrations for select to authenticated using (
  user_id=auth.uid()
  or public.has_vdc_permission('manage_research_devices',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );

drop policy if exists research_device_events_read on public.research_device_events;
create policy research_device_events_read
 on public.research_device_events for select to authenticated using (
  exists(
   select 1 from public.research_device_registrations d
   where d.id=research_device_events.device_registration_id
    and d.vdc_id=research_device_events.vdc_id and d.user_id=auth.uid()
  )
  or public.has_vdc_permission('manage_research_devices',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );

drop policy if exists research_device_sync_batches_read on public.research_device_sync_batches;
create policy research_device_sync_batches_read
 on public.research_device_sync_batches for select to authenticated using (
  user_id=auth.uid()
  or public.has_vdc_permission('manage_research_devices',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );

commit;
