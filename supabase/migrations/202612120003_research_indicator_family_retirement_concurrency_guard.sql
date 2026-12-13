-- Serialize indicator-family approval, submission, revision and retirement.
-- All lifecycle transitions lock the version row first, then its parent definition.
-- A retired family cannot receive new submissions, revisions or approvals.
begin;

create or replace function public.research_indicator_decide(
 p_vdc_id uuid,p_version_id uuid,p_decision text,p_note text default null
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_item public.research_indicator_versions%rowtype;
 v_definition public.research_indicator_definitions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  or public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_REVIEW_NOT_AUTHORISED_OR_ROLE_CONFLICT';
 end if;
 if p_decision is null or p_decision not in ('approve','reject')
  or (p_decision='reject' and length(btrim(coalesce(p_note,''))) not between 5 and 2000)
  or (p_note is not null and length(p_note)>2000) then
  raise exception using errcode='22023',message='INDICATOR_REVIEW_DECISION_INVALID';
 end if;

 select * into v_item from public.research_indicator_versions
 where id=p_version_id and vdc_id=p_vdc_id and status='submitted' for update;
 if not found then raise exception using errcode='22023',message='INDICATOR_VERSION_NOT_PENDING_REVIEW'; end if;

 -- Parent-row lock serializes decisions for different versions in the same family.
 select * into v_definition from public.research_indicator_definitions
 where id=v_item.indicator_id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='23503',message='INDICATOR_FAMILY_NOT_FOUND'; end if;
 if p_decision='approve' and v_definition.retired_at is not null then
  raise exception using errcode='55000',message='INDICATOR_FAMILY_ALREADY_RETIRED';
 end if;

 if v_item.created_by=v_actor then
  raise exception using errcode='42501',message='INDICATOR_SELF_REVIEW_NOT_ALLOWED';
 end if;
 if public.research_indicator_definition_digest(p_version_id,p_vdc_id)<>v_item.definition_digest then
  raise exception using errcode='23514',message='INDICATOR_DEFINITION_DIGEST_MISMATCH';
 end if;
 update public.research_indicator_versions
 set status=case p_decision when 'approve' then 'approved' else 'rejected' end,
  reviewed_by=v_actor,reviewed_at=now(),review_note=nullif(btrim(coalesce(p_note,'')),''),
  updated_at=now()
 where id=p_version_id and vdc_id=p_vdc_id;
 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_item.indicator_id,p_version_id,v_actor,
  case p_decision when 'approve' then 'version_approved' else 'version_rejected' end,
  jsonb_build_object('note',nullif(btrim(coalesce(p_note,'')),''),'definition_digest',v_item.definition_digest));
 return p_version_id;
end;
$function$;

create or replace function public.research_indicator_create_revision(
 p_vdc_id uuid,p_source_version_id uuid
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_source public.research_indicator_versions%rowtype;
 v_definition public.research_indicator_definitions%rowtype;
 v_next integer;
 v_new uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_REVISION_CREATE_NOT_AUTHORISED';
 end if;
 select * into v_source from public.research_indicator_versions
 where id=p_source_version_id and vdc_id=p_vdc_id and status in ('approved','rejected') for update;
 if not found then raise exception using errcode='22023',message='INDICATOR_SOURCE_VERSION_NOT_REVISIONABLE'; end if;

 select * into v_definition from public.research_indicator_definitions
 where id=v_source.indicator_id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='23503',message='INDICATOR_FAMILY_NOT_FOUND'; end if;
 if v_definition.retired_at is not null then
  raise exception using errcode='55000',message='INDICATOR_FAMILY_ALREADY_RETIRED';
 end if;

 select coalesce(max(version_no),0)+1 into v_next
 from public.research_indicator_versions
 where indicator_id=v_source.indicator_id and vdc_id=p_vdc_id;
 insert into public.research_indicator_versions(
  vdc_id,indicator_id,version_no,title,domain_code,definition_text,unit_code,
  numerator_definition,denominator_definition,population_definition,reference_period,
  geography_level,disaggregation_schema,missing_value_rules,quality_rules,disclosure_rules,
  methodology_ref,formula_spec,created_by,supersedes_version_id
 ) values (
  p_vdc_id,v_source.indicator_id,v_next,v_source.title,v_source.domain_code,v_source.definition_text,
  v_source.unit_code,v_source.numerator_definition,v_source.denominator_definition,
  v_source.population_definition,v_source.reference_period,v_source.geography_level,
  v_source.disaggregation_schema,v_source.missing_value_rules,v_source.quality_rules,
  v_source.disclosure_rules,v_source.methodology_ref,v_source.formula_spec,v_actor,v_source.id
 ) returning id into v_new;
 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_source.indicator_id,v_new,v_actor,'version_created',
  jsonb_build_object('version_no',v_next,'supersedes_version_id',v_source.id));
 return v_new;
end;
$function$;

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
 where rule_set_version='metadata-rules-v1';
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
   p_vdc_id,v_item.indicator_id,p_version_id,v_actor,v_digest,'metadata-v1',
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
    'validator_version','metadata-v1','rule_set_version',v_rule_set.rule_set_version,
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

create or replace function public.research_indicator_retire(
 p_vdc_id uuid,p_version_id uuid,p_note text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_item public.research_indicator_versions%rowtype;
 v_definition public.research_indicator_definitions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  or public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_RETIRE_NOT_AUTHORISED_OR_ROLE_CONFLICT';
 end if;
 if p_note is null or length(btrim(p_note)) not between 5 and 2000 then
  raise exception using errcode='22023',message='INDICATOR_RETIRE_REASON_REQUIRED';
 end if;
 select * into v_item from public.research_indicator_versions
 where id=p_version_id and vdc_id=p_vdc_id and status='approved' for update;
 if not found then raise exception using errcode='22023',message='APPROVED_INDICATOR_VERSION_NOT_FOUND'; end if;

 -- Lock the shared family row before checking for other active approved versions.
 select * into v_definition from public.research_indicator_definitions
 where id=v_item.indicator_id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='23503',message='INDICATOR_FAMILY_NOT_FOUND'; end if;
 if v_definition.retired_at is not null then
  raise exception using errcode='55000',message='INDICATOR_FAMILY_ALREADY_RETIRED';
 end if;

 update public.research_indicator_versions
 set status='retired',review_note=btrim(p_note),updated_at=now()
 where id=p_version_id and vdc_id=p_vdc_id;

 if not exists(
  select 1 from public.research_indicator_versions active
  where active.indicator_id=v_item.indicator_id and active.vdc_id=p_vdc_id
   and active.id<>p_version_id and active.status='approved'
 ) then
  update public.research_indicator_definitions
  set retired_at=coalesce(retired_at,now())
  where id=v_item.indicator_id and vdc_id=p_vdc_id;
 end if;

 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_item.indicator_id,p_version_id,v_actor,'version_retired',
  jsonb_build_object('reason',btrim(p_note)));
 return p_version_id;
end;
$function$;

revoke all on function public.research_indicator_decide(uuid,uuid,text,text) from public,anon,authenticated;
revoke all on function public.research_indicator_create_revision(uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_indicator_submit(uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_indicator_retire(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.research_indicator_decide(uuid,uuid,text,text) to authenticated;
grant execute on function public.research_indicator_create_revision(uuid,uuid) to authenticated;
grant execute on function public.research_indicator_submit(uuid,uuid) to authenticated;
grant execute on function public.research_indicator_retire(uuid,uuid,text) to authenticated;

commit;
