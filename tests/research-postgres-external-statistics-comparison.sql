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

-- Expanded adversarial matrix. Owner-level fixture mutations are confined to
-- this disposable PostgreSQL database; the comparison RPC still evaluates the
-- authenticated actor and VDC permission context set above.
create or replace function pg_temp.assert_pair_blocked(
 p_vdc uuid,p_left uuid,p_right uuid,p_expected_issue text
) returns void language plpgsql as $assert$
declare v_allowed boolean; v_issues text[];
begin
 select c.comparison_allowed,c.issue_codes into v_allowed,v_issues
 from public.research_external_check_pairwise_comparability(p_vdc,p_left,p_right) c;
 if v_allowed is distinct from false or not (p_expected_issue=any(coalesce(v_issues,array[]::text[]))) then
  raise exception 'Expected comparison block issue %, got allowed=% issues=%',
   p_expected_issue,v_allowed,v_issues;
 end if;
end
$assert$;

do $comparison_adversarial$
declare
 v_vdc uuid:='20000000-0000-4000-8000-000000000002';
 v_other_vdc uuid:='21000000-0000-4000-8000-000000000021';
 v_left uuid;
 v_right uuid;
 v_metadata_locked boolean:=false;\n v_name text;
begin
 select id into v_right from public.research_external_observations
  where vdc_id=v_vdc and indicator_code='EXT-POP-TEST'
   and workflow_status='approved'
  order by created_at desc limit 1;
 select id into v_left from public.research_external_observations
  where vdc_id=v_vdc and indicator_code='EXT-POP-TEST'
   and workflow_status='approved' and id<>v_right
  order by created_at asc limit 1;
 if v_left is null or v_right is null then
  raise exception 'Two approved synthetic comparison observations are required';
 end if;

 -- Same record cannot be compared with itself.
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_left,'SAME_OBSERVATION');

 -- Indicator identity and definition must match exactly.
 update public.research_external_observations set indicator_definition='Different synthetic definition'
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'INDICATOR_DEFINITION_MISMATCH_OR_MISSING');
 update public.research_external_observations set indicator_definition=(select indicator_definition from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set indicator_code='EXT-OTHER-INDICATOR'
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'INDICATOR_DEFINITION_MISMATCH_OR_MISSING');
 update public.research_external_observations set indicator_code=(select indicator_code from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set indicator_definition=null
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'INDICATOR_DEFINITION_MISMATCH_OR_MISSING');
 update public.research_external_observations set indicator_definition=(select indicator_definition from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 -- Unit identity and scale are not inferred or converted.
 update public.research_external_observations set canonical_unit_code='synthetic_other_unit'
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'UNIT_OR_SCALE_MISMATCH_OR_MISSING');
 update public.research_external_observations set canonical_unit_code=(select canonical_unit_code from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set unit_scale=2
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'UNIT_OR_SCALE_MISMATCH_OR_MISSING');
 update public.research_external_observations set unit_scale=(select unit_scale from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set unit_scale=null
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'UNIT_OR_SCALE_MISMATCH_OR_MISSING');
 update public.research_external_observations set unit_scale=(select unit_scale from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set canonical_unit_code=null
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'UNIT_OR_SCALE_MISMATCH_OR_MISSING');
 update public.research_external_observations set canonical_unit_code=(select canonical_unit_code from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 -- Geography level, code and normalized name must be compatible.
 update public.research_external_observations set geography_level='region'
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'GEOGRAPHY_MISMATCH_OR_UNVERIFIED');
 update public.research_external_observations set geography_level=(select geography_level from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set geography_code='SYNTH-GEO-A'
  where id=v_left and vdc_id=v_vdc;
 update public.research_external_observations set geography_code='SYNTH-GEO-B'
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'GEOGRAPHY_MISMATCH_OR_UNVERIFIED');
 update public.research_external_observations set geography_code=null
  where id in (v_left,v_right) and vdc_id=v_vdc;

 update public.research_external_observations set normalized_geography_name='Different synthetic district'
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'GEOGRAPHY_MISMATCH_OR_UNVERIFIED');
 update public.research_external_observations set normalized_geography_name=(select normalized_geography_name from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set normalized_geography_name=null
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'GEOGRAPHY_MISMATCH_OR_UNVERIFIED');
 update public.research_external_observations set normalized_geography_name=(select normalized_geography_name from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 -- Period type and both exact period boundaries are mandatory.
 update public.research_external_observations set reference_period_type='interval'
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'REFERENCE_PERIOD_MISMATCH_OR_MISSING');
 update public.research_external_observations set reference_period_type=(select reference_period_type from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set reference_period_type=null
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'REFERENCE_PERIOD_MISMATCH_OR_MISSING');
 update public.research_external_observations set reference_period_type=(select reference_period_type from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set reference_period_start=date '2024-01-01'
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'REFERENCE_PERIOD_MISMATCH_OR_MISSING');
 update public.research_external_observations set reference_period_start=(select reference_period_start from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set reference_period_start=null
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'REFERENCE_PERIOD_MISMATCH_OR_MISSING');
 update public.research_external_observations set reference_period_start=(select reference_period_start from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set reference_period_end=null
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'REFERENCE_PERIOD_MISMATCH_OR_MISSING');
 update public.research_external_observations set reference_period_end=(select reference_period_end from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 -- Population, evidence basis, methodology and local relevance are strict gates.
 update public.research_external_observations set target_population='Different synthetic population'
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'TARGET_POPULATION_MISMATCH_OR_MISSING');
 update public.research_external_observations set target_population=(select target_population from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set target_population=null
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'TARGET_POPULATION_MISMATCH_OR_MISSING');
 update public.research_external_observations set target_population=(select target_population from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set evidence_type='administrative_statistic'
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'EVIDENCE_BASIS_MISMATCH');
 update public.research_external_observations set evidence_type=(select evidence_type from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set methodology_code='different_methodology_v1'
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'METHODOLOGY_MISMATCH_OR_MISSING');
 update public.research_external_observations set methodology_code=(select methodology_code from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set methodology_code=null
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'METHODOLOGY_MISMATCH_OR_MISSING');
 update public.research_external_observations set methodology_code=(select methodology_code from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 update public.research_external_observations set local_relevance='not_applicable'
  where id=v_right and vdc_id=v_vdc;
 perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'LOCAL_RELEVANCE_MISMATCH');
 update public.research_external_observations set local_relevance=(select local_relevance from public.research_external_observations where id=v_left)
  where id=v_right and vdc_id=v_vdc;

 -- Every non-approved workflow state must block comparison, not only submitted.
 foreach v_name in array array['draft','submitted','under_review','returned','pending_approval','rejected','archived'] loop
  update public.research_external_observations set workflow_status=v_name
   where id=v_right and vdc_id=v_vdc;
  perform pg_temp.assert_pair_blocked(v_vdc,v_left,v_right,'OBSERVATIONS_NOT_BOTH_APPROVED');
 end loop;
 update public.research_external_observations set workflow_status='approved'
  where id=v_right and vdc_id=v_vdc;

 -- Metadata is locked once the record has entered review.
 begin
  perform public.research_external_set_comparison_metadata(
   v_vdc,v_right,'persons',1,'annual','All usual residents of Lower Baddib District','census_de_jure_household_v1'
  );
 exception when object_not_in_prerequisite_state then
  v_metadata_locked:=true;
 end;
 if not v_metadata_locked then
  raise exception 'Comparison metadata was mutable after review/approval';
 end if;

 -- Cross-VDC identifiers must fail closed without exposing whether the row exists.
 begin
  perform * from public.research_external_check_pairwise_comparability(v_other_vdc,v_left,v_right);
  raise exception 'Cross-VDC comparison unexpectedly succeeded';
 exception when insufficient_privilege or no_data_found then null;
 end;

 -- A VDC member without an allowed research permission cannot call the gate.
 perform set_config('app.test_allowed_permissions','',true);
 begin
  perform * from public.research_external_check_pairwise_comparability(v_vdc,v_left,v_right);
  raise exception 'Unauthorised actor was allowed to compare observations';
 exception when insufficient_privilege then null;
 end;
 perform set_config('app.test_allowed_permissions','manage_external_statistics',true);

 -- The unmodified approved positive-control pair must still pass.
 if not exists (
  select 1 from public.research_external_check_pairwise_comparability(v_vdc,v_left,v_right)
  where comparison_allowed and cardinality(issue_codes)=0
 ) then raise exception 'Positive-control pair failed after adversarial tests'; end if;
end
$comparison_adversarial$;


-- Direct tenant-isolation checks for the external-statistics register.
-- The synthetic VDC B actor must not read VDC A's source, observation or event rows.
set role authenticated;
select set_config('request.jwt.claim.sub','21000000-0000-4000-8000-000000000021',false);
select set_config('app.test_allowed_vdc','21000000-0000-4000-8000-000000000021',false);
select set_config('app.test_allowed_permissions','manage_external_statistics',false);
do $external_tenant_rls$
declare v_count integer;
begin
 select count(*) into v_count from public.research_external_sources
  where vdc_id='20000000-0000-4000-8000-000000000002';
 if v_count<>0 then raise exception 'VDC B can read VDC A external source rows'; end if;

 select count(*) into v_count from public.research_external_observations
  where vdc_id='20000000-0000-4000-8000-000000000002';
 if v_count<>0 then raise exception 'VDC B can read VDC A external observation rows'; end if;

 select count(*) into v_count from public.research_external_statistics_events
  where vdc_id='20000000-0000-4000-8000-000000000002';
 if v_count<>0 then raise exception 'VDC B can read VDC A external statistics events'; end if;

 begin
  insert into public.research_external_sources(vdc_id,source_code,publisher,title,source_type,access_classification)
  values ('20000000-0000-4000-8000-000000000002','CROSS-TENANT-DIRECT-INSERT',
   'Synthetic publisher','Synthetic publication','other_documented_source','public_report_table');
  raise exception 'VDC B inserted a VDC A external source directly';
 exception when insufficient_privilege then null;
 end;

 begin
  update public.research_external_observations
   set quality_notes='unauthorised cross-tenant mutation'
   where vdc_id='20000000-0000-4000-8000-000000000002';
  raise exception 'VDC B updated VDC A external observations directly';
 exception when insufficient_privilege then null;
 end;
end
$external_tenant_rls$;
reset role;

select 'external statistics comparison PostgreSQL runtime checks passed' as result;
