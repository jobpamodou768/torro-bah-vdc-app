-- Verify delegate-only RLS visibility for delegated authority.
begin;
set local role authenticated;
do $test$
declare
 v_vdc uuid := '20000000-0000-4000-8000-000000000002';
 v_delegate uuid := '1a000000-0000-4000-8000-000000000011';
 v_authority uuid;
 v_count integer;
begin
 perform set_config('request.jwt.claim.sub',v_delegate::text,true);
 select id into v_authority from public.research_governance_authorities
 where vdc_id=v_vdc and delegated_to=v_delegate
 order by created_at desc limit 1;
 if v_authority is null then raise exception 'Delegate cannot read their own authority'; end if;
 select count(*) into v_count from public.research_governance_authority_events
 where authority_id=v_authority and vdc_id=v_vdc;
 if v_count<1 then raise exception 'Delegate cannot read own authority audit events'; end if;
end
$test$;
reset role;
rollback;
