-- Deterministic metadata-only validation before indicator submission.
-- No respondent answers, assessment tables, calculations or publication are introduced.
begin;

create or replace function public.research_indicator_validate_draft(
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
 if v_operation not in ('count','ratio') then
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

 if v_item.methodology_ref is null then
  v_findings:=v_findings||jsonb_build_array(jsonb_build_object(
   'code','methodology_reference_missing','severity','warning','message',
   'Add a methodology reference before independent technical review where one is available.'));
  v_warnings:=v_warnings+1;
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
 v_digest text;
 v_sources integer;
 v_validation jsonb;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_SUBMIT_NOT_AUTHORISED';
 end if;
 select * into v_item from public.research_indicator_versions
 where id=p_version_id and vdc_id=p_vdc_id and status='draft' for update;
 if not found then raise exception using errcode='22023',message='INDICATOR_DRAFT_NOT_FOUND'; end if;

 v_validation:=public.research_indicator_validate_draft(p_vdc_id,p_version_id);
 if coalesce((v_validation->>'valid')::boolean,false) is not true then
  raise exception using errcode='22023',message='INDICATOR_DRAFT_QUALITY_VALIDATION_FAILED',
   detail=v_validation::text;
 end if;

 select count(*) into v_sources from public.research_indicator_source_bindings
 where vdc_id=p_vdc_id and indicator_version_id=p_version_id;
 v_digest:=public.research_indicator_definition_digest(p_version_id,p_vdc_id);
 if v_digest is null or v_digest !~ '^[0-9a-f]{64}$' then
  raise exception using errcode='22023',message='INDICATOR_DEFINITION_DIGEST_COULD_NOT_BE_COMPUTED';
 end if;
 update public.research_indicator_versions
 set status='submitted',submitted_at=now(),definition_digest=v_digest,updated_at=now()
 where id=p_version_id and vdc_id=p_vdc_id and status='draft';
 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_item.indicator_id,p_version_id,v_actor,'version_submitted',
  jsonb_build_object('definition_digest',v_digest,'source_binding_count',v_sources,
   'quality_validation_status',v_validation->>'status',
   'quality_warning_count',v_validation->'warning_count'));
 return p_version_id;
end;
$function$;

revoke all on function public.research_indicator_submit(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_indicator_submit(uuid,uuid) to authenticated;

commit;
