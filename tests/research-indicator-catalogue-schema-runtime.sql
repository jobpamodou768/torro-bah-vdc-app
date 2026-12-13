-- Statistical indicator catalogue schema runtime acceptance tests.
-- Synthetic disposable PostgreSQL/Supabase fixture; no respondent data.
begin;
set local role authenticated;
do $test$
declare
 v_vdc uuid:='20000000-0000-4000-8000-000000000002';
 v_other_vdc uuid:='21000000-0000-4000-8000-000000000021';
 v_sg uuid:='10000000-0000-4000-8000-000000000001';
 v_chair uuid:='12000000-0000-4000-8000-000000000012';
 v_study uuid;
 v_instrument uuid;
 v_indicator uuid;
 v_version uuid;
 v_digest text;
 v_schema jsonb:='[
  {"id":"water_source","label":"What is the household main water source?","type":"single_choice","required":true,"options":["piped","well","borehole"]},
  {"id":"reliable_access","label":"Is water reliably available?","type":"boolean","required":true}
 ]'::jsonb;
 v_count integer;
begin
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_study:=public.research_create_study(v_vdc,'IND-CAT-CI','Indicator catalogue synthetic study',
  'Synthetic CI fixture for VDC indicator source binding and immutable version safeguards.',null,null,null);
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_approve_study(v_vdc,v_study);

 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_instrument:=public.research_create_instrument(v_vdc,v_study,'IND-INST-01','1.0',
  'Synthetic indicator source questionnaire','Synthetic questionnaire for indicator catalogue CI.',v_schema);
 perform public.research_submit_instrument(v_vdc,v_instrument);
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_decide_instrument(v_vdc,v_instrument,'approve','Synthetic CI instrument review.');
 select content_digest into v_digest from public.research_instruments where id=v_instrument;

 reset role;
 insert into public.research_indicator_definitions(vdc_id,indicator_code,created_by)
 values(v_vdc,'WATER_ACCESS',v_sg) returning id into v_indicator;

 insert into public.research_indicator_versions(
  vdc_id,indicator_id,version_no,title,domain_code,definition_text,unit_code,
  numerator_definition,denominator_definition,population_definition,reference_period,
  created_by
 ) values (
  v_vdc,v_indicator,1,'Households with reliable water access','water',
  'Proportion of households reporting reliable access to their primary water source.','percent',
  'Number of surveyed households reporting reliable water access.',
  'Number of surveyed households with a valid response to the water reliability question.',
  'Households within the VDC covered by the approved study.','annual',v_sg
 ) returning id into v_version;

 insert into public.research_indicator_source_bindings(
  vdc_id,indicator_version_id,instrument_id,study_id,instrument_version,instrument_digest,
  question_id,source_role
 ) values(v_vdc,v_version,v_instrument,v_study,'1.0',v_digest,'reliable_access','numerator');

 select count(*) into v_count from public.research_indicator_source_bindings
 where indicator_version_id=v_version and question_id='reliable_access';
 if v_count<>1 then raise exception 'Valid exact instrument question binding was not stored'; end if;

 -- Unknown question identifiers must fail; labels and array positions are not accepted.
 begin
  insert into public.research_indicator_source_bindings(
   vdc_id,indicator_version_id,instrument_id,study_id,instrument_version,instrument_digest,
   question_id,source_role
  ) values(v_vdc,v_version,v_instrument,v_study,'1.0',v_digest,'household_water','context');
  raise exception 'Unknown source question identifier was accepted';
 exception when check_violation then null; end;

 -- Cross-VDC indicator/version binding must fail through the composite foreign key.
 begin
  insert into public.research_indicator_source_bindings(
   vdc_id,indicator_version_id,instrument_id,study_id,instrument_version,instrument_digest,
   question_id,source_role
  ) values(v_other_vdc,v_version,v_instrument,v_study,'1.0',v_digest,'water_source','context');
  raise exception 'Cross-VDC indicator source binding was accepted';
 exception when foreign_key_violation then null; end;

 -- Submission freezes the definition and all source bindings.
 update public.research_indicator_versions
 set status='submitted',submitted_at=now(),definition_digest=repeat('a',64),updated_at=now()
 where id=v_version and vdc_id=v_vdc;

 begin
  update public.research_indicator_versions set title='Tampered after submission'
   where id=v_version and vdc_id=v_vdc;
  raise exception 'Submitted indicator definition mutation succeeded';
 exception when sqlstate '55000' then null; end;

 begin
  delete from public.research_indicator_source_bindings where indicator_version_id=v_version;
  raise exception 'Submitted indicator source binding deletion succeeded';
 exception when sqlstate '55000' then null; end;

 -- Event history is append-only.
 insert into public.research_indicator_events(
  vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data
 ) values(v_vdc,v_indicator,v_version,v_sg,'version_submitted','{}'::jsonb);

 begin
  delete from public.research_indicator_events where indicator_version_id=v_version;
  raise exception 'Indicator event deletion succeeded';
 exception when sqlstate '55000' then null; end;

 -- A reviewer cannot be the creator; digest must be present after draft.
 begin
  update public.research_indicator_versions
  set status='approved',reviewed_by=v_sg,reviewed_at=now()
  where id=v_version and vdc_id=v_vdc;
  raise exception 'Self-review state was accepted';
 exception when check_violation then null; end;

 if to_regclass('public.research_responses') is not null
  or to_regclass('public.research_respondent_responses') is not null
  or to_regprocedure('public.research_submit_response(uuid,uuid,uuid,jsonb)') is not null then
  raise exception 'Respondent-response storage or submission endpoint must not exist';
 end if;
end
$test$;

do $rule_set_integrity$
declare
 v_rules jsonb;
 v_stored_digest text;
 v_expected_digest text;
begin
 select rule_definitions,rule_set_digest
 into v_rules,v_stored_digest
 from public.research_indicator_metadata_rule_sets
 where rule_set_version='metadata-rules-v2';
 if not found then
  raise exception 'Immutable metadata-rules-v2 catalogue entry is missing';
 end if;
 v_expected_digest:=encode(extensions.digest(convert_to(v_rules::text,'UTF8'),'sha256'),'hex');
 if v_stored_digest is distinct from v_expected_digest then
  raise exception 'metadata-rules-v2 digest does not match its immutable rule definitions';
 end if;
 if not exists(
  select 1 from jsonb_array_elements(v_rules->'rules') as rule(value)
  where rule.value->>'code'='small_cell_threshold_invalid'
    and rule.value->>'dimension'='disclosure'
    and rule.value->>'severity'='block'
 ) then
  raise exception 'metadata-rules-v2 is missing its blocking small-cell threshold rule';
 end if;
end
$rule_set_integrity$;

rollback;
