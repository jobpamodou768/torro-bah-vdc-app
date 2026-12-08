-- DESIGN DRAFT ONLY — NOT A DEPLOYMENT MIGRATION.
-- Strict same-period pairwise comparison metadata and eligibility gate.
-- Apply only after the external statistics register and lifecycle SQL drafts
-- in a disposable PostgreSQL/Supabase-compatible test environment.

begin;

alter table public.research_external_observations
 add column canonical_unit_code text,
 add column unit_scale numeric,
 add column reference_period_type text,
 add column target_population text,
 add column methodology_code text;

alter table public.research_external_observations
 add constraint research_external_comparison_metadata_check
 check (
  (canonical_unit_code is null or (btrim(canonical_unit_code)<>'' and length(canonical_unit_code)<=80))
  and (unit_scale is null or unit_scale>0)
  and (reference_period_type is null or reference_period_type in
   ('point_in_time','interval','annual','survey_round','other'))
  and (target_population is null or (btrim(target_population)<>'' and length(target_population)<=500))
  and (methodology_code is null or (btrim(methodology_code)<>'' and length(methodology_code)<=120))
 );

alter table public.research_external_statistics_events
 drop constraint if exists research_external_statistics_events_event_type_check;
alter table public.research_external_statistics_events
 add constraint research_external_statistics_events_event_type_check
 check(event_type in
  ('created','submitted','review_started','returned','reviewed','approved','rejected',
   'revision_created','archived','source_linked','source_registered','source_activated',
   'source_archived','source_metadata_updated','comparison_metadata_set'));

create or replace function public.research_external_set_comparison_metadata(
 p_vdc_id uuid,p_observation_id uuid,p_canonical_unit_code text,p_unit_scale numeric,
 p_reference_period_type text,p_target_population text,p_methodology_code text
)
returns void language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_old public.research_external_observations%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.research_has_vdc_permission('manage_external_statistics',p_vdc_id) then
  raise exception using errcode='42501',message='EXTERNAL_STATISTICS_MANAGE_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_canonical_unit_code,'')),'') is null
  or length(btrim(p_canonical_unit_code))>80
  or p_unit_scale is null or p_unit_scale<=0
  or p_reference_period_type is null or p_reference_period_type not in ('point_in_time','interval','annual','survey_round','other')
  or nullif(btrim(coalesce(p_target_population,'')),'') is null
  or length(btrim(p_target_population))>500
  or nullif(btrim(coalesce(p_methodology_code,'')),'') is null
  or length(btrim(p_methodology_code))>120 then
  raise exception using errcode='22023',message='EXTERNAL_COMPARISON_METADATA_INVALID';
 end if;
 select o.* into v_old from public.research_external_observations o
  where o.id=p_observation_id and o.vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='P0002',message='EXTERNAL_OBSERVATION_NOT_FOUND'; end if;
 if v_old.workflow_status<>'submitted' then
  raise exception using errcode='55000',message='COMPARISON_METADATA_LOCKED_AFTER_REVIEW_START';
 end if;
 if v_old.created_by<>v_actor or v_old.submitted_by<>v_actor then
  raise exception using errcode='42501',message='ONLY_SUBMITTER_CAN_SET_COMPARISON_METADATA';
 end if;
 update public.research_external_observations set
  canonical_unit_code=btrim(p_canonical_unit_code),unit_scale=p_unit_scale,
  reference_period_type=p_reference_period_type,target_population=btrim(p_target_population),
  methodology_code=btrim(p_methodology_code)
 where id=p_observation_id and vdc_id=p_vdc_id;
 insert into public.research_external_statistics_events(
  vdc_id,observation_id,event_type,reason,actor_user_id,event_data
 ) values(p_vdc_id,p_observation_id,'comparison_metadata_set',
  'Comparison metadata supplied before review',v_actor,
  jsonb_build_object('canonical_unit_code',btrim(p_canonical_unit_code),
   'unit_scale',p_unit_scale,'reference_period_type',p_reference_period_type,
   'target_population',btrim(p_target_population),'methodology_code',btrim(p_methodology_code)));
end;
$function$;

create or replace function public.research_external_check_pairwise_comparability(
 p_vdc_id uuid,p_left_observation_id uuid,p_right_observation_id uuid
)
returns table(comparison_allowed boolean,issue_codes text[],explanation text)
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_left public.research_external_observations%rowtype;
 v_right public.research_external_observations%rowtype;
 v_issues text[]:=array[]::text[];
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not (
  public.research_has_vdc_permission('view_external_statistics',p_vdc_id)
  or public.research_has_vdc_permission('manage_external_statistics',p_vdc_id)
  or public.research_has_vdc_permission('review_external_statistics',p_vdc_id)
  or public.research_has_vdc_permission('approve_external_statistics',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='EXTERNAL_STATISTICS_VIEW_NOT_AUTHORISED';
 end if;
 if p_left_observation_id=p_right_observation_id then
  v_issues:=array_append(v_issues,'SAME_OBSERVATION');
 else
  select o.* into v_left from public.research_external_observations o
   where o.id=p_left_observation_id and o.vdc_id=p_vdc_id;
  select o.* into v_right from public.research_external_observations o
   where o.id=p_right_observation_id and o.vdc_id=p_vdc_id;
  if v_left.id is null or v_right.id is null then
   raise exception using errcode='P0002',message='EXTERNAL_OBSERVATION_NOT_FOUND';
  end if;
  if v_left.workflow_status<>'approved' or v_right.workflow_status<>'approved' then
   v_issues:=array_append(v_issues,'OBSERVATIONS_NOT_BOTH_APPROVED');
  end if;
  if v_left.indicator_code is distinct from v_right.indicator_code
   or v_left.indicator_definition is null or v_right.indicator_definition is null
   or v_left.indicator_definition is distinct from v_right.indicator_definition then
   v_issues:=array_append(v_issues,'INDICATOR_DEFINITION_MISMATCH_OR_MISSING');
  end if;
  if v_left.canonical_unit_code is null or v_right.canonical_unit_code is null
   or v_left.canonical_unit_code is distinct from v_right.canonical_unit_code
   or v_left.unit_scale is null or v_right.unit_scale is null
   or v_left.unit_scale is distinct from v_right.unit_scale then
   v_issues:=array_append(v_issues,'UNIT_OR_SCALE_MISMATCH_OR_MISSING');
  end if;
  if v_left.geography_level is distinct from v_right.geography_level
   or (v_left.geography_code is not null and v_right.geography_code is not null
       and v_left.geography_code is distinct from v_right.geography_code)
   or ((v_left.geography_code is null or v_right.geography_code is null)
       and (v_left.normalized_geography_name is null
        or v_right.normalized_geography_name is null
        or lower(btrim(v_left.normalized_geography_name)) is distinct from
           lower(btrim(v_right.normalized_geography_name)))) then
   v_issues:=array_append(v_issues,'GEOGRAPHY_MISMATCH_OR_UNVERIFIED');
  end if;
  if v_left.reference_period_type is null or v_right.reference_period_type is null
   or v_left.reference_period_type is distinct from v_right.reference_period_type
   or v_left.reference_period_start is null or v_right.reference_period_start is null
   or v_left.reference_period_end is null or v_right.reference_period_end is null
   or v_left.reference_period_start is distinct from v_right.reference_period_start
   or v_left.reference_period_end is distinct from v_right.reference_period_end then
   v_issues:=array_append(v_issues,'REFERENCE_PERIOD_MISMATCH_OR_MISSING');
  end if;
  if v_left.target_population is null or v_right.target_population is null
   or lower(btrim(v_left.target_population)) is distinct from
      lower(btrim(v_right.target_population)) then
   v_issues:=array_append(v_issues,'TARGET_POPULATION_MISMATCH_OR_MISSING');
  end if;
  if v_left.evidence_type is distinct from v_right.evidence_type then
   v_issues:=array_append(v_issues,'EVIDENCE_BASIS_MISMATCH');
  end if;
  if v_left.methodology_code is null or v_right.methodology_code is null
   or v_left.methodology_code is distinct from v_right.methodology_code then
   v_issues:=array_append(v_issues,'METHODOLOGY_MISMATCH_OR_MISSING');
  end if;
  if v_left.local_relevance is distinct from v_right.local_relevance then
   v_issues:=array_append(v_issues,'LOCAL_RELEVANCE_MISMATCH');
  end if;
 end if;
 return query select cardinality(v_issues)=0,v_issues,
  case when cardinality(v_issues)=0
   then 'Approved observations meet the strict same-period pairwise comparison rules.'
   else 'Comparison blocked. Resolve every listed issue; no values have been combined.' end;
end;
$function$;

revoke all on function public.research_external_set_comparison_metadata(uuid,uuid,text,numeric,text,text,text) from public,anon,authenticated;
revoke all on function public.research_external_check_pairwise_comparability(uuid,uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_external_set_comparison_metadata(uuid,uuid,text,numeric,text,text,text) to authenticated;
grant execute on function public.research_external_check_pairwise_comparability(uuid,uuid,uuid) to authenticated;

commit;
