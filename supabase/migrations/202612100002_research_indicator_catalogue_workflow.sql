-- Permission-gated authoring and independent review RPCs for the indicator catalogue.
-- No role grants are assigned; governance must separately assign the reviewer capability.
begin;

-- Indicator authors/reviewers may inspect approved questionnaire definitions for source binding.
-- Draft instruments remain hidden unless the user has instrument-management/review authority.
drop policy if exists research_instruments_read on public.research_instruments;
create policy research_instruments_read on public.research_instruments
 for select to authenticated using (
  public.has_vdc_permission('manage_research_instruments',vdc_id)
  or public.has_vdc_permission('approve_research_instruments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or (
   status='approved' and (
    public.has_vdc_permission('manage_research_indicators',vdc_id)
    or public.has_vdc_permission('review_research_indicators',vdc_id)
   )
  )
 );

alter table public.research_indicator_events
 drop constraint if exists research_indicator_events_event_type_check;
alter table public.research_indicator_events
 add constraint research_indicator_events_event_type_check
 check (event_type in ('definition_created','version_created','version_updated',
  'source_bound','source_unbound','version_submitted','version_approved','version_rejected','version_retired'));

create or replace function public.research_indicator_definition_digest(p_version_id uuid,p_vdc_id uuid)
returns text
language sql stable set search_path=''
as $function$
 select encode(extensions.digest(convert_to(
  jsonb_build_object(
   'digest_format','torro-bah-indicator-definition-v1',
   'vdc_id',v.vdc_id,
   'indicator_id',v.indicator_id,
   'version_no',v.version_no,
   'title',v.title,
   'domain_code',v.domain_code,
   'definition_text',v.definition_text,
   'unit_code',v.unit_code,
   'numerator_definition',v.numerator_definition,
   'denominator_definition',v.denominator_definition,
   'population_definition',v.population_definition,
   'reference_period',v.reference_period,
   'geography_level',v.geography_level,
   'disaggregation_schema',v.disaggregation_schema,
   'missing_value_rules',v.missing_value_rules,
   'quality_rules',v.quality_rules,
   'disclosure_rules',v.disclosure_rules,
   'methodology_ref',v.methodology_ref,
   'formula_spec',v.formula_spec,
   'sources',coalesce((
    select jsonb_agg(jsonb_build_object(
      'instrument_id',b.instrument_id,
      'study_id',b.study_id,
      'instrument_version',b.instrument_version,
      'instrument_digest',b.instrument_digest,
      'question_id',b.question_id,
      'source_role',b.source_role
     ) order by b.source_role,b.instrument_id,b.question_id)
    from public.research_indicator_source_bindings b
    where b.indicator_version_id=v.id and b.vdc_id=v.vdc_id
   ),'[]'::jsonb)
  )::text,'UTF8'),'sha256'),'hex')
 from public.research_indicator_versions v
 where v.id=p_version_id and v.vdc_id=p_vdc_id;
$function$;
revoke all on function public.research_indicator_definition_digest(uuid,uuid) from public,anon,authenticated;

create or replace function public.research_indicator_create_draft(
 p_vdc_id uuid,p_indicator_code text,p_title text,p_domain_code text,
 p_definition_text text,p_unit_code text,p_numerator_definition text,
 p_denominator_definition text,p_population_definition text,p_reference_period text,
 p_geography_level text,p_disaggregation_schema jsonb,p_missing_value_rules jsonb,
 p_quality_rules jsonb,p_disclosure_rules jsonb,p_methodology_ref text,p_formula_spec jsonb
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_indicator uuid; v_version uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_DRAFT_CREATE_NOT_AUTHORISED';
 end if;
 if p_indicator_code is null or p_indicator_code !~ '^[A-Z][A-Z0-9_]{2,49}$'
  or p_title is null or length(btrim(p_title)) not between 3 and 180
  or p_domain_code is null or p_domain_code !~ '^[a-z][a-z0-9_]{1,39}$'
  or p_definition_text is null or length(btrim(p_definition_text)) not between 10 and 5000
  or p_unit_code is null or p_unit_code !~ '^[a-z][a-z0-9_]{1,39}$'
  or p_numerator_definition is null or length(btrim(p_numerator_definition)) not between 5 and 2000
  or (p_denominator_definition is not null and length(btrim(p_denominator_definition)) not between 5 and 2000)
  or p_population_definition is null or length(btrim(p_population_definition)) not between 5 and 2000
  or p_reference_period is null or length(btrim(p_reference_period)) not between 2 and 120
  or p_geography_level is null or p_geography_level not in ('vdc','community','ward','district','region')
  or coalesce(jsonb_typeof(p_disaggregation_schema),'null')<>'array'
  or coalesce(jsonb_typeof(p_missing_value_rules),'null')<>'object'
  or coalesce(jsonb_typeof(p_quality_rules),'null')<>'object'
  or coalesce(jsonb_typeof(p_disclosure_rules),'null')<>'object'
  or coalesce(jsonb_typeof(p_formula_spec),'null')<>'object'
  or exists(select 1 from jsonb_object_keys(coalesce(p_formula_spec,'{}'::jsonb)) as keys(key)
    where lower(key) in ('sql','query','script','code','expression','function','javascript','plpgsql')) then
  raise exception using errcode='22023',message='INDICATOR_DEFINITION_INPUT_INVALID';
 end if;

 insert into public.research_indicator_definitions(vdc_id,indicator_code,created_by)
 values(p_vdc_id,p_indicator_code,v_actor) returning id into v_indicator;

 insert into public.research_indicator_versions(
  vdc_id,indicator_id,version_no,title,domain_code,definition_text,unit_code,
  numerator_definition,denominator_definition,population_definition,reference_period,
  geography_level,disaggregation_schema,missing_value_rules,quality_rules,disclosure_rules,
  methodology_ref,formula_spec,created_by
 ) values (
  p_vdc_id,v_indicator,1,btrim(p_title),p_domain_code,btrim(p_definition_text),p_unit_code,
  btrim(p_numerator_definition),nullif(btrim(p_denominator_definition),''),btrim(p_population_definition),
  btrim(p_reference_period),p_geography_level,p_disaggregation_schema,p_missing_value_rules,
  p_quality_rules,p_disclosure_rules,nullif(btrim(p_methodology_ref),''),p_formula_spec,v_actor
 ) returning id into v_version;

 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_indicator,v_version,v_actor,'definition_created',
  jsonb_build_object('indicator_code',p_indicator_code,'version_no',1));
 return v_version;
end;
$function$;

create or replace function public.research_indicator_update_draft(
 p_vdc_id uuid,p_version_id uuid,p_title text,p_domain_code text,
 p_definition_text text,p_unit_code text,p_numerator_definition text,
 p_denominator_definition text,p_population_definition text,p_reference_period text,
 p_geography_level text,p_disaggregation_schema jsonb,p_missing_value_rules jsonb,
 p_quality_rules jsonb,p_disclosure_rules jsonb,p_methodology_ref text,p_formula_spec jsonb
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid();
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_DRAFT_UPDATE_NOT_AUTHORISED';
 end if;
 if p_title is null or length(btrim(p_title)) not between 3 and 180
  or p_domain_code is null or p_domain_code !~ '^[a-z][a-z0-9_]{1,39}$'
  or p_definition_text is null or length(btrim(p_definition_text)) not between 10 and 5000
  or p_unit_code is null or p_unit_code !~ '^[a-z][a-z0-9_]{1,39}$'
  or p_numerator_definition is null or length(btrim(p_numerator_definition)) not between 5 and 2000
  or (p_denominator_definition is not null and length(btrim(p_denominator_definition)) not between 5 and 2000)
  or p_population_definition is null or length(btrim(p_population_definition)) not between 5 and 2000
  or p_reference_period is null or length(btrim(p_reference_period)) not between 2 and 120
  or p_geography_level is null or p_geography_level not in ('vdc','community','ward','district','region')
  or coalesce(jsonb_typeof(p_disaggregation_schema),'null')<>'array'
  or coalesce(jsonb_typeof(p_missing_value_rules),'null')<>'object'
  or coalesce(jsonb_typeof(p_quality_rules),'null')<>'object'
  or coalesce(jsonb_typeof(p_disclosure_rules),'null')<>'object'
  or coalesce(jsonb_typeof(p_formula_spec),'null')<>'object'
  or exists(select 1 from jsonb_object_keys(coalesce(p_formula_spec,'{}'::jsonb)) as keys(key)
    where lower(key) in ('sql','query','script','code','expression','function','javascript','plpgsql')) then
  raise exception using errcode='22023',message='INDICATOR_DEFINITION_INPUT_INVALID';
 end if;

 update public.research_indicator_versions
 set title=btrim(p_title),domain_code=p_domain_code,definition_text=btrim(p_definition_text),
  unit_code=p_unit_code,numerator_definition=btrim(p_numerator_definition),
  denominator_definition=nullif(btrim(p_denominator_definition),''),population_definition=btrim(p_population_definition),
  reference_period=btrim(p_reference_period),geography_level=p_geography_level,
  disaggregation_schema=p_disaggregation_schema,missing_value_rules=p_missing_value_rules,
  quality_rules=p_quality_rules,disclosure_rules=p_disclosure_rules,
  methodology_ref=nullif(btrim(p_methodology_ref),''),formula_spec=p_formula_spec,
  updated_at=now()
 where id=p_version_id and vdc_id=p_vdc_id and status='draft';
 if not found then
  raise exception using errcode='55000',message='INDICATOR_VERSION_NOT_FOUND_OR_NOT_DRAFT';
 end if;
 update public.research_indicator_versions
 set definition_digest=null where id=p_version_id and vdc_id=p_vdc_id;
 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type)
 select p_vdc_id,indicator_id,id,v_actor,'version_updated'
 from public.research_indicator_versions where id=p_version_id and vdc_id=p_vdc_id;
 return p_version_id;
end;
$function$;

create or replace function public.research_indicator_bind_source(
 p_vdc_id uuid,p_version_id uuid,p_instrument_id uuid,p_study_id uuid,
 p_instrument_version text,p_instrument_digest text,p_question_id text,p_source_role text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_id uuid; v_indicator uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_SOURCE_BIND_NOT_AUTHORISED';
 end if;
 select indicator_id into v_indicator from public.research_indicator_versions
 where id=p_version_id and vdc_id=p_vdc_id and status='draft' for update;
 if not found then raise exception using errcode='55000',message='INDICATOR_VERSION_NOT_FOUND_OR_NOT_DRAFT'; end if;
 insert into public.research_indicator_source_bindings(
  vdc_id,indicator_version_id,instrument_id,study_id,instrument_version,instrument_digest,question_id,source_role
 ) values (
  p_vdc_id,p_version_id,p_instrument_id,p_study_id,p_instrument_version,p_instrument_digest,p_question_id,p_source_role
 ) returning id into v_id;
 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_indicator,p_version_id,v_actor,'source_bound',
  jsonb_build_object('instrument_id',p_instrument_id,'instrument_version',p_instrument_version,
   'question_id',p_question_id,'source_role',p_source_role));
 return v_id;
end;
$function$;

create or replace function public.research_indicator_unbind_source(
 p_vdc_id uuid,p_source_binding_id uuid
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_binding public.research_indicator_source_bindings%rowtype;
 v_indicator uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_SOURCE_UNBIND_NOT_AUTHORISED';
 end if;
 select * into v_binding from public.research_indicator_source_bindings
 where id=p_source_binding_id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='22023',message='INDICATOR_SOURCE_BINDING_NOT_FOUND'; end if;
 select indicator_id into v_indicator from public.research_indicator_versions
 where id=v_binding.indicator_version_id and vdc_id=p_vdc_id and status='draft' for update;
 if not found then raise exception using errcode='55000',message='INDICATOR_SOURCES_CAN_ONLY_BE_CHANGED_IN_DRAFT'; end if;
 delete from public.research_indicator_source_bindings where id=p_source_binding_id and vdc_id=p_vdc_id;
 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_indicator,v_binding.indicator_version_id,v_actor,'source_unbound',
  jsonb_build_object('instrument_id',v_binding.instrument_id,'question_id',v_binding.question_id,'source_role',v_binding.source_role));
 return p_source_binding_id;
end;
$function$;

create or replace function public.research_indicator_submit(
 p_vdc_id uuid,p_version_id uuid
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_item public.research_indicator_versions%rowtype;
 v_digest text; v_sources integer;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_SUBMIT_NOT_AUTHORISED';
 end if;
 select * into v_item from public.research_indicator_versions
 where id=p_version_id and vdc_id=p_vdc_id and status='draft' for update;
 if not found then raise exception using errcode='22023',message='INDICATOR_DRAFT_NOT_FOUND'; end if;
 select count(*) into v_sources from public.research_indicator_source_bindings
 where vdc_id=p_vdc_id and indicator_version_id=p_version_id;
 if v_sources=0 or not exists(select 1 from public.research_indicator_source_bindings
   where vdc_id=p_vdc_id and indicator_version_id=p_version_id and source_role='numerator')
  or (v_item.denominator_definition is not null and not exists(
   select 1 from public.research_indicator_source_bindings
   where vdc_id=p_vdc_id and indicator_version_id=p_version_id and source_role='denominator')) then
  raise exception using errcode='22023',message='INDICATOR_REQUIRES_NUMERATOR_AND_DENOMINATOR_SOURCE_BINDINGS';
 end if;
 v_digest:=public.research_indicator_definition_digest(p_version_id,p_vdc_id);
 if v_digest is null or v_digest !~ '^[0-9a-f]{64}$' then
  raise exception using errcode='22023',message='INDICATOR_DEFINITION_DIGEST_COULD_NOT_BE_COMPUTED';
 end if;
 update public.research_indicator_versions
 set status='submitted',submitted_at=now(),definition_digest=v_digest,updated_at=now()
 where id=p_version_id and vdc_id=p_vdc_id and status='draft';
 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_item.indicator_id,p_version_id,v_actor,'version_submitted',
  jsonb_build_object('definition_digest',v_digest,'source_binding_count',v_sources));
 return p_version_id;
end;
$function$;

create or replace function public.research_indicator_decide(
 p_vdc_id uuid,p_version_id uuid,p_decision text,p_note text default null
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_item public.research_indicator_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  or public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_REVIEW_NOT_AUTHORISED_OR_ROLE_CONFLICT';
 end if;
 if p_decision not in ('approve','reject')
  or (p_decision='reject' and length(btrim(coalesce(p_note,''))) not between 5 and 2000)
  or (p_note is not null and length(p_note)>2000) then
  raise exception using errcode='22023',message='INDICATOR_REVIEW_DECISION_INVALID';
 end if;
 select * into v_item from public.research_indicator_versions
 where id=p_version_id and vdc_id=p_vdc_id and status='submitted' for update;
 if not found then raise exception using errcode='22023',message='INDICATOR_VERSION_NOT_PENDING_REVIEW'; end if;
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
declare v_actor uuid:=auth.uid(); v_source public.research_indicator_versions%rowtype;
 v_next integer; v_new uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_REVISION_CREATE_NOT_AUTHORISED';
 end if;
 select * into v_source from public.research_indicator_versions
 where id=p_source_version_id and vdc_id=p_vdc_id and status in ('approved','rejected') for update;
 if not found then raise exception using errcode='22023',message='INDICATOR_SOURCE_VERSION_NOT_REVISIONABLE'; end if;
 perform 1 from public.research_indicator_definitions
 where id=v_source.indicator_id and vdc_id=p_vdc_id for update;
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

create or replace function public.research_indicator_retire(
 p_vdc_id uuid,p_version_id uuid,p_note text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_item public.research_indicator_versions%rowtype;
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
 update public.research_indicator_versions
 set status='retired',review_note=btrim(p_note),updated_at=now()
 where id=p_version_id and vdc_id=p_vdc_id;
 update public.research_indicator_definitions d
 set retired_at=coalesce(d.retired_at,now())
 where d.id=v_item.indicator_id and d.vdc_id=p_vdc_id
  and not exists(
   select 1 from public.research_indicator_versions active
   where active.indicator_id=d.id and active.vdc_id=d.vdc_id
    and active.id<>p_version_id and active.status='approved'
  );
 insert into public.research_indicator_events(vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_item.indicator_id,p_version_id,v_actor,'version_retired',jsonb_build_object('reason',btrim(p_note)));
 return p_version_id;
end;
$function$;

revoke all on function public.research_indicator_create_draft(uuid,text,text,text,text,text,text,text,text,text,text,jsonb,jsonb,jsonb,jsonb,text,jsonb) from public,anon,authenticated;
revoke all on function public.research_indicator_update_draft(uuid,uuid,text,text,text,text,text,text,text,text,text,jsonb,jsonb,jsonb,jsonb,text,jsonb) from public,anon,authenticated;
revoke all on function public.research_indicator_bind_source(uuid,uuid,uuid,uuid,text,text,text,text) from public,anon,authenticated;
revoke all on function public.research_indicator_unbind_source(uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_indicator_submit(uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_indicator_decide(uuid,uuid,text,text) from public,anon,authenticated;
revoke all on function public.research_indicator_create_revision(uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_indicator_retire(uuid,uuid,text) from public,anon,authenticated;

grant execute on function public.research_indicator_create_draft(uuid,text,text,text,text,text,text,text,text,text,text,jsonb,jsonb,jsonb,jsonb,text,jsonb) to authenticated;
grant execute on function public.research_indicator_update_draft(uuid,uuid,text,text,text,text,text,text,text,text,text,jsonb,jsonb,jsonb,jsonb,text,jsonb) to authenticated;
grant execute on function public.research_indicator_bind_source(uuid,uuid,uuid,uuid,text,text,text,text) to authenticated;
grant execute on function public.research_indicator_unbind_source(uuid,uuid) to authenticated;
grant execute on function public.research_indicator_submit(uuid,uuid) to authenticated;
grant execute on function public.research_indicator_decide(uuid,uuid,text,text) to authenticated;
grant execute on function public.research_indicator_create_revision(uuid,uuid) to authenticated;
grant execute on function public.research_indicator_retire(uuid,uuid,text) to authenticated;

commit;
