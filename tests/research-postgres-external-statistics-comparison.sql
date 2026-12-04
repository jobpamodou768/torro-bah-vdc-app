-- Disposable PostgreSQL runtime checks for strict pairwise comparability.
-- Requires external lifecycle fixtures and comparison RPC draft.
set role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false);
select set_config('app.test_allowed_vdc','20000000-0000-4000-8000-000000000002',false);
select set_config('app.test_allowed_permissions','manage_external_statistics',false);

do $comparison_runtime$
declare
 v_vdc uuid:='20000000-0000-4000-8000-000000000002';
 v_source uuid;
 v_second uuid;
 v_allowed boolean;
 v_issues text[];
begin
 select id into v_source from public.research_external_sources
  where vdc_id=v_vdc and source_code='EXT-LIFECYCLE-RUNTIME';
 if v_source is null then raise exception 'External lifecycle fixture source is missing'; end if;

 v_second:=public.research_external_submit_observation(
  v_vdc,v_source,'EXT-POP-TEST','Synthetic population indicator',
  'Synthetic definition','15',15,'persons',null,null,
  'district','Lower Baddib District','Lower Baddib District',null,
  date '2025-01-01',date '2025-12-31','2025',date '2026-02-01',
  'official_census','Synthetic methodology',null,null,
  'Table 1 second row','Synthetic caveat',null,'context_only',null
 );
 perform public.research_external_set_comparison_metadata(
  v_vdc,v_second,'persons',1,'annual','All usual residents of Lower Baddib District','census_de_jure_household_v1'
 );

 perform set_config('request.jwt.claim.sub','11000000-0000-4000-8000-000000000011',true);
 perform set_config('app.test_allowed_permissions','review_external_statistics',true);
 perform public.research_external_begin_review(v_vdc,v_second);
 perform public.research_external_complete_review(v_vdc,v_second,'Synthetic comparison fixture reviewed');

 perform set_config('request.jwt.claim.sub','12000000-0000-4000-8000-000000000012',true);
 perform set_config('app.test_allowed_permissions','approve_external_statistics',true);
 perform public.research_external_approve_observation(v_vdc,v_second);

 select c.comparison_allowed,c.issue_codes into v_allowed,v_issues
 from public.research_external_check_pairwise_comparability(
  v_vdc,
  (select id from public.research_external_observations where indicator_code='EXT-POP-TEST' and workflow_status='approved' and id<>v_second),
  v_second
 ) c;
 if v_allowed is distinct from true or cardinality(v_issues)<>0 then
  raise exception 'Matching approved observations should pass strict comparison gate: %',v_issues;
 end if;

 select c.comparison_allowed,c.issue_codes into v_allowed,v_issues
 from public.research_external_check_pairwise_comparability(
  v_vdc,
  (select id from public.research_external_observations where indicator_code='EXT-POP-TEST' and workflow_status='approved' and id<>v_second),
  (select id from public.research_external_observations where indicator_code='EXT-POP-RETURN' and workflow_status='returned')
 ) c;
 if v_allowed is distinct from false
  or not ('OBSERVATIONS_NOT_BOTH_APPROVED'=any(v_issues))
  or not ('UNIT_OR_SCALE_MISMATCH_OR_MISSING'=any(v_issues)) then
  raise exception 'Unapproved or incomplete observation was not blocked with explicit reasons: %',v_issues;
 end if;
end
$comparison_runtime$;
reset role;

-- Metadata setter and comparison gate must be authenticated-only SECURITY DEFINER RPCs.
do $comparison_rpc_security$
declare v_name text; v_oid regprocedure; v_config text[];
begin
 foreach v_name in array array[
  'public.research_external_set_comparison_metadata(uuid,uuid,text,numeric,text,text,text)',
  'public.research_external_check_pairwise_comparability(uuid,uuid,uuid)'
 ] loop
  v_oid:=v_name::regprocedure;
  select p.proconfig into v_config from pg_proc p where p.oid=v_oid;
  if not exists(select 1 from pg_proc p where p.oid=v_oid and p.prosecdef) then
   raise exception 'Comparison RPC is not SECURITY DEFINER: %',v_name;
  end if;
  if not coalesce(v_config @> array['search_path=""'],false) then
   raise exception 'Comparison RPC lacks empty search_path: %',v_name;
  end if;
  if not has_function_privilege('authenticated',v_oid,'EXECUTE')
   or has_function_privilege('anon',v_oid,'EXECUTE')
   or exists(select 1 from pg_proc fp,lateral aclexplode(coalesce(fp.proacl,acldefault('f',fp.proowner))) acl
    where fp.oid=v_oid and acl.grantee=0 and acl.privilege_type='EXECUTE') then
   raise exception 'Comparison RPC execute grants are incorrect: %',v_name;
  end if;
 end loop;
end
$comparison_rpc_security$;
select 'external statistics comparison PostgreSQL runtime checks passed' as result;
