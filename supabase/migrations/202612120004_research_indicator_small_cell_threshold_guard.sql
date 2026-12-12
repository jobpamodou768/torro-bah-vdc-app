-- Strengthen small-cell disclosure validation without mutating prior rule history.
-- Existing validation receipts remain pinned to metadata-rules-v1; new validations
-- use immutable metadata-rules-v2 with an enforced minimum cell size of five.
begin;

do $seed$
declare
 v_rules jsonb;
 v_expected_digest text;
 v_existing public.research_indicator_metadata_rule_sets%rowtype;
begin
 select rule_definitions into v_rules
 from public.research_indicator_metadata_rule_sets
 where rule_set_version='metadata-rules-v1';
 if v_rules is null then
  raise exception using errcode='55000',message='INDICATOR_METADATA_RULE_SET_V1_UNAVAILABLE';
 end if;
 v_rules:=jsonb_set(v_rules,'{rules}',v_rules->'rules'||jsonb_build_array(
  jsonb_build_object('code','small_cell_threshold_invalid','dimension','disclosure','severity','block')
 ));
 v_expected_digest:=encode(extensions.digest(convert_to(v_rules::text,'UTF8'),'sha256'),'hex');
 insert into public.research_indicator_metadata_rule_sets(rule_set_version,rule_definitions,rule_set_digest)
 values('metadata-rules-v2',v_rules,v_expected_digest)
 on conflict(rule_set_version) do nothing;

 -- An existing immutable row is acceptable only when it is exactly the
 -- canonical v2 definition derived above. Never silently accept a stale or
 -- pre-seeded rule set merely because its version key already exists.
 select * into v_existing
 from public.research_indicator_metadata_rule_sets
 where rule_set_version='metadata-rules-v2';
 if not found
  or v_existing.rule_definitions is distinct from v_rules
  or v_existing.rule_set_digest is distinct from v_expected_digest
  or v_existing.rule_set_digest is distinct from
     encode(extensions.digest(convert_to(v_existing.rule_definitions::text,'UTF8'),'sha256'),'hex') then
  raise exception using errcode='55000',message='INDICATOR_METADATA_RULE_SET_V2_INTEGRITY_MISMATCH';
 end if;
end;
$seed$;

create or replace function public.research_indicator_evaluate_draft(
 p_vdc_id uuid,p_version_id uuid
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_item public.research_indicator_versions%rowtype;
 v_findings jsonb:='[]'::jsonb;
 v_blocking integer:=0;
 v_warnings integer:=0;
 v_invalid integer:=0;
 v_sources integer:=0;
 v_numerator integer:=0;
 v_denominator integer:=0;
 v_operation text;
 v_digest text;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('audit_research_history',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_VALIDATION_NOT_AUTHORISED';
 end if;

 select * into v_item from public.research_indicator_versions
 where id=p_version_id and vdc_id=p_vdc_id;
 if not found then
  raise exception using errcode='22023',message='INDICATOR_VERSION_NOT_FOUND';
 end if;
 if v_item.status not in ('draft','submitted') then
  raise exception using errcode='55000',message='INDICATOR_VERSION_NOT_VALIDATABLE';
 end if;

 v_operation:=v_item.formula_spec->>'operation';
 if coalesce(v_operation,'') not in ('count','ratio') then
  v_findings:=v_findings||jsonb_build_array(jsonb_build_object(
   'code','formula_operation_unsupported','severity','block','message',
   'Select a supported formula operation: count or ratio.'));
  v_blocking:=v_blocking+1;
 end if;
 if v_operation='ratio' and nullif(btrim(v_item.denominator_definition),'') is null then
  v_findings:=v_findings||jsonb_build_array(jsonb_build_object(
   'code','ratio_denominator_missing','severity','block','message',
   'A ratio indicator must define its denominator.'));
  v_blocking:=v_blocking+1;
 end if;

 if not (v_item.missing_value_rules ? 'missing')
  or not (v_item.missing_value_rules ? 'refused')
  or not (v_item.missing_value_rules ? 'not_applicable') then
  v_findings:=v_findings||jsonb_build_array(jsonb_build_object(
   'code','missing_states_not_distinct','severity','block','message',
   'Define separate handling for missing, refused and not-applicable values.'));
  v_blocking:=v_blocking+1;
 end if;

 if jsonb_typeof(v_item.quality_rules)<>'object' or v_item.quality_rules='{}'::jsonb then
  v_findings:=v_findings||jsonb_build_array(jsonb_build_object(
   'code','quality_rules_missing','severity','block','message',
   'Add at least one explicit quality rule to the indicator definition.'));
  v_blocking:=v_blocking+1;
 end if;

 if v_item.disclosure_rules->'small_cell_suppression' is distinct from 'true'::jsonb then
  v_findings:=v_findings||jsonb_build_array(jsonb_build_object(
   'code','small_cell_suppression_missing','severity','block','message',
   'Enable small-cell suppression in the disclosure policy.'));
  v_blocking:=v_blocking+1;
 end if;

 -- Require a whole-number minimum cell size of at least five. CASE prevents
 -- invalid text/boolean/object JSON values from reaching the numeric cast.
 if not (case
  when jsonb_typeof(v_item.disclosure_rules->'minimum_cell_size')='number' then
   (v_item.disclosure_rules->>'minimum_cell_size')::numeric>=5
   and trunc((v_item.disclosure_rules->>'minimum_cell_size')::numeric)
       =(v_item.disclosure_rules->>'minimum_cell_size')::numeric
  else false
 end) then
  v_findings:=v_findings||jsonb_build_array(jsonb_build_object(
   'code','small_cell_threshold_invalid','severity','block','message',
   'Set minimum_cell_size to a whole number of at least 5.'));
  v_blocking:=v_blocking+1;
 end if;

 select count(*) into v_invalid
 from jsonb_array_elements(v_item.disaggregation_schema) as x(value)
 where jsonb_typeof(x.value)<>'string'
  or coalesce(x.value #>> '{}','') !~ '^[a-z][a-z0-9_]{1,39}$';
 if v_invalid>0 then
  v_findings:=v_findings||jsonb_build_array(jsonb_build_object(
   'code','disaggregation_identifier_invalid','severity','block','message',
   'Disaggregation entries must be stable lowercase identifiers.'));
  v_blocking:=v_blocking+1;
 end if;
 select count(*) into v_invalid from (
  select x.value #>> '{}' as dimension
  from jsonb_array_elements(v_item.disaggregation_schema) as x(value)
  group by x.value #>> '{}' having count(*)>1
 ) duplicates;
 if v_invalid>0 then
  v_findings:=v_findings||jsonb_build_array(jsonb_build_object(
   'code','disaggregation_identifier_duplicated','severity','block','message',
   'Remove duplicate disaggregation dimensions.'));
  v_blocking:=v_blocking+1;
 end if;

 select count(*),count(*) filter(where source_role='numerator'),
  count(*) filter(where source_role='denominator')
 into v_sources,v_numerator,v_denominator
 from public.research_indicator_source_bindings
 where vdc_id=p_vdc_id and indicator_version_id=p_version_id;
 if v_numerator=0 then
  v_findings:=v_findings||jsonb_build_array(jsonb_build_object(
   'code','numerator_source_missing','severity','block','message',
   'Bind at least one approved questionnaire question to the numerator.'));
  v_blocking:=v_blocking+1;
 end if;
 if nullif(btrim(v_item.denominator_definition),'') is not null and v_denominator=0 then
  v_findings:=v_findings||jsonb_build_array(jsonb_build_object(
   'code','denominator_source_missing','severity','block','message',
   'Bind at least one approved questionnaire question to the denominator.'));
  v_blocking:=v_blocking+1;
 end if;
 if v_sources=0 then
  v_findings:=v_findings||jsonb_build_array(jsonb_build_object(
   'code','source_binding_missing','severity','block','message',
   'Bind this indicator to its approved source questions.'));
  v_blocking:=v_blocking+1;
 end if;

 select count(*) into v_invalid
 from public.research_indicator_source_bindings b
 join public.research_instruments i
  on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
  and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
 where b.vdc_id=p_vdc_id and b.indicator_version_id=p_version_id
  and (i.status<>'approved' or i.content_digest<>b.instrument_digest
   or (select count(*) from jsonb_array_elements(i.question_schema) as q(value)
       where q.value->>'id'=b.question_id)<>1);
 if v_invalid>0 then
  v_findings:=v_findings||jsonb_build_array(jsonb_build_object(
   'code','source_lineage_invalid','severity','block','message',
   'A source binding is not present exactly once in its exact approved questionnaire version.'));
  v_blocking:=v_blocking+1;
 end if;

 v_digest:=public.research_indicator_definition_digest(p_version_id,p_vdc_id);
 return jsonb_build_object(
  'valid',v_blocking=0,
  'status',case when v_blocking>0 then 'blocked' when v_warnings>0 then 'warning' else 'pass' end,
  'blocking_count',v_blocking,'warning_count',v_warnings,
  'candidate_digest',v_digest,'findings',v_findings
 );
end;
$function$;


revoke all on function public.research_indicator_evaluate_draft(uuid,uuid) from public,anon,authenticated;

create or replace function public.research_indicator_validate_draft(
 p_vdc_id uuid,p_version_id uuid
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_item public.research_indicator_versions%rowtype;
 v_result jsonb;
 v_run uuid;
 v_status text;
 v_rule_set public.research_indicator_metadata_rule_sets%rowtype;
begin
 if v_actor is null or (
  not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='INDICATOR_VALIDATION_NOT_AUTHORISED';
 end if;
 select * into v_item from public.research_indicator_versions
 where id=p_version_id and vdc_id=p_vdc_id;
 if not found then raise exception using errcode='22023',message='INDICATOR_VERSION_NOT_FOUND'; end if;
 select * into v_rule_set from public.research_indicator_metadata_rule_sets
 where rule_set_version='metadata-rules-v2';
 if not found or v_rule_set.rule_set_digest !~ '^[0-9a-f]{64}$' then
  raise exception using errcode='55000',message='INDICATOR_METADATA_RULE_SET_UNAVAILABLE';
 end if;

 v_result:=public.research_indicator_evaluate_draft(p_vdc_id,p_version_id);
 v_status:=case when coalesce((v_result->>'valid')::boolean,false) then 'passed' else 'blocked' end;
 insert into public.research_indicator_validation_runs(
  vdc_id,indicator_id,indicator_version_id,actor_user_id,candidate_digest,
  validator_version,rule_set_version,rule_set_digest,status,blocking_count,warning_count,findings
 ) values (
  p_vdc_id,v_item.indicator_id,p_version_id,v_actor,
  v_result->>'candidate_digest','metadata-v2',v_rule_set.rule_set_version,
  v_rule_set.rule_set_digest,v_status,
  coalesce((v_result->>'blocking_count')::integer,0),
  coalesce((v_result->>'warning_count')::integer,0),
  coalesce(v_result->'findings','[]'::jsonb)
 ) returning id into v_run;

 insert into public.research_indicator_events(
  vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data,validation_run_id
 ) values (
  p_vdc_id,v_item.indicator_id,p_version_id,v_actor,'version_validated',
  jsonb_build_object('validation_run_id',v_run,'candidate_digest',v_result->>'candidate_digest',
   'validator_version','metadata-v2','rule_set_version',v_rule_set.rule_set_version,
   'rule_set_digest',v_rule_set.rule_set_digest,'status',v_status,
   'blocking_count',v_result->'blocking_count','warning_count',v_result->'warning_count'),v_run
 );
 return v_result||jsonb_build_object('validation_run_id',v_run,
  'validator_version','metadata-v2','rule_set_version',v_rule_set.rule_set_version,
  'rule_set_digest',v_rule_set.rule_set_digest);
end;
$function$;
revoke all on function public.research_indicator_validate_draft(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_indicator_validate_draft(uuid,uuid) to authenticated;

create or replace function public.research_indicator_submit(
 p_vdc_id uuid,p_version_id uuid
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_item public.research_indicator_versions%rowtype;
 v_definition public.research_indicator_definitions%rowtype;
 v_digest text;
 v_sources integer;
 v_validation jsonb;
 v_validation_run uuid;
 v_rule_set public.research_indicator_metadata_rule_sets%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_SUBMIT_NOT_AUTHORISED';
 end if;
 select * into v_item from public.research_indicator_versions
 where id=p_version_id and vdc_id=p_vdc_id and status='draft' for update;
 if not found then raise exception using errcode='22023',message='INDICATOR_DRAFT_NOT_FOUND'; end if;

 select * into v_definition from public.research_indicator_definitions
 where id=v_item.indicator_id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='23503',message='INDICATOR_FAMILY_NOT_FOUND'; end if;
 if v_definition.retired_at is not null then
  raise exception using errcode='55000',message='INDICATOR_FAMILY_ALREADY_RETIRED';
 end if;

 select * into v_rule_set from public.research_indicator_metadata_rule_sets
 where rule_set_version='metadata-rules-v2';
 if not found then raise exception using errcode='55000',message='INDICATOR_METADATA_RULE_SET_UNAVAILABLE'; end if;
 v_validation:=public.research_indicator_evaluate_draft(p_vdc_id,p_version_id);
 if coalesce((v_validation->>'valid')::boolean,false) is not true then
  raise exception using errcode='22023',message='INDICATOR_DRAFT_QUALITY_VALIDATION_FAILED',
   detail=v_validation::text;
 end if;
 v_digest:=public.research_indicator_definition_digest(p_version_id,p_vdc_id);
 if v_digest is null or v_digest !~ '^[0-9a-f]{64}$' then
  raise exception using errcode='22023',message='INDICATOR_DEFINITION_DIGEST_COULD_NOT_BE_COMPUTED';
 end if;

 select id into v_validation_run
 from public.research_indicator_validation_runs
 where vdc_id=p_vdc_id and indicator_version_id=p_version_id
  and candidate_digest=v_digest and status='passed'
  and rule_set_version=v_rule_set.rule_set_version and rule_set_digest=v_rule_set.rule_set_digest
 order by created_at desc,id desc limit 1;
 if v_validation_run is null then
  insert into public.research_indicator_validation_runs(
   vdc_id,indicator_id,indicator_version_id,actor_user_id,candidate_digest,
   validator_version,rule_set_version,rule_set_digest,status,blocking_count,warning_count,findings
  ) values (
   p_vdc_id,v_item.indicator_id,p_version_id,v_actor,v_digest,'metadata-v2',
   v_rule_set.rule_set_version,v_rule_set.rule_set_digest,'passed',
   coalesce((v_validation->>'blocking_count')::integer,0),
   coalesce((v_validation->>'warning_count')::integer,0),
   coalesce(v_validation->'findings','[]'::jsonb)
  ) returning id into v_validation_run;
  insert into public.research_indicator_events(
   vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data,validation_run_id
  ) values (
   p_vdc_id,v_item.indicator_id,p_version_id,v_actor,'version_validated',
   jsonb_build_object('validation_run_id',v_validation_run,'candidate_digest',v_digest,
    'validator_version','metadata-v2','rule_set_version',v_rule_set.rule_set_version,
    'rule_set_digest',v_rule_set.rule_set_digest,'status','passed',
    'blocking_count',v_validation->'blocking_count','warning_count',v_validation->'warning_count'),v_validation_run
  );
 end if;

 select count(*) into v_sources from public.research_indicator_source_bindings
 where vdc_id=p_vdc_id and indicator_version_id=p_version_id;
 update public.research_indicator_versions
 set status='submitted',submitted_at=now(),definition_digest=v_digest,updated_at=now()
 where id=p_version_id and vdc_id=p_vdc_id and status='draft';
 insert into public.research_indicator_events(
  vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data,validation_run_id
 ) values (
  p_vdc_id,v_item.indicator_id,p_version_id,v_actor,'version_submitted',
  jsonb_build_object('definition_digest',v_digest,'source_binding_count',v_sources,
   'quality_validation_status',v_validation->>'status',
   'quality_warning_count',v_validation->'warning_count',
   'rule_set_version',v_rule_set.rule_set_version,'rule_set_digest',v_rule_set.rule_set_digest,
   'validation_run_id',v_validation_run),v_validation_run
 );
 return p_version_id;
end;
$function$;
revoke all on function public.research_indicator_submit(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_indicator_submit(uuid,uuid) to authenticated;

commit;
