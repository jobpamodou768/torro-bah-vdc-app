-- Runtime EXECUTE ACL checks for Research governance and delegated-authority RPCs.
-- Run after the administrative authority migrations.
do $acl$
declare
 v_signature text;
 v_function regprocedure;
 v_public_api text[] := array[
  'public.research_governance_create(uuid,text,text,text,text,jsonb,date,date)',
  'public.research_governance_submit(uuid,uuid)',
  'public.research_governance_endorse(uuid,uuid,text)',
  'public.research_governance_reject(uuid,uuid,text)',
  'public.research_governance_record_admin_decision(uuid,text,text,text,text,text,text,jsonb,date,date)',
  'public.research_governance_authority_propose(uuid,uuid,text,text,text,date,date)',
  'public.research_governance_authority_decide(uuid,uuid,boolean,text)',
  'public.research_governance_authority_revoke(uuid,uuid,text)',
  'public.research_governance_record_admin_decision_v2(uuid,uuid,text,text,text,text,jsonb,date,date)'
 ];
 v_internal text[] := array[
  'public.research_governance_reject_event_mutation()',
  'public.research_governance_authority_event_immutable()'
 ];
begin
 foreach v_signature in array v_public_api loop
  v_function:=to_regprocedure(v_signature);
  if v_function is null then raise exception 'Expected governance RPC is missing: %',v_signature; end if;
  if has_function_privilege('anon',v_function,'EXECUTE') then
   raise exception 'Anonymous role can execute governance RPC: %',v_signature;
  end if;
  if not has_function_privilege('authenticated',v_function,'EXECUTE') then
   raise exception 'Authenticated role cannot execute governance RPC: %',v_signature;
  end if;
 end loop;
 foreach v_signature in array v_internal loop
  v_function:=to_regprocedure(v_signature);
  if v_function is null then raise exception 'Expected governance internal function is missing: %',v_signature; end if;
  if has_function_privilege('anon',v_function,'EXECUTE')
   or has_function_privilege('authenticated',v_function,'EXECUTE') then
   raise exception 'Governance trigger function is directly executable by an API role: %',v_signature;
  end if;
 end loop;
end
$acl$;
