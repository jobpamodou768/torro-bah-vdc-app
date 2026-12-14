-- The application uses the authority-ID v2 RPC. The legacy overload is
-- deliberately fail-closed and must not remain callable by API roles.
begin;
revoke all on function public.research_governance_record_admin_decision(
 uuid,text,text,text,text,text,text,jsonb,date,date
) from public, anon, authenticated, service_role;
commit;
