-- The legacy Research admin-decision RPC is an intentionally disabled
-- compatibility stub. It always raises
-- RESEARCH_ADMIN_RECORD_REQUIRES_VERIFIED_AUTHORITY_ID and has no database
-- object dependencies. Remove direct API execution rather than exposing a
-- callable SECURITY DEFINER endpoint that can never succeed.
do $migration$
begin
  if to_regprocedure(
    'public.research_governance_record_admin_decision(uuid,text,text,text,text,text,text,jsonb,date,date)'
  ) is not null then
    revoke execute on function public.research_governance_record_admin_decision(
      uuid,text,text,text,text,text,text,jsonb,date,date
    ) from public, anon, authenticated, service_role;
  end if;
end
$migration$;
