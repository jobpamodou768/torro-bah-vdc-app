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
 v_other_vdc uuid:='21000000-0000-4000-8000-000000000021';
 v_other_user uuid;
 v_auditor uuid:='14000000-0000-4000-8000-000000000014';
 v_isolation_count integer;
 v_sg uuid:='10000000-0000-4000-8000-000000000001';
 v_chair uuid:='12000000-0000-4000-8000-000000000012';
 v_study uuid; v_instrument uuid; v_version uuid; v_revision uuid; v_revision_rejected uuid; v_pending uuid; v_unsubmitted uuid;
 v_instrument_digest text; v_definition_digest text; v_status text; v_count integer; v_retired timestamptz;
 v_validation jsonb; v_detail text; v_validation_run uuid; v_bad_policy jsonb;
 v_signature text; v_function_def text;
 v_first jsonb; v_second jsonb; v_list jsonb; v_verified jsonb; v_denied boolean;
 v_binding_ids jsonb; v_question_results jsonb; v_quality_receipt jsonb;
 v_evidence_items jsonb; v_evidence_review jsonb;
 v_binding_num uuid; v_binding_den uuid; v_event_id uuid; v_rule_set_digest text;
 v_schema jsonb:='[
  {"id":"water_reliability","label":"Is water reliably available?","type":"boolean","required":true},
  {"id":"water_source","label":"What is the household main water source?","type":"single_choice","required":true,"options":["piped","well","borehole"]}
 ]'::jsonb;
 v_disagg jsonb:='["sex","community"]'::jsonb;
 v_missing jsonb:='{"missing":"exclude","refused":"exclude","not_applicable":"exclude"}'::jsonb;
 v_quality jsonb:='{"policy_version":"research-quality-v1","minimum_valid_denominator":10,"maximum_missing_rate":0.1,"maximum_invalid_rate":0.02,"minimum_valid_count":10}'::jsonb;
 v_disclosure jsonb:='{"small_cell_suppression":true,"minimum_cell_size":5}'::jsonb;
 v_formula jsonb:='{"operation":"ratio","scale":100,"rounding":"one_decimal"}'::jsonb;
begin
 -- Guard the shared-family lock and retired-family fail-closed checks in every
 -- transition that can create, submit, approve or retire an indicator version.
 foreach v_signature in array array[
  'public.research_indicator_decide(uuid,uuid,text,text)',
  'public.research_indicator_create_revision(uuid,uuid)',
  'public.research_indicator_submit(uuid,uuid)',
  'public.research_indicator_retire(uuid,uuid,text)'
 ] loop
  select pg_get_functiondef(v_signature::regprocedure) into v_function_def;
  if position('research_indicator_definitions' in v_function_def)=0
   or position('FOR UPDATE' in upper(v_function_def))=0 then
   raise exception 'Indicator family transition lacks the shared definition-row lock: %',v_signature;
  end if;
  if v_signature<>'public.research_indicator_retire(uuid,uuid,text)'
   and position('INDICATOR_FAMILY_ALREADY_RETIRED' in v_function_def)=0 then
   raise exception 'Indicator transition does not reject a retired family: %',v_signature;
  end if;
 end loop;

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

 -- Small-cell suppression requires an actual safe threshold, not only a true toggle.
 v_disclosure:='{"small_cell_suppression":true}'::jsonb;
 perform public.research_indicator_update_draft(
  v_vdc,v_version,'Households with reliable water','water',
  'Share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.',
  'Households with a valid answer to the water reliability question.',
  'Households in the VDC covered by the approved study.','annual','vdc',
  v_disagg,v_missing,v_quality,v_disclosure,'METHOD-WATER-01',v_formula
 );
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if coalesce((v_validation->>'valid')::boolean,true)
  or not exists(select 1 from jsonb_array_elements(v_validation->'findings') f(value)
    where f.value->>'code'='small_cell_threshold_invalid') then
  raise exception 'Missing small-cell threshold was not blocked';
 end if;

 v_disclosure:='{"small_cell_suppression":true,"minimum_cell_size":4}'::jsonb;
 perform public.research_indicator_update_draft(
  v_vdc,v_version,'Households with reliable water','water',
  'Share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.',
  'Households with a valid answer to the water reliability question.',
  'Households in the VDC covered by the approved study.','annual','vdc',
  v_disagg,v_missing,v_quality,v_disclosure,'METHOD-WATER-01',v_formula
 );
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if coalesce((v_validation->>'valid')::boolean,true)
  or not exists(select 1 from jsonb_array_elements(v_validation->'findings') f(value)
    where f.value->>'code'='small_cell_threshold_invalid') then
  raise exception 'Small-cell threshold below five was not blocked';
 end if;

 v_disclosure:='{"small_cell_suppression":true,"minimum_cell_size":5.5}'::jsonb;
 perform public.research_indicator_update_draft(
  v_vdc,v_version,'Households with reliable water','water',
  'Share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.',
  'Households with a valid answer to the water reliability question.',
  'Households in the VDC covered by the approved study.','annual','vdc',
  v_disagg,v_missing,v_quality,v_disclosure,'METHOD-WATER-01',v_formula
 );
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if coalesce((v_validation->>'valid')::boolean,true)
  or not exists(select 1 from jsonb_array_elements(v_validation->'findings') f(value)
    where f.value->>'code'='small_cell_threshold_invalid') then
  raise exception 'Fractional small-cell threshold was not blocked';
 end if;

 v_disclosure:='{"small_cell_suppression":true,"minimum_cell_size":"5"}'::jsonb;
 perform public.research_indicator_update_draft(
  v_vdc,v_version,'Households with reliable water','water',
  'Share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.',
  'Households with a valid answer to the water reliability question.',
  'Households in the VDC covered by the approved study.','annual','vdc',
  v_disagg,v_missing,v_quality,v_disclosure,'METHOD-WATER-01',v_formula
 );
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if coalesce((v_validation->>'valid')::boolean,true)
  or not exists(select 1 from jsonb_array_elements(v_validation->'findings') f(value)
    where f.value->>'code'='small_cell_threshold_invalid') then
  raise exception 'Text-valued small-cell threshold was not blocked';
 end if;

 -- Layer A validation must pass for a complete, exact-source draft.
 v_disclosure:='{"small_cell_suppression":true,"minimum_cell_size":5}'::jsonb;
 perform public.research_indicator_update_draft(
  v_vdc,v_version,'Households with reliable water','water',
  'Share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.',
  'Households with a valid answer to the water reliability question.',
  'Households in the VDC covered by the approved study.','annual','vdc',
  v_disagg,v_missing,v_quality,v_disclosure,'METHOD-WATER-01',v_formula
 );
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if coalesce((v_validation->>'valid')::boolean,false) is not true
  or v_validation->>'status'<>'pass'
  or v_validation->>'validator_version'<>'metadata-v2'
  or v_validation->>'rule_set_version'<>'metadata-rules-v2' then
  raise exception 'Valid synthetic indicator did not pass metadata-v2 checks: %',v_validation;
 end if;
 if length(coalesce(v_validation->>'candidate_digest',''))<>64
  or (v_validation->>'candidate_digest') ~ '[^0-9a-f]' then
  raise exception 'Metadata validator did not return a valid candidate digest';
 end if;
 -- Inspect the protected immutable catalogue as the database owner in this disposable CI test.
 -- Application roles remain unable to read or mutate the rule-set table directly.
 reset role;
 -- Assert that the immutable rule-set catalogue contains the exact stable code,
 -- dimension and severity contract exercised by the database validator tests.
 if exists (
  with expected(code,dimension,severity) as (values
   ('formula_operation_unsupported','methodology','block'),
   ('ratio_denominator_missing','methodology','block'),
   ('missing_states_not_distinct','missingness','block'),
   ('quality_rules_missing','validity','block'),
   ('small_cell_suppression_missing','disclosure','block'),
   ('disaggregation_identifier_invalid','disaggregation','block'),
   ('disaggregation_identifier_duplicated','disaggregation','block'),
   ('numerator_source_missing','source_lineage','block'),
   ('denominator_source_missing','source_lineage','block'),
   ('source_binding_missing','source_lineage','block'),
   ('source_lineage_invalid','source_lineage','block'),
   ('small_cell_threshold_invalid','disclosure','block')
  )
  select 1 from expected e
  where not exists (
   select 1 from public.research_indicator_metadata_rule_sets rs,
    lateral jsonb_array_elements(rs.rule_definitions->'rules') rule(value)
   where rs.rule_set_version='metadata-rules-v2'
    and rule.value->>'code'=e.code
    and rule.value->>'dimension'=e.dimension
    and rule.value->>'severity'=e.severity
  )
 ) then
  raise exception 'Immutable rule-set catalogue does not match the 12-rule validator contract';
 end if;
 if (
  select jsonb_array_length(rule_definitions->'rules')
  from public.research_indicator_metadata_rule_sets
  where rule_set_version='metadata-rules-v2'
 )<>12 then
  raise exception 'Immutable metadata rule-set catalogue contains an unexpected rule count';
 end if;
 if (
  select rule_set_digest<>encode(extensions.digest(convert_to(rule_definitions::text,'UTF8'),'sha256'),'hex')
  from public.research_indicator_metadata_rule_sets
  where rule_set_version='metadata-rules-v2'
 ) then
  raise exception 'Stored metadata rule-set digest does not match its canonical rule definitions';
 end if;
 set local role authenticated;
 v_validation_run:=(v_validation->>'validation_run_id')::uuid;
 if v_validation->>'rule_set_version'<>'metadata-rules-v2'
  or length(coalesce(v_validation->>'rule_set_digest',''))<>64
  or (v_validation->>'rule_set_digest') ~ '[^0-9a-f]' then
  raise exception 'Validation result did not pin an immutable rule-set version and SHA-256 digest: %',v_validation;
 end if;
 select count(*) into v_count from public.research_indicator_validation_runs
 where id=v_validation_run and rule_set_version='metadata-rules-v2'
  and rule_set_digest=v_validation->>'rule_set_digest';
 if v_count<>1 then raise exception 'Persisted validation history does not match the returned rule-set identity'; end if;
 reset role;
 begin
  update public.research_indicator_metadata_rule_sets
  set rule_set_digest=repeat('f',64) where rule_set_version='metadata-rules-v2';
  raise exception 'Immutable metadata rule-set accepted an update';
 exception when sqlstate '55000' then null; end;
 set local role authenticated;

 select count(*) into v_count from public.research_indicator_validation_runs
 where id=v_validation_run and vdc_id=v_vdc and indicator_version_id=v_version
  and status='passed' and candidate_digest=v_validation->>'candidate_digest';
 if v_count<>1 then raise exception 'Successful validation run was not persisted with its exact digest'; end if;
 select count(*) into v_count from public.research_indicator_events
 where vdc_id=v_vdc and indicator_version_id=v_version and event_type='version_validated'
  and validation_run_id=v_validation_run;
 if v_count<>1 then raise exception 'Validation run is not linked to immutable lifecycle history'; end if;
 select count(*) into v_count from public.research_indicator_validation_runs
 where vdc_id='30000000-0000-4000-8000-000000000003';
 if v_count<>0 then raise exception 'Validation history leaked across VDC boundaries'; end if;
 begin
  insert into public.research_indicator_validation_runs(
   vdc_id,indicator_id,indicator_version_id,actor_user_id,candidate_digest,
   validator_version,status,blocking_count,warning_count,findings
  ) values(v_vdc,(select indicator_id from public.research_indicator_versions where id=v_version),
   v_version,v_sg,repeat('a',64),'metadata-v1','passed',0,0,'[]'::jsonb);
  raise exception 'Authenticated client inserted directly into validation history';
 exception when insufficient_privilege then null; end;
 reset role;
 begin
  update public.research_indicator_validation_runs set status='blocked' where id=v_validation_run;
  raise exception 'Validation run history accepted an update';
 exception when sqlstate '55000' then null; end;
 set local role authenticated;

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

 -- Complete rule-to-validator acceptance matrix: each remaining stable rule code
 -- must be emitted by the database validator under its intended metadata defect.
 perform public.research_indicator_update_draft(
  v_vdc,v_version,'Households with reliable water','water',
  'Share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.',null,
  'Households in the VDC covered by the approved study.','annual','vdc',
  v_disagg,v_missing,v_quality,v_disclosure,'METHOD-WATER-01',
  '{"operation":"ratio","scale":100}'::jsonb
 );
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if not (v_validation->'findings' @> '[{"code":"ratio_denominator_missing","severity":"block"}]'::jsonb) then
  raise exception 'Missing ratio denominator was not blocked: %',v_validation;
 end if;

 perform public.research_indicator_update_draft(
  v_vdc,v_version,'Households with reliable water','water',
  'Share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.','Households with a valid answer to the water reliability question.',
  'Households in the VDC covered by the approved study.','annual','vdc',
  v_disagg,v_missing,'{}'::jsonb,v_disclosure,'METHOD-WATER-01',v_formula
 );
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if not (v_validation->'findings' @> '[{"code":"quality_rules_missing","severity":"block"}]'::jsonb) then
  raise exception 'Missing quality rules were not blocked: %',v_validation;
 end if;

 perform public.research_indicator_update_draft(
  v_vdc,v_version,'Households with reliable water','water',
  'Share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.','Households with a valid answer to the water reliability question.',
  'Households in the VDC covered by the approved study.','annual','vdc',
  v_disagg,v_missing,v_quality,'{"small_cell_suppression":false}'::jsonb,'METHOD-WATER-01',v_formula
 );
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if not (v_validation->'findings' @> '[{"code":"small_cell_suppression_missing","severity":"block"}]'::jsonb) then
  raise exception 'Missing small-cell suppression was not blocked: %',v_validation;
 end if;

 perform public.research_indicator_update_draft(
  v_vdc,v_version,'Households with reliable water','water',
  'Share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.','Households with a valid answer to the water reliability question.',
  'Households in the VDC covered by the approved study.','annual','vdc',
  '["invalid dimension"]'::jsonb,v_missing,v_quality,v_disclosure,'METHOD-WATER-01',v_formula
 );
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if not (v_validation->'findings' @> '[{"code":"disaggregation_identifier_invalid","severity":"block"}]'::jsonb) then
  raise exception 'Invalid disaggregation identifier was not blocked: %',v_validation;
 end if;

 perform public.research_indicator_update_draft(
  v_vdc,v_version,'Households with reliable water','water',
  'Share of households reporting reliable access to their primary water source.','percent',
  'Households reporting reliable water access.','Households with a valid answer to the water reliability question.',
  'Households in the VDC covered by the approved study.','annual','vdc',
  '["sex","sex"]'::jsonb,v_missing,v_quality,v_disclosure,'METHOD-WATER-01',v_formula
 );
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if not (v_validation->'findings' @> '[{"code":"disaggregation_identifier_duplicated","severity":"block"}]'::jsonb) then
  raise exception 'Duplicate disaggregation identifier was not blocked: %',v_validation;
 end if;

 select id into v_binding_num from public.research_indicator_source_bindings
 where vdc_id=v_vdc and indicator_version_id=v_version and source_role='numerator' limit 1;
 select id into v_binding_den from public.research_indicator_source_bindings
 where vdc_id=v_vdc and indicator_version_id=v_version and source_role='denominator' limit 1;
 perform public.research_indicator_unbind_source(v_vdc,v_binding_num);
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if not (v_validation->'findings' @> '[{"code":"numerator_source_missing","severity":"block"}]'::jsonb) then
  raise exception 'Missing numerator source was not blocked: %',v_validation;
 end if;
 perform public.research_indicator_bind_source(v_vdc,v_version,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','numerator');
 select id into v_binding_num from public.research_indicator_source_bindings
 where vdc_id=v_vdc and indicator_version_id=v_version and source_role='numerator' limit 1;

 perform public.research_indicator_unbind_source(v_vdc,v_binding_den);
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if not (v_validation->'findings' @> '[{"code":"denominator_source_missing","severity":"block"}]'::jsonb) then
  raise exception 'Missing denominator source was not blocked: %',v_validation;
 end if;
 perform public.research_indicator_bind_source(v_vdc,v_version,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','denominator');
 select id into v_binding_den from public.research_indicator_source_bindings
 where vdc_id=v_vdc and indicator_version_id=v_version and source_role='denominator' limit 1;

 -- A binding whose question ID no longer resolves against the exact approved
 -- instrument version must be rejected by the validator, even if its FK remains valid.
 reset role;
 alter table public.research_indicator_source_bindings disable trigger user;
 update public.research_indicator_source_bindings set question_id='unknown_question_id'
 where id=v_binding_num;
 alter table public.research_indicator_source_bindings enable trigger user;
 set local role authenticated;
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if not (v_validation->'findings' @> '[{"code":"source_lineage_invalid","severity":"block"}]'::jsonb) then
  raise exception 'Invalid exact-question lineage was not blocked: %',v_validation;
 end if;
 reset role;
 alter table public.research_indicator_source_bindings disable trigger user;
 update public.research_indicator_source_bindings set question_id='water_reliability'
 where id=v_binding_num;
 alter table public.research_indicator_source_bindings enable trigger user;
 set local role authenticated;

 -- Removing every source must produce the aggregate missing-binding finding.
 select id into v_binding_num from public.research_indicator_source_bindings
 where vdc_id=v_vdc and indicator_version_id=v_version and source_role='numerator' limit 1;
 perform public.research_indicator_unbind_source(v_vdc,v_binding_num);
 select id into v_binding_den from public.research_indicator_source_bindings
 where vdc_id=v_vdc and indicator_version_id=v_version and source_role='denominator' limit 1;
 perform public.research_indicator_unbind_source(v_vdc,v_binding_den);
 v_validation:=public.research_indicator_validate_draft(v_vdc,v_version);
 if not (v_validation->'findings' @> '[{"code":"source_binding_missing","severity":"block"}]'::jsonb) then
  raise exception 'Missing source bindings were not blocked: %',v_validation;
 end if;
 perform public.research_indicator_bind_source(v_vdc,v_version,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','numerator');
 perform public.research_indicator_bind_source(v_vdc,v_version,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','denominator');

 -- The database binding guard rejects a stable question ID absent from the exact approved instrument.
 begin
  perform public.research_indicator_bind_source(
   v_vdc,v_version,v_instrument,v_study,'1.0',v_instrument_digest,'unknown_question_id','context'
  );
  raise exception 'Unknown questionnaire question ID was accepted as a source binding';
 exception when others then
  get stacked diagnostics v_detail=message_text;
  if v_detail<>'SOURCE_QUESTION_ID_NOT_FOUND_OR_NOT_UNIQUE' then raise; end if;
 end;

 -- Restore valid metadata and verify the final submission gate.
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
 v_validation_run:=(v_validation->>'validation_run_id')::uuid;
 select count(*) into v_count from public.research_indicator_validation_runs
 where vdc_id=v_vdc and indicator_version_id=v_version and status='blocked';
 if v_count<2 then raise exception 'Blocked validation attempts were not retained in history'; end if;

 -- The approved indicator's immutable quality_rules are its policy source.
 -- Invalid policy versions, missing thresholds and unsafe limits must fail
 -- at the database submission boundary even if generic metadata validation passes.
 foreach v_bad_policy in array array[
  '{"policy_version":"research-quality-v0","minimum_valid_denominator":10,"maximum_missing_rate":0.1,"maximum_invalid_rate":0.02,"minimum_valid_count":10}'::jsonb,
  '{"policy_version":"research-quality-v1","minimum_valid_denominator":4,"maximum_missing_rate":0.1,"maximum_invalid_rate":0.02,"minimum_valid_count":10}'::jsonb,
  '{"policy_version":"research-quality-v1","minimum_valid_denominator":10,"maximum_missing_rate":1.1,"maximum_invalid_rate":0.02,"minimum_valid_count":10}'::jsonb,
  '{"policy_version":"research-quality-v1","minimum_valid_denominator":10,"maximum_missing_rate":0.1,"maximum_invalid_rate":-0.01,"minimum_valid_count":10}'::jsonb,
  '{"policy_version":"research-quality-v1","minimum_valid_denominator":10,"maximum_missing_rate":0.1,"maximum_invalid_rate":0.02,"minimum_valid_count":4}'::jsonb,
  '{"policy_version":"research-quality-v1","minimum_valid_denominator":10,"maximum_missing_rate":0.1,"maximum_invalid_rate":0.02}'::jsonb
 ] loop
  perform public.research_indicator_update_draft(
   v_vdc,v_version,'Households with reliable water','water',
   'Share of households reporting reliable access to their primary water source.','percent',
   'Households reporting reliable water access.',
   'Households with a valid answer to the water reliability question.',
   'Households in the VDC covered by the approved study.','annual','vdc',
   v_disagg,v_missing,v_bad_policy,v_disclosure,'METHOD-WATER-01',v_formula
  );
  begin
   perform public.research_indicator_submit(v_vdc,v_version);
   raise exception 'Invalid quality policy was accepted: %',v_bad_policy;
  exception when check_violation then
   get stacked diagnostics v_detail=message_text;
   if v_detail not like 'RESEARCH_QUALITY_POLICY_INVALID:%' then raise; end if;
  end;
 end loop;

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
  raise exception 'Restored quality policy did not pass metadata validation: %',v_validation;
 end if;
 v_validation_run:=(v_validation->>'validation_run_id')::uuid;
 perform public.research_indicator_submit(v_vdc,v_version);
 select count(*) into v_count from public.research_indicator_events
 where vdc_id=v_vdc and indicator_version_id=v_version and event_type='version_submitted'
  and validation_run_id=v_validation_run;
 if v_count<>1 then raise exception 'Submission did not pin the exact passing validation run'; end if;
 select definition_digest into v_definition_digest from public.research_indicator_versions where id=v_version;
 if v_definition_digest is null or v_definition_digest !~ '^[0-9a-f]{64}$' then
  raise exception 'Submitted indicator digest is missing or invalid';
 end if;

 -- A submitted version cannot be revised until a reviewer has decided it.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 begin
  perform public.research_indicator_create_revision(v_vdc,v_version);
  raise exception 'Submitted indicator version was incorrectly revisionable';
 exception when sqlstate '22023' then null; end;
 select count(*) into v_count from public.research_indicator_versions
 where indicator_id=(select indicator_id from public.research_indicator_versions where id=v_version);
 if v_count<>1 then raise exception 'Failed revision attempt left an extra version behind'; end if;

 -- A rejection must include a meaningful written reason and failed decisions
 -- must leave both lifecycle state and event history unchanged.
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 begin
  perform public.research_indicator_decide(v_vdc,v_version,'reject',' ');
  raise exception 'Reviewer rejection without a reason was accepted';
 exception when sqlstate '22023' then null; end;
 begin
  perform public.research_indicator_decide(v_vdc,v_version,null,'Null decision attempt.');
  raise exception 'Null indicator review decision was accepted';
 exception when sqlstate '22023' then
  get stacked diagnostics v_detail=message_text;
  if v_detail<>'INDICATOR_REVIEW_DECISION_INVALID' then raise; end if;
 end;
 select status into v_status from public.research_indicator_versions where id=v_version;
 select count(*) into v_count from public.research_indicator_events
 where indicator_version_id=v_version and event_type='version_rejected';
 if v_status<>'submitted' or v_count<>0 then
  raise exception 'Invalid rejection partially changed lifecycle state or audit history';
 end if;

 -- A creator cannot decide their own submission, including when capabilities overlap.
 reset role;
 insert into public.role_permissions(role_id,permission_id)
 select r.id,p.id from public.roles r join public.permissions p
  on p.permission_code='review_research_indicators'
 where r.role_code='secretary_general'
 on conflict do nothing;
 set local role authenticated;
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 begin
  perform public.research_indicator_decide(v_vdc,v_version,'approve','Self-review attempt.');
  raise exception 'Creator with overlapping permissions self-approved indicator';
 exception when insufficient_privilege then null; end;
 reset role;
 delete from public.role_permissions rp using public.roles r,public.permissions p
 where rp.role_id=r.id and rp.permission_id=p.id
  and r.role_code='secretary_general' and p.permission_code='review_research_indicators';
 set local role authenticated;
 -- Authoring authority alone must not permit approval or rejection.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 begin
  perform public.research_indicator_decide(v_vdc,v_version,'approve','Author-only decision attempt.');
  raise exception 'Authoring-only Secretary General approved an indicator';
 exception when insufficient_privilege then null; end;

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

 
 -- Persist aggregate calculation drafts while the approved revision is active.
 -- These are manual aggregates and must remain unverified, never publication-ready.
 v_first:=public.research_save_calculation_draft(v_vdc,v_revision,9,10);
 if v_first->>'status'<>'draft_unverified'
  or v_first#>>'{payload,qualityStatus}'<>'not_verified'
  or (v_first#>>'{payload,publicationEligible}')::boolean is not false
  or (v_first#>>'{payload,calculationReceipt,value}')::numeric<>90.0
  or (v_first->>'sequence')::integer<>1 then
  raise exception 'First server-side calculation draft is incorrect: %',v_first;
 end if;
 v_second:=public.research_save_calculation_draft(v_vdc,v_revision,2,10);
 if (v_second->>'sequence')::integer<>2
  or (v_second->>'previousHash')<>(v_first->>'entryHash')
  or (v_second#>>'{payload,calculationReceipt,value}')::numeric<>20.0 then
  raise exception 'Second calculation draft did not continue the VDC hash chain: %',v_second;
 end if;
 v_verified:=public.research_verify_calculation_draft_chain(v_vdc);
 if coalesce((v_verified->>'valid')::boolean,false) is not true
  or (v_verified->>'verifiedEntries')::integer<>2 then
  raise exception 'Server-side calculation chain verification failed: %',v_verified;
 end if;

 select jsonb_agg(b.id::text order by b.id) into v_binding_ids
 from public.research_indicator_source_bindings b
 where b.vdc_id=v_vdc and b.indicator_version_id=v_revision
  and b.question_id='water_reliability';
 if jsonb_array_length(v_binding_ids)<>2 then
  raise exception 'Quality assessment source binding fixture is incomplete: %',v_binding_ids;
 end if;
 v_question_results:=jsonb_build_array(jsonb_build_object(
  'questionId','water_reliability','sourceBindingIds',v_binding_ids,
  'eligibleCount',10,'validCount',10,'missingCount',0,'invalidCount',0,'notApplicableCount',0
 ));
 -- The calculation author cannot independently review their own manual aggregates.
 v_denied:=false;
 begin
  perform public.research_assess_calculation_draft_quality(v_vdc,(v_first->>'id')::uuid,v_question_results);
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Calculation author independently assessed their own draft'; end if;

 -- A separate reviewer can assess against the immutable approved policy, but
 -- the receipt must continue to state that manual source provenance is unverified.
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 v_quality_receipt:=public.research_assess_calculation_draft_quality(
  v_vdc,(v_first->>'id')::uuid,v_question_results
 );
 if v_quality_receipt#>>'{receipt,assessmentStatus}'<>'pass'
  or v_quality_receipt#>>'{receipt,verificationStatus}'<>'not_verified'
  or (v_quality_receipt#>>'{receipt,publicationEligible}')::boolean is not false
  or length(v_quality_receipt->>'receiptHash')<>64 then
  raise exception 'Passing quality receipt did not preserve its unverified release status: %',v_quality_receipt;
 end if;
 v_quality_receipt:=public.research_get_calculation_draft_quality(v_vdc,(v_first->>'id')::uuid);
 if v_quality_receipt is null or v_quality_receipt->'receipt' is null then
  raise exception 'New quality receipt was not persisted and readable by its authorised reviewer';
 end if;

 -- Evidence metadata must cover every exact approved source binding, and an
 -- independent reviewer records the review without claiming source authenticity.
 select jsonb_agg(jsonb_build_object(
  'sourceBindingId',b.id,
  'evidenceReference','SYNTHETIC-REGISTER-'||b.id::text,
  'evidenceSha256',repeat('a',64),
  'evidenceLocator','Synthetic test fixture, row 1',
  'extractionMethod','tabulation',
  'sourceCustodian','Synthetic fixture custodian',
  'sourcePeriod','2026-01'
 ) order by b.id) into v_evidence_items
 from public.research_indicator_source_bindings b
 where b.vdc_id=v_vdc and b.indicator_version_id=v_revision;
 if jsonb_array_length(v_evidence_items)<>2 then
  raise exception 'Source evidence fixture does not cover both approved bindings';
 end if;
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_denied:=false;
 begin
  perform public.research_review_calculation_draft_source_evidence(
   v_vdc,(v_first->>'id')::uuid,v_evidence_items
  );
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Calculation author reviewed own source evidence'; end if;
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 v_evidence_review:=public.research_review_calculation_draft_source_evidence(
  v_vdc,(v_first->>'id')::uuid,v_evidence_items
 );
 if v_evidence_review#>>'{review,evidenceReviewStatus}'<>'reviewed_not_authenticated'
  or v_evidence_review#>>'{review,respondentProvenanceStatus}'<>'not_verified'
  or (v_evidence_review#>>'{review,publicationEligible}')::boolean is not false
  or (v_evidence_review#>>'{review,evidenceCount}')::integer<>2
  or length(v_evidence_review->>'reviewHash')<>64 then
  raise exception 'Source evidence review incorrectly implies authenticated provenance: %',v_evidence_review;
 end if;
 v_denied:=false;
 begin
  perform public.research_review_calculation_draft_source_evidence(
   v_vdc,(v_first->>'id')::uuid,v_evidence_items
  );
 exception when sqlstate '55000' then v_denied:=true;
 end;
 if not v_denied then raise exception 'Duplicate source evidence review was accepted'; end if;

 -- Reconciled counts are mandatory; a malformed total must fail before a receipt is stored.
 v_question_results:=jsonb_build_array(jsonb_build_object(
  'questionId','water_reliability','sourceBindingIds',v_binding_ids,
  'eligibleCount',10,'validCount',9,'missingCount',4,'invalidCount',1,'notApplicableCount',0
 ));
 v_denied:=false;
 begin
  perform public.research_assess_calculation_draft_quality(
   v_vdc,(v_second->>'id')::uuid,v_question_results
  );
 exception when invalid_parameter_value then v_denied:=true;
 end;
 if not v_denied then raise exception 'Non-reconciling quality counts were accepted'; end if;

 -- Every approved binding requires evidence metadata; partial evidence cannot be reviewed.
 v_denied:=false;
 begin
  perform public.research_review_calculation_draft_source_evidence(
   v_vdc,(v_second->>'id')::uuid,jsonb_build_array(v_evidence_items->0)
  );
 exception when invalid_parameter_value then v_denied:=true;
 end;
 if not v_denied then raise exception 'Incomplete source evidence set was accepted'; end if;

 -- Persist a failing assessment too; failures are evidence, not discarded attempts.
 v_question_results:=jsonb_build_array(jsonb_build_object(
  'questionId','water_reliability','sourceBindingIds',v_binding_ids,
  'eligibleCount',10,'validCount',5,'missingCount',4,'invalidCount',1,'notApplicableCount',0
 ));
 v_quality_receipt:=public.research_assess_calculation_draft_quality(
  v_vdc,(v_second->>'id')::uuid,v_question_results
 );
 if v_quality_receipt#>>'{receipt,assessmentStatus}'<>'fail'
  or not (v_quality_receipt#>'{receipt,results,0,flags}' @> '["missing_rate_exceeds_policy","invalid_rate_exceeds_policy","valid_count_below_policy"]'::jsonb) then
  raise exception 'Failing quality receipt did not retain all policy breaches: %',v_quality_receipt;
 end if;

 v_denied:=false;
 begin
  perform public.research_assess_calculation_draft_quality(
   v_vdc,(v_second->>'id')::uuid,v_question_results
  );
 exception when sqlstate '55000' then v_denied:=true;
 end;
 if not v_denied then raise exception 'Duplicate quality receipt was accepted'; end if;

 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 v_quality_receipt:=public.research_get_calculation_draft_quality(v_vdc,(v_first->>'id')::uuid);
 if v_quality_receipt#>>'{receipt,assessmentStatus}'<>'pass'
  or v_quality_receipt#>>'{receipt,verificationStatus}'<>'not_verified' then
  raise exception 'Auditor cannot read quality receipt or receipt status changed: %',v_quality_receipt;
 end if;
 v_evidence_review:=public.research_get_calculation_draft_source_evidence_review(v_vdc,(v_first->>'id')::uuid);
 if v_evidence_review#>>'{review,evidenceReviewStatus}'<>'reviewed_not_authenticated'
  or v_evidence_review#>>'{review,respondentProvenanceStatus}'<>'not_verified' then
  raise exception 'Auditor cannot read source evidence review or review status changed: %',v_evidence_review;
 end if;
 v_list:=public.research_list_calculation_drafts(v_vdc,10);
 if jsonb_array_length(v_list)<>2
  or v_list->0->>'status'<>'draft_unverified' then
  raise exception 'Auditor cannot read the calculation draft register: %',v_list;
 end if;
 v_verified:=public.research_verify_calculation_draft_chain(v_vdc);
 if coalesce((v_verified->>'valid')::boolean,false) is not true then
  raise exception 'Auditor cannot verify calculation draft chain';
 end if;
 v_denied:=false;
 begin
  perform public.research_save_calculation_draft(v_vdc,v_revision,1,2);
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Auditor was allowed to create a calculation draft'; end if;

 reset role;
 select m.user_id into v_other_user
 from public.members m
 join public.member_role_assignments a on a.member_id=m.id and a.vdc_id=v_other_vdc
 join public.roles r on r.id=a.role_id and r.role_code='secretary_general'
 where m.vdc_id=v_other_vdc and a.is_active=true limit 1;
 if v_other_user is null then raise exception 'Second-VDC secretary fixture is missing'; end if;
 set local role authenticated;
 perform set_config('request.jwt.claim.sub',v_other_user::text,true);
 v_denied:=false;
 begin
  perform public.research_list_calculation_drafts(v_vdc,10);
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Cross-VDC calculation draft read was allowed'; end if;
 v_denied:=false;
 begin
  perform public.research_get_calculation_draft_quality(v_vdc,(v_first->>'id')::uuid);
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Cross-VDC quality receipt read was allowed'; end if;
 v_denied:=false;
 begin
  perform public.research_get_calculation_draft_source_evidence_review(v_vdc,(v_first->>'id')::uuid);
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Cross-VDC source evidence review read was allowed'; end if;
 v_denied:=false;
 begin
  execute 'select count(*) from public.research_calculation_source_evidence_reviews' into v_count;
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Authenticated role can directly read source evidence review table'; end if;
 v_denied:=false;
 begin
  execute 'select count(*) from public.research_calculation_draft_quality_receipts' into v_count;
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Authenticated role can directly read protected quality receipt table'; end if;
 v_denied:=false;
 begin
  execute 'select count(*) from public.research_calculation_drafts' into v_count;
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Authenticated role can directly read protected calculation draft table'; end if;
 perform set_config('request.jwt.claim.sub',v_sg::text,true);

 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_revision_rejected:=public.research_indicator_create_revision(v_vdc,v_revision);
 perform public.research_indicator_bind_source(v_vdc,v_revision_rejected,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','numerator');
 perform public.research_indicator_bind_source(v_vdc,v_revision_rejected,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','denominator');
 perform public.research_indicator_submit(v_vdc,v_revision_rejected);

 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_indicator_decide(v_vdc,v_revision_rejected,'reject','Further methodology evidence is required.');

 -- Leave a submitted and a draft revision pending before retiring the family.
 -- Once the final approved version is retired, neither may progress or create
 -- another revision. This protects the family state across later decisions.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_pending:=public.research_indicator_create_revision(v_vdc,v_revision_rejected);
 perform public.research_indicator_bind_source(v_vdc,v_pending,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','numerator');
 perform public.research_indicator_bind_source(v_vdc,v_pending,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','denominator');
 perform public.research_indicator_submit(v_vdc,v_pending);

 v_unsubmitted:=public.research_indicator_create_revision(v_vdc,v_revision_rejected);
 perform public.research_indicator_bind_source(v_vdc,v_unsubmitted,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','numerator');
 perform public.research_indicator_bind_source(v_vdc,v_unsubmitted,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','denominator');

 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_indicator_retire(v_vdc,v_version,'Superseded by revised indicator version.');
 select retired_at into v_retired from public.research_indicator_definitions where id=(select indicator_id from public.research_indicator_versions where id=v_version);
 if v_retired is not null then raise exception 'Retiring an older version retired an indicator that still has another approved version'; end if;
 perform public.research_indicator_retire(v_vdc,v_revision,'Indicator family retired after independent review.');
 select retired_at into v_retired from public.research_indicator_definitions where id=(select indicator_id from public.research_indicator_versions where id=v_version);
 if v_retired is null then raise exception 'Indicator definition was not retired after its final approved version was retired'; end if;

 -- Retired families cannot approve a pending submission, submit an existing
 -- draft, or create another revision from a rejected historical version.
 begin
  perform public.research_indicator_decide(v_vdc,v_pending,'approve','Attempt after family retirement.');
  raise exception 'A pending indicator version was approved after its family was retired';
 exception when sqlstate '55000' then
  get stacked diagnostics v_detail=message_text;
  if v_detail<>'INDICATOR_FAMILY_ALREADY_RETIRED' then raise; end if;
 end;
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 begin
  perform public.research_indicator_submit(v_vdc,v_unsubmitted);
  raise exception 'A draft indicator version was submitted after its family was retired';
 exception when sqlstate '55000' then
  get stacked diagnostics v_detail=message_text;
  if v_detail<>'INDICATOR_FAMILY_ALREADY_RETIRED' then raise; end if;
 end;
 begin
  perform public.research_indicator_create_revision(v_vdc,v_revision_rejected);
  raise exception 'A new revision was created after its family was retired';
 exception when sqlstate '55000' then
  get stacked diagnostics v_detail=message_text;
  if v_detail<>'INDICATOR_FAMILY_ALREADY_RETIRED' then raise; end if;
 end;

 select count(*) into v_count from public.research_indicator_events
 where vdc_id=v_vdc and indicator_id in (
  select indicator_id from public.research_indicator_versions where id in (v_version,v_revision)
 );
 if v_count<8 then raise exception 'Indicator lifecycle event history is incomplete'; end if;

 -- Authenticated clients receive read-only table grants; all writes must use
 -- permission-checked RPCs. Check grants independently of UI controls.
 if has_table_privilege('authenticated','public.research_indicator_definitions','INSERT')
  or has_table_privilege('authenticated','public.research_indicator_definitions','UPDATE')
  or has_table_privilege('authenticated','public.research_indicator_definitions','DELETE')
  or has_table_privilege('authenticated','public.research_indicator_versions','INSERT')
  or has_table_privilege('authenticated','public.research_indicator_versions','UPDATE')
  or has_table_privilege('authenticated','public.research_indicator_versions','DELETE')
  or has_table_privilege('authenticated','public.research_indicator_source_bindings','INSERT')
  or has_table_privilege('authenticated','public.research_indicator_source_bindings','UPDATE')
  or has_table_privilege('authenticated','public.research_indicator_source_bindings','DELETE')
  or has_table_privilege('authenticated','public.research_indicator_events','INSERT')
  or has_table_privilege('authenticated','public.research_indicator_events','UPDATE')
  or has_table_privilege('authenticated','public.research_indicator_events','DELETE')
  or has_table_privilege('authenticated','public.research_indicator_validation_runs','INSERT')
  or has_table_privilege('authenticated','public.research_indicator_validation_runs','UPDATE')
  or has_table_privilege('authenticated','public.research_indicator_validation_runs','DELETE')
  or has_table_privilege('authenticated','public.research_indicator_metadata_rule_sets','INSERT')
  or has_table_privilege('authenticated','public.research_indicator_metadata_rule_sets','UPDATE')
  or has_table_privilege('authenticated','public.research_indicator_metadata_rule_sets','DELETE') then
  raise exception 'Authenticated role unexpectedly has direct write privileges on protected indicator records';
 end if;

 -- Every client-callable lifecycle RPC must be SECURITY DEFINER, pin an empty
 -- search_path, deny anon/PUBLIC execution, and remain callable by authenticated.
 select count(*) into v_count from pg_proc p
 join pg_namespace n on n.oid=p.pronamespace
 where n.nspname='public' and p.proname=any(array[
  'research_indicator_create_draft','research_indicator_update_draft',
  'research_indicator_bind_source','research_indicator_unbind_source',
  'research_indicator_submit','research_indicator_decide',
  'research_indicator_create_revision','research_indicator_retire',
  'research_indicator_validate_draft'
 ]);
 if v_count<>9 then raise exception 'Expected all nine indicator lifecycle RPCs in the function catalogue'; end if;
 if exists (
  select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname=any(array[
   'research_indicator_create_draft','research_indicator_update_draft',
   'research_indicator_bind_source','research_indicator_unbind_source',
   'research_indicator_submit','research_indicator_decide',
   'research_indicator_create_revision','research_indicator_retire',
   'research_indicator_validate_draft'
  ])
  and (
   not p.prosecdef
   or not coalesce(p.proconfig,array[]::text[]) @> array['search_path=""']::text[]
   or has_function_privilege('anon',p.oid,'EXECUTE')
   or not has_function_privilege('authenticated',p.oid,'EXECUTE')
  )
 ) then
  raise exception 'Indicator lifecycle RPC has unsafe execution mode, search_path, or role grants';
 end if;

 -- Internal digest/evaluator and trigger functions must not be directly callable
 -- by API roles; SECURITY DEFINER entry points invoke them under controlled ownership.
 if exists (
  select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public' and p.proname=any(array[
   'research_indicator_definition_digest','research_indicator_evaluate_draft',
   'research_indicator_reject_event_mutation','research_indicator_version_guard',
   'research_indicator_source_binding_guard','research_indicator_source_binding_immutable',
   'research_indicator_reject_validation_run_mutation',
   'research_indicator_reject_rule_set_mutation'
  ])
  and (has_function_privilege('anon',p.oid,'EXECUTE')
   or has_function_privilege('authenticated',p.oid,'EXECUTE'))
 ) then
  raise exception 'An internal indicator helper or trigger function is directly executable by an API role';
 end if;

 -- Exercise database immutability triggers as the disposable CI database owner.
 reset role;
 select id into v_event_id from public.research_indicator_events
  where vdc_id=v_vdc and indicator_version_id=v_version limit 1;
 if v_event_id is null then raise exception 'Expected lifecycle event for immutability test'; end if;
 begin
  update public.research_indicator_events set event_data='{"tampered":true}'::jsonb where id=v_event_id;
  raise exception 'Indicator event history accepted an update';
 exception when sqlstate '55000' then null; end;
 begin
  delete from public.research_indicator_events where id=v_event_id;
  raise exception 'Indicator event history accepted a delete';
 exception when sqlstate '55000' then null; end;

 begin
  update public.research_indicator_validation_runs set warning_count=warning_count+1
   where id=v_validation_run;
  raise exception 'Validation receipt accepted an update';
 exception when sqlstate '55000' then null; end;
 begin
  delete from public.research_indicator_validation_runs where id=v_validation_run;
  raise exception 'Validation receipt accepted a delete';
 exception when sqlstate '55000' then null; end;

 begin
  update public.research_indicator_versions set title='Tampered approved indicator'
   where id=v_version;
  raise exception 'Final indicator version accepted a content mutation';
 exception when sqlstate '55000' then null; end;

 select id into v_binding_num from public.research_indicator_source_bindings
  where vdc_id=v_vdc and indicator_version_id=v_version limit 1;
 if v_binding_num is null then raise exception 'Expected immutable source binding is missing'; end if;
 begin
  update public.research_indicator_source_bindings set question_id='tampered_question'
   where id=v_binding_num;
  raise exception 'Submitted source binding accepted an update';
 exception when sqlstate '55000' then null; end;
 begin
  delete from public.research_indicator_source_bindings where id=v_binding_num;
  raise exception 'Submitted source binding accepted a delete';
 exception when sqlstate '55000' then null; end;

 select rule_set_digest into v_rule_set_digest
  from public.research_indicator_metadata_rule_sets where rule_set_version='metadata-rules-v2';
 if v_rule_set_digest is null then raise exception 'Pinned metadata rule set is missing'; end if;
 begin
  update public.research_indicator_metadata_rule_sets
   set rule_set_digest=repeat('0',64) where rule_set_version='metadata-rules-v2';
  raise exception 'Pinned metadata rule set accepted an update';
 exception when sqlstate '55000' then null; end;
 begin
  delete from public.research_indicator_metadata_rule_sets where rule_set_version='metadata-rules-v2';
  raise exception 'Pinned metadata rule set accepted a delete';
 exception when sqlstate '55000' then null; end;
 set local role authenticated;

 if to_regclass('public.research_responses') is not null
  or to_regclass('public.research_respondent_responses') is not null
  or to_regprocedure('public.research_submit_response(uuid,uuid,uuid,jsonb)') is not null then
  raise exception 'Respondent-response storage or submission endpoint must not exist';
 end if;

 -- A Secretary General in another VDC must not read this VDC's catalogue,
 -- source bindings, event history, or immutable validation receipts.
 reset role;
 select m.user_id into v_other_user
 from public.members m
 join public.member_role_assignments a on a.member_id=m.id and a.vdc_id=v_other_vdc
 join public.roles r on r.id=a.role_id and r.role_code='secretary_general'
 where m.vdc_id=v_other_vdc and a.is_active=true
 limit 1;
 if v_other_user is null then
  raise exception 'Second-VDC Secretary General fixture is missing';
 end if;
 set local role authenticated;
 perform set_config('request.jwt.claim.sub',v_other_user::text,true);
 select count(*) into v_isolation_count from public.research_indicator_definitions where vdc_id=v_vdc;
 if v_isolation_count<>0 then raise exception 'Cross-VDC indicator definitions were visible'; end if;
 select count(*) into v_isolation_count from public.research_indicator_versions where vdc_id=v_vdc;
 if v_isolation_count<>0 then raise exception 'Cross-VDC indicator versions were visible'; end if;
 select count(*) into v_isolation_count from public.research_indicator_source_bindings where vdc_id=v_vdc;
 if v_isolation_count<>0 then raise exception 'Cross-VDC source bindings were visible'; end if;
 select count(*) into v_isolation_count from public.research_indicator_events where vdc_id=v_vdc;
 if v_isolation_count<>0 then raise exception 'Cross-VDC indicator events were visible'; end if;
 select count(*) into v_isolation_count from public.research_indicator_validation_runs where vdc_id=v_vdc;
 if v_isolation_count<>0 then raise exception 'Cross-VDC validation receipts were visible'; end if;

 -- Auditor/read-history authority is read-only and cannot invoke lifecycle RPCs.
 reset role;
 set local role authenticated;
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 begin
  perform public.research_indicator_create_draft(
   v_vdc,'AUDITOR-CREATE','Auditor write denial','water','Synthetic denial test.',
   'count','Count of cases.',null,'All households.','annual','vdc',
   '[]'::jsonb,'{}'::jsonb,'{}'::jsonb,'{}'::jsonb,null,'{"operation":"count"}'::jsonb
  );
  raise exception 'Auditor created an indicator draft';
 exception when insufficient_privilege then null; end;
 begin
  perform public.research_indicator_update_draft(
   v_vdc,v_version,'Auditor update denial','water','Synthetic denial test.',
   'percent','Numerator.', 'Denominator.','Population.','annual','vdc',
   v_disagg,v_missing,v_quality,v_disclosure,'METHOD-AUDIT',v_formula
  );
  raise exception 'Auditor updated an indicator draft';
 exception when insufficient_privilege then null; end;
 begin
  perform public.research_indicator_bind_source(v_vdc,v_version,v_instrument,v_study,'1.0',v_instrument_digest,'water_reliability','context');
  raise exception 'Auditor changed source bindings';
 exception when insufficient_privilege then null; end;
 begin
  perform public.research_indicator_validate_draft(v_vdc,v_version);
  raise exception 'Auditor ran metadata validation';
 exception when insufficient_privilege then null; end;
 begin
  perform public.research_indicator_submit(v_vdc,v_version);
  raise exception 'Auditor submitted an indicator';
 exception when insufficient_privilege then null; end;
 begin
  perform public.research_indicator_decide(v_vdc,v_version,'approve','Auditor decision denial.');
  raise exception 'Auditor approved an indicator';
 exception when insufficient_privilege then null; end;
 begin
  perform public.research_indicator_retire(v_vdc,v_version,'Auditor retirement denial.');
  raise exception 'Auditor retired an indicator';
 exception when insufficient_privilege then null; end;
end
$test$;
 
reset role;
do $calculation_draft_immutability$
declare
 v_id uuid;
 v_blocked boolean;
begin
 select id into v_id from public.research_calculation_drafts limit 1;
 if v_id is null then raise exception 'Calculation draft fixture was not persisted'; end if;
 v_blocked:=false;
 begin
  update public.research_calculation_drafts set status='changed' where id=v_id;
 exception when sqlstate '55000' then v_blocked:=true;
 end;
 if not v_blocked then raise exception 'Calculation draft history accepted an update'; end if;
 v_blocked:=false;
 begin
  delete from public.research_calculation_drafts where id=v_id;
 exception when sqlstate '55000' then v_blocked:=true;
 end;
 if not v_blocked then raise exception 'Calculation draft history accepted a delete'; end if;

 select id into v_id from public.research_calculation_source_evidence_reviews limit 1;
 if v_id is null then raise exception 'Source evidence review fixture was not persisted'; end if;
 v_blocked:=false;
 begin
  update public.research_calculation_source_evidence_reviews set review_hash=repeat('f',64) where id=v_id;
 exception when sqlstate '55000' then v_blocked:=true;
 end;
 if not v_blocked then raise exception 'Source evidence review accepted an update'; end if;
 v_blocked:=false;
 begin
  delete from public.research_calculation_source_evidence_reviews where id=v_id;
 exception when sqlstate '55000' then v_blocked:=true;
 end;
 if not v_blocked then raise exception 'Source evidence review accepted a delete'; end if;

 select id into v_id from public.research_calculation_draft_quality_receipts limit 1;
 if v_id is null then raise exception 'Quality receipt fixture was not persisted'; end if;
 v_blocked:=false;
 begin
  update public.research_calculation_draft_quality_receipts set receipt_hash=repeat('f',64) where id=v_id;
 exception when sqlstate '55000' then v_blocked:=true;
 end;
 if not v_blocked then raise exception 'Quality receipt history accepted an update'; end if;
 v_blocked:=false;
 begin
  delete from public.research_calculation_draft_quality_receipts where id=v_id;
 exception when sqlstate '55000' then v_blocked:=true;
 end;
 if not v_blocked then raise exception 'Quality receipt history accepted a delete'; end if;
end
$calculation_draft_immutability$;

rollback;
