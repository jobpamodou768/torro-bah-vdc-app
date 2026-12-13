-- Pin every metadata validation run to an immutable, versioned rule catalogue.
-- Rule definitions describe the deterministic metadata checks; they contain no executable payload.
begin;

create table if not exists public.research_indicator_metadata_rule_sets (
 rule_set_version text primary key check (rule_set_version ~ '^[a-z0-9][a-z0-9._-]{1,63}$'),
 rule_definitions jsonb not null check (jsonb_typeof(rule_definitions)='object'),
 rule_set_digest text not null check (rule_set_digest ~ '^[0-9a-f]{64}$'),
 created_at timestamptz not null default clock_timestamp(),
 unique (rule_set_version,rule_set_digest)
);

create or replace function public.research_indicator_reject_rule_set_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_INDICATOR_RULE_SET_IS_IMMUTABLE';
end;
$function$;
revoke all on function public.research_indicator_reject_rule_set_mutation() from public,anon,authenticated;
drop trigger if exists research_indicator_metadata_rule_sets_immutable
 on public.research_indicator_metadata_rule_sets;
create trigger research_indicator_metadata_rule_sets_immutable
 before update or delete on public.research_indicator_metadata_rule_sets
 for each row execute function public.research_indicator_reject_rule_set_mutation();
revoke all on public.research_indicator_metadata_rule_sets from public,anon,authenticated;

do $seed$
declare
 v_rules jsonb:=jsonb_build_object('layer','metadata_only','rules',jsonb_build_array(
  jsonb_build_object('code','formula_operation_unsupported','dimension','methodology','severity','block'),
  jsonb_build_object('code','ratio_denominator_missing','dimension','methodology','severity','block'),
  jsonb_build_object('code','missing_states_not_distinct','dimension','missingness','severity','block'),
  jsonb_build_object('code','quality_rules_missing','dimension','validity','severity','block'),
  jsonb_build_object('code','small_cell_suppression_missing','dimension','disclosure','severity','block'),
  jsonb_build_object('code','disaggregation_identifier_invalid','dimension','disaggregation','severity','block'),
  jsonb_build_object('code','disaggregation_identifier_duplicated','dimension','disaggregation','severity','block'),
  jsonb_build_object('code','numerator_source_missing','dimension','source_lineage','severity','block'),
  jsonb_build_object('code','denominator_source_missing','dimension','source_lineage','severity','block'),
  jsonb_build_object('code','source_binding_missing','dimension','source_lineage','severity','block'),
  jsonb_build_object('code','source_lineage_invalid','dimension','source_lineage','severity','block')
 ));
begin
 insert into public.research_indicator_metadata_rule_sets(rule_set_version,rule_definitions,rule_set_digest)
 values('metadata-rules-v1',v_rules,encode(extensions.digest(convert_to(v_rules::text,'UTF8'),'sha256'),'hex'))
 on conflict(rule_set_version) do nothing;
end;
$seed$;

alter table public.research_indicator_validation_runs
 add column if not exists rule_set_version text,
 add column if not exists rule_set_digest text;

update public.research_indicator_validation_runs r
set rule_set_version=s.rule_set_version,rule_set_digest=s.rule_set_digest
from public.research_indicator_metadata_rule_sets s
where r.rule_set_version is null and s.rule_set_version='metadata-rules-v1';

alter table public.research_indicator_validation_runs
 alter column rule_set_version set not null,
 alter column rule_set_digest set not null;
alter table public.research_indicator_validation_runs
 drop constraint if exists research_indicator_validation_runs_rule_set_fkey;
alter table public.research_indicator_validation_runs
 add constraint research_indicator_validation_runs_rule_set_fkey
 foreign key(rule_set_version,rule_set_digest)
 references public.research_indicator_metadata_rule_sets(rule_set_version,rule_set_digest)
 on delete restrict;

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
 where rule_set_version='metadata-rules-v1';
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
  v_result->>'candidate_digest','metadata-v1',v_rule_set.rule_set_version,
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
   'validator_version','metadata-v1','rule_set_version',v_rule_set.rule_set_version,
   'rule_set_digest',v_rule_set.rule_set_digest,'status',v_status,
   'blocking_count',v_result->'blocking_count','warning_count',v_result->'warning_count'),v_run
 );
 return v_result||jsonb_build_object('validation_run_id',v_run,
  'validator_version','metadata-v1','rule_set_version',v_rule_set.rule_set_version,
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
revoke all on function public.research_indicator_submit(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_indicator_submit(uuid,uuid) to authenticated;

commit;
