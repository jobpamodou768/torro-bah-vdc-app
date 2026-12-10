-- Indicator catalogue authoring/review RPC runtime tests.
-- CI-only synthetic grants; production migration deliberately assigns no officer roles.
begin;
insert into public.role_permissions(role_id,permission_id)
select r.id,p.id from public.roles r join public.permissions p
 on p.permission_code='manage_research_indicators'
where r.role_code='secretary_general'
on conflict do nothing;
insert into public.role_permissions(role_id,permission_id)
select r.id,p.id from public.roles r join public.permissions p
 on p.permission_code='review_research_indicators'
where r.role_code='chairperson'
on conflict do nothing;

set local role authenticated;
do $test$
declare
 v_vdc uuid:='20000000-0000-4000-8000-000000000002';
 v_sg uuid:='10000000-0000-4000-8000-000000000001';
 v_chair uuid:='12000000-0000-4000-8000-000000000012';
 v_study uuid; v_instrument uuid; v_version uuid; v_revision uuid; v_revision_rejected uuid;
 v_instrument_digest text; v_definition_digest text; v_status text; v_count integer;
 v_validation jsonb; v_detail text; v_invalid_binding uuid; v_retired timestamptz;
 v_schema jsonb:='[
  {"id":"water_reliability","label":"Is water reliably available?","type":"boolean","required":true},
  {"id":"water_source","label":"What is the household main water source?","type":"single_choice","required":true,"options":["piped","well","borehole"]}
 ]'::jsonb;
 v_disagg jsonb:='["sex","community"]'::jsonb;
 v_missing jsonb:='{"missing":"exclude","refused":"exclude","not_applicable":"exclude"}'::jsonb;
 v_quality jsonb:='{"minimum_valid_denominator":10}'::jsonb;
 v_disclosure jsonb:='{"small_cell_suppression":true,"minimum_cell_size":5}'::jsonb;
 v_formula jsonb:='{"operation":"ratio","scale":100,"rounding":"one_decimal"}'::jsonb;
begin
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_study:=public.research_create_study(v_vdc,'IND-WF-CI','Indicator workflow synthetic study',
  'Synthetic CI study for indicator catalogue authoring and approval.',null,null,null);
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_approve_study(v_vdc,v_study);

 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_instrument:=public.research_create_instrument(v_vdc,v_study,'IND-WF-01','1.0',
  'Synthetic indicator questionnaire','Synthetic questionnaire for indicator workflow CI.',v_schema);
 perform public.research_submit_instrument(v_vdc,v_instrument);
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_decide_instrument(v_vdc,v_instrument,'approve','Synthetic CI approval.');
 select content_digest into v_instrument_digest from public.research_instruments where id=v_instrument;
 select count(*) into v_count from public.research_instruments where id=v_instrument and vdc_id=v_vdc;
 if v_count<>1 then raise exception 'Indicator author cannot read the approved instrument needed for source binding'; end if;

 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_version:=public.research_indicator_create_draft(
  v_vdc,'WATER_RELIABILITY','Households with reliable water','water',
  'Share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.',
  'Households with a valid answer to the water reliability question.',
  'Households in the VDC covered by the approved study.','annual','vdc',
  v_disagg,v_missing,v_quality,v_disclosure,'METHOD-WATER-01',v_formula
 );
 perform public.research_indicator_bind_source(v_vdc,v_version,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','numerator');
 perform public.research_indicator_bind_source(v_vdc,v_version,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','denominator');

 -- Arbitrary executable formula keys must be rejected.
 begin
  perform public.research_indicator_create_draft(
   v_vdc,'BAD_FORMULA','Invalid formula test','water','Synthetic invalid formula definition.',
   'count','Count of cases.',null,'All households.','annual','vdc',
   '[]'::jsonb,'{}'::jsonb,'{}'::jsonb,'{}'::jsonb,null,'{"sql":"select 1"}'::jsonb
  );
  raise exception 'Executable SQL formula input was accepted';
 exception when sqlstate '22023' then null; end;

 -- Layer A validation must pass for a complete, exact-source draft.
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if coalesce((v_validation->>'valid')::boolean,false) is not true
  or v_validation->>'status'<>'pass' then
  raise exception 'Valid synthetic indicator did not pass metadata checks: %',v_validation;
 end if;
 if v_validation->>'candidate_digest' !~ '^[0-9a-f]\{64\}
 select definition_digest into v_definition_digest from public.research_indicator_versions where id=v_version;
 if v_definition_digest is null or v_definition_digest !~ '^[0-9a-f]{64}$' then
  raise exception 'Submitted indicator digest is missing or invalid';
 end if;

 -- A creator cannot decide their own submission, including when capabilities overlap.
 reset role;
 insert into public.role_permissions(role_id,permission_id)
 select r.id,p.id from public.roles r join public.permissions p
  on p.permission_code='review_research_indicators'
 where r.role_code='secretary_general'
 on conflict do nothing;
 set local role authenticated;
 begin
  perform public.research_indicator_decide(v_vdc,v_version,'approve','Self-review attempt.');
  raise exception 'Creator with overlapping permissions self-approved indicator';
 exception when insufficient_privilege then null; end;
 reset role;
 delete from public.role_permissions rp using public.roles r,public.permissions p
 where rp.role_id=r.id and rp.permission_id=p.id
  and r.role_code='secretary_general' and p.permission_code='review_research_indicators';
 set local role authenticated;

 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_indicator_decide(v_vdc,v_version,'approve','Independent technical review completed.');
 select status into v_status from public.research_indicator_versions where id=v_version;
 if v_status<>'approved' then raise exception 'Independent approval did not transition version'; end if;

 -- Revision creates a new draft, retains lineage and does not silently copy source bindings.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_revision:=public.research_indicator_create_revision(v_vdc,v_version);
 select count(*) into v_count from public.research_indicator_versions
 where id=v_revision and supersedes_version_id=v_version and version_no=2 and status='draft';
 if v_count<>1 then raise exception 'New revision lineage or draft state is invalid'; end if;
 select count(*) into v_count from public.research_indicator_source_bindings where indicator_version_id=v_revision;
 if v_count<>0 then raise exception 'Revision unexpectedly copied source bindings'; end if;

 perform public.research_indicator_update_draft(
  v_vdc,v_revision,'Households with reliable water access - revised','water',
  'Revised share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.',
  'Households with a valid answer to the water reliability question.',
  'Households in the VDC covered by the approved study.','annual','vdc',
  v_disagg,v_missing,v_quality,v_disclosure,'METHOD-WATER-02',v_formula
 );
 perform public.research_indicator_bind_source(v_vdc,v_revision,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','numerator');
 perform public.research_indicator_bind_source(v_vdc,v_revision,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','denominator');
 perform public.research_indicator_submit(v_vdc,v_revision);

 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_indicator_decide(v_vdc,v_revision,'approve','Revised indicator passed independent technical review.');

 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_revision_rejected:=public.research_indicator_create_revision(v_vdc,v_revision);
 perform public.research_indicator_bind_source(v_vdc,v_revision_rejected,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','numerator');
 perform public.research_indicator_bind_source(v_vdc,v_revision_rejected,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','denominator');
 perform public.research_indicator_submit(v_vdc,v_revision_rejected);

 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_indicator_decide(v_vdc,v_revision_rejected,'reject','Further methodology evidence is required.');
 perform public.research_indicator_retire(v_vdc,v_version,'Superseded by revised indicator version.');
 select retired_at into v_retired from public.research_indicator_definitions where id=(select indicator_id from public.research_indicator_versions where id=v_version);
 if v_retired is not null then raise exception 'Retiring an older version retired an indicator that still has another approved version'; end if;
 perform public.research_indicator_retire(v_vdc,v_revision,'Indicator family retired after independent review.');
 select retired_at into v_retired from public.research_indicator_definitions where id=(select indicator_id from public.research_indicator_versions where id=v_version);
 if v_retired is null then raise exception 'Indicator definition was not retired after its final approved version was retired'; end if;

 select count(*) into v_count from public.research_indicator_events
 where vdc_id=v_vdc and indicator_id in (
  select indicator_id from public.research_indicator_versions where id in (v_version,v_revision)
 );
 if v_count<8 then raise exception 'Indicator lifecycle event history is incomplete'; end if;

 if to_regclass('public.research_responses') is not null
  or to_regclass('public.research_respondent_responses') is not null
  or to_regprocedure('public.research_submit_response(uuid,uuid,uuid,jsonb)') is not null then
  raise exception 'Respondent-response storage or submission endpoint must not exist';
 end if;
end
$test$;
rollback;
 then
  raise exception 'Metadata validator did not return a pinned candidate digest';
 end if;

 -- Unsupported formula operations are reported and block submission at the database boundary.
 perform public.research_indicator_update_draft(
  v_vdc,v_version,'Households with reliable water','water',
  'Share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.',
  'Households with a valid answer to the water reliability question.',
  'Households in the VDC covered by the approved study.','annual','vdc',
  v_disagg,v_missing,v_quality,v_disclosure,'METHOD-WATER-01','{"operation":"execute"}'::jsonb
 );
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if coalesce((v_validation->>'valid')::boolean,true) is not false
  or not (v_validation->'findings' @> '[{"code":"formula_operation_unsupported","severity":"block"}]'::jsonb) then
  raise exception 'Unsupported formula operation was not blocked: %',v_validation;
 end if;
 begin
  perform public.research_indicator_submit(v_vdc,v_version);
  raise exception 'Submission accepted an unsupported formula operation';
 exception when sqlstate '22023' then
  get stacked diagnostics v_detail=message_text;
  if v_detail<>'INDICATOR_DRAFT_QUALITY_VALIDATION_FAILED' then raise; end if;
 end;

 -- Missing, refused and not-applicable states must be represented separately.
 perform public.research_indicator_update_draft(
  v_vdc,v_version,'Households with reliable water','water',
  'Share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.',
  'Households with a valid answer to the water reliability question.',
  'Households in the VDC covered by the approved study.','annual','vdc',
  v_disagg,'{"missing":"exclude","refused":"exclude"}'::jsonb,
  v_quality,v_disclosure,'METHOD-WATER-01',v_formula
 );
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if coalesce((v_validation->>'valid')::boolean,true) is not false
  or not (v_validation->'findings' @> '[{"code":"missing_states_not_distinct","severity":"block"}]'::jsonb) then
  raise exception 'Missing/refused/not-applicable distinction was not enforced: %',v_validation;
 end if;

 -- A source ID that does not occur exactly once in the approved instrument is blocked.
 v_invalid_binding:=public.research_indicator_bind_source(
  v_vdc,v_version,v_instrument,v_study,'1.0',v_instrument_digest,'unknown_question_id','context'
 );
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if coalesce((v_validation->>'valid')::boolean,true) is not false
  or not (v_validation->'findings' @> '[{"code":"source_lineage_invalid","severity":"block"}]'::jsonb) then
  raise exception 'Unknown questionnaire question ID was not blocked: %',v_validation;
 end if;
 perform public.research_indicator_unbind_source(v_vdc,v_invalid_binding);

 -- Restore the valid metadata policy and confirm the draft passes.
 perform public.research_indicator_update_draft(
  v_vdc,v_version,'Households with reliable water','water',
  'Share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.',
  'Households with a valid answer to the water reliability question.',
  'Households in the VDC covered by the approved study.','annual','vdc',
  v_disagg,v_missing,v_quality,v_disclosure,'METHOD-WATER-01',v_formula
 );
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if coalesce((v_validation->>'valid')::boolean,false) is not true then
  raise exception 'Restored metadata did not pass validation: %',v_validation;
 end if;

 perform public.research_indicator_submit(v_vdc,v_version);
 select definition_digest into v_definition_digest from public.research_indicator_versions where id=v_version;
 if v_definition_digest is null or v_definition_digest !~ '^[0-9a-f]{64}$' then
  raise exception 'Submitted indicator digest is missing or invalid';
 end if;

 -- A creator cannot decide their own submission, including when capabilities overlap.
 reset role;
 insert into public.role_permissions(role_id,permission_id)
 select r.id,p.id from public.roles r join public.permissions p
  on p.permission_code='review_research_indicators'
 where r.role_code='secretary_general'
 on conflict do nothing;
 set local role authenticated;
 begin
  perform public.research_indicator_decide(v_vdc,v_version,'approve','Self-review attempt.');
  raise exception 'Creator with overlapping permissions self-approved indicator';
 exception when insufficient_privilege then null; end;
 reset role;
 delete from public.role_permissions rp using public.roles r,public.permissions p
 where rp.role_id=r.id and rp.permission_id=p.id
  and r.role_code='secretary_general' and p.permission_code='review_research_indicators';
 set local role authenticated;

 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_indicator_decide(v_vdc,v_version,'approve','Independent technical review completed.');
 select status into v_status from public.research_indicator_versions where id=v_version;
 if v_status<>'approved' then raise exception 'Independent approval did not transition version'; end if;

 -- Revision creates a new draft, retains lineage and does not silently copy source bindings.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_revision:=public.research_indicator_create_revision(v_vdc,v_version);
 select count(*) into v_count from public.research_indicator_versions
 where id=v_revision and supersedes_version_id=v_version and version_no=2 and status='draft';
 if v_count<>1 then raise exception 'New revision lineage or draft state is invalid'; end if;
 select count(*) into v_count from public.research_indicator_source_bindings where indicator_version_id=v_revision;
 if v_count<>0 then raise exception 'Revision unexpectedly copied source bindings'; end if;

 perform public.research_indicator_update_draft(
  v_vdc,v_revision,'Households with reliable water access - revised','water',
  'Revised share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.',
  'Households with a valid answer to the water reliability question.',
  'Households in the VDC covered by the approved study.','annual','vdc',
  v_disagg,v_missing,v_quality,v_disclosure,'METHOD-WATER-02',v_formula
 );
 perform public.research_indicator_bind_source(v_vdc,v_revision,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','numerator');
 perform public.research_indicator_bind_source(v_vdc,v_revision,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','denominator');
 perform public.research_indicator_submit(v_vdc,v_revision);

 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_indicator_decide(v_vdc,v_revision,'approve','Revised indicator passed independent technical review.');

 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_revision_rejected:=public.research_indicator_create_revision(v_vdc,v_revision);
 perform public.research_indicator_bind_source(v_vdc,v_revision_rejected,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','numerator');
 perform public.research_indicator_bind_source(v_vdc,v_revision_rejected,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','denominator');
 perform public.research_indicator_submit(v_vdc,v_revision_rejected);

 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_indicator_decide(v_vdc,v_revision_rejected,'reject','Further methodology evidence is required.');
 perform public.research_indicator_retire(v_vdc,v_version,'Superseded by revised indicator version.');
 select retired_at into v_retired from public.research_indicator_definitions where id=(select indicator_id from public.research_indicator_versions where id=v_version);
 if v_retired is not null then raise exception 'Retiring an older version retired an indicator that still has another approved version'; end if;
 perform public.research_indicator_retire(v_vdc,v_revision,'Indicator family retired after independent review.');
 select retired_at into v_retired from public.research_indicator_definitions where id=(select indicator_id from public.research_indicator_versions where id=v_version);
 if v_retired is null then raise exception 'Indicator definition was not retired after its final approved version was retired'; end if;

 select count(*) into v_count from public.research_indicator_events
 where vdc_id=v_vdc and indicator_id in (
  select indicator_id from public.research_indicator_versions where id in (v_version,v_revision)
 );
 if v_count<8 then raise exception 'Indicator lifecycle event history is incomplete'; end if;

 if to_regclass('public.research_responses') is not null
  or to_regclass('public.research_respondent_responses') is not null
  or to_regprocedure('public.research_submit_response(uuid,uuid,uuid,jsonb)') is not null then
  raise exception 'Respondent-response storage or submission endpoint must not exist';
 end if;
end
$test$;
rollback;
