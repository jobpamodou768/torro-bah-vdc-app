-- DRAFT ONLY — aggregate statistics review/list RPCs.
-- Requires the research schema, lifecycle RPCs and automatic calculator drafts.

begin;

create or replace function public.research_list_aggregate_snapshots(
 p_vdc_id uuid,p_study_id uuid default null,p_status text default null,
 p_limit integer default 50,p_offset integer default 0
)
returns table (
 snapshot_id uuid,study_id uuid,study_title text,questionnaire_version_id uuid,
 snapshot_code text,period_start date,period_end date,methodology text,
 denominator integer,minimum_cell_size smallint,aggregate_data jsonb,
 created_by uuid,created_at timestamptz,disclosure_reviewed boolean,
 disclosure_reviewed_by uuid,status text,approved_by uuid,approved_at timestamptz,
 published_by uuid,published_at timestamptz,total_count bigint
)
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_manager boolean;
 v_aggregate_viewer boolean;
begin
 if auth.uid() is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 v_manager:=public.research_has_vdc_permission('manage_research',p_vdc_id)
  or public.research_has_vdc_permission('verify_research',p_vdc_id)
  or public.research_has_vdc_permission('approve_research_findings',p_vdc_id)
  or public.research_has_vdc_permission('publish_research_statistics',p_vdc_id)
  or public.research_has_vdc_permission('audit_research_history',p_vdc_id);
 v_aggregate_viewer:=public.research_has_vdc_permission('view_research_aggregates',p_vdc_id);
 if not v_manager and not v_aggregate_viewer then
  raise exception using errcode='42501',message='AGGREGATE_SNAPSHOT_READ_NOT_AUTHORISED';
 end if;
 if p_status is not null and p_status not in ('draft','returned','approved','published','withdrawn','rejected') then
  raise exception using errcode='22023',message='AGGREGATE_SNAPSHOT_STATUS_FILTER_INVALID';
 end if;
 if p_limit is null or p_limit<1 or p_limit>100 or p_offset is null or p_offset<0 or p_offset>10000 then
  raise exception using errcode='22023',message='AGGREGATE_SNAPSHOT_PAGE_INVALID';
 end if;
 return query
 with visible as (
  select s.*,st.title as study_title
  from public.research_aggregate_snapshots s
  join public.research_studies st on st.id=s.study_id and st.vdc_id=s.vdc_id
  where s.vdc_id=p_vdc_id
   and (p_study_id is null or s.study_id=p_study_id)
   and (p_status is null or s.status=p_status)
   and (v_manager or s.status in ('approved','published'))
 )
 select v.id,v.study_id,v.study_title,v.questionnaire_version_id,v.snapshot_code,
  v.period_start,v.period_end,v.methodology,v.denominator,v.minimum_cell_size,
  v.aggregate_data,v.created_by,v.created_at,v.disclosure_reviewed,
  v.disclosure_reviewed_by,v.status,v.approved_by,v.approved_at,
  v.published_by,v.published_at,count(*) over()
 from visible v
 order by v.created_at desc,v.id
 limit p_limit offset p_offset;
end;
$function$;

create or replace function public.research_list_snapshot_events(
 p_vdc_id uuid,p_snapshot_id uuid
)
returns table(event_id uuid,event_type text,reason text,actor_user_id uuid,created_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $function$
declare v_allowed boolean;
begin
 if auth.uid() is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 v_allowed:=public.research_has_vdc_permission('manage_research',p_vdc_id)
  or public.research_has_vdc_permission('verify_research',p_vdc_id)
  or public.research_has_vdc_permission('approve_research_findings',p_vdc_id)
  or public.research_has_vdc_permission('publish_research_statistics',p_vdc_id)
  or public.research_has_vdc_permission('audit_research_history',p_vdc_id);
 if not v_allowed then
  raise exception using errcode='42501',message='SNAPSHOT_EVENT_READ_NOT_AUTHORISED';
 end if;
 if not exists(select 1 from public.research_aggregate_snapshots s
  where s.id=p_snapshot_id and s.vdc_id=p_vdc_id) then
  raise exception using errcode='P0002',message='AGGREGATE_SNAPSHOT_NOT_FOUND';
 end if;
 return query
 select e.id,e.event_type,e.reason,e.actor_user_id,e.created_at
 from public.research_snapshot_events e
 where e.vdc_id=p_vdc_id and e.snapshot_id=p_snapshot_id
 order by e.created_at,e.id;
end;
$function$;

revoke all on function public.research_list_aggregate_snapshots(uuid,uuid,text,integer,integer) from public,anon,authenticated;
revoke all on function public.research_list_snapshot_events(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_list_aggregate_snapshots(uuid,uuid,text,integer,integer) to authenticated;
grant execute on function public.research_list_snapshot_events(uuid,uuid) to authenticated;

commit;
