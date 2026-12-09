-- Verify RLS policies expose a delegate's own authority and related events.
do $test$
declare authority_policy text; event_policy text;
begin
 select qual into authority_policy from pg_policies
 where schemaname='public' and tablename='research_governance_authorities'
 and policyname='research_governance_authorities_read';
 select qual into event_policy from pg_policies
 where schemaname='public' and tablename='research_governance_authority_events'
 and policyname='research_governance_authority_events_read';
 if authority_policy is null or position('delegated_to' in authority_policy)=0
   or position('auth.uid()' in authority_policy)=0 then
   raise exception 'Delegate self-read policy missing or incomplete';
 end if;
 if event_policy is null or position('research_governance_authorities' in event_policy)=0
   or position('delegated_to' in event_policy)=0 then
   raise exception 'Delegate authority-event self-read policy missing or incomplete';
 end if;
end
$test$;
