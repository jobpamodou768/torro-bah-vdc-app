-- Permit active assigned enumerators to read only the fieldwork authorization
-- and safeguards needed for their own approved consent workflow.
begin;

drop policy if exists research_fieldwork_authorizations_read on public.research_fieldwork_authorizations;
create policy research_fieldwork_authorizations_read on public.research_fieldwork_authorizations
for select to authenticated using (
 public.has_vdc_permission('request_research_fieldwork',vdc_id)
 or public.has_vdc_permission('authorize_research_fieldwork',vdc_id)
 or public.has_vdc_permission('audit_research_history',vdc_id)
 or exists(select 1 from public.research_enumerator_assignments a
  where a.vdc_id=research_fieldwork_authorizations.vdc_id
   and a.fieldwork_authorization_id=research_fieldwork_authorizations.id
   and a.enumerator_user_id=auth.uid() and a.status='active'
   and current_date between a.assignment_start and a.assignment_end)
);

drop policy if exists research_fieldwork_authorization_events_read on public.research_fieldwork_authorization_events;
create policy research_fieldwork_authorization_events_read on public.research_fieldwork_authorization_events
for select to authenticated using (
 public.has_vdc_permission('request_research_fieldwork',vdc_id)
 or public.has_vdc_permission('authorize_research_fieldwork',vdc_id)
 or public.has_vdc_permission('audit_research_history',vdc_id)
 or exists(select 1 from public.research_enumerator_assignments a
  where a.vdc_id=research_fieldwork_authorization_events.vdc_id
   and a.fieldwork_authorization_id=research_fieldwork_authorization_events.authorization_id
   and a.enumerator_user_id=auth.uid() and a.status='active'
   and current_date between a.assignment_start and a.assignment_end)
);

commit;
