-- Align live Research Governance register read policies with its dedicated permission.
-- Existing role permissions remain independently checked by has_vdc_permission.
begin;
drop policy if exists research_governance_decisions_read on public.research_governance_decisions;
create policy research_governance_decisions_read on public.research_governance_decisions
for select to authenticated using (
 public.has_vdc_permission('manage_research_governance',vdc_id)
 or public.has_vdc_permission('create_research_projects',vdc_id)
 or public.has_vdc_permission('approve_research_projects',vdc_id)
 or public.has_vdc_permission('audit_research_history',vdc_id)
);
drop policy if exists research_governance_events_read on public.research_governance_events;
create policy research_governance_events_read on public.research_governance_events
for select to authenticated using (
 public.has_vdc_permission('manage_research_governance',vdc_id)
 or public.has_vdc_permission('create_research_projects',vdc_id)
 or public.has_vdc_permission('approve_research_projects',vdc_id)
 or public.has_vdc_permission('audit_research_history',vdc_id)
);
commit;
