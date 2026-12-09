-- Allow the named delegate to inspect only their own VDC-scoped authority.
-- This enables the delegate UI to discover its authority ID without exposing
-- other officers' delegations. Audit-event visibility follows the same scope.
begin;
drop policy if exists research_governance_authorities_read on public.research_governance_authorities;
create policy research_governance_authorities_read on public.research_governance_authorities
for select to authenticated using (
  delegated_to = auth.uid()
  or public.has_vdc_permission('manage_delegations',vdc_id)
  or public.has_vdc_permission('manage_research_governance',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);
drop policy if exists research_governance_authority_events_read on public.research_governance_authority_events;
create policy research_governance_authority_events_read on public.research_governance_authority_events
for select to authenticated using (
  exists (
    select 1 from public.research_governance_authorities a
    where a.id=authority_id and a.vdc_id=research_governance_authority_events.vdc_id
      and a.delegated_to=auth.uid()
  )
  or public.has_vdc_permission('manage_delegations',vdc_id)
  or public.has_vdc_permission('manage_research_governance',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);
commit;
