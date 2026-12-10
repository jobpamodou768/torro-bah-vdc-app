-- Trigger entry points are invoked by PostgreSQL, not directly by API roles.
-- Remove the default PUBLIC EXECUTE grant from the research authority audit trigger.
begin;

revoke all on function public.research_governance_authority_event_immutable()
  from public, anon, authenticated;

commit;
