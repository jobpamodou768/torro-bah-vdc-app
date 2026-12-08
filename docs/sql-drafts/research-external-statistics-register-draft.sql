-- DESIGN DRAFT ONLY — NOT A DEPLOYMENT MIGRATION.
-- External statistics source catalogue, observations and immutable audit events.
-- Requires the existing VDC schema and research permission helper conventions.
-- No live Supabase project is modified by this documentation draft.

begin;

insert into public.permissions(permission_code,permission_name,description)
values
 ('manage_external_statistics','Manage External Statistics','Register sources and submit external statistical observations.'),
 ('review_external_statistics','Review External Statistics','Review external statistic provenance, methodology, geography and quality.'),
 ('approve_external_statistics','Approve External Statistics','Approve reviewed external observations for official VDC use.'),
 ('view_external_statistics','View External Statistics','View approved external statistical observations.')
on conflict(permission_code) do nothing;

create table public.research_external_sources (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 source_code text not null,
 publisher text not null,
 title text not null,
 source_type text not null check(source_type in
  ('official_statistical_agency','government_department','international_organisation',
   'academic_research','humanitarian_development','other')),
 access_classification text not null check(access_classification in
  ('public_report_table','public_dashboard_api','registration_required',
   'request_or_licence_required','restricted_non_public','unknown')),
 source_url text not null,
 metadata_url text,
 terms_summary text,
 terms_url text,
 update_frequency text,
 coverage_notes text,
 limitations text,
 status text not null default 'draft'
  check(status in ('draft','active','archived')),
 last_checked_at timestamptz,
 last_checked_by uuid references auth.users(id) on delete restrict,
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(vdc_id,source_code),
 unique(id,vdc_id),
 check(source_url ~ '^https?://'),
 check(metadata_url is null or metadata_url ~ '^https?://'),
 check(terms_url is null or terms_url ~ '^https?://')
);

create table public.research_external_observations (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 source_id uuid not null,
 indicator_code text not null,
 indicator_name text not null,
 indicator_definition text,
 original_value text,
 numeric_value numeric,
 unit text not null,
 numerator numeric,
 denominator numeric,
 geography_level text not null check(geography_level in
  ('country','region','district','local_government_area','ward','settlement_village',
   'rural_urban_domain','other')),
 source_geography_label text not null,
 normalized_geography_name text,
 geography_code text,
 reference_period_start date,
 reference_period_end date,
 reference_period_label text not null,
 release_date date,
 accessed_at timestamptz not null default now(),
 evidence_type text not null check(evidence_type in
  ('official_census','probability_sample_survey','administrative_statistic',
   'modelled_harmonised_estimate','research_publication','other_documented_evidence')),
 methodology_notes text,
 sample_design_notes text,
 weighting_notes text,
 source_locator text,
 caveats text,
 quality_notes text,
 local_relevance text not null default 'context_only'
  check(local_relevance in ('context_only','village_geography_verified','not_applicable')),
 workflow_status text not null default 'draft'
  check(workflow_status in ('draft','submitted','under_review','returned','approved','rejected','archived')),
 revision_number integer not null default 1 check(revision_number>0),
 supersedes_observation_id uuid,
 submitted_by uuid references auth.users(id) on delete restrict,
 submitted_at timestamptz,
 reviewed_by uuid references auth.users(id) on delete restrict,
 reviewed_at timestamptz,
 approved_by uuid references auth.users(id) on delete restrict,
 approved_at timestamptz,
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 unique(id,vdc_id),
 foreign key(source_id,vdc_id)
  references public.research_external_sources(id,vdc_id) on delete restrict,
 foreign key(supersedes_observation_id,vdc_id)
  references public.research_external_observations(id,vdc_id) on delete restrict,
 check(original_value is not null or numeric_value is not null),
 check(denominator is null or denominator>0),
 check(numerator is null or numerator>=0),
 check(numerator is null or denominator is not null),
 check(numerator is null or numerator<=denominator),
 check(reference_period_end is null or reference_period_start is null
  or reference_period_end>=reference_period_start),
 check((workflow_status not in ('submitted','under_review','returned','approved','rejected','archived'))
  or submitted_at is not null),
 check((workflow_status<>'approved') or
  (approved_at is not null and approved_by is not null and reviewed_at is not null and reviewed_by is not null)),
 check(local_relevance<>'village_geography_verified'
  or (geography_level='settlement_village' and normalized_geography_name is not null
   and btrim(normalized_geography_name)<>'' and source_geography_label is not null))
);

create table public.research_external_statistics_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 observation_id uuid not null,
 event_type text not null check(event_type in
  ('created','submitted','review_started','returned','reviewed','approved','rejected',
   'revision_created','archived','source_linked')),
 from_status text,
 to_status text,
 reason text,
 event_data jsonb not null default '{}'::jsonb,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 foreign key(observation_id,vdc_id)
  references public.research_external_observations(id,vdc_id) on delete restrict
);

create index research_external_sources_vdc_status_idx
 on public.research_external_sources(vdc_id,status,source_code);
create index research_external_observations_vdc_status_period_idx
 on public.research_external_observations(vdc_id,workflow_status,reference_period_end desc);
create index research_external_observations_source_indicator_idx
 on public.research_external_observations(source_id,indicator_code,reference_period_label,revision_number);
create index research_external_events_observation_idx
 on public.research_external_statistics_events(vdc_id,observation_id,created_at);

alter table public.research_external_sources enable row level security;
alter table public.research_external_observations enable row level security;
alter table public.research_external_statistics_events enable row level security;

create policy research_external_sources_read on public.research_external_sources
 for select to authenticated using (
  public.has_vdc_permission('manage_external_statistics',vdc_id)
  or public.has_vdc_permission('review_external_statistics',vdc_id)
  or public.has_vdc_permission('approve_external_statistics',vdc_id)
  or public.has_vdc_permission('view_external_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);

create policy research_external_observations_read on public.research_external_observations
 for select to authenticated using (
  (workflow_status='approved' and (
   public.has_vdc_permission('view_external_statistics',vdc_id)
   or public.has_vdc_permission('manage_external_statistics',vdc_id)
   or public.has_vdc_permission('review_external_statistics',vdc_id)
   or public.has_vdc_permission('approve_external_statistics',vdc_id)
   or public.has_vdc_permission('audit_research_history',vdc_id)
  ))
  or public.has_vdc_permission('manage_external_statistics',vdc_id)
  or public.has_vdc_permission('review_external_statistics',vdc_id)
  or public.has_vdc_permission('approve_external_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);

create policy research_external_events_read on public.research_external_statistics_events
 for select to authenticated using (
  public.has_vdc_permission('manage_external_statistics',vdc_id)
  or public.has_vdc_permission('review_external_statistics',vdc_id)
  or public.has_vdc_permission('approve_external_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);

-- Clients may read only through RLS. All writes and event creation will be RPC-only.
revoke all on public.research_external_sources from public,anon,authenticated;
revoke all on public.research_external_observations from public,anon,authenticated;
revoke all on public.research_external_statistics_events from public,anon,authenticated;
grant select on public.research_external_sources to authenticated;
grant select on public.research_external_observations to authenticated;
grant select on public.research_external_statistics_events to authenticated;

create or replace function public.research_external_reject_event_mutation()
returns trigger
language plpgsql
security definer
set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='EXTERNAL_STATISTICS_EVENT_IMMUTABLE';
end;
$function$;

create trigger research_external_statistics_events_immutable
 before update or delete on public.research_external_statistics_events
 for each row execute function public.research_external_reject_event_mutation();

revoke all on function public.research_external_reject_event_mutation() from public,anon,authenticated;

commit;
