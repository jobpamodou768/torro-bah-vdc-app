# Preview ledger SQL supplement — part 2

> **ARCHIVAL EVIDENCE ONLY — NOT A MIGRATION FILE.** These statements were read from the hosted Supabase migration ledger. Do not execute this document, replay it, or copy its SQL blocks into `supabase/migrations/`. It is not a canonical migration chain. Review each statement against the live schema and repository history before any future forward-only change. No hosted database was modified by this export.

## 20261214035632 — research_indicator_metadata_validation

Source: hosted preview project migration ledger. Stored statement payload; character count: 8800.

````sql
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

````

## 20261214035634 — research_indicator_retirement_family_guard

Source: hosted preview project migration ledger. Stored statement payload; character count: 2064.

````sql
-- Preserve the indicator family while any other approved version remains active.
begin;

create or replace function public.research_indicator_retire(
 p_vdc_id uuid,p_version_id uuid,p_note text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_item public.research_indicator_versions%rowtype;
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
 values(p_vdc_id,v_item.indicator_id,p_version_id,v_actor,'version_retired',
  jsonb_build_object('reason',btrim(p_note)));
 return p_version_id;
end;
$function$;

revoke all on function public.research_indicator_retire(uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.research_indicator_retire(uuid,uuid,text) to authenticated;

commit;

````

## 20261214035635 — research_indicator_validation_history

Source: hosted preview project migration ledger. Stored statement payload; character count: 9661.

````sql
-- Persist metadata-only validation runs and link them to the indicator lifecycle.
-- This stores no respondent answers, participant identifiers or row-level data.
begin;

alter function public.research_indicator_validate_draft(uuid,uuid)
 rename to research_indicator_evaluate_draft;
revoke all on function public.research_indicator_evaluate_draft(uuid,uuid) from public,anon,authenticated;

create table if not exists public.research_indicator_validation_runs (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 indicator_id uuid not null,
 indicator_version_id uuid not null,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 candidate_digest text not null check (candidate_digest ~ '^[0-9a-f]{64}$'),
 validator_version text not null default 'metadata-v1',
 status text not null check (status in ('passed','blocked')),
 blocking_count integer not null default 0 check (blocking_count>=0),
 warning_count integer not null default 0 check (warning_count>=0),
 findings jsonb not null default '[]'::jsonb check (jsonb_typeof(findings)='array'),
 created_at timestamptz not null default clock_timestamp(),
 unique (id,vdc_id),
 foreign key (indicator_version_id,vdc_id,indicator_id)
  references public.research_indicator_versions(id,vdc_id,indicator_id) on delete restrict
);

create index if not exists research_indicator_validation_runs_scope_time_idx
 on public.research_indicator_validation_runs(vdc_id,indicator_id,indicator_version_id,created_at desc);

alter table public.research_indicator_validation_runs enable row level security;
drop policy if exists research_indicator_validation_runs_read on public.research_indicator_validation_runs;
create policy research_indicator_validation_runs_read on public.research_indicator_validation_runs
 for select to authenticated using (
  public.has_vdc_permission('manage_research_indicators',vdc_id)
  or public.has_vdc_permission('review_research_indicators',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);

create or replace function public.research_indicator_reject_validation_run_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_INDICATOR_VALIDATION_HISTORY_IS_APPEND_ONLY';
end;
$function$;
revoke all on function public.research_indicator_reject_validation_run_mutation() from public,anon,authenticated;
drop trigger if exists research_indicator_validation_runs_immutable on public.research_indicator_validation_runs;
create trigger research_indicator_validation_runs_immutable
 before update or delete on public.research_indicator_validation_runs
 for each row execute function public.research_indicator_reject_validation_run_mutation();

revoke all on public.research_indicator_validation_runs from public,anon,authenticated;
grant select on public.research_indicator_validation_runs to authenticated;

alter table public.research_indicator_events
 add column if not exists validation_run_id uuid;
alter table public.research_indicator_events
 drop constraint if exists research_indicator_events_event_type_check;
alter table public.research_indicator_events
 add constraint research_indicator_events_event_type_check
 check (event_type in ('definition_created','version_created','version_updated',
  'source_bound','source_unbound','version_validated','version_submitted',
  'version_approved','version_rejected','version_retired'));
alter table public.research_indicator_events
 drop constraint if exists research_indicator_events_validation_run_scope_fkey;
alter table public.research_indicator_events
 add constraint research_indicator_events_validation_run_scope_fkey
 foreign key (validation_run_id,vdc_id)
 references public.research_indicator_validation_runs(id,vdc_id) on delete restrict;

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

 v_result:=public.research_indicator_evaluate_draft(p_vdc_id,p_version_id);
 v_status:=case when coalesce((v_result->>'valid')::boolean,false) then 'passed' else 'blocked' end;
 insert into public.research_indicator_validation_runs(
  vdc_id,indicator_id,indicator_version_id,actor_user_id,candidate_digest,
  validator_version,status,blocking_count,warning_count,findings
 ) values (
  p_vdc_id,v_item.indicator_id,p_version_id,v_actor,
  v_result->>'candidate_digest','metadata-v1',v_status,
  coalesce((v_result->>'blocking_count')::integer,0),
  coalesce((v_result->>'warning_count')::integer,0),
  coalesce(v_result->'findings','[]'::jsonb)
 ) returning id into v_run;

 insert into public.research_indicator_events(
  vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data,validation_run_id
 ) values (
  p_vdc_id,v_item.indicator_id,p_version_id,v_actor,'version_validated',
  jsonb_build_object('validation_run_id',v_run,'candidate_digest',v_result->>'candidate_digest',
   'status',v_status,'blocking_count',v_result->'blocking_count',
   'warning_count',v_result->'warning_count'),v_run
 );
 return v_result||jsonb_build_object('validation_run_id',v_run);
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
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='INDICATOR_SUBMIT_NOT_AUTHORISED';
 end if;
 select * into v_item from public.research_indicator_versions
 where id=p_version_id and vdc_id=p_vdc_id and status='draft' for update;
 if not found then raise exception using errcode='22023',message='INDICATOR_DRAFT_NOT_FOUND'; end if;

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
 order by created_at desc,id desc limit 1;
 if v_validation_run is null then
  insert into public.research_indicator_validation_runs(
   vdc_id,indicator_id,indicator_version_id,actor_user_id,candidate_digest,
   validator_version,status,blocking_count,warning_count,findings
  ) values (
   p_vdc_id,v_item.indicator_id,p_version_id,v_actor,v_digest,'metadata-v1','passed',
   coalesce((v_validation->>'blocking_count')::integer,0),
   coalesce((v_validation->>'warning_count')::integer,0),
   coalesce(v_validation->'findings','[]'::jsonb)
  ) returning id into v_validation_run;
  insert into public.research_indicator_events(
   vdc_id,indicator_id,indicator_version_id,actor_user_id,event_type,event_data,validation_run_id
  ) values (
   p_vdc_id,v_item.indicator_id,p_version_id,v_actor,'version_validated',
   jsonb_build_object('validation_run_id',v_validation_run,'candidate_digest',v_digest,
    'status','passed','blocking_count',v_validation->'blocking_count',
    'warning_count',v_validation->'warning_count'),v_validation_run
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
   'validation_run_id',v_validation_run),v_validation_run
 );
 return p_version_id;
end;
$function$;
revoke all on function public.research_indicator_submit(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_indicator_submit(uuid,uuid) to authenticated;

commit;

````

## 20261214035637 — research_indicator_rule_set_pinning

Source: hosted preview project migration ledger. Stored statement payload; character count: 11206.

````sql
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

````

## 20261214035638 — research_indicator_rule_set_rls

Source: hosted preview project migration ledger. Stored statement payload; character count: 425.

````sql
-- Fail-closed protection for the immutable metadata rule-set catalogue.
-- The catalogue is read only by SECURITY DEFINER validation RPCs; clients receive
-- no direct table grants and intentionally have no row-level read policy.
begin;

alter table public.research_indicator_metadata_rule_sets enable row level security;
revoke all on public.research_indicator_metadata_rule_sets from public, anon, authenticated;

commit;

````

## 20261214035642 — research_explicit_offline_upload_deadline

Source: hosted preview project migration ledger. Stored statement payload; character count: 4031.

````sql
-- Explicit, auditable grace window for uploading encrypted offline batches.
-- This does not extend fieldwork collection authority or create response storage.
begin;

alter table public.research_fieldwork_authorizations
  add column if not exists offline_upload_deadline_at timestamptz;

comment on column public.research_fieldwork_authorizations.offline_upload_deadline_at is
  'Optional explicit UTC deadline for uploading encrypted batches collected within the approved fieldwork and enumerator assignment windows. NULL means no post-expiry upload grace. Does not extend collection authority and does not override revocation or consent withdrawal.';

-- Remove the previous RPC signature so no caller can bypass the explicit-deadline contract.
revoke all on function public.research_decide_fieldwork(uuid,uuid,boolean,text)
  from public, anon, authenticated;
drop function public.research_decide_fieldwork(uuid,uuid,boolean,text);

create function public.research_decide_fieldwork(
  p_vdc_id uuid,
  p_authorization_id uuid,
  p_authorize boolean,
  p_note text,
  p_offline_upload_deadline_at timestamptz default null
) returns uuid
language plpgsql
security definer
set search_path=''
as $function$
declare
  v_actor uuid:=auth.uid();
  v_request public.research_fieldwork_authorizations%rowtype;
begin
  if v_actor is null or not public.has_vdc_permission('authorize_research_fieldwork',p_vdc_id) then
    raise exception using errcode='42501',message='FIELDWORK_DECISION_NOT_AUTHORISED';
  end if;

  if p_authorize is null
    or (not p_authorize and length(btrim(coalesce(p_note,'')))<5)
    or length(coalesce(p_note,''))>2000 then
    raise exception using errcode='22023',message='FIELDWORK_DECISION_NOTE_REQUIRED';
  end if;

  if not p_authorize and p_offline_upload_deadline_at is not null then
    raise exception using errcode='22023',message='UPLOAD_DEADLINE_NOT_ALLOWED_ON_REJECTION';
  end if;

  select * into v_request
  from public.research_fieldwork_authorizations
  where id=p_authorization_id and vdc_id=p_vdc_id and status='pending_review'
  for update;

  if not found then
    raise exception using errcode='22023',message='FIELDWORK_REQUEST_NOT_PENDING';
  end if;

  if v_request.requested_by=v_actor then
    raise exception using errcode='42501',message='FIELDWORK_SELF_AUTHORIZATION_NOT_ALLOWED';
  end if;

  if p_offline_upload_deadline_at is not null then
    if p_offline_upload_deadline_at <= now()
      or p_offline_upload_deadline_at <= ((v_request.fieldwork_end + 1)::timestamp at time zone 'UTC') then
      raise exception using errcode='22023',message='OFFLINE_UPLOAD_DEADLINE_MUST_BE_FUTURE_AND_AFTER_FIELDWORK_END_UTC';
    end if;
  end if;

  update public.research_fieldwork_authorizations
  set status=case when p_authorize then 'authorized' else 'rejected' end,
      decided_by=v_actor,
      decided_at=now(),
      decision_note=case when p_authorize then nullif(btrim(p_note),'') else null end,
      rejection_reason=case when not p_authorize then btrim(p_note) else null end,
      offline_upload_deadline_at=case when p_authorize then p_offline_upload_deadline_at else null end
  where id=p_authorization_id and vdc_id=p_vdc_id;

  insert into public.research_fieldwork_authorization_events(
    vdc_id,authorization_id,actor_user_id,event_type,event_data
  ) values (
    p_vdc_id,p_authorization_id,v_actor,
    case when p_authorize then 'authorized' else 'rejected' end,
    jsonb_build_object(
      'note',case when p_authorize then nullif(btrim(p_note),'') else null end,
      'reason',case when not p_authorize then btrim(p_note) else null end,
      'offline_upload_deadline_at',case when p_authorize then p_offline_upload_deadline_at else null end
    )
  );

  return p_authorization_id;
end;
$function$;

revoke all on function public.research_decide_fieldwork(uuid,uuid,boolean,text,timestamptz)
  from public,anon,authenticated;
grant execute on function public.research_decide_fieldwork(uuid,uuid,boolean,text,timestamptz)
  to authenticated;

commit;

````

## 20261214035644 — research_question_privacy_classification

Source: hosted preview project migration ledger. Stored statement payload; character count: 11669.

````sql
-- Question-level privacy classification for versioned Research instruments.
-- Existing unclassified questions are treated as protected/encrypted by default.
-- No respondent-response tables, collection endpoints, or live fieldwork are enabled.
begin;

create or replace function public.research_normalize_question_schema(p_schema jsonb)
returns jsonb
language sql immutable set search_path=''
as $function$
 select case when jsonb_typeof(p_schema)='array' then
  (select coalesce(jsonb_agg(
   q || jsonb_build_object(
    'storage_class',coalesce(nullif(q->>'storage_class',''),'protected_encrypted'),
    'sensitivity_category',coalesce(nullif(q->>'sensitivity_category',''),'none'),
    'sensitivity_justification',nullif(btrim(coalesce(q->>'sensitivity_justification','')),''),
    'allow_decline',case when q ? 'allow_decline' then q->'allow_decline' else 'true'::jsonb end,
    'risk_level',coalesce(nullif(q->>'risk_level',''),'moderate'),
    'aggregation_justification',nullif(btrim(coalesce(q->>'aggregation_justification','')),'')
   ) order by ordinality
  ),'[]'::jsonb)
  from jsonb_array_elements(p_schema) with ordinality as questions(q,ordinality))
 else p_schema end;
$function$;
revoke all on function public.research_normalize_question_schema(jsonb) from public,anon,authenticated;

create or replace function public.research_validate_question_schema(p_schema jsonb)
returns boolean language plpgsql immutable set search_path=''
as $function$
declare
 q jsonb; qid text; qtype text; seen text[]:='{}'; opts jsonb;
 qlabel text; v_schema jsonb; v_storage text; v_sensitivity text;
 v_risk text; v_justification text; v_aggregation_justification text;
begin
 if p_schema is null or jsonb_typeof(p_schema)<>'array'
  or jsonb_array_length(p_schema) not between 1 and 100 then return false; end if;
 v_schema:=public.research_normalize_question_schema(p_schema);
 for q in select value from jsonb_array_elements(v_schema) loop
  if jsonb_typeof(q)<>'object' then return false; end if;
  if exists(select 1 from jsonb_object_keys(q) as fields(field_name)
   where fields.field_name not in ('id','label','type','required','options','storage_class',
    'sensitivity_category','sensitivity_justification','allow_decline','risk_level','aggregation_justification')) then
   return false;
  end if;
  qid:=q->>'id'; qtype:=q->>'type'; qlabel:=q->>'label';
  if qid is null or qid !~ '^[a-z][a-z0-9_]{1,39}$' or qid=any(seen) then return false; end if;
  if qlabel is null or length(btrim(qlabel)) not between 3 and 300 then return false; end if;
  if qtype is null or qtype not in ('text','integer','decimal','boolean','single_choice','multi_choice','date') then return false; end if;
  if jsonb_typeof(q->'required') is distinct from 'boolean'
    or jsonb_typeof(q->'allow_decline') is distinct from 'boolean' then return false; end if;
  v_storage:=q->>'storage_class';
  v_sensitivity:=q->>'sensitivity_category';
  v_risk:=q->>'risk_level';
  v_justification:=q->>'sensitivity_justification';
  v_aggregation_justification:=q->>'aggregation_justification';
  if v_storage not in ('protected_encrypted','aggregate_only') then return false; end if;
  if v_sensitivity not in ('none','health','financial','political','legal','biometric','location','other_sensitive') then return false; end if;
  if v_risk not in ('low','moderate','high') then return false; end if;
  if v_sensitivity<>'none' then
   if v_justification is null or length(btrim(v_justification)) not between 10 and 500
    or (q->>'required')::boolean is true or (q->>'allow_decline')::boolean is false
    or v_storage<>'protected_encrypted' then return false; end if;
  elsif nullif(btrim(coalesce(v_justification,'')),'') is not null then
   return false;
  end if;
  if v_storage='aggregate_only' then
   if qtype not in ('boolean','single_choice','multi_choice')
    or v_sensitivity<>'none' or v_risk<>'low'
    or v_aggregation_justification is null
    or length(btrim(v_aggregation_justification)) not between 10 and 500 then return false; end if;
  elsif nullif(btrim(coalesce(v_aggregation_justification,'')),'') is not null then
   return false;
  end if;
  if qtype in ('single_choice','multi_choice') then
   opts:=q->'options';
   if jsonb_typeof(opts)<>'array' or jsonb_array_length(opts) not between 2 and 30 then return false; end if;
   if exists(select 1 from jsonb_array_elements(opts) o
    where jsonb_typeof(o)<>'string' or length(btrim(o#>>'{}')) not between 1 and 100) then return false; end if;
  elsif q ? 'options' then
   return false;
  end if;
  seen:=array_append(seen,qid);
 end loop;
 return true;
exception when others then return false;
end;$function$;
revoke all on function public.research_validate_question_schema(jsonb) from public,anon,authenticated;

create or replace function public.research_create_instrument(
 p_vdc_id uuid,p_study_id uuid,p_code text,p_version text,p_title text,p_purpose text,p_question_schema jsonb
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_id uuid; v_digest text; v_schema jsonb;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_instruments',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_INSTRUMENT_MANAGEMENT_NOT_AUTHORISED';
 end if;
 v_schema:=public.research_normalize_question_schema(p_question_schema);
 if p_code is null or length(p_code) not between 3 and 40 or p_code !~ '^[A-Z0-9]' or p_code ~ '[^A-Z0-9_-]'
  or p_version is null or length(btrim(p_version)) not between 1 and 40
  or p_title is null or length(btrim(p_title)) not between 3 and 160
  or p_purpose is null or length(btrim(p_purpose)) not between 10 and 2000
  or not public.research_validate_question_schema(v_schema) then
  raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_DEFINITION_INVALID';
 end if;
 if not exists(select 1 from public.research_studies s where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='approved') then
  raise exception using errcode='42501',message='RESEARCH_STUDY_NOT_APPROVED';
 end if;
 v_digest:=public.research_instrument_content_digest(p_code,btrim(p_version),btrim(p_title),btrim(p_purpose),v_schema);
 insert into public.research_instruments(vdc_id,study_id,instrument_code,instrument_version,title,purpose,question_schema,content_digest,created_by)
 values(p_vdc_id,p_study_id,p_code,btrim(p_version),btrim(p_title),btrim(p_purpose),v_schema,v_digest,v_actor)
 returning id into v_id;
 insert into public.research_instrument_events(vdc_id,instrument_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_id,v_actor,'instrument_created',jsonb_build_object('code',p_code,'version',btrim(p_version),'question_count',jsonb_array_length(v_schema),'content_digest',v_digest));
 return v_id;
end;$function$;
revoke all on function public.research_create_instrument(uuid,uuid,text,text,text,text,jsonb) from public,anon,authenticated;
grant execute on function public.research_create_instrument(uuid,uuid,text,text,text,text,jsonb) to authenticated;

create or replace function public.research_submit_instrument(p_vdc_id uuid,p_instrument_id uuid)
returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_item public.research_instruments%rowtype;
 v_schema jsonb; v_digest text;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_instruments',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_INSTRUMENT_MANAGEMENT_NOT_AUTHORISED'; end if;
 select * into v_item from public.research_instruments where id=p_instrument_id and vdc_id=p_vdc_id for update;
 if not found or v_item.status<>'draft' then raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_NOT_DRAFT'; end if;
 v_schema:=public.research_normalize_question_schema(v_item.question_schema);
 if not public.research_validate_question_schema(v_schema) then
  raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_PRIVACY_CLASSIFICATION_INVALID'; end if;
 v_digest:=public.research_instrument_content_digest(v_item.instrument_code,v_item.instrument_version,v_item.title,v_item.purpose,v_schema);
 update public.research_instruments set question_schema=v_schema,content_digest=v_digest,status='submitted',updated_at=now()
 where id=p_instrument_id and vdc_id=p_vdc_id;
 insert into public.research_instrument_events(vdc_id,instrument_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_instrument_id,v_actor,'instrument_submitted',
  jsonb_build_object('content_digest',v_digest,'question_count',jsonb_array_length(v_schema)));
 return p_instrument_id;
end;$function$;
revoke all on function public.research_submit_instrument(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_submit_instrument(uuid,uuid) to authenticated;

create or replace function public.research_decide_instrument(
 p_vdc_id uuid,p_instrument_id uuid,p_decision text,p_note text default null
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_item public.research_instruments%rowtype;
 v_schema jsonb; v_digest text;
begin
 if v_actor is null or not public.has_vdc_permission('approve_research_instruments',p_vdc_id)
  or public.has_vdc_permission('manage_research_instruments',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_INSTRUMENT_APPROVAL_NOT_AUTHORISED_OR_ROLE_CONFLICT';
 end if;
 if p_decision is null or p_decision not in ('approve','reject')
  or (p_decision='reject' and length(btrim(coalesce(p_note,''))) not between 5 and 2000)
  or (p_decision='approve' and p_note is not null and length(p_note)>2000) then
  raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_DECISION_INVALID';
 end if;
 select * into v_item from public.research_instruments
 where id=p_instrument_id and vdc_id=p_vdc_id for update;
 if not found or v_item.status<>'submitted' or v_item.created_by=v_actor then
  raise exception using errcode='42501',message='INDEPENDENT_INSTRUMENT_APPROVAL_REQUIRED';
 end if;
 if p_decision='approve' then
  v_schema:=public.research_normalize_question_schema(v_item.question_schema);
  if not public.research_validate_question_schema(v_schema) then
   raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_PRIVACY_CLASSIFICATION_INVALID';
  end if;
 else
  v_schema:=v_item.question_schema;
 end if;
 v_digest:=public.research_instrument_content_digest(v_item.instrument_code,v_item.instrument_version,v_item.title,v_item.purpose,v_schema);
 update public.research_instruments
 set status=case p_decision when 'approve' then 'approved' else 'rejected' end,
  question_schema=v_schema,content_digest=v_digest,
  approved_by=case when p_decision='approve' then v_actor else null end,
  approved_at=case when p_decision='approve' then now() else null end,
  approval_note=nullif(btrim(coalesce(p_note,'')),''),
  updated_at=now()
 where id=p_instrument_id and vdc_id=p_vdc_id;
 insert into public.research_instrument_events(vdc_id,instrument_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_instrument_id,v_actor,
  case p_decision when 'approve' then 'instrument_approved' else 'instrument_rejected' end,
  jsonb_build_object('note',nullif(btrim(coalesce(p_note,'')),''),'content_digest',case when p_decision='approve' then v_digest else null end));
 return p_instrument_id;
end;$function$;
revoke all on function public.research_decide_instrument(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_decide_instrument(uuid,uuid,text,text) to authenticated;

commit;

````

## 20261214035645 — research_question_option_identifiers

Source: hosted preview project migration ledger. Stored statement payload; character count: 8765.

````sql
-- Stable option identifiers and server-side answer validation primitives.
-- This migration changes questionnaire definitions only. It creates no response
-- tables, capture endpoints, offline queues, or fieldwork activation path.
begin;

create or replace function public.research_normalize_question_schema(p_schema jsonb)
returns jsonb
language sql immutable set search_path=''
as $function$
 select case when jsonb_typeof(p_schema)='array' then
  (select coalesce(jsonb_agg(
   q || jsonb_build_object(
    'storage_class',coalesce(nullif(q->>'storage_class',''),'protected_encrypted'),
    'sensitivity_category',coalesce(nullif(q->>'sensitivity_category',''),'none'),
    'sensitivity_justification',nullif(btrim(coalesce(q->>'sensitivity_justification','')),''),
    'allow_decline',case when q ? 'allow_decline' then q->'allow_decline' else 'true'::jsonb end,
    'risk_level',coalesce(nullif(q->>'risk_level',''),'moderate'),
    'aggregation_justification',nullif(btrim(coalesce(q->>'aggregation_justification','')),'')
   ) || case when jsonb_typeof(q->'options')='array' then jsonb_build_object('options',
    (select coalesce(jsonb_agg(
      case when jsonb_typeof(o.option_value)='string' then
       jsonb_build_object(
        'id','opt_'||substr(md5(o.option_value#>>'{}'),1,24),
        'label',o.option_value#>>'{}'
       )
      else o.option_value end
      order by o.ordinality
     ),'[]'::jsonb)
     from jsonb_array_elements(q->'options') with ordinality as o(option_value,ordinality))
    ) else case when q ? 'options' then jsonb_build_object('options',q->'options') else '{}'::jsonb end end
   order by questions.ordinality
  ),'[]'::jsonb)
  from jsonb_array_elements(p_schema) with ordinality as questions(q,ordinality))
 else p_schema end;
$function$;
revoke all on function public.research_normalize_question_schema(jsonb) from public,anon,authenticated;

create or replace function public.research_validate_question_schema(p_schema jsonb)
returns boolean language plpgsql immutable set search_path=''
as $function$
declare
 q jsonb; qid text; qtype text; seen text[]:='{}'; opts jsonb; opt jsonb;
 qlabel text; v_schema jsonb; v_storage text; v_sensitivity text;
 v_risk text; v_justification text; v_aggregation_justification text;
 option_ids text[]; option_labels text[]; option_id text; option_label text;
begin
 if p_schema is null or jsonb_typeof(p_schema)<>'array'
  or jsonb_array_length(p_schema) not between 1 and 100 then return false; end if;
 v_schema:=public.research_normalize_question_schema(p_schema);
 for q in select value from jsonb_array_elements(v_schema) loop
  if jsonb_typeof(q)<>'object' then return false; end if;
  if exists(select 1 from jsonb_object_keys(q) as fields(field_name)
   where fields.field_name not in ('id','label','type','required','options','storage_class',
    'sensitivity_category','sensitivity_justification','allow_decline','risk_level','aggregation_justification')) then
   return false;
  end if;
  qid:=q->>'id'; qtype:=q->>'type'; qlabel:=q->>'label';
  if qid is null or qid !~ '^[a-z][a-z0-9_]{1,39}$' or qid=any(seen) then return false; end if;
  if qlabel is null or length(btrim(qlabel)) not between 3 and 300 then return false; end if;
  if qtype is null or qtype not in ('text','integer','decimal','boolean','single_choice','multi_choice','date') then return false; end if;
  if jsonb_typeof(q->'required') is distinct from 'boolean'
   or jsonb_typeof(q->'allow_decline') is distinct from 'boolean' then return false; end if;
  v_storage:=q->>'storage_class';
  v_sensitivity:=q->>'sensitivity_category';
  v_risk:=q->>'risk_level';
  v_justification:=q->>'sensitivity_justification';
  v_aggregation_justification:=q->>'aggregation_justification';
  if v_storage not in ('protected_encrypted','aggregate_only') then return false; end if;
  if v_sensitivity not in ('none','health','financial','political','legal','biometric','location','other_sensitive') then return false; end if;
  if v_risk not in ('low','moderate','high') then return false; end if;
  if v_sensitivity<>'none' then
   if v_justification is null or length(btrim(v_justification)) not between 10 and 500
    or (q->>'required')::boolean is true or (q->>'allow_decline')::boolean is false
    or v_storage<>'protected_encrypted' then return false; end if;
  elsif nullif(btrim(coalesce(v_justification,'')),'') is not null then
   return false;
  end if;
  if v_storage='aggregate_only' then
   if qtype not in ('boolean','single_choice','multi_choice')
    or v_sensitivity<>'none' or v_risk<>'low'
    or v_aggregation_justification is null
    or length(btrim(v_aggregation_justification)) not between 10 and 500 then return false; end if;
  elsif nullif(btrim(coalesce(v_aggregation_justification,'')),'') is not null then
   return false;
  end if;
  if qtype in ('single_choice','multi_choice') then
   opts:=q->'options';
   if opts is null or jsonb_typeof(opts)<>'array' or jsonb_array_length(opts) not between 2 and 30 then return false; end if;
   option_ids:='{}'; option_labels:='{}';
   for opt in select value from jsonb_array_elements(opts) loop
    if jsonb_typeof(opt)<>'object' or (select count(*) from jsonb_object_keys(opt))<>2
     or exists(select 1 from jsonb_object_keys(opt) as fields(field_name) where fields.field_name not in ('id','label')) then return false; end if;
    option_id:=opt->>'id'; option_label:=opt->>'label';
    if option_id is null or option_id !~ '^[a-z][a-z0-9_]{1,39}$'
     or option_label is null or length(btrim(option_label)) not between 1 and 100
     or option_id=any(option_ids) or option_label=any(option_labels) then return false; end if;
    option_ids:=array_append(option_ids,option_id);
    option_labels:=array_append(option_labels,option_label);
   end loop;
  elsif q ? 'options' then
   return false;
  end if;
  seen:=array_append(seen,qid);
 end loop;
 return true;
exception when others then return false;
end;$function$;
revoke all on function public.research_validate_question_schema(jsonb) from public,anon,authenticated;

create or replace function public.research_validate_question_answer(p_question jsonb,p_value jsonb)
returns boolean language plpgsql immutable set search_path=''
as $function$
declare
 v_type text; v_options jsonb; v_option_id text; v_item jsonb;
 v_date date; v_seen text[]:='{}'; v_count integer:=0;
begin
 if p_question is null or jsonb_typeof(p_question)<>'object'
  or p_value is null or jsonb_typeof(p_value)='null' then return false; end if;
 v_type:=p_question->>'type'; v_options:=p_question->'options';
 if v_type='text' then
  return jsonb_typeof(p_value)='string'
   and length(p_value#>>'{}')<=4000
   and (not coalesce((p_question->>'required')::boolean,false)
    or length(btrim(p_value#>>'{}'))>0);
 elsif v_type='integer' then
  return jsonb_typeof(p_value)='number'
   and length(p_value#>>'{}')<=32
   and (p_value#>>'{}') ~ '^-?(0|[1-9][0-9]*)$';
 elsif v_type='decimal' then
  return jsonb_typeof(p_value)='number'
   and length(p_value#>>'{}')<=64
   and abs((p_value#>>'{}')::numeric)<=1000000000000000;
 elsif v_type='boolean' then
  return jsonb_typeof(p_value)='boolean';
 elsif v_type='single_choice' then
  return jsonb_typeof(p_value)='string'
   and exists(select 1 from jsonb_array_elements(v_options) o
    where (jsonb_typeof(o)='object' and o->>'id'=p_value#>>'{}')
     or (jsonb_typeof(o)='string' and 'opt_'||substr(md5(o#>>'{}'),1,24)=p_value#>>'{}'));
 elsif v_type='multi_choice' then
  if jsonb_typeof(p_value)<>'array' or jsonb_array_length(p_value) not between 1 and 30 then return false; end if;
  for v_item in select value from jsonb_array_elements(p_value) loop
   if jsonb_typeof(v_item)<>'string' then return false; end if;
   v_option_id:=v_item#>>'{}';
   if v_option_id=any(v_seen) or not exists(
    select 1 from jsonb_array_elements(v_options) o
     where (jsonb_typeof(o)='object' and o->>'id'=v_option_id)
      or (jsonb_typeof(o)='string' and 'opt_'||substr(md5(o#>>'{}'),1,24)=v_option_id)) then return false; end if;
   v_seen:=array_append(v_seen,v_option_id);
   v_count:=v_count+1;
  end loop;
  return v_count between 1 and 30;
 elsif v_type='date' then
  if jsonb_typeof(p_value)<>'string' or (p_value#>>'{}') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' then return false; end if;
  v_date:=(p_value#>>'{}')::date;
  return to_char(v_date,'YYYY-MM-DD')=p_value#>>'{}';
 end if;
 return false;
exception when others then return false;
end;$function$;
revoke all on function public.research_validate_question_answer(jsonb,jsonb) from public,anon,authenticated;

comment on function public.research_validate_question_answer(jsonb,jsonb) is
 'Pure validation primitive for future response capture. Does not persist or authorize responses.';

commit;
````

## 20261214035651 — research_device_sync_persistence

Source: hosted preview project migration ledger. Stored statement payload; character count: 12221.

````sql
-- Research device registration and offline-sync persistence foundation.
-- This migration intentionally creates no respondent-response table, collection
-- endpoint, or client-writable RPC. Device proof verification and sync acceptance
-- must be performed by the separately reviewed Edge gateway before records are
-- activated or accepted. Synthetic test fixtures only.
begin;

-- Bind a device to the exact VDC, study, authorisation, assignment and user.
-- The additional unique key permits a composite FK that prevents a device from
-- being rebound to another enumerator's assignment by changing client IDs.
create unique index if not exists research_enumerator_assignment_device_binding_uq
 on public.research_enumerator_assignments
 (id,vdc_id,study_id,fieldwork_authorization_id,enumerator_user_id);
create unique index if not exists research_enumerator_assignment_user_binding_uq
 on public.research_enumerator_assignments(id,vdc_id,study_id,enumerator_user_id);

create table if not exists public.research_device_registrations (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 user_id uuid not null references auth.users(id) on delete restrict,
 study_id uuid not null,
 fieldwork_authorization_id uuid not null,
 assignment_id uuid not null,
 device_label text not null,
 platform text not null check(platform in ('pwa','android','ios','desktop','other')),
 key_algorithm text not null check(key_algorithm='ECDH-P256'),
 public_key_jwk jsonb not null check(jsonb_typeof(public_key_jwk)='object'),
 public_key_fingerprint text not null check(public_key_fingerprint ~ '^[0-9a-f]{64}$'),
 proof_algorithm text not null check(proof_algorithm='ECDSA-P256-SHA256'),
 proof_signing_public_key_jwk jsonb not null check(jsonb_typeof(proof_signing_public_key_jwk)='object'),
 proof_signing_fingerprint text not null check(proof_signing_fingerprint ~ '^[0-9a-f]{64}$'),
 key_version integer not null default 1 check(key_version>0),
 assurance_level text not null check(assurance_level in ('browser_non_hardware','platform_attested')),
 status text not null default 'pending_proof'
  check(status in ('pending_proof','pending_approval','active','rejected','revoked')),
 proof_verified_at timestamptz,
 proof_verification_reference text,
 approved_by uuid references auth.users(id) on delete restrict,
 approved_at timestamptz,
 approval_reason text,
 revoked_by uuid references auth.users(id) on delete restrict,
 revoked_at timestamptz,
 revocation_reason text,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(id,vdc_id),
 unique(id,vdc_id,user_id,study_id,assignment_id),
 unique(id,vdc_id,user_id,study_id,fieldwork_authorization_id,assignment_id,key_version),
 unique(vdc_id,user_id,study_id,assignment_id,public_key_fingerprint),
 foreign key(study_id,vdc_id)
  references public.research_studies(id,vdc_id) on delete restrict,
 foreign key(fieldwork_authorization_id,vdc_id)
  references public.research_fieldwork_authorizations(id,vdc_id) on delete restrict,
 foreign key(assignment_id,vdc_id,study_id,fieldwork_authorization_id,user_id)
  references public.research_enumerator_assignments
  (id,vdc_id,study_id,fieldwork_authorization_id,enumerator_user_id) on delete restrict,
 check(length(btrim(device_label)) between 2 and 100),
 check(
  (status='pending_proof' and proof_verified_at is null and approved_at is null and approved_by is null and revoked_at is null)
  or (status='pending_approval' and proof_verified_at is not null and approved_at is null and approved_by is null and revoked_at is null)
  or (status='active' and proof_verified_at is not null and approved_at is not null and approved_by is not null and revoked_at is null)
  or (status='rejected' and revoked_at is null)
  or (status='revoked' and revoked_at is not null and revoked_by is not null)
 )
);

create index if not exists research_device_registrations_user_scope_idx
 on public.research_device_registrations(vdc_id,user_id,status);
create index if not exists research_device_registrations_assignment_scope_idx
 on public.research_device_registrations(vdc_id,assignment_id,status);

create table if not exists public.research_device_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 device_registration_id uuid not null,
 actor_user_id uuid references auth.users(id) on delete restrict,
 event_type text not null check(event_type in
  ('registration_requested','proof_verified','approval_granted','approval_rejected',
   'device_revoked','key_rotated','sync_challenge_issued','sync_batch_accepted',
   'sync_batch_retry','sync_batch_rejected')),
 event_data jsonb not null default '{}'::jsonb check(jsonb_typeof(event_data)='object'),
 occurred_at timestamptz not null default now(),
 foreign key(device_registration_id,vdc_id)
  references public.research_device_registrations(id,vdc_id) on delete restrict
);
create index if not exists research_device_events_scope_time_idx
 on public.research_device_events(vdc_id,device_registration_id,occurred_at desc);

create table if not exists public.research_device_enrolment_challenges (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 user_id uuid not null references auth.users(id) on delete restrict,
 study_id uuid not null,
 assignment_id uuid not null,
 device_registration_id uuid,
 signing_fingerprint text not null check(signing_fingerprint ~ '^[0-9a-f]{64}$'),
 agreement_fingerprint text not null check(agreement_fingerprint ~ '^[0-9a-f]{64}$'),
 nonce_sha256 bytea not null check(octet_length(nonce_sha256)=32),
 expires_at timestamptz not null,
 consumed_at timestamptz,
 created_at timestamptz not null default now(),
 foreign key(assignment_id,vdc_id,study_id,user_id)
  references public.research_enumerator_assignments(id,vdc_id,study_id,enumerator_user_id) on delete restrict,
 foreign key(device_registration_id,vdc_id,user_id,study_id,assignment_id)
  references public.research_device_registrations(id,vdc_id,user_id,study_id,assignment_id) on delete restrict,
 check(expires_at>created_at),
 check(consumed_at is null or consumed_at>=created_at)
);
create index if not exists research_device_enrolment_challenges_expiry_idx
 on public.research_device_enrolment_challenges(expires_at)
 where consumed_at is null;

create table if not exists public.research_device_sync_challenges (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 user_id uuid not null references auth.users(id) on delete restrict,
 device_registration_id uuid not null,
 assignment_id uuid not null,
 study_id uuid not null,
 interview_id uuid not null,
 expected_revision integer not null check(expected_revision>0),
 batch_id uuid not null,
 nonce_sha256 bytea not null check(octet_length(nonce_sha256)=32),
 payload_sha256 bytea not null check(octet_length(payload_sha256)=32),
 expires_at timestamptz not null,
 consumed_at timestamptz,
 created_at timestamptz not null default now(),
 foreign key(device_registration_id,vdc_id,user_id,study_id,assignment_id)
  references public.research_device_registrations
  (id,vdc_id,user_id,study_id,assignment_id) on delete restrict,
 foreign key(assignment_id,vdc_id)
  references public.research_enumerator_assignments(id,vdc_id) on delete restrict,
 check(expires_at>created_at),
 check(consumed_at is null or consumed_at>=created_at)
);
create index if not exists research_device_sync_challenges_expiry_idx
 on public.research_device_sync_challenges(expires_at)
 where consumed_at is null;
create index if not exists research_device_sync_challenges_interview_idx
 on public.research_device_sync_challenges(vdc_id,interview_id,created_at desc);

create table if not exists public.research_device_sync_batches (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 device_registration_id uuid not null,
 user_id uuid not null references auth.users(id) on delete restrict,
 assignment_id uuid not null,
 study_id uuid not null,
 interview_id uuid not null,
 batch_id uuid not null,
 payload_sha256 bytea not null check(octet_length(payload_sha256)=32),
 saved_count integer not null check(saved_count>=0),
 new_revision integer not null check(new_revision>0),
 receipt_data jsonb not null check(jsonb_typeof(receipt_data)='object'),
 accepted_at timestamptz not null default now(),
 unique(device_registration_id,batch_id),
 unique(id,vdc_id),
 foreign key(device_registration_id,vdc_id,user_id,study_id,assignment_id)
  references public.research_device_registrations
  (id,vdc_id,user_id,study_id,assignment_id) on delete restrict,
 foreign key(assignment_id,vdc_id)
  references public.research_enumerator_assignments(id,vdc_id) on delete restrict
);
create index if not exists research_device_sync_batches_scope_idx
 on public.research_device_sync_batches(vdc_id,study_id,accepted_at desc);

-- Append-only device history and receipts: no direct authenticated mutation.
create or replace function public.research_device_history_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_DEVICE_HISTORY_IS_APPEND_ONLY';
end;
$function$;
revoke all on function public.research_device_history_immutable() from public,anon,authenticated;
drop trigger if exists research_device_events_immutable on public.research_device_events;
create trigger research_device_events_immutable
 before update or delete on public.research_device_events
 for each row execute function public.research_device_history_immutable();
drop trigger if exists research_device_sync_batches_immutable on public.research_device_sync_batches;
create trigger research_device_sync_batches_immutable
 before update or delete on public.research_device_sync_batches
 for each row execute function public.research_device_history_immutable();

alter table public.research_device_registrations enable row level security;
alter table public.research_device_events enable row level security;
alter table public.research_device_enrolment_challenges enable row level security;
alter table public.research_device_sync_challenges enable row level security;
alter table public.research_device_sync_batches enable row level security;

drop policy if exists research_device_registrations_read on public.research_device_registrations;
create policy research_device_registrations_read on public.research_device_registrations
 for select to authenticated using (
  user_id=auth.uid()
  or public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
drop policy if exists research_device_events_read on public.research_device_events;
create policy research_device_events_read on public.research_device_events
 for select to authenticated using (
  exists(select 1 from public.research_device_registrations d
   where d.id=research_device_events.device_registration_id
    and d.vdc_id=research_device_events.vdc_id and d.user_id=auth.uid())
  or public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
drop policy if exists research_device_sync_batches_read on public.research_device_sync_batches;
create policy research_device_sync_batches_read on public.research_device_sync_batches
 for select to authenticated using (
  user_id=auth.uid()
  or public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );

-- No client can mint devices, challenges, receipts, or audit events directly.
revoke all on public.research_device_registrations,
 public.research_device_events,public.research_device_enrolment_challenges,
 public.research_device_sync_challenges,public.research_device_sync_batches
 from public,anon,authenticated;
grant select on public.research_device_registrations,
 public.research_device_events,public.research_device_sync_batches to authenticated;
grant all on public.research_device_registrations,
 public.research_device_events,public.research_device_enrolment_challenges,
 public.research_device_sync_challenges,public.research_device_sync_batches to service_role;

commit;

````

## 20261214035653 — research_device_enrolment_rpc

Source: hosted preview project migration ledger. Stored statement payload; character count: 16307.

````sql
-- Device enrolment challenge, proof completion, independent approval and revocation.
-- Only the trusted Edge gateway may start or complete cryptographic enrolment.
-- The VDC's authorised device manager independently approves or rejects devices.
begin;

-- Device approval is a distinct capability from enumerator assignment
-- management. The Secretary General receives this capability by default.
insert into public.permissions(permission_code,permission_name,description)
values ('manage_research_devices','Manage Research Devices',
 'Independently approve, reject and revoke cryptographically registered research devices.')
on conflict(permission_code) do nothing;

-- Do not assign device-management authority to an officer role automatically.
-- The VDC must approve the exact role/permission assignment separately.

create or replace function public.research_start_device_enrolment(
 p_actor_user_id uuid,p_vdc_id uuid,p_study_id uuid,
 p_authorization_id uuid,p_assignment_id uuid,
 p_device_label text,p_platform text,
 p_agreement_public_jwk jsonb,p_agreement_fingerprint text,
 p_signing_public_jwk jsonb,p_signing_fingerprint text,
 p_nonce bytea,p_expires_at timestamptz
) returns table(device_id uuid,challenge_id uuid)
language plpgsql security definer set search_path=''
as $function$
declare
 v_device_id uuid;
 v_challenge_id uuid;
 v_existing public.research_device_registrations%rowtype;
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_ENROLMENT_GATEWAY_ONLY';
 end if;
 if p_actor_user_id is null or p_vdc_id is null or p_study_id is null
  or p_authorization_id is null or p_assignment_id is null
  or p_nonce is null or octet_length(p_nonce)<>32
  or p_agreement_public_jwk is null or jsonb_typeof(p_agreement_public_jwk)<>'object'
  or p_signing_public_jwk is null or jsonb_typeof(p_signing_public_jwk)<>'object'
  or p_agreement_fingerprint is null or p_agreement_fingerprint !~ '^[0-9a-f]{64}$'
  or p_signing_fingerprint is null or p_signing_fingerprint !~ '^[0-9a-f]{64}$'
  or p_device_label is null or length(btrim(p_device_label)) not between 2 and 100
  or p_platform is null or p_platform not in ('pwa','android','ios','desktop','other')
  or p_expires_at is null or p_expires_at<=now()
  or p_expires_at>now()+interval '5 minutes' then
  raise exception using errcode='22023',message='DEVICE_ENROLMENT_INPUT_INVALID';
 end if;

 if not exists(
  select 1 from public.research_enumerator_assignments a
  join public.research_fieldwork_authorizations f
   on f.id=a.fieldwork_authorization_id and f.vdc_id=a.vdc_id and f.study_id=a.study_id
  join public.research_studies s on s.id=a.study_id and s.vdc_id=a.vdc_id
  join public.research_instruments i
   on i.id=f.instrument_id and i.vdc_id=f.vdc_id and i.study_id=f.study_id
    and i.instrument_version=f.instrument_version and i.content_digest=f.instrument_digest
  join public.user_accounts ua on ua.id=a.enumerator_user_id
  join public.members m on m.id=ua.member_id and m.user_id=ua.id
  where a.id=p_assignment_id and a.vdc_id=p_vdc_id and a.study_id=p_study_id
   and a.fieldwork_authorization_id=p_authorization_id
   and a.enumerator_user_id=p_actor_user_id and a.status='active'
   and current_date between a.assignment_start and a.assignment_end
   and f.status='authorized' and current_date between f.fieldwork_start and f.fieldwork_end
   and s.status in ('approved','active')
   and i.status='approved' and i.approved_by is not null and i.approved_by<>i.created_by
   and i.content_digest=public.research_instrument_content_digest(
    i.instrument_code,i.instrument_version,i.title,i.purpose,i.question_schema)
   and ua.account_status='active' and m.status='approved' and m.vdc_id=p_vdc_id
 ) then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_FIELDWORK_ASSIGNMENT_REQUIRED';
 end if;

 if (select count(*) from public.research_device_enrolment_challenges c
  where c.user_id=p_actor_user_id and c.vdc_id=p_vdc_id
   and c.created_at>now()-interval '1 hour')>=5 then
  raise exception using errcode='54000',message='DEVICE_ENROLMENT_RATE_LIMITED';
 end if;

 select d.* into v_existing
 from public.research_device_registrations d
 where d.vdc_id=p_vdc_id and d.user_id=p_actor_user_id
  and d.study_id=p_study_id and d.assignment_id=p_assignment_id
  and d.public_key_fingerprint=p_agreement_fingerprint
  and d.proof_signing_fingerprint=p_signing_fingerprint
 for update;

 if found then
  if v_existing.status<>'pending_proof' then
   raise exception using errcode='55000',message='DEVICE_KEY_ALREADY_REGISTERED';
  end if;
  v_device_id:=v_existing.id;
  update public.research_device_registrations
  set device_label=btrim(p_device_label),platform=p_platform,updated_at=now()
  where id=v_device_id;
 else
  if exists(
   select 1 from public.research_device_registrations d
   where d.vdc_id=p_vdc_id and d.user_id=p_actor_user_id
    and d.study_id=p_study_id and d.assignment_id=p_assignment_id
    and (d.public_key_fingerprint=p_agreement_fingerprint
      or d.proof_signing_fingerprint=p_signing_fingerprint)
  ) then
   raise exception using errcode='55000',message='DEVICE_KEY_ALREADY_REGISTERED';
  end if;
  insert into public.research_device_registrations(
   vdc_id,user_id,study_id,fieldwork_authorization_id,assignment_id,
   device_label,platform,key_algorithm,public_key_jwk,public_key_fingerprint,
   proof_algorithm,proof_signing_public_key_jwk,proof_signing_fingerprint,
   key_version,assurance_level,status
  ) values(
   p_vdc_id,p_actor_user_id,p_study_id,p_authorization_id,p_assignment_id,
   btrim(p_device_label),p_platform,'ECDH-P256',p_agreement_public_jwk,p_agreement_fingerprint,
   'ECDSA-P256-SHA256',p_signing_public_jwk,p_signing_fingerprint,
   1,'browser_non_hardware','pending_proof'
  ) returning id into v_device_id;
 end if;

 if exists(
  select 1 from public.research_device_enrolment_challenges c
  where c.device_registration_id=v_device_id and c.consumed_at is null
   and c.expires_at>now()
 ) then
  raise exception using errcode='55000',message='DEVICE_ENROLMENT_CHALLENGE_ALREADY_ACTIVE';
 end if;

 insert into public.research_device_enrolment_challenges(
  vdc_id,user_id,study_id,assignment_id,device_registration_id,
  signing_fingerprint,agreement_fingerprint,nonce_sha256,expires_at
 ) values(
  p_vdc_id,p_actor_user_id,p_study_id,p_assignment_id,v_device_id,
  p_signing_fingerprint,p_agreement_fingerprint,extensions.digest(p_nonce,'sha256'),p_expires_at
 ) returning id into v_challenge_id;

 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,event_data
 ) values(
  p_vdc_id,v_device_id,p_actor_user_id,'registration_requested',
  jsonb_build_object('challenge_id',v_challenge_id,
   'signing_fingerprint',p_signing_fingerprint,
   'agreement_fingerprint',p_agreement_fingerprint)
 );

 return query select v_device_id,v_challenge_id;
end;
$function$;
revoke all on function public.research_start_device_enrolment(uuid,uuid,uuid,uuid,uuid,text,text,jsonb,text,jsonb,text,bytea,timestamptz)
 from public,anon,authenticated;
grant execute on function public.research_start_device_enrolment(uuid,uuid,uuid,uuid,uuid,text,text,jsonb,text,jsonb,text,bytea,timestamptz)
 to service_role;

create or replace function public.research_complete_device_enrolment_proof(
 p_challenge_id uuid,p_actor_user_id uuid,p_nonce_sha256 bytea,
 p_signing_fingerprint text,p_agreement_fingerprint text,
 p_verification_reference text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_challenge public.research_device_enrolment_challenges%rowtype;
 v_device public.research_device_registrations%rowtype;
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_PROOF_GATEWAY_ONLY';
 end if;
 if p_actor_user_id is null or p_nonce_sha256 is null or octet_length(p_nonce_sha256)<>32
  or p_signing_fingerprint is null or p_agreement_fingerprint is null
  or p_verification_reference is null
  or p_signing_fingerprint !~ '^[0-9a-f]{64}$'
  or p_agreement_fingerprint !~ '^[0-9a-f]{64}$'
  or p_verification_reference !~ '^[0-9a-f]{64}$' then
  raise exception using errcode='22023',message='DEVICE_PROOF_INPUT_INVALID';
 end if;

 select * into v_challenge
 from public.research_device_enrolment_challenges c
 where c.id=p_challenge_id and c.user_id=p_actor_user_id
  and c.consumed_at is null and c.expires_at>now()
  and c.expires_at<=c.created_at+interval '5 minutes'
  and c.nonce_sha256=p_nonce_sha256
  and c.signing_fingerprint=p_signing_fingerprint
  and c.agreement_fingerprint=p_agreement_fingerprint
 for update;
 if not found or v_challenge.device_registration_id is null then
  raise exception using errcode='42501',message='DEVICE_ENROLMENT_CHALLENGE_INVALID';
 end if;

 select * into v_device
 from public.research_device_registrations d
 where d.id=v_challenge.device_registration_id
  and d.vdc_id=v_challenge.vdc_id and d.user_id=v_challenge.user_id
  and d.study_id=v_challenge.study_id and d.assignment_id=v_challenge.assignment_id
  and d.status='pending_proof'
  and d.proof_signing_fingerprint=p_signing_fingerprint
  and d.public_key_fingerprint=p_agreement_fingerprint
 for update;
 if not found then
  raise exception using errcode='42501',message='DEVICE_ENROLMENT_DEVICE_BINDING_INVALID';
 end if;

 if not exists(
  select 1 from public.research_enumerator_assignments a
  join public.research_fieldwork_authorizations f
   on f.id=a.fieldwork_authorization_id and f.vdc_id=a.vdc_id and f.study_id=a.study_id
  join public.research_studies s on s.id=a.study_id and s.vdc_id=a.vdc_id
  join public.research_instruments i
   on i.id=f.instrument_id and i.vdc_id=f.vdc_id and i.study_id=f.study_id
    and i.instrument_version=f.instrument_version and i.content_digest=f.instrument_digest
  join public.user_accounts ua on ua.id=a.enumerator_user_id
  join public.members m on m.id=ua.member_id and m.user_id=ua.id
  where a.id=v_challenge.assignment_id and a.vdc_id=v_challenge.vdc_id
   and a.study_id=v_challenge.study_id and a.enumerator_user_id=p_actor_user_id
   and a.status='active' and current_date between a.assignment_start and a.assignment_end
   and f.id=v_device.fieldwork_authorization_id and f.status='authorized'
   and current_date between f.fieldwork_start and f.fieldwork_end
   and s.status in ('approved','active')
   and i.status='approved' and i.approved_by is not null and i.approved_by<>i.created_by
   and i.content_digest=public.research_instrument_content_digest(
    i.instrument_code,i.instrument_version,i.title,i.purpose,i.question_schema)
   and ua.account_status='active' and m.status='approved' and m.vdc_id=v_challenge.vdc_id
 ) then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_FIELDWORK_ASSIGNMENT_REQUIRED';
 end if;

 update public.research_device_registrations
 set status='pending_approval',proof_verified_at=now(),
  proof_verification_reference=p_verification_reference,updated_at=now()
 where id=v_device.id and status='pending_proof';

 update public.research_device_enrolment_challenges
 set consumed_at=now()
 where id=v_challenge.id and consumed_at is null;

 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,event_data
 ) values(
  v_device.vdc_id,v_device.id,p_actor_user_id,'proof_verified',
  jsonb_build_object('challenge_id',v_challenge.id,
   'signing_fingerprint',p_signing_fingerprint,
   'agreement_fingerprint',p_agreement_fingerprint,
   'verification_reference',p_verification_reference)
 );
 return v_device.id;
end;
$function$;
revoke all on function public.research_complete_device_enrolment_proof(uuid,uuid,bytea,text,text,text)
 from public,anon,authenticated;
grant execute on function public.research_complete_device_enrolment_proof(uuid,uuid,bytea,text,text,text)
 to service_role;

create or replace function public.research_decide_device_registration(
 p_vdc_id uuid,p_device_id uuid,p_decision text,p_reason text default null
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_device public.research_device_registrations%rowtype;
 v_event text;
begin
 if v_actor is null or not public.has_vdc_permission(
  'manage_research_devices',p_vdc_id
 ) then
  raise exception using errcode='42501',message='DEVICE_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_decision is null or p_decision not in ('approve','reject','revoke') then
  raise exception using errcode='22023',message='DEVICE_DECISION_INVALID';
 end if;
 if (p_decision in ('reject','revoke')
  and length(btrim(coalesce(p_reason,''))) not between 5 and 1000)
  or (p_decision='approve' and length(coalesce(p_reason,''))>1000) then
  raise exception using errcode='22023',message='DEVICE_DECISION_REASON_REQUIRED';
 end if;

 select * into v_device
 from public.research_device_registrations d
 where d.id=p_device_id and d.vdc_id=p_vdc_id
 for update;
 if not found then
  raise exception using errcode='22023',message='DEVICE_REGISTRATION_NOT_FOUND';
 end if;
 if v_device.user_id=v_actor then
  raise exception using errcode='42501',message='DEVICE_SELF_APPROVAL_NOT_ALLOWED';
 end if;

 if p_decision='approve' then
  if v_device.status<>'pending_approval' or v_device.proof_verified_at is null then
   raise exception using errcode='55000',message='VERIFIED_DEVICE_PROOF_REQUIRED_BEFORE_APPROVAL';
  end if;
  if not exists(
   select 1 from public.research_enumerator_assignments a
   join public.research_fieldwork_authorizations f
    on f.id=a.fieldwork_authorization_id and f.vdc_id=a.vdc_id and f.study_id=a.study_id
   join public.research_studies s on s.id=a.study_id and s.vdc_id=a.vdc_id
   join public.research_instruments i
    on i.id=f.instrument_id and i.vdc_id=f.vdc_id and i.study_id=f.study_id
     and i.instrument_version=f.instrument_version and i.content_digest=f.instrument_digest
   where a.id=v_device.assignment_id and a.vdc_id=p_vdc_id
    and a.enumerator_user_id=v_device.user_id and a.study_id=v_device.study_id
    and a.status='active' and current_date between a.assignment_start and a.assignment_end
    and f.id=v_device.fieldwork_authorization_id and f.status='authorized'
    and current_date between f.fieldwork_start and f.fieldwork_end
    and s.status in ('approved','active')
    and i.status='approved' and i.approved_by is not null and i.approved_by<>i.created_by
    and i.content_digest=public.research_instrument_content_digest(
     i.instrument_code,i.instrument_version,i.title,i.purpose,i.question_schema)
  ) then
   raise exception using errcode='42501',message='ACTIVE_FIELDWORK_ASSIGNMENT_REQUIRED_FOR_DEVICE_APPROVAL';
  end if;
  update public.research_device_registrations
  set status='active',approved_by=v_actor,approved_at=now(),
   approval_reason=nullif(btrim(p_reason),''),updated_at=now()
  where id=p_device_id and vdc_id=p_vdc_id;
  v_event:='approval_granted';
 elsif p_decision='reject' then
  if v_device.status not in ('pending_proof','pending_approval') then
   raise exception using errcode='55000',message='DEVICE_NOT_PENDING_DECISION';
  end if;
  update public.research_device_registrations
  set status='rejected',approval_reason=btrim(p_reason),updated_at=now()
  where id=p_device_id and vdc_id=p_vdc_id;
  v_event:='approval_rejected';
 else
  if v_device.status<>'active' then
   raise exception using errcode='55000',message='ONLY_ACTIVE_DEVICE_CAN_BE_REVOKED';
  end if;
  update public.research_device_registrations
  set status='revoked',revoked_by=v_actor,revoked_at=now(),
   revocation_reason=btrim(p_reason),updated_at=now()
  where id=p_device_id and vdc_id=p_vdc_id;
  v_event:='device_revoked';
 end if;

 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,event_data
 ) values(
  p_vdc_id,p_device_id,v_actor,v_event,
  jsonb_build_object('decision',p_decision,'reason',nullif(btrim(coalesce(p_reason,'')),''))
 );
 return p_device_id;
end;
$function$;
revoke all on function public.research_decide_device_registration(uuid,uuid,text,text)
 from public,anon,authenticated;
grant execute on function public.research_decide_device_registration(uuid,uuid,text,text)
 to authenticated;

commit;

````

## 20261214035654 — research_device_manager_rls_alignment

Source: hosted preview project migration ledger. Stored statement payload; character count: 1536.

````sql
-- Separate device oversight reads from enumerator assignment management.
-- The enumerator can still read their own device; device managers and auditors
-- retain VDC-scoped oversight without inheriting assignment-management rights.
begin;

drop policy if exists research_device_registrations_read on public.research_device_registrations;
create policy research_device_registrations_read
 on public.research_device_registrations for select to authenticated using (
  user_id=auth.uid()
  or public.has_vdc_permission('manage_research_devices',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );

drop policy if exists research_device_events_read on public.research_device_events;
create policy research_device_events_read
 on public.research_device_events for select to authenticated using (
  exists(
   select 1 from public.research_device_registrations d
   where d.id=research_device_events.device_registration_id
    and d.vdc_id=research_device_events.vdc_id and d.user_id=auth.uid()
  )
  or public.has_vdc_permission('manage_research_devices',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );

drop policy if exists research_device_sync_batches_read on public.research_device_sync_batches;
create policy research_device_sync_batches_read
 on public.research_device_sync_batches for select to authenticated using (
  user_id=auth.uid()
  or public.has_vdc_permission('manage_research_devices',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );

commit;

````

## 20261214035656 — research_sync_challenge_key_version

Source: hosted preview project migration ledger. Stored statement payload; character count: 2732.

````sql
-- Bind every signed sync challenge to the exact server-held device key version.
-- Additive only: existing version-1 devices and challenges remain valid.
begin;

alter table public.research_device_sync_challenges
 add column if not exists key_version integer;

update public.research_device_sync_challenges c
set key_version=d.key_version
from public.research_device_registrations d
where d.id=c.device_registration_id
 and d.vdc_id=c.vdc_id
 and c.key_version is null;

do $block$
begin
 if exists(select 1 from public.research_device_sync_challenges where key_version is null or key_version<1) then
  raise exception 'RESEARCH_SYNC_CHALLENGE_KEY_VERSION_BACKFILL_FAILED';
 end if;
end;
$block$;

alter table public.research_device_sync_challenges
 alter column key_version set not null;
alter table public.research_device_sync_challenges
 add constraint research_device_sync_challenges_key_version_positive
 check(key_version>0);

create index if not exists research_device_sync_challenges_device_key_version_idx
 on public.research_device_sync_challenges(device_registration_id,key_version,created_at desc);

create or replace function public.research_bind_sync_challenge_key_version()
returns trigger language plpgsql security definer set search_path=''
as $function$
declare
 v_key_version integer;
begin
 if tg_op='UPDATE' then
  if new.key_version is distinct from old.key_version then
   raise exception using errcode='55000',message='SYNC_CHALLENGE_KEY_VERSION_IMMUTABLE';
  end if;
  return new;
 end if;

 select d.key_version into v_key_version
 from public.research_device_registrations d
 where d.id=new.device_registration_id
  and d.vdc_id=new.vdc_id and d.user_id=new.user_id
  and d.status='active'
 for share;
 if not found or v_key_version is null or v_key_version<1 then
  raise exception using errcode='42501',message='ACTIVE_DEVICE_KEY_VERSION_REQUIRED';
 end if;
 if new.key_version is not null and new.key_version<>v_key_version then
  raise exception using errcode='42501',message='CLIENT_KEY_VERSION_MISMATCH';
 end if;
 new.key_version:=v_key_version;
 return new;
end;
$function$;

revoke all on function public.research_bind_sync_challenge_key_version() from public,anon,authenticated;
drop trigger if exists research_sync_challenge_key_version_binding on public.research_device_sync_challenges;
create trigger research_sync_challenge_key_version_binding
 before insert or update of key_version on public.research_device_sync_challenges
 for each row execute function public.research_bind_sync_challenge_key_version();

comment on column public.research_device_sync_challenges.key_version is
 'Immutable server-selected device key version captured when the signed sync challenge is issued.';

commit;

````

## 20261214035657 — research_device_key_rotation_registry

Source: hosted preview project migration ledger. Stored statement payload; character count: 26001.

````sql
-- Server-side device key-version registry and independently approved rotation staging.
-- This migration deliberately does NOT activate successor keys: the client still has
-- one local key slot and cannot safely re-encrypt queued ciphertext yet.
begin;

-- The device table's existing unique key includes additional scope columns; add the exact
-- composite target needed by the version/challenge foreign keys.
create unique index if not exists research_device_registrations_id_vdc_user_uq
 on public.research_device_registrations(id,vdc_id,user_id);

create table if not exists public.research_device_key_versions (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 device_registration_id uuid not null,
 user_id uuid not null references auth.users(id) on delete restrict,
 key_version integer not null check(key_version>0),
 agreement_public_key_jwk jsonb not null check(jsonb_typeof(agreement_public_key_jwk)='object'),
 agreement_fingerprint text not null check(agreement_fingerprint ~ '^[0-9a-f]{64}$'),
 signing_public_key_jwk jsonb not null check(jsonb_typeof(signing_public_key_jwk)='object'),
 signing_fingerprint text not null check(signing_fingerprint ~ '^[0-9a-f]{64}$'),
 status text not null check(status in ('active','pending_proof','pending_approval','approved','retired','rejected','aborted')),
 proof_verified_at timestamptz,
 proof_verification_reference text,
 approved_by uuid references auth.users(id) on delete restrict,
 approved_at timestamptz,
 approval_reason text,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(device_registration_id,key_version),
 unique(device_registration_id,agreement_fingerprint),
 unique(device_registration_id,signing_fingerprint),
 foreign key(device_registration_id,vdc_id,user_id)
  references public.research_device_registrations(id,vdc_id,user_id) on delete restrict,
 check(
  (status='active' and proof_verified_at is not null)
  or status<>'active'
 ),
 check(
  (status in ('pending_proof','rejected') and approved_by is null and approved_at is null)
  or (status in ('pending_approval','approved','active','retired') and proof_verified_at is not null)
  or status='aborted'
 ),
 check(approved_at is null or approved_by is not null),
 check(proof_verification_reference is null or proof_verification_reference ~ '^[0-9a-f]{64}$')
);

-- Seed the existing, already approved registration key as version 1 without changing it.
insert into public.research_device_key_versions(
 vdc_id,device_registration_id,user_id,key_version,
 agreement_public_key_jwk,agreement_fingerprint,
 signing_public_key_jwk,signing_fingerprint,status,
 proof_verified_at,proof_verification_reference,approved_by,approved_at,approval_reason,
 created_at,updated_at
)
select d.vdc_id,d.id,d.user_id,d.key_version,d.public_key_jwk,d.public_key_fingerprint,
 d.proof_signing_public_key_jwk,d.proof_signing_fingerprint,'active',
 d.proof_verified_at,d.proof_verification_reference,d.approved_by,d.approved_at,d.approval_reason,
 d.created_at,d.updated_at
from public.research_device_registrations d
where d.status='active'
on conflict(device_registration_id,key_version) do nothing;

create unique index if not exists research_device_key_versions_one_active_idx
 on public.research_device_key_versions(device_registration_id) where status='active';
create unique index if not exists research_device_key_versions_one_pending_idx
 on public.research_device_key_versions(device_registration_id)
 where status in ('pending_proof','pending_approval','approved');

create table if not exists public.research_device_key_rotation_challenges (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 user_id uuid not null references auth.users(id) on delete restrict,
 device_registration_id uuid not null,
 key_version_id uuid not null references public.research_device_key_versions(id) on delete restrict,
 expected_active_key_version integer not null check(expected_active_key_version>0),
 agreement_fingerprint text not null check(agreement_fingerprint ~ '^[0-9a-f]{64}$'),
 signing_fingerprint text not null check(signing_fingerprint ~ '^[0-9a-f]{64}$'),
 nonce_sha256 bytea not null check(octet_length(nonce_sha256)=32),
 expires_at timestamptz not null,
 consumed_at timestamptz,
 created_at timestamptz not null default now(),
 foreign key(device_registration_id,vdc_id,user_id)
  references public.research_device_registrations(id,vdc_id,user_id) on delete restrict,
 check(expires_at>created_at),
 check(expires_at<=created_at+interval '5 minutes'),
 check(consumed_at is null or consumed_at>=created_at)
);
create index if not exists research_device_key_rotation_challenge_expiry_idx
 on public.research_device_key_rotation_challenges(expires_at) where consumed_at is null;

alter table public.research_device_key_versions enable row level security;
alter table public.research_device_key_rotation_challenges enable row level security;
revoke all on public.research_device_key_versions,public.research_device_key_rotation_challenges
 from public,anon,authenticated;
grant select on public.research_device_key_versions to authenticated;
grant all on public.research_device_key_versions,public.research_device_key_rotation_challenges to service_role;
drop policy if exists research_device_key_versions_read on public.research_device_key_versions;
create policy research_device_key_versions_read on public.research_device_key_versions
 for select to authenticated using(
  user_id=auth.uid()
  or public.has_vdc_permission('manage_research_devices',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);

-- Challenge issuance now requires the registration pointer and exactly one
-- server-approved active public-key record to agree.
create or replace function public.research_bind_sync_challenge_key_version()
returns trigger language plpgsql security definer set search_path=''
as $function$
declare
 v_key_version integer;
begin
 if tg_op='UPDATE' then
  if new.key_version is distinct from old.key_version then
   raise exception using errcode='55000',message='SYNC_CHALLENGE_KEY_VERSION_IMMUTABLE';
  end if;
  return new;
 end if;
 select d.key_version into v_key_version
 from public.research_device_registrations d
 join public.research_device_key_versions k
  on k.device_registration_id=d.id and k.vdc_id=d.vdc_id
   and k.user_id=d.user_id and k.key_version=d.key_version and k.status='active'
 where d.id=new.device_registration_id
  and d.vdc_id=new.vdc_id and d.user_id=new.user_id and d.status='active'
 for share of d,k;
 if not found or v_key_version is null or v_key_version<1 then
  raise exception using errcode='42501',message='ACTIVE_DEVICE_KEY_VERSION_REQUIRED';
 end if;
 if new.key_version is not null and new.key_version<>v_key_version then
  raise exception using errcode='42501',message='CLIENT_KEY_VERSION_MISMATCH';
 end if;
 new.key_version:=v_key_version;
 return new;
end;
$function$;
revoke all on function public.research_bind_sync_challenge_key_version() from public,anon,authenticated;

-- New registrations are enrolled after this migration is installed. Capture their
-- approved v1 public keys when (and only when) independent device approval activates them.
create or replace function public.research_seed_approved_device_key_version()
returns trigger language plpgsql security definer set search_path=''
as $function$
begin
 if tg_op='INSERT' then
  if new.status='active' then
   insert into public.research_device_key_versions(
   vdc_id,device_registration_id,user_id,key_version,
   agreement_public_key_jwk,agreement_fingerprint,
   signing_public_key_jwk,signing_fingerprint,status,
   proof_verified_at,proof_verification_reference,approved_by,approved_at,approval_reason,
   created_at,updated_at
  ) values(
   new.vdc_id,new.id,new.user_id,new.key_version,
   new.public_key_jwk,new.public_key_fingerprint,
   new.proof_signing_public_key_jwk,new.proof_signing_fingerprint,'active',
   new.proof_verified_at,new.proof_verification_reference,new.approved_by,new.approved_at,
   new.approval_reason,new.created_at,new.updated_at
  )
   on conflict(device_registration_id,key_version) do nothing;
  end if;
 elsif new.status='active' and old.status is distinct from 'active' then
  insert into public.research_device_key_versions(
   vdc_id,device_registration_id,user_id,key_version,
   agreement_public_key_jwk,agreement_fingerprint,
   signing_public_key_jwk,signing_fingerprint,status,
   proof_verified_at,proof_verification_reference,approved_by,approved_at,approval_reason,
   created_at,updated_at
  ) values(
   new.vdc_id,new.id,new.user_id,new.key_version,
   new.public_key_jwk,new.public_key_fingerprint,
   new.proof_signing_public_key_jwk,new.proof_signing_fingerprint,'active',
   new.proof_verified_at,new.proof_verification_reference,new.approved_by,new.approved_at,
   new.approval_reason,new.created_at,new.updated_at
  )
  on conflict(device_registration_id,key_version) do nothing;
 end if;
 return new;
end;
$function$;
revoke all on function public.research_seed_approved_device_key_version() from public,anon,authenticated;
drop trigger if exists research_seed_approved_device_key_version_insert on public.research_device_registrations;
drop trigger if exists research_seed_approved_device_key_version_update on public.research_device_registrations;
create trigger research_seed_approved_device_key_version_insert
 after insert on public.research_device_registrations
 for each row execute function public.research_seed_approved_device_key_version();
create trigger research_seed_approved_device_key_version_update
 after update of status on public.research_device_registrations
 for each row execute function public.research_seed_approved_device_key_version();

-- Device revocation retires the active public-key version and aborts any
-- staged/approved successor. Outstanding challenges then fail device-state checks.
create or replace function public.research_retire_device_key_versions_on_revocation()
returns trigger language plpgsql security definer set search_path=''
as $function$
begin
 if new.status='revoked' and old.status is distinct from 'revoked' then
  update public.research_device_key_versions
  set status=case when status='active' then 'retired' else 'aborted' end,
      updated_at=now()
  where device_registration_id=new.id
   and status in ('active','pending_proof','pending_approval','approved');
 end if;
 return new;
end;
$function$;
revoke all on function public.research_retire_device_key_versions_on_revocation() from public,anon,authenticated;
drop trigger if exists research_retire_device_key_versions_on_revocation on public.research_device_registrations;
create trigger research_retire_device_key_versions_on_revocation
 after update of status on public.research_device_registrations
 for each row execute function public.research_retire_device_key_versions_on_revocation();

-- Extend append-only event vocabulary for the rotation lifecycle.
alter table public.research_device_events drop constraint if exists research_device_events_event_type_check;
alter table public.research_device_events add constraint research_device_events_event_type_check
 check(event_type in(
  'registration_requested','proof_verified','approval_granted','approval_rejected',
  'device_revoked','key_rotated','key_rotation_staged','key_rotation_proof_verified',
  'key_rotation_approved','key_rotation_rejected','sync_challenge_issued',
  'sync_batch_accepted','sync_batch_retry','sync_batch_rejected'
 ));

create or replace function public.research_device_key_version_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.device_registration_id is distinct from old.device_registration_id
  or new.user_id is distinct from old.user_id
  or new.key_version is distinct from old.key_version
  or new.agreement_public_key_jwk is distinct from old.agreement_public_key_jwk
  or new.agreement_fingerprint is distinct from old.agreement_fingerprint
  or new.signing_public_key_jwk is distinct from old.signing_public_key_jwk
  or new.signing_fingerprint is distinct from old.signing_fingerprint
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='DEVICE_KEY_VERSION_MATERIAL_IMMUTABLE';
 end if;
 if old.proof_verified_at is not null and new.proof_verified_at is distinct from old.proof_verified_at then
  raise exception using errcode='55000',message='DEVICE_KEY_PROOF_METADATA_IMMUTABLE';
 end if;
 if old.proof_verification_reference is not null
  and new.proof_verification_reference is distinct from old.proof_verification_reference then
  raise exception using errcode='55000',message='DEVICE_KEY_PROOF_METADATA_IMMUTABLE';
 end if;
 if old.approved_by is not null and new.approved_by is distinct from old.approved_by then
  raise exception using errcode='55000',message='DEVICE_KEY_APPROVAL_METADATA_IMMUTABLE';
 end if;
 if old.approved_at is not null and new.approved_at is distinct from old.approved_at then
  raise exception using errcode='55000',message='DEVICE_KEY_APPROVAL_METADATA_IMMUTABLE';
 end if;
 if old.status in ('approved','active','retired','rejected','aborted')
  and new.approval_reason is distinct from old.approval_reason then
  raise exception using errcode='55000',message='DEVICE_KEY_APPROVAL_METADATA_IMMUTABLE';
 end if;
 if new.status is distinct from old.status and not (
  (old.status='pending_proof' and new.status in ('pending_approval','rejected','aborted'))
  or (old.status='pending_approval' and new.status in ('approved','rejected','aborted'))
  or (old.status='approved' and new.status in ('active','aborted'))
  or (old.status='active' and new.status='retired')
 ) then
  raise exception using errcode='55000',message='DEVICE_KEY_VERSION_TRANSITION_INVALID';
 end if;
 return new;
end;
$function$;
revoke all on function public.research_device_key_version_immutable() from public,anon,authenticated;
drop trigger if exists research_device_key_version_immutable on public.research_device_key_versions;
create trigger research_device_key_version_immutable before update on public.research_device_key_versions
 for each row execute function public.research_device_key_version_immutable();

create or replace function public.research_stage_device_key_rotation(
 p_actor_user_id uuid,p_device_id uuid,p_expected_active_key_version integer,
 p_agreement_public_jwk jsonb,p_agreement_fingerprint text,
 p_signing_public_jwk jsonb,p_signing_fingerprint text,
 p_nonce bytea,p_expires_at timestamptz
) returns table(key_version_id uuid,key_version integer,challenge_id uuid)
language plpgsql security definer set search_path=''
as $function$
declare
 v_device public.research_device_registrations%rowtype;
 v_version integer;
 v_version_id uuid;
 v_challenge_id uuid;
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_KEY_ROTATION_GATEWAY_ONLY';
 end if;
 if p_actor_user_id is null or p_device_id is null or p_expected_active_key_version is null
  or p_expected_active_key_version<1
  or p_agreement_public_jwk is null or jsonb_typeof(p_agreement_public_jwk)<>'object'
  or p_signing_public_jwk is null or jsonb_typeof(p_signing_public_jwk)<>'object'
  or p_agreement_fingerprint is null or p_agreement_fingerprint !~ '^[0-9a-f]{64}$'
  or p_signing_fingerprint is null or p_signing_fingerprint !~ '^[0-9a-f]{64}$'
  or p_agreement_fingerprint=p_signing_fingerprint
  or p_nonce is null or octet_length(p_nonce)<>32
  or p_expires_at is null or p_expires_at<=now()
  or p_expires_at>now()+interval '5 minutes' then
  raise exception using errcode='22023',message='DEVICE_KEY_ROTATION_INPUT_INVALID';
 end if;
 select * into v_device from public.research_device_registrations d
 where d.id=p_device_id and d.user_id=p_actor_user_id and d.status='active'
  and d.key_version=p_expected_active_key_version
  and exists(select 1 from public.research_device_key_versions k
   where k.device_registration_id=d.id and k.vdc_id=d.vdc_id
    and k.user_id=d.user_id and k.key_version=d.key_version and k.status='active')
 for update;
 if not found then raise exception using errcode='42501',message='ACTIVE_DEVICE_KEY_VERSION_REQUIRED'; end if;
 if exists(select 1 from public.research_device_key_versions k
  where k.device_registration_id=p_device_id
   and k.status in ('pending_proof','pending_approval','approved')) then
  raise exception using errcode='55000',message='DEVICE_KEY_ROTATION_ALREADY_PENDING';
 end if;
 if exists(select 1 from public.research_device_key_versions k
  where k.device_registration_id=p_device_id
   and (k.agreement_fingerprint=p_agreement_fingerprint or k.signing_fingerprint=p_signing_fingerprint
    or k.agreement_fingerprint=p_signing_fingerprint or k.signing_fingerprint=p_agreement_fingerprint)) then
  raise exception using errcode='55000',message='DEVICE_KEY_FINGERPRINT_ALREADY_USED';
 end if;
 select coalesce(max(k.key_version),0)+1 into v_version
 from public.research_device_key_versions k where k.device_registration_id=p_device_id;
 if v_version<=p_expected_active_key_version then
  raise exception using errcode='40001',message='DEVICE_KEY_VERSION_SEQUENCE_CONFLICT';
 end if;
 insert into public.research_device_key_versions(
  vdc_id,device_registration_id,user_id,key_version,
  agreement_public_key_jwk,agreement_fingerprint,
  signing_public_key_jwk,signing_fingerprint,status
 ) values(
  v_device.vdc_id,v_device.id,v_device.user_id,v_version,
  p_agreement_public_jwk,p_agreement_fingerprint,
  p_signing_public_jwk,p_signing_fingerprint,'pending_proof'
 ) returning id into v_version_id;
 insert into public.research_device_key_rotation_challenges(
  vdc_id,user_id,device_registration_id,key_version_id,expected_active_key_version,
  agreement_fingerprint,signing_fingerprint,nonce_sha256,expires_at
 ) values(
  v_device.vdc_id,v_device.user_id,v_device.id,v_version_id,v_device.key_version,
  p_agreement_fingerprint,p_signing_fingerprint,extensions.digest(p_nonce,'sha256'),p_expires_at
 ) returning id into v_challenge_id;
 insert into public.research_device_events(vdc_id,device_registration_id,actor_user_id,event_type,event_data)
 values(v_device.vdc_id,v_device.id,p_actor_user_id,'key_rotation_staged',
  jsonb_build_object('key_version',v_version,'key_version_id',v_version_id,'challenge_id',v_challenge_id,
   'previous_key_version',v_device.key_version,'agreement_fingerprint',p_agreement_fingerprint,
   'signing_fingerprint',p_signing_fingerprint));
 return query select v_version_id,v_version,v_challenge_id;
end;
$function$;
revoke all on function public.research_stage_device_key_rotation(uuid,uuid,integer,jsonb,text,jsonb,text,bytea,timestamptz)
 from public,anon,authenticated;
grant execute on function public.research_stage_device_key_rotation(uuid,uuid,integer,jsonb,text,jsonb,text,bytea,timestamptz)
 to service_role;

create or replace function public.research_complete_device_key_rotation_proof(
 p_actor_user_id uuid,p_challenge_id uuid,p_nonce_sha256 bytea,
 p_agreement_fingerprint text,p_signing_fingerprint text,p_verification_reference text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_challenge public.research_device_key_rotation_challenges%rowtype;
 v_device public.research_device_registrations%rowtype;
 v_key public.research_device_key_versions%rowtype;
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_KEY_ROTATION_PROOF_GATEWAY_ONLY';
 end if;
 if p_actor_user_id is null or p_challenge_id is null
  or p_nonce_sha256 is null or octet_length(p_nonce_sha256)<>32
  or p_agreement_fingerprint is null or p_signing_fingerprint is null
  or p_verification_reference is null
  or p_agreement_fingerprint !~ '^[0-9a-f]{64}$'
  or p_signing_fingerprint !~ '^[0-9a-f]{64}$'
  or p_verification_reference !~ '^[0-9a-f]{64}$' then
  raise exception using errcode='22023',message='DEVICE_KEY_ROTATION_PROOF_INPUT_INVALID';
 end if;
 select * into v_challenge from public.research_device_key_rotation_challenges c
 where c.id=p_challenge_id and c.user_id=p_actor_user_id
  and c.consumed_at is null and c.expires_at>now()
  and c.nonce_sha256=p_nonce_sha256
  and c.agreement_fingerprint=p_agreement_fingerprint
  and c.signing_fingerprint=p_signing_fingerprint
 for update;
 if not found then raise exception using errcode='42501',message='DEVICE_KEY_ROTATION_CHALLENGE_INVALID'; end if;
 select * into v_device from public.research_device_registrations d
 where d.id=v_challenge.device_registration_id and d.vdc_id=v_challenge.vdc_id
  and d.user_id=p_actor_user_id and d.status='active'
  and d.key_version=v_challenge.expected_active_key_version
 for update;
 if not found then raise exception using errcode='42501',message='DEVICE_ACTIVE_KEY_VERSION_CHANGED'; end if;
 select * into v_key from public.research_device_key_versions k
 where k.id=v_challenge.key_version_id and k.device_registration_id=v_device.id
  and k.user_id=p_actor_user_id and k.key_version>v_device.key_version
  and k.status='pending_proof'
  and k.agreement_fingerprint=p_agreement_fingerprint
  and k.signing_fingerprint=p_signing_fingerprint
 for update;
 if not found then raise exception using errcode='42501',message='DEVICE_KEY_ROTATION_VERSION_BINDING_INVALID'; end if;
 update public.research_device_key_versions set status='pending_approval',
  proof_verified_at=now(),proof_verification_reference=p_verification_reference,updated_at=now()
 where id=v_key.id and status='pending_proof';
 update public.research_device_key_rotation_challenges set consumed_at=now()
 where id=v_challenge.id and consumed_at is null;
 insert into public.research_device_events(vdc_id,device_registration_id,actor_user_id,event_type,event_data)
 values(v_device.vdc_id,v_device.id,p_actor_user_id,'key_rotation_proof_verified',
  jsonb_build_object('key_version',v_key.key_version,'key_version_id',v_key.id,
   'challenge_id',v_challenge.id,'verification_reference',p_verification_reference));
 return v_key.id;
end;
$function$;
revoke all on function public.research_complete_device_key_rotation_proof(uuid,uuid,bytea,text,text,text)
 from public,anon,authenticated;
grant execute on function public.research_complete_device_key_rotation_proof(uuid,uuid,bytea,text,text,text)
 to service_role;

create or replace function public.research_decide_device_key_rotation(
 p_vdc_id uuid,p_device_id uuid,p_key_version integer,p_decision text,p_reason text default null
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_key public.research_device_key_versions%rowtype;
 v_device public.research_device_registrations%rowtype;
 v_event text;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_devices',p_vdc_id) then
  raise exception using errcode='42501',message='DEVICE_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_decision is null or p_decision not in ('approve','reject')
  or p_key_version is null or p_key_version<2
  or (p_decision='reject' and length(btrim(coalesce(p_reason,''))) not between 5 and 1000)
  or (p_decision='approve' and length(coalesce(p_reason,''))>1000) then
  raise exception using errcode='22023',message='DEVICE_KEY_ROTATION_DECISION_INVALID';
 end if;
 select * into v_device from public.research_device_registrations d
 where d.id=p_device_id and d.vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='22023',message='DEVICE_REGISTRATION_NOT_FOUND'; end if;
 if v_device.user_id=v_actor then raise exception using errcode='42501',message='DEVICE_SELF_APPROVAL_NOT_ALLOWED'; end if;
 select * into v_key from public.research_device_key_versions k
 where k.device_registration_id=p_device_id and k.vdc_id=p_vdc_id
  and k.key_version=p_key_version for update;
 if not found then raise exception using errcode='22023',message='DEVICE_KEY_VERSION_NOT_FOUND'; end if;
 if p_decision='approve' then
  if v_key.status<>'pending_approval' or v_key.proof_verified_at is null
   or v_device.status<>'active' or p_key_version<=v_device.key_version then
   raise exception using errcode='55000',message='VERIFIED_SUCCESSOR_KEY_PROOF_REQUIRED';
  end if;
  update public.research_device_key_versions set status='approved',
   approved_by=v_actor,approved_at=now(),approval_reason=nullif(btrim(p_reason),''),
   updated_at=now() where id=v_key.id;
  v_event:='key_rotation_approved';
 else
  if v_key.status not in ('pending_proof','pending_approval') then
   raise exception using errcode='55000',message='DEVICE_KEY_VERSION_NOT_PENDING_DECISION';
  end if;
  update public.research_device_key_versions set status='rejected',
   approval_reason=btrim(p_reason),updated_at=now() where id=v_key.id;
  v_event:='key_rotation_rejected';
 end if;
 insert into public.research_device_events(vdc_id,device_registration_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_device_id,v_actor,v_event,
  jsonb_build_object('key_version',p_key_version,'key_version_id',v_key.id,
   'decision',p_decision,'reason',nullif(btrim(coalesce(p_reason,'')),'')));
 return v_key.id;
end;
$function$;
revoke all on function public.research_decide_device_key_rotation(uuid,uuid,integer,text,text)
 from public,anon,authenticated;
grant execute on function public.research_decide_device_key_rotation(uuid,uuid,integer,text,text)
 to authenticated;

comment on table public.research_device_key_versions is
 'Server-side public-key registry and approval lifecycle. Private keys never leave the originating device; approval does not activate a successor until client queue migration and activation safeguards are implemented.';
comment on table public.research_device_key_rotation_challenges is
 'Short-lived, single-use server challenges binding successor key fingerprints to the current active device key version.';

commit;

````

## 20261214035659 — research_device_key_rotation_activation

Source: hosted preview project migration ledger. Stored statement payload; character count: 7396.

````sql
-- Server-confirmed activation gate for a fully migrated offline device key.
-- The gateway must verify the successor-key signature over the canonical migration
-- manifest before calling this RPC. This migration does not expose activation to clients.
begin;

alter table public.research_device_key_versions
  add column if not exists activation_manifest_digest text,
  add column if not exists activation_item_count bigint,
  add column if not exists activation_signature_reference text,
  add column if not exists activated_at timestamptz;

alter table public.research_device_key_versions
  drop constraint if exists research_device_key_versions_activation_metadata_check;
alter table public.research_device_key_versions
  add constraint research_device_key_versions_activation_metadata_check
  check (
    (activation_manifest_digest is null and activation_item_count is null
      and activation_signature_reference is null and activated_at is null)
    or
    (activation_manifest_digest is not null
      and activation_manifest_digest ~ '^[0-9a-f]{64}$'
      and activation_item_count is not null and activation_item_count >= 0
      and activation_signature_reference is not null
      and activation_signature_reference ~ '^[0-9a-f]{64}$'
      and activated_at is not null)
  );

create or replace function public.research_activate_device_key_rotation(
  p_actor_user_id uuid,
  p_device_id uuid,
  p_expected_active_key_version integer,
  p_successor_key_version integer,
  p_manifest_digest text,
  p_migrated_item_count bigint,
  p_signature_reference text
) returns table(device_id uuid, active_key_version integer, previous_key_status text)
language plpgsql security definer set search_path=''
as $function$
declare
  v_device public.research_device_registrations%rowtype;
  v_old public.research_device_key_versions%rowtype;
  v_new public.research_device_key_versions%rowtype;
begin
  if coalesce(auth.role(),'') <> 'service_role' then
    raise exception using errcode='42501', message='DEVICE_KEY_ROTATION_GATEWAY_ONLY';
  end if;
  if p_actor_user_id is null or p_device_id is null
    or p_expected_active_key_version is null or p_expected_active_key_version < 1
    or p_successor_key_version is null or p_successor_key_version <= p_expected_active_key_version
    or p_manifest_digest is null or p_manifest_digest !~ '^[0-9a-f]{64}$'
    or p_migrated_item_count is null or p_migrated_item_count < 0
    or p_signature_reference is null or p_signature_reference !~ '^[0-9a-f]{64}$' then
    raise exception using errcode='22023', message='DEVICE_KEY_ROTATION_ACTIVATION_INPUT_INVALID';
  end if;

  select * into v_device
  from public.research_device_registrations d
  where d.id=p_device_id and d.user_id=p_actor_user_id and d.status='active'
  for update;
  if not found then
    raise exception using errcode='42501', message='ACTIVE_DEVICE_KEY_VERSION_REQUIRED';
  end if;

  -- A retry after a lost HTTP response is safe only when the exact same
  -- activation evidence is already committed for this successor version.
  if v_device.key_version=p_successor_key_version then
    select * into v_new
    from public.research_device_key_versions k
    where k.device_registration_id=v_device.id
      and k.vdc_id=v_device.vdc_id and k.user_id=v_device.user_id
      and k.key_version=p_successor_key_version and k.status='active'
      and k.activation_manifest_digest=p_manifest_digest
      and k.activation_item_count=p_migrated_item_count
      and k.activation_signature_reference=p_signature_reference
    for update;
    if found then
      return query select v_device.id,v_new.key_version,'retired'::text;
      return;
    end if;
    raise exception using errcode='55000', message='DEVICE_KEY_ROTATION_ACTIVATION_CONFLICT';
  end if;
  if v_device.key_version<>p_expected_active_key_version then
    raise exception using errcode='42501', message='ACTIVE_DEVICE_KEY_VERSION_REQUIRED';
  end if;

  select * into v_old
  from public.research_device_key_versions k
  where k.device_registration_id=v_device.id
    and k.vdc_id=v_device.vdc_id and k.user_id=v_device.user_id
    and k.key_version=p_expected_active_key_version and k.status='active'
  for update;
  if not found then
    raise exception using errcode='55000', message='ACTIVE_DEVICE_KEY_REGISTRY_MISMATCH';
  end if;

  select * into v_new
  from public.research_device_key_versions k
  where k.device_registration_id=v_device.id
    and k.vdc_id=v_device.vdc_id and k.user_id=v_device.user_id
    and k.key_version=p_successor_key_version and k.status='approved'
    and k.proof_verified_at is not null and k.approved_by is not null
    and k.approved_by <> p_actor_user_id
  for update;
  if not found then
    raise exception using errcode='55000', message='INDEPENDENTLY_APPROVED_SUCCESSOR_KEY_REQUIRED';
  end if;

  if exists (
    select 1
    from public.research_device_sync_challenges c
    where c.device_registration_id=v_device.id
      and c.key_version=p_expected_active_key_version
      and c.consumed_at is null
      and c.expires_at>now()
  ) then
    raise exception using errcode='55000', message='DEVICE_KEY_ROTATION_SYNC_CHALLENGES_PENDING';
  end if;

  update public.research_device_key_versions
  set status='retired', updated_at=now()
  where id=v_old.id and status='active';

  update public.research_device_key_versions
  set status='active',
      activation_manifest_digest=p_manifest_digest,
      activation_item_count=p_migrated_item_count,
      activation_signature_reference=p_signature_reference,
      activated_at=now(),
      updated_at=now()
  where id=v_new.id and status='approved';

  update public.research_device_registrations
  set key_version=v_new.key_version,
      public_key_jwk=v_new.agreement_public_key_jwk,
      public_key_fingerprint=v_new.agreement_fingerprint,
      proof_signing_public_key_jwk=v_new.signing_public_key_jwk,
      proof_signing_fingerprint=v_new.signing_fingerprint,
      updated_at=now()
  where id=v_device.id and user_id=p_actor_user_id
    and status='active' and key_version=p_expected_active_key_version;

  if not found then
    raise exception using errcode='40001', message='DEVICE_KEY_ROTATION_POINTER_UPDATE_FAILED';
  end if;

  insert into public.research_device_events(
    vdc_id,device_registration_id,actor_user_id,event_type,event_data
  ) values (
    v_device.vdc_id,v_device.id,p_actor_user_id,'key_rotated',
    jsonb_build_object(
      'previous_key_version',p_expected_active_key_version,
      'active_key_version',v_new.key_version,
      'manifest_digest',p_manifest_digest,
      'migrated_item_count',p_migrated_item_count,
      'signature_reference',p_signature_reference
    )
  );

  return query select v_device.id,v_new.key_version,'retired'::text;
end;
$function$;

revoke all on function public.research_activate_device_key_rotation(
  uuid,uuid,integer,integer,text,bigint,text
) from public,anon,authenticated;
grant execute on function public.research_activate_device_key_rotation(
  uuid,uuid,integer,integer,text,bigint,text
) to service_role;

comment on function public.research_activate_device_key_rotation(
  uuid,uuid,integer,integer,text,bigint,text
) is
'Gateway-only atomic key activation. Caller must verify a successor-key signature over a canonical, complete queue-migration manifest before invoking. Never call directly from an untrusted client.';

commit;

````

## 20261214035703 — research_indicator_family_retirement_concurrency_guard

Source: hosted preview project migration ledger. Stored statement payload; character count: 13212.

````sql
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

````

## 20261214035705 — research_indicator_small_cell_threshold_guard

Source: hosted preview project migration ledger. Stored statement payload; character count: 16581.

````sql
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

````

## 20261214035706 — research_calculation_draft_persistence

Source: hosted preview project migration ledger. Stored statement payload; character count: 14769.

````sql
-- Persist aggregate-only Research calculation drafts with server-side formula checks.
-- Draft inputs are manually supplied aggregates: they are NOT verified respondent-derived statistics.
-- This migration does not enable respondent collection, fieldwork, offline sync or publication.
begin;

create table if not exists public.research_calculation_draft_chain_heads (
 vdc_id uuid primary key references public.vdcs(id) on delete restrict,
 last_sequence bigint not null default 0 check (last_sequence>=0),
 last_hash text not null default repeat('0',64) check (last_hash ~ '^[0-9a-f]{64}$'),
 updated_at timestamptz not null default clock_timestamp()
);

create table if not exists public.research_calculation_drafts (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 indicator_id uuid not null,
 indicator_version_id uuid not null,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 chain_sequence bigint not null check (chain_sequence>0),
 previous_hash text not null check (previous_hash ~ '^[0-9a-f]{64}$'),
 entry_hash text not null check (entry_hash ~ '^[0-9a-f]{64}$'),
 payload jsonb not null check (jsonb_typeof(payload)='object'),
 payload_canonical text not null,
 status text not null default 'draft_unverified'
  check (status='draft_unverified'),
 created_at timestamptz not null default clock_timestamp(),
 unique(vdc_id,chain_sequence),
 unique(vdc_id,entry_hash),
 foreign key(indicator_version_id,vdc_id,indicator_id)
  references public.research_indicator_versions(id,vdc_id,indicator_id) on delete restrict,
 check (payload_canonical=payload::text),
 check (entry_hash=encode(extensions.digest(convert_to(payload_canonical,'UTF8'),'sha256'),'hex')),
 check (payload->>'actorId'=actor_user_id::text),
 check (payload->>'vdcId'=vdc_id::text),
 check (payload->>'indicatorId'=indicator_id::text),
 check (payload->>'indicatorVersionId'=indicator_version_id::text),
 check ((payload->>'sequence')::bigint=chain_sequence),
 check (payload->>'previousHash'=previous_hash),
 check (payload->>'status'='draft_unverified'
  and payload->>'qualityStatus'='not_verified'
  and payload->>'publicationEligible'='false')
);

create index if not exists research_calculation_drafts_vdc_time_idx
 on public.research_calculation_drafts(vdc_id,created_at desc);

alter table public.research_calculation_draft_chain_heads enable row level security;
alter table public.research_calculation_drafts enable row level security;
revoke all on public.research_calculation_draft_chain_heads,
 public.research_calculation_drafts from public,anon,authenticated;

create or replace function public.research_calculation_draft_reject_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_CALCULATION_DRAFT_HISTORY_IS_APPEND_ONLY';
end;
$function$;
revoke all on function public.research_calculation_draft_reject_mutation() from public,anon,authenticated;
drop trigger if exists research_calculation_drafts_immutable on public.research_calculation_drafts;
create trigger research_calculation_drafts_immutable
 before update or delete on public.research_calculation_drafts
 for each row execute function public.research_calculation_draft_reject_mutation();

create or replace function public.research_save_calculation_draft(
 p_vdc_id uuid,
 p_indicator_version_id uuid,
 p_numerator_count bigint,
 p_denominator_count bigint default null
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_item public.research_indicator_versions%rowtype;
 v_definition public.research_indicator_definitions%rowtype;
 v_operation text;
 v_scale numeric:=1;
 v_precision integer:=0;
 v_value numeric;
 v_binding_count integer:=0;
 v_all_binding_count integer:=0;
 v_numerator_sources integer:=0;
 v_denominator_sources integer:=0;
 v_sources jsonb:='[]'::jsonb;
 v_recorded_at timestamptz:=clock_timestamp();
 v_head public.research_calculation_draft_chain_heads%rowtype;
 v_sequence bigint;
 v_previous_hash text;
 v_receipt jsonb;
 v_payload jsonb;
 v_payload_text text;
 v_entry_hash text;
 v_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_DRAFT_CREATE_NOT_AUTHORISED';
 end if;
 if p_numerator_count is null or p_numerator_count<0
  or p_numerator_count>9007199254740991
  or (p_denominator_count is not null and
   (p_denominator_count<0 or p_denominator_count>9007199254740991)) then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_COUNTS_INVALID';
 end if;

 select * into v_item
 from public.research_indicator_versions
 where id=p_indicator_version_id and vdc_id=p_vdc_id and status='approved'
 for share;
 if not found then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_REQUIRES_APPROVED_INDICATOR_VERSION';
 end if;
 select * into v_definition
 from public.research_indicator_definitions
 where id=v_item.indicator_id and vdc_id=p_vdc_id
 for share;
 if not found or v_definition.retired_at is not null then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_INDICATOR_FAMILY_NOT_ACTIVE';
 end if;
 if v_item.definition_digest is null
  or public.research_indicator_definition_digest(v_item.id,p_vdc_id) is distinct from v_item.definition_digest then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_INDICATOR_DIGEST_MISMATCH';
 end if;

 v_operation:=v_item.formula_spec->>'operation';
 if v_operation='count' then
  if p_denominator_count is not null then
   raise exception using errcode='22023',message='COUNT_INDICATOR_MUST_NOT_SUPPLY_DENOMINATOR';
  end if;
  v_value:=p_numerator_count::numeric;
 elsif v_operation='ratio' then
  if p_denominator_count is null or p_denominator_count=0 then
   raise exception using errcode='22023',message='RATIO_INDICATOR_REQUIRES_NONZERO_DENOMINATOR';
  end if;
  begin
   v_scale:=coalesce(v_item.formula_spec->>'scaleFactor',v_item.formula_spec->>'scale','1')::numeric;
   if v_item.formula_spec ? 'precision' then
    v_precision:=(v_item.formula_spec->>'precision')::integer;
   else
    v_precision:=case v_item.formula_spec->>'rounding'
     when 'whole_number' then 0 when 'integer' then 0
     when 'one_decimal' then 1 when 'two_decimals' then 2
     when 'three_decimals' then 3 else -1 end;
   end if;
  exception when others then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_FORMULA_SETTINGS_INVALID';
  end;
  if v_scale<1 or v_scale>10000 or trunc(v_scale)<>v_scale
   or v_precision<0 or v_precision>6 then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_FORMULA_SETTINGS_INVALID';
  end if;
  v_value:=round((p_numerator_count::numeric*v_scale)/p_denominator_count::numeric,v_precision);
 else
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_FORMULA_OPERATION_UNSUPPORTED';
 end if;
 if abs(v_value)>9007199254740991 then
  raise exception using errcode='22003',message='RESEARCH_CALCULATION_RESULT_OUT_OF_RANGE';
 end if;

 select (select count(*) from public.research_indicator_source_bindings all_b
   where all_b.vdc_id=p_vdc_id and all_b.indicator_version_id=v_item.id),
  count(*),count(*) filter(where b.source_role='numerator'),
  count(*) filter(where b.source_role='denominator'),
  coalesce(jsonb_agg(jsonb_build_object(
   'id',b.id,'instrumentId',b.instrument_id,'instrumentVersion',b.instrument_version,
   'instrumentDigest',b.instrument_digest,'questionId',b.question_id,
   'sourceRole',b.source_role,'approved',true
  ) order by b.source_role,b.id),'[]'::jsonb)
 into v_all_binding_count,v_binding_count,v_numerator_sources,v_denominator_sources,v_sources
 from public.research_indicator_source_bindings b
 join public.research_instruments i
  on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
  and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
 where b.vdc_id=p_vdc_id and b.indicator_version_id=v_item.id
  and i.status='approved'
  and i.content_digest=b.instrument_digest
  and (select count(*) from jsonb_array_elements(i.question_schema) q(value)
       where q.value->>'id'=b.question_id)=1;
 if v_binding_count=0 or v_binding_count<>v_all_binding_count or v_numerator_sources=0
  or (v_operation='ratio' and v_denominator_sources=0) then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_APPROVED_SOURCE_BINDINGS_INCOMPLETE';
 end if;

 v_receipt:=jsonb_build_object(
  'calculationVersion','research-calculation-v1',
  'indicatorId',v_item.indicator_id,
  'indicatorVersionId',v_item.id,
  'indicatorVersionNo',v_item.version_no,
  'definitionDigest',v_item.definition_digest,
  'operation',v_operation,
  'numeratorCount',p_numerator_count,
  'denominatorCount',p_denominator_count,
  'scaleFactor',v_scale,
  'precision',v_precision,
  'value',v_value,
  'sourceBindings',v_sources
 );

 insert into public.research_calculation_draft_chain_heads(vdc_id,last_sequence,last_hash)
 values(p_vdc_id,0,repeat('0',64))
 on conflict(vdc_id) do nothing;
 select * into v_head from public.research_calculation_draft_chain_heads
 where vdc_id=p_vdc_id for update;
 v_sequence:=v_head.last_sequence+1;
 v_previous_hash:=v_head.last_hash;

 v_payload:=jsonb_build_object(
  'historyVersion','research-calculation-draft-history-v1',
  'status','draft_unverified',
  'qualityStatus','not_verified',
  'publicationEligible',false,
  'aggregateInputOrigin','manual_aggregate_entry',
  'vdcId',p_vdc_id,
  'indicatorId',v_item.indicator_id,
  'indicatorVersionId',v_item.id,
  'actorId',v_actor,
  'recordedAt',to_char(v_recorded_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'sequence',v_sequence,
  'previousHash',v_previous_hash,
  'calculationReceipt',v_receipt
 );
 v_payload_text:=v_payload::text;
 v_entry_hash:=encode(extensions.digest(convert_to(v_payload_text,'UTF8'),'sha256'),'hex');

 insert into public.research_calculation_drafts(
  vdc_id,indicator_id,indicator_version_id,actor_user_id,chain_sequence,
  previous_hash,entry_hash,payload,payload_canonical,status,created_at
 ) values (
  p_vdc_id,v_item.indicator_id,v_item.id,v_actor,v_sequence,
  v_previous_hash,v_entry_hash,v_payload,v_payload_text,'draft_unverified',v_recorded_at
 ) returning id into v_id;

 update public.research_calculation_draft_chain_heads
 set last_sequence=v_sequence,last_hash=v_entry_hash,updated_at=v_recorded_at
 where vdc_id=p_vdc_id;

 return jsonb_build_object(
  'id',v_id,'sequence',v_sequence,'previousHash',v_previous_hash,
  'entryHash',v_entry_hash,'payload',v_payload,'payloadCanonical',v_payload_text,
  'status','draft_unverified','createdAt',v_recorded_at
 );
end;
$function$;
revoke all on function public.research_save_calculation_draft(uuid,uuid,bigint,bigint) from public,anon,authenticated;
grant execute on function public.research_save_calculation_draft(uuid,uuid,bigint,bigint) to authenticated;

create or replace function public.research_list_calculation_drafts(
 p_vdc_id uuid,p_limit integer default 25
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
begin
 if auth.uid() is null or (
  not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_DRAFT_READ_NOT_AUTHORISED';
 end if;
 if p_limit is null or p_limit<1 or p_limit>100 then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_DRAFT_LIMIT_INVALID';
 end if;
 return coalesce((
  select jsonb_agg(jsonb_build_object(
   'id',d.id,'sequence',d.chain_sequence,'previousHash',d.previous_hash,
   'entryHash',d.entry_hash,'payload',d.payload,'payloadCanonical',d.payload_canonical,
   'status',d.status,'createdAt',d.created_at
  ) order by d.chain_sequence desc)
  from (
   select * from public.research_calculation_drafts
   where vdc_id=p_vdc_id order by chain_sequence desc limit p_limit
  ) d
 ),'[]'::jsonb);
end;
$function$;
revoke all on function public.research_list_calculation_drafts(uuid,integer) from public,anon,authenticated;
grant execute on function public.research_list_calculation_drafts(uuid,integer) to authenticated;

create or replace function public.research_verify_calculation_draft_chain(p_vdc_id uuid)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_expected bigint:=1;
 v_previous text:=repeat('0',64);
 v_row record;
 v_hash text;
 v_error text;
 v_head public.research_calculation_draft_chain_heads%rowtype;
begin
 if auth.uid() is null or (
  not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_DRAFT_AUDIT_NOT_AUTHORISED';
 end if;
 for v_row in
  select chain_sequence,previous_hash,entry_hash,payload,payload_canonical
  from public.research_calculation_drafts
  where vdc_id=p_vdc_id order by chain_sequence
 loop
  if v_row.chain_sequence<>v_expected then v_error:='sequence_mismatch'; exit; end if;
  if v_row.previous_hash<>v_previous
   or v_row.payload->>'previousHash'<>v_previous then v_error:='previous_hash_mismatch'; exit; end if;
  if v_row.payload_canonical<>v_row.payload::text then v_error:='payload_canonical_mismatch'; exit; end if;
  v_hash:=encode(extensions.digest(convert_to(v_row.payload_canonical,'UTF8'),'sha256'),'hex');
  if v_hash<>v_row.entry_hash then v_error:='entry_hash_mismatch'; exit; end if;
  v_previous:=v_row.entry_hash;
  v_expected:=v_expected+1;
 end loop;
 select * into v_head from public.research_calculation_draft_chain_heads where vdc_id=p_vdc_id;
 if v_error is null and v_expected-1>0
  and (not found or v_head.last_sequence<>v_expected-1 or v_head.last_hash<>v_previous) then
  v_error:='chain_head_mismatch';
 elsif v_error is null and v_expected=1 and found
  and (v_head.last_sequence<>0 or v_head.last_hash<>repeat('0',64)) then
  v_error:='empty_chain_head_mismatch';
 end if;
 return jsonb_build_object(
  'valid',v_error is null,'verifiedEntries',v_expected-1,
  'latestHash',v_previous,'error',v_error
 );
end;
$function$;
revoke all on function public.research_verify_calculation_draft_chain(uuid) from public,anon,authenticated;
grant execute on function public.research_verify_calculation_draft_chain(uuid) to authenticated;

commit;

````

## 20261214035708 — research_indicator_quality_policy_guard

Source: hosted preview project migration ledger. Stored statement payload; character count: 2735.

````sql
-- Enforce a structured, versioned quality policy before indicator submission.
-- Policy thresholds are part of the immutable approved indicator definition digest.
begin;

create or replace function public.research_indicator_quality_policy_guard()
returns trigger
language plpgsql
set search_path=''
as $function$
declare
 v_rules jsonb:=new.quality_rules;
 v_key_count integer;
begin
 if new.status not in ('submitted','approved') then
  return new;
 end if;

 if tg_op='UPDATE' and old.status in ('submitted','approved') then
  return new;
 end if;

 if jsonb_typeof(v_rules) is distinct from 'object' then
  raise exception using errcode='23514',
   message='RESEARCH_QUALITY_POLICY_INVALID: policy must be a JSON object';
 end if;
 select count(*) into v_key_count from jsonb_object_keys(v_rules);
 if v_key_count<>5 or v_rules->>'policy_version'<>'research-quality-v1'
  or jsonb_typeof(v_rules->'minimum_valid_denominator')<>'number'
  or jsonb_typeof(v_rules->'maximum_missing_rate')<>'number'
  or jsonb_typeof(v_rules->'maximum_invalid_rate')<>'number'
  or jsonb_typeof(v_rules->'minimum_valid_count')<>'number' then
  raise exception using errcode='23514',
   message='RESEARCH_QUALITY_POLICY_INVALID: expected the complete research-quality-v1 policy';
 end if;

 if (v_rules->>'minimum_valid_denominator') !~ '^[0-9]+$'
  or (v_rules->>'minimum_valid_count') !~ '^[0-9]+$' then
  raise exception using errcode='23514',
   message='RESEARCH_QUALITY_POLICY_INVALID: minimum counts must be whole numbers';
 end if;

 if (v_rules->>'minimum_valid_denominator')::numeric<5
  or (v_rules->>'minimum_valid_denominator')::numeric>2147483647
  or (v_rules->>'minimum_valid_count')::numeric<5
  or (v_rules->>'minimum_valid_count')::numeric>2147483647 then
  raise exception using errcode='23514',
   message='RESEARCH_QUALITY_POLICY_INVALID: minimum counts must be at least five and within range';
 end if;

 if (v_rules->>'maximum_missing_rate')::numeric<0
  or (v_rules->>'maximum_missing_rate')::numeric>1
  or (v_rules->>'maximum_invalid_rate')::numeric<0
  or (v_rules->>'maximum_invalid_rate')::numeric>1 then
  raise exception using errcode='23514',
   message='RESEARCH_QUALITY_POLICY_INVALID: missing and invalid rates must be between zero and one';
 end if;

 return new;
end;
$function$;

revoke all on function public.research_indicator_quality_policy_guard() from public,anon,authenticated;

drop trigger if exists research_indicator_quality_policy_validate
 on public.research_indicator_versions;
create trigger research_indicator_quality_policy_validate
 before insert or update of status on public.research_indicator_versions
 for each row execute function public.research_indicator_quality_policy_guard();

commit;

````

## 20261214035709 — research_calculation_quality_receipts

Source: hosted preview project migration ledger. Stored statement payload; character count: 14890.

````sql
-- Persist independent, policy-bound quality assessments for manual aggregate calculation drafts.
-- Assessment results remain unverified: no respondent provenance, fieldwork or publication is activated.
begin;

create table if not exists public.research_calculation_draft_quality_receipts (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 draft_id uuid not null references public.research_calculation_drafts(id) on delete restrict,
 indicator_id uuid not null,
 indicator_version_id uuid not null,
 reviewer_user_id uuid not null references auth.users(id) on delete restrict,
 policy_digest text not null check (policy_digest ~ '^[0-9a-f]{64}$'),
 receipt jsonb not null check (jsonb_typeof(receipt)='object'),
 receipt_canonical text not null,
 receipt_hash text not null check (receipt_hash ~ '^[0-9a-f]{64}$'),
 created_at timestamptz not null default clock_timestamp(),
 unique(vdc_id,draft_id),
 foreign key(indicator_version_id,vdc_id,indicator_id)
  references public.research_indicator_versions(id,vdc_id,indicator_id) on delete restrict,
 check (receipt_canonical=receipt::text),
 check (receipt_hash=encode(extensions.digest(convert_to(receipt_canonical,'UTF8'),'sha256'),'hex')),
 check (receipt->>'vdcId'=vdc_id::text),
 check (receipt->>'draftId'=draft_id::text),
 check (receipt->>'indicatorId'=indicator_id::text),
 check (receipt->>'indicatorVersionId'=indicator_version_id::text),
 check (receipt->>'reviewerId'=reviewer_user_id::text),
 check (receipt->>'policyDigest'=policy_digest),
 check (receipt->>'draftEntryHash' is not null),
 check (receipt->>'verificationStatus'='not_verified'
  and receipt->>'publicationEligible'='false'
  and receipt->>'sourceOrigin'='manual_aggregate_entry')
);

create index if not exists research_calculation_quality_receipts_vdc_time_idx
 on public.research_calculation_draft_quality_receipts(vdc_id,created_at desc);

alter table public.research_calculation_draft_quality_receipts enable row level security;
revoke all on public.research_calculation_draft_quality_receipts from public,anon,authenticated;

create or replace function public.research_calculation_quality_receipt_reject_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_RECEIPT_IS_IMMUTABLE';
end;
$function$;
revoke all on function public.research_calculation_quality_receipt_reject_mutation() from public,anon,authenticated;
drop trigger if exists research_calculation_quality_receipts_immutable
 on public.research_calculation_draft_quality_receipts;
create trigger research_calculation_quality_receipts_immutable
 before update or delete on public.research_calculation_draft_quality_receipts
 for each row execute function public.research_calculation_quality_receipt_reject_mutation();

create or replace function public.research_assess_calculation_draft_quality(
 p_vdc_id uuid,p_draft_id uuid,p_question_results jsonb
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_draft public.research_calculation_drafts%rowtype;
 v_version public.research_indicator_versions%rowtype;
 v_policy jsonb;
 v_source_lineage jsonb;
 v_policy_digest text;
 v_expected_questions integer;
 v_result jsonb;
 v_question_id text;
 v_binding_ids jsonb;
 v_expected_bindings integer;
 v_matched_bindings integer;
 v_eligible bigint;
 v_valid bigint;
 v_missing bigint;
 v_invalid bigint;
 v_not_applicable bigint;
 v_missing_rate numeric;
 v_invalid_rate numeric;
 v_flags jsonb;
 v_item_status text;
 v_results jsonb:='[]'::jsonb;
 v_overall_status text:='pass';
 v_receipt jsonb;
 v_canonical text;
 v_hash text;
 v_created_at timestamptz:=clock_timestamp();
begin
 if v_actor is null or not public.has_vdc_permission('review_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_QUALITY_REVIEW_NOT_AUTHORISED';
 end if;

 select * into v_draft from public.research_calculation_drafts
 where id=p_draft_id and vdc_id=p_vdc_id for update;
 if not found then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_DRAFT_NOT_FOUND';
 end if;
 if v_draft.actor_user_id=v_actor then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_QUALITY_REVIEW_MUST_BE_INDEPENDENT';
 end if;

 select * into v_version from public.research_indicator_versions
 where id=v_draft.indicator_version_id and vdc_id=p_vdc_id
  and indicator_id=v_draft.indicator_id;
 if not found or v_version.definition_digest is null then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_INDICATOR_VERSION_INVALID';
 end if;
 if public.research_indicator_definition_digest(v_version.id,p_vdc_id) is distinct from v_version.definition_digest then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_INDICATOR_DIGEST_MISMATCH';
 end if;

 v_policy:=v_version.quality_rules;
 v_policy_digest:=v_version.definition_digest;
 if jsonb_typeof(v_policy) is distinct from 'object'
  or v_policy->>'policy_version' is distinct from 'research-quality-v1'
  or jsonb_typeof(v_policy->'minimum_valid_denominator') is distinct from 'number'
  or jsonb_typeof(v_policy->'minimum_valid_count') is distinct from 'number'
  or jsonb_typeof(v_policy->'maximum_missing_rate') is distinct from 'number'
  or jsonb_typeof(v_policy->'maximum_invalid_rate') is distinct from 'number' then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_POLICY_INVALID';
 end if;
 if (v_policy->>'minimum_valid_denominator') !~ '^[0-9]+$'
  or (v_policy->>'minimum_valid_count') !~ '^[0-9]+$'
  or (v_policy->>'minimum_valid_denominator')::numeric<5
  or (v_policy->>'minimum_valid_count')::numeric<5
  or (v_policy->>'maximum_missing_rate')::numeric<0
  or (v_policy->>'maximum_missing_rate')::numeric>1
  or (v_policy->>'maximum_invalid_rate')::numeric<0
  or (v_policy->>'maximum_invalid_rate')::numeric>1 then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_POLICY_INVALID';
 end if;

 if jsonb_typeof(p_question_results) is distinct from 'array'
  or coalesce(jsonb_array_length(p_question_results),0)=0 then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_RESULTS_REQUIRED';
 end if;

 select count(distinct b.question_id) into v_expected_questions
 from public.research_indicator_source_bindings b
 join public.research_instruments i
  on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
  and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
 where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id and i.status='approved';
 if v_expected_questions=0 or jsonb_array_length(p_question_results)<>v_expected_questions then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_QUESTION_SET_INCOMPLETE';
 end if;

 for v_result in select value from jsonb_array_elements(p_question_results)
 loop
  v_question_id:=v_result->>'questionId';
  v_binding_ids:=v_result->'sourceBindingIds';
  if coalesce(v_question_id,'') !~ '^[a-z][a-z0-9_]{1,39}$'
   or jsonb_typeof(v_binding_ids) is distinct from 'array'
   or coalesce(jsonb_array_length(v_binding_ids),0)=0 then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_LINEAGE_INVALID';
  end if;
  if exists (
   select 1 from jsonb_array_elements_text(v_binding_ids) x(value)
   group by x.value having count(*)>1
  ) then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_BINDING_DUPLICATED';
  end if;

  select count(*),count(*) filter(where b.id::text in (
   select jsonb_array_elements_text(v_binding_ids)
  )),
  coalesce(jsonb_agg(jsonb_build_object(
   'bindingId',b.id,'instrumentId',b.instrument_id,
   'instrumentVersion',b.instrument_version,'instrumentDigest',b.instrument_digest,
   'questionId',b.question_id,'sourceRole',b.source_role
  ) order by b.id),'[]'::jsonb)
  into v_expected_bindings,v_matched_bindings,v_source_lineage
  from public.research_indicator_source_bindings b
  join public.research_instruments i
   on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
   and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
  where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id
   and b.question_id=v_question_id and i.status='approved';
  if v_expected_bindings=0 or v_expected_bindings<>jsonb_array_length(v_binding_ids)
   or v_matched_bindings<>v_expected_bindings then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_BINDING_MISMATCH';
  end if;

  if jsonb_typeof(v_result->'eligibleCount') is distinct from 'number'
   or jsonb_typeof(v_result->'validCount') is distinct from 'number'
   or jsonb_typeof(v_result->'missingCount') is distinct from 'number'
   or jsonb_typeof(v_result->'invalidCount') is distinct from 'number'
   or jsonb_typeof(v_result->'notApplicableCount') is distinct from 'number'
   or coalesce(v_result->>'eligibleCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'validCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'missingCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'invalidCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'notApplicableCount','') !~ '^[0-9]+$' then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_COUNTS_INVALID';
  end if;
  v_eligible:=(v_result->>'eligibleCount')::bigint;
  v_valid:=(v_result->>'validCount')::bigint;
  v_missing:=(v_result->>'missingCount')::bigint;
  v_invalid:=(v_result->>'invalidCount')::bigint;
  v_not_applicable:=(v_result->>'notApplicableCount')::bigint;
  if v_eligible>9007199254740991 or v_valid>9007199254740991
   or v_missing>9007199254740991 or v_invalid>9007199254740991
   or v_not_applicable>9007199254740991
   or v_valid::numeric+v_missing::numeric+v_invalid::numeric+v_not_applicable::numeric<>v_eligible::numeric then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_COUNTS_DO_NOT_RECONCILE';
  end if;

  v_flags:='[]'::jsonb;
  if v_eligible=0 then
   v_flags:=v_flags||jsonb_build_array('no_eligible_cases');
   v_missing_rate:=null; v_invalid_rate:=null;
  else
   v_missing_rate:=round(v_missing::numeric/v_eligible::numeric,4);
   v_invalid_rate:=round(v_invalid::numeric/v_eligible::numeric,4);
   if v_missing_rate>(v_policy->>'maximum_missing_rate')::numeric then
    v_flags:=v_flags||jsonb_build_array('missing_rate_exceeds_policy');
   end if;
   if v_invalid_rate>(v_policy->>'maximum_invalid_rate')::numeric then
    v_flags:=v_flags||jsonb_build_array('invalid_rate_exceeds_policy');
   end if;
  end if;
  if v_eligible<(v_policy->>'minimum_valid_denominator')::bigint then
   v_flags:=v_flags||jsonb_build_array('eligible_count_below_policy');
  end if;
  if v_valid<(v_policy->>'minimum_valid_count')::bigint then
   v_flags:=v_flags||jsonb_build_array('valid_count_below_policy');
  end if;
  v_item_status:=case when jsonb_array_length(v_flags)=0 then 'pass' else 'fail' end;
  if v_item_status='fail' then v_overall_status:='fail'; end if;

  v_results:=v_results||jsonb_build_array(jsonb_build_object(
   'questionId',v_question_id,'sourceBindingIds',v_binding_ids,'sourceLineage',v_source_lineage,
   'eligibleCount',v_eligible,'validCount',v_valid,'missingCount',v_missing,
   'invalidCount',v_invalid,'notApplicableCount',v_not_applicable,
   'missingRate',v_missing_rate,'invalidRate',v_invalid_rate,
   'status',v_item_status,'flags',v_flags
  ));
 end loop;

 if exists (
  select 1 from jsonb_array_elements(v_results) x(value)
  group by x.value->>'questionId' having count(*)>1
 ) then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_QUESTION_DUPLICATED';
 end if;
 if exists(select 1 from public.research_calculation_draft_quality_receipts
  where vdc_id=p_vdc_id and draft_id=p_draft_id) then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_RECEIPT_ALREADY_EXISTS';
 end if;

 v_receipt:=jsonb_build_object(
  'receiptVersion','research-calculation-quality-v1',
  'vdcId',p_vdc_id,'draftId',p_draft_id,
  'indicatorId',v_version.indicator_id,
  'indicatorVersionId',v_version.id,
  'draftEntryHash',v_draft.entry_hash,
  'draftSequence',v_draft.chain_sequence,
  'policyVersion',v_policy->>'policy_version',
  'policyDigest',v_policy_digest,
  'policyRules',v_policy,
  'assessmentStatus',v_overall_status,
  'verificationStatus','not_verified',
  'publicationEligible',false,
  'sourceOrigin','manual_aggregate_entry',
  'reviewerId',v_actor,
  'reviewedAt',to_char(v_created_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'questionCount',jsonb_array_length(v_results),
  'results',v_results
 );
 v_canonical:=v_receipt::text;
 v_hash:=encode(extensions.digest(convert_to(v_canonical,'UTF8'),'sha256'),'hex');
 insert into public.research_calculation_draft_quality_receipts(
  vdc_id,draft_id,indicator_id,indicator_version_id,reviewer_user_id,policy_digest,
  receipt,receipt_canonical,receipt_hash,created_at
 ) values(
  p_vdc_id,p_draft_id,v_version.indicator_id,v_version.id,v_actor,v_policy_digest,
  v_receipt,v_canonical,v_hash,v_created_at
 );
 return jsonb_build_object('receipt',v_receipt,'receiptHash',v_hash,'createdAt',v_created_at);
end;
$function$;
revoke all on function public.research_assess_calculation_draft_quality(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.research_assess_calculation_draft_quality(uuid,uuid,jsonb) to authenticated;

create or replace function public.research_get_calculation_draft_quality(
 p_vdc_id uuid,p_draft_id uuid
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare v_receipt public.research_calculation_draft_quality_receipts%rowtype;
begin
 if auth.uid() is null or (
  not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_QUALITY_READ_NOT_AUTHORISED';
 end if;
 select * into v_receipt from public.research_calculation_draft_quality_receipts
 where vdc_id=p_vdc_id and draft_id=p_draft_id;
 if not found then return null; end if;
 return jsonb_build_object('receipt',v_receipt.receipt,
  'receiptHash',v_receipt.receipt_hash,'createdAt',v_receipt.created_at);
end;
$function$;
revoke all on function public.research_get_calculation_draft_quality(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_get_calculation_draft_quality(uuid,uuid) to authenticated;

commit;

````

## 20261214035711 — research_calculation_source_evidence_review

Source: hosted preview project migration ledger. Stored statement payload; character count: 12699.

````sql
-- Record independent review of evidence references supporting manual aggregate calculation inputs.
-- Evidence metadata is reviewed, not authenticated; respondent provenance and publication remain disabled.
begin;

create table if not exists public.research_calculation_source_evidence_reviews (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 draft_id uuid not null references public.research_calculation_drafts(id) on delete restrict,
 indicator_id uuid not null,
 indicator_version_id uuid not null,
 reviewer_user_id uuid not null references auth.users(id) on delete restrict,
 quality_receipt_hash text not null check (quality_receipt_hash ~ '^[0-9a-f]{64}$'),
 evidence_digest text not null check (evidence_digest ~ '^[0-9a-f]{64}$'),
 review jsonb not null check (jsonb_typeof(review)='object'),
 review_canonical text not null,
 review_hash text not null check (review_hash ~ '^[0-9a-f]{64}$'),
 created_at timestamptz not null default clock_timestamp(),
 unique(vdc_id,draft_id),
 foreign key(indicator_version_id,vdc_id,indicator_id)
  references public.research_indicator_versions(id,vdc_id,indicator_id) on delete restrict,
 check (review_canonical=review::text),
 check (review_hash=encode(extensions.digest(convert_to(review_canonical,'UTF8'),'sha256'),'hex')),
 check (review->>'vdcId'=vdc_id::text),
 check (review->>'draftId'=draft_id::text),
 check (review->>'indicatorId'=indicator_id::text),
 check (review->>'indicatorVersionId'=indicator_version_id::text),
 check (review->>'reviewerId'=reviewer_user_id::text),
 check (review->>'qualityReceiptHash'=quality_receipt_hash),
 check (review->>'evidenceDigest'=evidence_digest),
 check (review->>'evidenceReviewStatus'='reviewed_not_authenticated'
  and review->>'respondentProvenanceStatus'='not_verified'
  and review->>'publicationEligible'='false'
  and review->>'sourceOrigin'='manual_aggregate_entry')
);

create index if not exists research_calculation_source_evidence_reviews_vdc_time_idx
 on public.research_calculation_source_evidence_reviews(vdc_id,created_at desc);
alter table public.research_calculation_source_evidence_reviews enable row level security;
revoke all on public.research_calculation_source_evidence_reviews from public,anon,authenticated;

create or replace function public.research_calculation_source_evidence_review_reject_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_SOURCE_EVIDENCE_REVIEW_IS_IMMUTABLE';
end;
$function$;
revoke all on function public.research_calculation_source_evidence_review_reject_mutation() from public,anon,authenticated;
drop trigger if exists research_calculation_source_evidence_reviews_immutable
 on public.research_calculation_source_evidence_reviews;
create trigger research_calculation_source_evidence_reviews_immutable
 before update or delete on public.research_calculation_source_evidence_reviews
 for each row execute function public.research_calculation_source_evidence_review_reject_mutation();

create or replace function public.research_review_calculation_draft_source_evidence(
 p_vdc_id uuid,p_draft_id uuid,p_evidence_items jsonb
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_draft public.research_calculation_drafts%rowtype;
 v_version public.research_indicator_versions%rowtype;
 v_quality jsonb;
 v_quality_hash text;
 v_expected_count integer;
 v_supplied_count integer;
 v_matched_count integer;
 v_item jsonb;
 v_binding_id uuid;
 v_reference text;
 v_sha text;
 v_locator text;
 v_method text;
 v_custodian text;
 v_period text;
 v_evidence jsonb:='[]'::jsonb;
 v_evidence_digest text;
 v_review jsonb;
 v_canonical text;
 v_hash text;
 v_created_at timestamptz:=clock_timestamp();
begin
 if v_actor is null or not public.has_vdc_permission('review_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_SOURCE_EVIDENCE_REVIEW_NOT_AUTHORISED';
 end if;
 select * into v_draft from public.research_calculation_drafts
 where id=p_draft_id and vdc_id=p_vdc_id for update;
 if not found then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_DRAFT_NOT_FOUND';
 end if;
 if v_draft.actor_user_id=v_actor then
  raise exception using errcode='42501',message='RESEARCH_SOURCE_EVIDENCE_REVIEW_MUST_BE_INDEPENDENT';
 end if;
 select * into v_version from public.research_indicator_versions
 where id=v_draft.indicator_version_id and vdc_id=p_vdc_id
  and indicator_id=v_draft.indicator_id and status='approved';
 if not found or public.research_indicator_definition_digest(v_version.id,p_vdc_id)
  is distinct from v_version.definition_digest then
  raise exception using errcode='55000',message='RESEARCH_SOURCE_EVIDENCE_INDICATOR_LINEAGE_INVALID';
 end if;
 v_quality:=public.research_get_calculation_draft_quality(p_vdc_id,p_draft_id);
 if v_quality is null or v_quality->'receipt' is null then
  raise exception using errcode='55000',message='RESEARCH_SOURCE_EVIDENCE_QUALITY_RECEIPT_MISSING';
 end if;
 if v_quality#>>'{receipt,draftEntryHash}' is distinct from v_draft.entry_hash::text then
  raise exception using errcode='55000',message='RESEARCH_SOURCE_EVIDENCE_QUALITY_DRAFT_HASH_MISMATCH';
 end if;
 v_quality_hash:=v_quality->>'receiptHash';
 if jsonb_typeof(p_evidence_items) is distinct from 'array'
  or coalesce(jsonb_array_length(p_evidence_items),0)=0 then
  raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_ITEMS_REQUIRED';
 end if;
 select count(*) into v_expected_count
 from public.research_indicator_source_bindings b
 join public.research_instruments i
  on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
  and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
 where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id
  and i.status='approved'
  and (select count(*) from jsonb_array_elements(i.question_schema) q(value)
       where q.value->>'id'=b.question_id)=1;
 v_supplied_count:=jsonb_array_length(p_evidence_items);
 if v_expected_count=0 or v_supplied_count<>v_expected_count then
  raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_BINDING_SET_INCOMPLETE';
 end if;
 if exists(select 1 from jsonb_array_elements(p_evidence_items) x(value)
  group by x.value->>'sourceBindingId' having count(*)>1) then
  raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_BINDING_DUPLICATED';
 end if;

 for v_item in select value from jsonb_array_elements(p_evidence_items)
 loop
  if coalesce(v_item->>'sourceBindingId','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
   raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_BINDING_ID_INVALID';
  end if;
  v_binding_id:=(v_item->>'sourceBindingId')::uuid;
  v_reference:=nullif(btrim(v_item->>'evidenceReference'),'');
  v_sha:=v_item->>'evidenceSha256';
  v_locator:=nullif(btrim(v_item->>'evidenceLocator'),'');
  v_method:=v_item->>'extractionMethod';
  v_custodian:=nullif(btrim(v_item->>'sourceCustodian'),'');
  v_period:=nullif(btrim(v_item->>'sourcePeriod'),'');
  if v_reference is null or length(v_reference)>500
   or v_sha is null or v_sha !~ '^[0-9a-f]{64}$'
   or v_locator is null or length(v_locator)>500
   or v_method is null or v_method not in ('manual_transcription','tabulation','administrative_register','published_dataset','other_documented')
   or v_custodian is null or length(v_custodian)>180
   or v_period is null or length(v_period)>120 then
   raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_METADATA_INVALID';
  end if;
  if not exists(
   select 1 from public.research_indicator_source_bindings b
   join public.research_instruments i
    on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
    and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
   where b.id=v_binding_id and b.vdc_id=p_vdc_id
    and b.indicator_version_id=v_version.id and i.status='approved'
    and (select count(*) from jsonb_array_elements(i.question_schema) q(value)
         where q.value->>'id'=b.question_id)=1
  ) then
   raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_BINDING_NOT_APPROVED';
  end if;
  select jsonb_build_object(
   'sourceBindingId',b.id,'instrumentId',b.instrument_id,'studyId',b.study_id,
   'instrumentVersion',b.instrument_version,'instrumentDigest',b.instrument_digest,
   'questionId',b.question_id,'sourceRole',b.source_role,
   'evidenceReference',v_reference,'evidenceSha256',v_sha,
   'evidenceLocator',v_locator,'extractionMethod',v_method,
   'sourceCustodian',v_custodian,'sourcePeriod',v_period
  ) into v_item
  from public.research_indicator_source_bindings b
  where b.id=v_binding_id and b.vdc_id=p_vdc_id;
  v_evidence:=v_evidence||jsonb_build_array(v_item);
 end loop;
 select count(*) into v_matched_count
 from jsonb_array_elements(v_evidence) x(value)
 join public.research_indicator_source_bindings b
  on b.id=(x.value->>'sourceBindingId')::uuid
 where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id;
 if v_matched_count<>v_expected_count then
  raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_BINDING_SET_MISMATCH';
 end if;
 if exists(select 1 from public.research_calculation_source_evidence_reviews
  where vdc_id=p_vdc_id and draft_id=p_draft_id) then
  raise exception using errcode='55000',message='RESEARCH_SOURCE_EVIDENCE_REVIEW_ALREADY_EXISTS';
 end if;
 v_evidence_digest:=encode(extensions.digest(convert_to(v_evidence::text,'UTF8'),'sha256'),'hex');
 v_review:=jsonb_build_object(
  'reviewVersion','research-calculation-source-evidence-v1',
  'vdcId',p_vdc_id,'draftId',p_draft_id,'indicatorId',v_version.indicator_id,
  'indicatorVersionId',v_version.id,'draftEntryHash',v_draft.entry_hash,
  'qualityReceiptHash',v_quality_hash,
  'reviewerId',v_actor,
  'reviewedAt',to_char(v_created_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'evidenceReviewStatus','reviewed_not_authenticated',
  'respondentProvenanceStatus','not_verified',
  'publicationEligible',false,
  'sourceOrigin','manual_aggregate_entry',
  'evidenceCount',jsonb_array_length(v_evidence),
  'evidenceDigest',v_evidence_digest,
  'evidence',v_evidence,
  'reviewScope','Reviewer records evidence references and metadata; this does not authenticate source files, establish respondent-level provenance, or validate the truth of manually supplied aggregate counts.'
 );
 v_canonical:=v_review::text;
 v_hash:=encode(extensions.digest(convert_to(v_canonical,'UTF8'),'sha256'),'hex');
 insert into public.research_calculation_source_evidence_reviews(
  vdc_id,draft_id,indicator_id,indicator_version_id,reviewer_user_id,
  quality_receipt_hash,evidence_digest,review,review_canonical,review_hash,created_at
 ) values(
  p_vdc_id,p_draft_id,v_version.indicator_id,v_version.id,v_actor,
  v_quality_hash,v_evidence_digest,v_review,v_canonical,v_hash,v_created_at
 );
 return jsonb_build_object('review',v_review,'reviewHash',v_hash,'createdAt',v_created_at);
end;
$function$;
revoke all on function public.research_review_calculation_draft_source_evidence(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.research_review_calculation_draft_source_evidence(uuid,uuid,jsonb) to authenticated;

create or replace function public.research_get_calculation_draft_source_evidence_review(
 p_vdc_id uuid,p_draft_id uuid
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare v_review public.research_calculation_source_evidence_reviews%rowtype;
begin
 if auth.uid() is null or (
  not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='RESEARCH_SOURCE_EVIDENCE_READ_NOT_AUTHORISED';
 end if;
 select * into v_review from public.research_calculation_source_evidence_reviews
 where vdc_id=p_vdc_id and draft_id=p_draft_id;
 if not found then return null; end if;
 return jsonb_build_object('review',v_review.review,
  'reviewHash',v_review.review_hash,'createdAt',v_review.created_at);
end;
$function$;
revoke all on function public.research_get_calculation_draft_source_evidence_review(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_get_calculation_draft_source_evidence_review(uuid,uuid) to authenticated;

commit;

````

