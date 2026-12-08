-- DESIGN DRAFT ONLY — DO NOT EXECUTE ON MAIN OR PREVIEW.
-- Permission-controlled External Statistics Register lifecycle RPCs.
-- Requires research-external-statistics-register-draft.sql and the existing
-- public.research_has_vdc_permission(text,uuid) VDC permission engine.
-- All actor identities come from auth.uid(); writes and audit events are atomic.
-- No direct client table writes are granted by this draft.

begin;

-- Add an explicit hand-off state so review and approval remain separate actions.
alter table public.research_external_observations
 drop constraint if exists research_external_observations_workflow_status_check;
alter table public.research_external_observations
 add constraint research_external_observations_workflow_status_check
 check(workflow_status in
  ('draft','submitted','under_review','returned','pending_approval','approved','rejected','archived'));

alter table public.research_external_statistics_events
 alter column observation_id drop not null;
alter table public.research_external_statistics_events
 add column if not exists source_id uuid;
alter table public.research_external_statistics_events
 add constraint research_external_events_source_fk
 foreign key(source_id,vdc_id) references public.research_external_sources(id,vdc_id) on delete restrict;
alter table public.research_external_statistics_events
 add constraint research_external_events_target_check
 check ((observation_id is not null and source_id is null)
     or (observation_id is null and source_id is not null));

alter table public.research_external_statistics_events
 drop constraint if exists research_external_statistics_events_event_type_check;
alter table public.research_external_statistics_events
 add constraint research_external_statistics_events_event_type_check
 check(event_type in
  ('created','submitted','review_started','returned','reviewed','approved','rejected',
   'revision_created','archived','source_linked','source_registered','source_activated','source_archived'));

-- Register a source as draft. A stable code makes retries safe within one VDC.
create or replace function public.research_external_register_source(
 p_vdc_id uuid,p_source_code text,p_publisher text,p_title text,p_source_type text,
 p_access_classification text,p_source_url text,p_metadata_url text default null,
 p_terms_summary text default null,p_terms_url text default null,
 p_update_frequency text default null,p_coverage_notes text default null,
 p_limitations text default null
)
returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_id uuid;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.research_has_vdc_permission('manage_external_statistics',p_vdc_id) then
  raise exception using errcode='42501',message='EXTERNAL_STATISTICS_MANAGE_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_source_code,'')),'') is null
  or length(btrim(p_source_code))>80
  or nullif(btrim(coalesce(p_publisher,'')),'') is null
  or nullif(btrim(coalesce(p_title,'')),'') is null
  or p_source_type not in ('official_statistical_agency','government_department',
    'international_organisation','academic_research','humanitarian_development','other')
  or p_access_classification not in ('public_report_table','public_dashboard_api',
    'registration_required','request_or_licence_required','restricted_non_public','unknown')
  or p_source_url !~ '^https?://'
  or (p_metadata_url is not null and p_metadata_url !~ '^https?://')
  or (p_terms_url is not null and p_terms_url !~ '^https?://') then
  raise exception using errcode='22023',message='EXTERNAL_SOURCE_INPUT_INVALID';
 end if;
 insert into public.research_external_sources(
  vdc_id,source_code,publisher,title,source_type,access_classification,source_url,
  metadata_url,terms_summary,terms_url,update_frequency,coverage_notes,limitations,
  created_by,status
 ) values (
  p_vdc_id,btrim(p_source_code),btrim(p_publisher),btrim(p_title),p_source_type,
  p_access_classification,btrim(p_source_url),nullif(btrim(p_metadata_url),''),
  nullif(btrim(p_terms_summary),''),nullif(btrim(p_terms_url),''),
  nullif(btrim(p_update_frequency),''),nullif(btrim(p_coverage_notes),''),
  nullif(btrim(p_limitations),''),v_actor,'draft'
 ) on conflict(vdc_id,source_code) do nothing
 returning id into v_id;
 if v_id is null then
  select s.id into v_id from public.research_external_sources s
   where s.vdc_id=p_vdc_id and s.source_code=btrim(p_source_code)
    and s.created_by=v_actor and s.publisher=btrim(p_publisher)
    and s.title=btrim(p_title) and s.source_url=btrim(p_source_url)
    and s.status='draft';
  if v_id is null then
   raise exception using errcode='23505',message='EXTERNAL_SOURCE_CODE_ALREADY_REGISTERED';
  end if;
  return v_id;
 end if;
 insert into public.research_external_statistics_events(
  vdc_id,source_id,event_type,to_status,actor_user_id,event_data
 ) values(p_vdc_id,v_id,'source_registered','draft',v_actor,
  jsonb_build_object('source_code',btrim(p_source_code),'publisher',btrim(p_publisher)));
 return v_id;
end;
$function$;

-- Activate or archive a source; source metadata is not silently overwritten.
create or replace function public.research_external_transition_source(
 p_vdc_id uuid,p_source_id uuid,p_new_status text,p_reason text default null
)
returns void language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_old text;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.research_has_vdc_permission('manage_external_statistics',p_vdc_id) then
  raise exception using errcode='42501',message='EXTERNAL_STATISTICS_MANAGE_NOT_AUTHORISED';
 end if;
 if p_new_status not in ('active','archived') or nullif(btrim(coalesce(p_reason,'')),'') is null then
  raise exception using errcode='22023',message='SOURCE_TRANSITION_AND_REASON_REQUIRED';
 end if;
 select s.status into v_old from public.research_external_sources s
  where s.id=p_source_id and s.vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='P0002',message='EXTERNAL_SOURCE_NOT_FOUND'; end if;
 if not ((v_old='draft' and p_new_status='active') or (v_old='active' and p_new_status='archived')) then
  raise exception using errcode='55000',message='EXTERNAL_SOURCE_TRANSITION_NOT_ALLOWED';
 end if;
 update public.research_external_sources set status=p_new_status,updated_at=now()
  where id=p_source_id and vdc_id=p_vdc_id;
 insert into public.research_external_statistics_events(
  vdc_id,source_id,event_type,from_status,to_status,reason,actor_user_id
 ) values(p_vdc_id,p_source_id,
  case p_new_status when 'active' then 'source_activated' else 'source_archived' end,
  v_old,p_new_status,btrim(p_reason),v_actor);
end;
$function$;

-- Submit a complete, sourced observation. Corrections are new linked revisions.
create or replace function public.research_external_submit_observation(
 p_vdc_id uuid,p_source_id uuid,p_indicator_code text,p_indicator_name text,
 p_indicator_definition text,p_original_value text,p_numeric_value numeric,p_unit text,
 p_numerator numeric,p_denominator numeric,p_geography_level text,
 p_source_geography_label text,p_normalized_geography_name text,p_geography_code text,
 p_reference_period_start date,p_reference_period_end date,p_reference_period_label text,
 p_release_date date,p_evidence_type text,p_methodology_notes text,
 p_sample_design_notes text,p_weighting_notes text,p_source_locator text,
 p_caveats text,p_quality_notes text,p_local_relevance text default 'context_only',
 p_supersedes_observation_id uuid default null
)
returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_id uuid; v_revision integer:=1;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.research_has_vdc_permission('manage_external_statistics',p_vdc_id) then
  raise exception using errcode='42501',message='EXTERNAL_STATISTICS_MANAGE_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_indicator_code,'')),'') is null
  or nullif(btrim(coalesce(p_indicator_name,'')),'') is null
  or nullif(btrim(coalesce(p_unit,'')),'') is null
  or (p_original_value is null and p_numeric_value is null)
  or p_geography_level not in ('country','region','district','local_government_area',
    'ward','settlement_village','rural_urban_domain','other')
  or nullif(btrim(coalesce(p_source_geography_label,'')),'') is null
  or nullif(btrim(coalesce(p_reference_period_label,'')),'') is null
  or p_evidence_type not in ('official_census','probability_sample_survey',
    'administrative_statistic','modelled_harmonised_estimate','research_publication',
    'other_documented_evidence')
  or p_local_relevance not in ('context_only','village_geography_verified','not_applicable')
  or (p_reference_period_start is not null and p_reference_period_end is not null
      and p_reference_period_end<p_reference_period_start)
  or (p_denominator is not null and p_denominator<=0)
  or (p_numerator is not null and (p_numerator<0 or p_denominator is null or p_numerator>p_denominator))
  or (p_local_relevance='village_geography_verified' and
      (p_geography_level<>'settlement_village' or
       nullif(btrim(coalesce(p_normalized_geography_name,'')),'') is null)) then
  raise exception using errcode='22023',message='EXTERNAL_OBSERVATION_INPUT_INVALID';
 end if;
 if not exists(select 1 from public.research_external_sources s
  where s.id=p_source_id and s.vdc_id=p_vdc_id and s.status='active') then
  raise exception using errcode='22023',message='ACTIVE_EXTERNAL_SOURCE_REQUIRED';
 end if;
 if p_supersedes_observation_id is not null then
  select o.revision_number+1 into v_revision
   from public.research_external_observations o
   where o.id=p_supersedes_observation_id and o.vdc_id=p_vdc_id
    and o.indicator_code=btrim(p_indicator_code) and o.workflow_status in ('approved','archived','returned') for update;
  if v_revision is null then
   raise exception using errcode='22023',message='VALID_PRIOR_APPROVED_REVISION_REQUIRED';
  end if;
 end if;
 insert into public.research_external_observations(
  vdc_id,source_id,indicator_code,indicator_name,indicator_definition,
  original_value,numeric_value,unit,numerator,denominator,geography_level,
  source_geography_label,normalized_geography_name,geography_code,
  reference_period_start,reference_period_end,reference_period_label,release_date,
  evidence_type,methodology_notes,sample_design_notes,weighting_notes,source_locator,
  caveats,quality_notes,local_relevance,workflow_status,revision_number,
  supersedes_observation_id,submitted_by,submitted_at,created_by
 ) values (
  p_vdc_id,p_source_id,btrim(p_indicator_code),btrim(p_indicator_name),
  nullif(btrim(p_indicator_definition),''),p_original_value,p_numeric_value,btrim(p_unit),
  p_numerator,p_denominator,p_geography_level,btrim(p_source_geography_label),
  nullif(btrim(p_normalized_geography_name),''),nullif(btrim(p_geography_code),''),
  p_reference_period_start,p_reference_period_end,btrim(p_reference_period_label),
  p_release_date,p_evidence_type,nullif(btrim(p_methodology_notes),''),
  nullif(btrim(p_sample_design_notes),''),nullif(btrim(p_weighting_notes),''),
  nullif(btrim(p_source_locator),''),nullif(btrim(p_caveats),''),
  nullif(btrim(p_quality_notes),''),p_local_relevance,'submitted',v_revision,
  p_supersedes_observation_id,v_actor,now(),v_actor
 ) returning id into v_id;
 insert into public.research_external_statistics_events(
  vdc_id,observation_id,event_type,from_status,to_status,actor_user_id,event_data
 ) values(p_vdc_id,v_id,case when v_revision=1 then 'submitted' else 'revision_created' end,
  null,'submitted',v_actor,jsonb_build_object('revision_number',v_revision,'source_id',p_source_id));
 return v_id;
end;
$function$;

-- Reviewer claims a submitted record. Creator/submitting actor cannot review.
create or replace function public.research_external_begin_review(
 p_vdc_id uuid,p_observation_id uuid
)
returns void language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_row public.research_external_observations%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.research_has_vdc_permission('review_external_statistics',p_vdc_id) then
  raise exception using errcode='42501',message='EXTERNAL_STATISTICS_REVIEW_NOT_AUTHORISED';
 end if;
 select o.* into v_row from public.research_external_observations o
  where o.id=p_observation_id and o.vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='P0002',message='EXTERNAL_OBSERVATION_NOT_FOUND'; end if;
 if v_row.created_by=v_actor or v_row.submitted_by=v_actor then
  raise exception using errcode='42501',message='CREATOR_CANNOT_REVIEW_OWN_OBSERVATION';
 end if;
 if v_row.workflow_status<>'submitted' then
  raise exception using errcode='55000',message='EXTERNAL_OBSERVATION_NOT_READY_FOR_REVIEW';
 end if;
 update public.research_external_observations set workflow_status='under_review',
  reviewed_by=v_actor,reviewed_at=null,approved_by=null,approved_at=null
  where id=p_observation_id and vdc_id=p_vdc_id;
 insert into public.research_external_statistics_events(
  vdc_id,observation_id,event_type,from_status,to_status,actor_user_id
 ) values(p_vdc_id,p_observation_id,'review_started',v_row.workflow_status,'under_review',v_actor);
end;
$function$;

create or replace function public.research_external_return_observation(
 p_vdc_id uuid,p_observation_id uuid,p_reason text
)
returns void language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_row public.research_external_observations%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.research_has_vdc_permission('review_external_statistics',p_vdc_id) then
  raise exception using errcode='42501',message='EXTERNAL_STATISTICS_REVIEW_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>2000 then
  raise exception using errcode='22023',message='RETURN_REASON_REQUIRED';
 end if;
 select o.* into v_row from public.research_external_observations o
  where o.id=p_observation_id and o.vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='P0002',message='EXTERNAL_OBSERVATION_NOT_FOUND'; end if;
 if v_row.workflow_status<>'under_review' or v_row.reviewed_by is distinct from v_actor then
  raise exception using errcode='55000',message='ONLY_ASSIGNED_REVIEWER_CAN_RETURN_OBSERVATION';
 end if;
 update public.research_external_observations set workflow_status='returned'
  where id=p_observation_id and vdc_id=p_vdc_id;
 insert into public.research_external_statistics_events(
  vdc_id,observation_id,event_type,from_status,to_status,reason,actor_user_id
 ) values(p_vdc_id,p_observation_id,'returned','under_review','returned',btrim(p_reason),v_actor);
end;
$function$;

create or replace function public.research_external_complete_review(
 p_vdc_id uuid,p_observation_id uuid,p_review_notes text
)
returns void language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_row public.research_external_observations%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.research_has_vdc_permission('review_external_statistics',p_vdc_id) then
  raise exception using errcode='42501',message='EXTERNAL_STATISTICS_REVIEW_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_review_notes,'')),'') is null or length(p_review_notes)>4000 then
  raise exception using errcode='22023',message='REVIEW_NOTES_REQUIRED';
 end if;
 select o.* into v_row from public.research_external_observations o
  where o.id=p_observation_id and o.vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='P0002',message='EXTERNAL_OBSERVATION_NOT_FOUND'; end if;
 if v_row.workflow_status<>'under_review' or v_row.reviewed_by is distinct from v_actor then
  raise exception using errcode='55000',message='ONLY_ASSIGNED_REVIEWER_CAN_COMPLETE_REVIEW';
 end if;
 if v_row.created_by=v_actor or v_row.submitted_by=v_actor then
  raise exception using errcode='42501',message='CREATOR_CANNOT_REVIEW_OWN_OBSERVATION';
 end if;
 update public.research_external_observations set workflow_status='pending_approval',
  reviewed_at=now()
  where id=p_observation_id and vdc_id=p_vdc_id;
 insert into public.research_external_statistics_events(
  vdc_id,observation_id,event_type,from_status,to_status,reason,actor_user_id
 ) values(p_vdc_id,p_observation_id,'reviewed','under_review','pending_approval',btrim(p_review_notes),v_actor);
end;
$function$;

create or replace function public.research_external_approve_observation(
 p_vdc_id uuid,p_observation_id uuid
)
returns void language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_row public.research_external_observations%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.research_has_vdc_permission('approve_external_statistics',p_vdc_id) then
  raise exception using errcode='42501',message='EXTERNAL_STATISTICS_APPROVAL_NOT_AUTHORISED';
 end if;
 select o.* into v_row from public.research_external_observations o
  where o.id=p_observation_id and o.vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='P0002',message='EXTERNAL_OBSERVATION_NOT_FOUND'; end if;
 if v_row.workflow_status<>'pending_approval' or v_row.reviewed_at is null
  or v_row.reviewed_by is null then
  raise exception using errcode='55000',message='REVIEWED_OBSERVATION_REQUIRED_FOR_APPROVAL';
 end if;
 if v_row.created_by=v_actor or v_row.submitted_by=v_actor or v_row.reviewed_by=v_actor then
  raise exception using errcode='42501',message='CREATOR_AND_REVIEWER_CANNOT_APPROVE_OBSERVATION';
 end if;
 update public.research_external_observations set workflow_status='approved',
  approved_by=v_actor,approved_at=now()
  where id=p_observation_id and vdc_id=p_vdc_id;
 insert into public.research_external_statistics_events(
  vdc_id,observation_id,event_type,from_status,to_status,actor_user_id
 ) values(p_vdc_id,p_observation_id,'approved','pending_approval','approved',v_actor);
end;
$function$;

create or replace function public.research_external_reject_observation(
 p_vdc_id uuid,p_observation_id uuid,p_reason text
)
returns void language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_row public.research_external_observations%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.research_has_vdc_permission('approve_external_statistics',p_vdc_id) then
  raise exception using errcode='42501',message='EXTERNAL_STATISTICS_APPROVAL_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>2000 then
  raise exception using errcode='22023',message='REJECTION_REASON_REQUIRED';
 end if;
 select o.* into v_row from public.research_external_observations o
  where o.id=p_observation_id and o.vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='P0002',message='EXTERNAL_OBSERVATION_NOT_FOUND'; end if;
 if v_row.workflow_status<>'pending_approval' or v_row.reviewed_by is null
  or v_row.reviewed_at is null then
  raise exception using errcode='55000',message='REVIEWED_OBSERVATION_REQUIRED_FOR_REJECTION';
 end if;
 if v_row.created_by=v_actor or v_row.submitted_by=v_actor or v_row.reviewed_by=v_actor then
  raise exception using errcode='42501',message='CREATOR_AND_REVIEWER_CANNOT_REJECT_OBSERVATION';
 end if;
 update public.research_external_observations set workflow_status='rejected'
  where id=p_observation_id and vdc_id=p_vdc_id;
 insert into public.research_external_statistics_events(
  vdc_id,observation_id,event_type,from_status,to_status,reason,actor_user_id
 ) values(p_vdc_id,p_observation_id,'rejected','pending_approval','rejected',btrim(p_reason),v_actor);
end;
$function$;

create or replace function public.research_external_archive_observation(
 p_vdc_id uuid,p_observation_id uuid,p_reason text
)
returns void language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_old text;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.research_has_vdc_permission('manage_external_statistics',p_vdc_id) then
  raise exception using errcode='42501',message='EXTERNAL_STATISTICS_ARCHIVE_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null then
  raise exception using errcode='22023',message='ARCHIVE_REASON_REQUIRED';
 end if;
 select o.workflow_status into v_old from public.research_external_observations o
  where o.id=p_observation_id and o.vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='P0002',message='EXTERNAL_OBSERVATION_NOT_FOUND'; end if;
 if v_old not in ('approved','rejected') then
  raise exception using errcode='55000',message='ONLY_FINAL_OBSERVATIONS_CAN_BE_ARCHIVED';
 end if;
 update public.research_external_observations set workflow_status='archived'
  where id=p_observation_id and vdc_id=p_vdc_id;
 insert into public.research_external_statistics_events(
  vdc_id,observation_id,event_type,from_status,to_status,reason,actor_user_id
 ) values(p_vdc_id,p_observation_id,'archived',v_old,'archived',btrim(p_reason),v_actor);
end;
$function$;

-- Update source metadata through a permission-checked, auditable RPC.
-- Archived sources remain immutable; optional verification stamps the checker.
alter table public.research_external_statistics_events
 drop constraint if exists research_external_statistics_events_event_type_check;
alter table public.research_external_statistics_events
 add constraint research_external_statistics_events_event_type_check
 check(event_type in
  ('created','submitted','review_started','returned','reviewed','approved','rejected',
   'revision_created','archived','source_linked','source_registered','source_activated',
   'source_archived','source_metadata_updated'));

create or replace function public.research_external_update_source_metadata(
 p_vdc_id uuid,p_source_id uuid,p_publisher text,p_title text,p_source_type text,
 p_access_classification text,p_source_url text,p_metadata_url text,
 p_terms_summary text,p_terms_url text,p_update_frequency text,
 p_coverage_notes text,p_limitations text,p_mark_checked boolean default false
)
returns void language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_old public.research_external_sources%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.research_has_vdc_permission('manage_external_statistics',p_vdc_id) then
  raise exception using errcode='42501',message='EXTERNAL_STATISTICS_MANAGE_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_publisher,'')),'') is null
  or nullif(btrim(coalesce(p_title,'')),'') is null
  or p_source_type not in ('official_statistical_agency','government_department',
    'international_organisation','academic_research','humanitarian_development','other')
  or p_access_classification not in ('public_report_table','public_dashboard_api',
    'registration_required','request_or_licence_required','restricted_non_public','unknown')
  or p_source_url !~ '^https?://'
  or (p_metadata_url is not null and p_metadata_url !~ '^https?://')
  or (p_terms_url is not null and p_terms_url !~ '^https?://') then
  raise exception using errcode='22023',message='EXTERNAL_SOURCE_METADATA_INVALID';
 end if;
 select s.* into v_old from public.research_external_sources s
  where s.id=p_source_id and s.vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='P0002',message='EXTERNAL_SOURCE_NOT_FOUND'; end if;
 if v_old.status='archived' then
  raise exception using errcode='55000',message='ARCHIVED_EXTERNAL_SOURCE_IMMUTABLE';
 end if;
 update public.research_external_sources set
  publisher=btrim(p_publisher),title=btrim(p_title),source_type=p_source_type,
  access_classification=p_access_classification,source_url=btrim(p_source_url),
  metadata_url=nullif(btrim(p_metadata_url),''),terms_summary=nullif(btrim(p_terms_summary),''),
  terms_url=nullif(btrim(p_terms_url),''),update_frequency=nullif(btrim(p_update_frequency),''),
  coverage_notes=nullif(btrim(p_coverage_notes),''),limitations=nullif(btrim(p_limitations),''),
  last_checked_at=case when p_mark_checked then now() else last_checked_at end,
  last_checked_by=case when p_mark_checked then v_actor else last_checked_by end,
  updated_at=now()
 where id=p_source_id and vdc_id=p_vdc_id;
 insert into public.research_external_statistics_events(
  vdc_id,source_id,event_type,reason,actor_user_id,event_data
 ) values(p_vdc_id,p_source_id,'source_metadata_updated',
  case when p_mark_checked then 'Source metadata updated and source checked'
       else 'Source metadata updated' end,v_actor,
  jsonb_build_object(
   'before',jsonb_build_object('publisher',v_old.publisher,'title',v_old.title,
    'source_type',v_old.source_type,'access_classification',v_old.access_classification,
    'source_url',v_old.source_url,'metadata_url',v_old.metadata_url,
    'terms_summary',v_old.terms_summary,'terms_url',v_old.terms_url,
    'update_frequency',v_old.update_frequency,'coverage_notes',v_old.coverage_notes,
    'limitations',v_old.limitations),
   'after',jsonb_build_object('publisher',btrim(p_publisher),'title',btrim(p_title),
    'source_type',p_source_type,'access_classification',p_access_classification,
    'source_url',btrim(p_source_url),'metadata_url',nullif(btrim(p_metadata_url),''),
    'terms_summary',nullif(btrim(p_terms_summary),''),'terms_url',nullif(btrim(p_terms_url),''),
    'update_frequency',nullif(btrim(p_update_frequency),''),
    'coverage_notes',nullif(btrim(p_coverage_notes),''),'limitations',nullif(btrim(p_limitations),'')),
   'marked_checked',p_mark_checked));
end;
$function$;

-- Every lifecycle entry point is executable only by authenticated callers;
-- permissions are checked inside each SECURITY DEFINER function.
revoke all on function public.research_external_register_source(uuid,text,text,text,text,text,text,text,text,text,text,text,text) from public,anon,authenticated;
revoke all on function public.research_external_transition_source(uuid,uuid,text,text) from public,anon,authenticated;
revoke all on function public.research_external_update_source_metadata(uuid,uuid,text,text,text,text,text,text,text,text,text,text,text,boolean) from public,anon,authenticated;
revoke all on function public.research_external_submit_observation(uuid,uuid,text,text,text,text,numeric,text,numeric,numeric,text,text,text,text,date,date,text,date,text,text,text,text,text,text,text,text,uuid) from public,anon,authenticated;
revoke all on function public.research_external_begin_review(uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_external_return_observation(uuid,uuid,text) from public,anon,authenticated;
revoke all on function public.research_external_complete_review(uuid,uuid,text) from public,anon,authenticated;
revoke all on function public.research_external_approve_observation(uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_external_reject_observation(uuid,uuid,text) from public,anon,authenticated;
revoke all on function public.research_external_archive_observation(uuid,uuid,text) from public,anon,authenticated;

grant execute on function public.research_external_register_source(uuid,text,text,text,text,text,text,text,text,text,text,text,text) to authenticated;
grant execute on function public.research_external_transition_source(uuid,uuid,text,text) to authenticated;
grant execute on function public.research_external_update_source_metadata(uuid,uuid,text,text,text,text,text,text,text,text,text,text,text,boolean) to authenticated;
grant execute on function public.research_external_submit_observation(uuid,uuid,text,text,text,text,numeric,text,numeric,numeric,text,text,text,text,date,date,text,date,text,text,text,text,text,text,text,text,uuid) to authenticated;
grant execute on function public.research_external_begin_review(uuid,uuid) to authenticated;
grant execute on function public.research_external_return_observation(uuid,uuid,text) to authenticated;
grant execute on function public.research_external_complete_review(uuid,uuid,text) to authenticated;
grant execute on function public.research_external_approve_observation(uuid,uuid) to authenticated;
grant execute on function public.research_external_reject_observation(uuid,uuid,text) to authenticated;
grant execute on function public.research_external_archive_observation(uuid,uuid,text) to authenticated;

commit;
