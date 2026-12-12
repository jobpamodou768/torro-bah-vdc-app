-- Trigger-only function: callers must not invoke it directly through RPC.
-- PostgreSQL checks EXECUTE when CREATE TRIGGER is issued; trigger execution
-- itself does not require granting EXECUTE to application roles.
begin;

revoke all on function public.research_governance_authority_event_immutable()
  from public, anon, authenticated;

commit;
