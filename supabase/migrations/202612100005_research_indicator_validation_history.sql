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
