-- Disposable PostgreSQL 17 lifecycle integration checks; synthetic records only.
-- Runs after research-postgres-assertions.sql has created test users and VDCs.
set role authenticated;
select set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',false);
select set_config('app.test_allowed_vdc','20000000-0000-4000-8000-000000000002',false);
select set_config('app.test_allowed_permissions','manage_external_statistics',false);

do $external_lifecycle$
declare
  v_vdc uuid := '20000000-0000-4000-8000-000000000002';
  v_other_vdc uuid := '21000000-0000-4000-8000-000000000021';
  v_source uuid;
  v_observation uuid;
  v_returned uuid;
  v_revision uuid;
  v_status text;
begin
  v_source := public.research_external_register_source(
    v_vdc,'EXT-LIFECYCLE-RUNTIME','Synthetic statistical publisher',
    'Synthetic lifecycle source','official_statistical_agency','public_report_table',
    'https://example.invalid/lifecycle-source',null,'Synthetic test terms',null,
    'annual','Synthetic national coverage','Synthetic test only'
  );

  perform public.research_external_update_source_metadata(
    v_vdc,v_source,'Synthetic statistical publisher','Synthetic lifecycle source',
    'official_statistical_agency','public_report_table',
    'https://example.invalid/lifecycle-source',null,'Synthetic test terms',null,
    'annual','Synthetic national coverage','Synthetic test only',true
  );
  if not exists (
    select 1 from public.research_external_sources
    where id=v_source and last_checked_by='10000000-0000-4000-8000-000000000001'
      and last_checked_at is not null
  ) then raise exception 'Source verification stamp was not recorded'; end if;

  perform public.research_external_transition_source(
    v_vdc,v_source,'active','Synthetic source activation for runtime test'
  );

  v_observation := public.research_external_submit_observation(
    v_vdc,v_source,'EXT-POP-TEST','Synthetic population indicator',
    'Synthetic definition','12',12,'persons',null,null,
    'district','Lower Baddib District','Lower Baddib District',null,
    date '2025-01-01',date '2025-12-31','2025',date '2026-02-01',
    'official_census','Synthetic methodology',null,null,
    'Table 1','Synthetic caveat',null,'context_only',null
  );

  perform public.research_external_set_comparison_metadata(
    v_vdc,v_observation,'persons',1,'annual','All usual residents of Lower Baddib District','census_de_jure_household_v1'
  );

  -- The creator cannot review their own submission.
  begin
    perform public.research_external_begin_review(v_vdc,v_observation);
    raise exception 'Creator was allowed to review their own external observation';
  exception when insufficient_privilege then null;
  end;

  -- A different VDC cannot operate on this source even with the manager capability name.
  begin
    perform public.research_external_transition_source(
      v_other_vdc,v_source,'archived','Cross-tenant attempt'
    );
    raise exception 'Cross-VDC source transition was accepted';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub','11000000-0000-4000-8000-000000000011',true);
  perform set_config('app.test_allowed_permissions','review_external_statistics',true);
  perform public.research_external_begin_review(v_vdc,v_observation);
  perform public.research_external_complete_review(
    v_vdc,v_observation,'Synthetic provenance and methodology review passed'
  );

  -- The reviewer cannot approve the record they reviewed.
  perform set_config('app.test_allowed_permissions','approve_external_statistics',true);
  begin
    perform public.research_external_approve_observation(v_vdc,v_observation);
    raise exception 'Reviewer was allowed to approve their own review';
  exception when insufficient_privilege then null;
  end;

  perform set_config('request.jwt.claim.sub','12000000-0000-4000-8000-000000000012',true);
  perform public.research_external_approve_observation(v_vdc,v_observation);
  if not exists (
    select 1 from public.research_external_observations
    where id=v_observation and workflow_status='approved'
      and reviewed_by='11000000-0000-4000-8000-000000000011'
      and approved_by='12000000-0000-4000-8000-000000000012'
  ) then raise exception 'External observation approval or actor separation failed'; end if;

  -- A returned observation must be corrected as a new linked revision.
  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
  perform set_config('app.test_allowed_permissions','manage_external_statistics',true);
  v_returned := public.research_external_submit_observation(
    v_vdc,v_source,'EXT-POP-RETURN','Synthetic returned indicator',
    'Synthetic definition','10',10,'persons',null,null,
    'district','Lower Baddib District',null,null,
    date '2025-01-01',date '2025-12-31','2025',date '2026-02-01',
    'official_census','Synthetic methodology',null,null,
    'Table 2','Synthetic caveat',null,'context_only',null
  );
  perform set_config('request.jwt.claim.sub','11000000-0000-4000-8000-000000000011',true);
  perform set_config('app.test_allowed_permissions','review_external_statistics',true);
  perform public.research_external_begin_review(v_vdc,v_returned);
  perform public.research_external_return_observation(
    v_vdc,v_returned,'Synthetic correction requested'
  );

  begin
    perform public.research_external_begin_review(v_vdc,v_returned);
    raise exception 'Returned observation was incorrectly reopened without a revision';
  exception when object_not_in_prerequisite_state then null;
  end;

  perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
  perform set_config('app.test_allowed_permissions','manage_external_statistics',true);
  v_revision := public.research_external_submit_observation(
    v_vdc,v_source,'EXT-POP-RETURN','Synthetic returned indicator',
    'Corrected synthetic definition','11',11,'persons',null,null,
    'district','Lower Baddib District',null,null,
    date '2025-01-01',date '2025-12-31','2025',date '2026-02-01',
    'official_census','Corrected synthetic methodology',null,null,
    'Table 2 revised','Synthetic caveat',null,'context_only',v_returned
  );
  if not exists (
    select 1 from public.research_external_observations
    where id=v_revision and supersedes_observation_id=v_returned
      and revision_number=2 and workflow_status='submitted'
  ) then raise exception 'Corrected external observation was not stored as linked revision 2'; end if;

  select count(*)::text into v_status
  from public.research_external_statistics_events
  where vdc_id=v_vdc and (source_id=v_source or observation_id in (v_observation,v_returned,v_revision));
  if v_status::integer < 10 then
    raise exception 'Expected source and observation lifecycle audit events; found %',v_status;
  end if;
end
$external_lifecycle$;
reset role;

-- Unprivileged members cannot see unapproved external observations. Auditors may
-- inspect the register and event history but cannot mutate/archive observations.
set role authenticated;
select set_config('request.jwt.claim.sub','15000000-0000-4000-8000-000000000015',false);
select set_config('app.test_allowed_vdc','20000000-0000-4000-8000-000000000002',false);
select set_config('app.test_allowed_permissions','',false);
do $external_visibility$
declare v_count integer;
begin
 select count(*) into v_count from public.research_external_observations
 where vdc_id='20000000-0000-4000-8000-000000000002';
 if v_count<>0 then raise exception 'Unauthorised member can see external observations'; end if;

 perform set_config('request.jwt.claim.sub','14000000-0000-4000-8000-000000000014',true);
 perform set_config('app.test_allowed_permissions','audit_research_history',true);
 select count(*) into v_count from public.research_external_statistics_events
 where vdc_id='20000000-0000-4000-8000-000000000002';
 if v_count<10 then raise exception 'Auditor cannot inspect external statistics event history'; end if;

 begin
  perform public.research_external_archive_observation(
   '20000000-0000-4000-8000-000000000002',
   (select id from public.research_external_observations
    where indicator_code='EXT-POP-TEST' and vdc_id='20000000-0000-4000-8000-000000000002'),
   'Auditor-only archive attempt'
  );
  raise exception 'Audit-only user was allowed to archive an observation';
 exception when insufficient_privilege then null;
 end;
end
$external_visibility$;
reset role;

-- Owner-level checks confirm lifecycle RPCs have no anonymous execution and
-- authenticated-only grants, SECURITY DEFINER and an empty search_path.
do $external_rpc_security$
declare v_name text; v_oid regprocedure; v_config text[];
begin
 foreach v_name in array array[
  'public.research_external_register_source(uuid,text,text,text,text,text,text,text,text,text,text,text,text)',
  'public.research_external_transition_source(uuid,uuid,text,text)',
  'public.research_external_update_source_metadata(uuid,uuid,text,text,text,text,text,text,text,text,text,text,text,boolean)',
  'public.research_external_submit_observation(uuid,uuid,text,text,text,text,numeric,text,numeric,numeric,text,text,text,text,date,date,text,date,text,text,text,text,text,text,text,text,uuid)',
  'public.research_external_begin_review(uuid,uuid)',
  'public.research_external_return_observation(uuid,uuid,text)',
  'public.research_external_complete_review(uuid,uuid,text)',
  'public.research_external_approve_observation(uuid,uuid)',
  'public.research_external_reject_observation(uuid,uuid,text)',
  'public.research_external_archive_observation(uuid,uuid,text)'
 ] loop
  v_oid:=v_name::regprocedure;
  select p.proconfig into v_config from pg_proc p where p.oid=v_oid;
  if not exists(select 1 from pg_proc p where p.oid=v_oid and p.prosecdef) then
   raise exception 'External statistics RPC is not SECURITY DEFINER: %',v_name;
  end if;
  if not coalesce(v_config @> array['search_path=""'],false) then
   raise exception 'External statistics RPC lacks empty search_path: %',v_name;
  end if;
  if not has_function_privilege('authenticated',v_oid,'EXECUTE')
   or has_function_privilege('anon',v_oid,'EXECUTE')
   or exists(
    select 1 from pg_proc fp, lateral aclexplode(coalesce(fp.proacl,acldefault('f',fp.proowner))) acl
    where fp.oid=v_oid and acl.grantee=0 and acl.privilege_type='EXECUTE'
   ) then
   raise exception 'External statistics RPC grants are incorrect: %',v_name;
  end if;
 end loop;
end
$external_rpc_security$;
select 'external statistics lifecycle PostgreSQL runtime checks passed' as result;
