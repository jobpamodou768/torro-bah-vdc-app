-- Research, Statistics & Community Intelligence foundation
-- Additive only: does not modify finance, membership, officer reporting or existing records.
-- Apply to a test database first. No real respondent data until security review and production approval.

create table if not exists public.vdc_research_studies (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  study_code text not null check (length(btrim(study_code)) between 3 and 80),
  title text not null check (length(btrim(title)) between 3 and 200),
  category_code text not null check (category_code in (
    'population_demographics','households_families','ethnic_cultural_composition',
    'religion_institutions','education_literacy','employment_occupations',
    'agriculture_livestock','health_welfare','disability_inclusion',
    'housing_living_conditions','water_sanitation','infrastructure_facilities',
    'youth_development','women_development','business_entrepreneurship',
    'environment_natural_resources','community_organisations',
    'community_needs_priorities','village_assets_resources','project_impact'
  )),
  purpose text,
  methodology text,
  target_population text,
  geographic_scope text,
  planned_start date,
  planned_end date,
  status text not null default 'draft'
    check (status in ('draft','approved','active','paused','completed','archived')),
  confidentiality text not null default 'restricted'
    check (confidentiality in ('standard','restricted','highly_restricted')),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_member_id uuid not null references public.members(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (vdc_id, study_code),
  check (planned_end is null or planned_start is null or planned_end >= planned_start)
);

create index if not exists vdc_research_studies_vdc_status_idx
  on public.vdc_research_studies(vdc_id,status,category_code);

create table if not exists public.vdc_research_questionnaires (
  id uuid primary key default gen_random_uuid(),
  study_id uuid not null references public.vdc_research_studies(id) on delete restrict,
  version_number integer not null check (version_number > 0),
  title text not null check (length(btrim(title)) between 3 and 200),
  respondent_type text not null default 'household'
    check (respondent_type in ('individual','household','farmer','business','youth','women_group','institution','community_leader','other')),
  schema_json jsonb not null check (jsonb_typeof(schema_json)='object'),
  status text not null default 'draft' check (status in ('draft','published','retired')),
  published_at timestamptz,
  created_by uuid not null references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  unique(study_id,version_number)
);

create index if not exists vdc_research_questionnaires_study_idx
  on public.vdc_research_questionnaires(study_id,status,version_number desc);

create table if not exists public.vdc_research_submissions (
  id uuid primary key default gen_random_uuid(),
  study_id uuid not null references public.vdc_research_studies(id) on delete restrict,
  questionnaire_id uuid not null references public.vdc_research_questionnaires(id) on delete restrict,
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  enumerator_user_id uuid not null references auth.users(id) on delete restrict,
  enumerator_member_id uuid not null references public.members(id) on delete restrict,
  respondent_type text not null,
  respondent_reference text,
  consent_status text not null check (consent_status in ('given','declined','not_required')),
  responses jsonb not null default '{}'::jsonb check (jsonb_typeof(responses)='object'),
  collection_method text not null default 'in_person'
    check (collection_method in ('in_person','phone','group_consultation','self_completed','other')),
  collected_on date not null default current_date,
  review_status text not null default 'pending'
    check (review_status in ('pending','verified','needs_correction','excluded')),
  reviewed_by uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  review_notes text,
  client_submission_id text,
  created_at timestamptz not null default now(),
  unique(enumerator_user_id,client_submission_id),
  check (consent_status <> 'declined'),
  check (review_status='pending' or reviewed_by is not null)
);

create index if not exists vdc_research_submissions_study_idx
  on public.vdc_research_submissions(study_id,review_status,collected_on desc);
create index if not exists vdc_research_submissions_vdc_idx
  on public.vdc_research_submissions(vdc_id,created_at desc);

create table if not exists public.vdc_research_events (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  study_id uuid not null references public.vdc_research_studies(id) on delete restrict,
  submission_id uuid references public.vdc_research_submissions(id) on delete restrict,
  event_type text not null check (event_type in (
    'study_created','study_updated','questionnaire_created','questionnaire_published',
    'submission_created','submission_verified','submission_correction_requested',
    'submission_excluded'
  )),
  event_note text,
  actor_user_id uuid references auth.users(id) on delete restrict,
  occurred_at timestamptz not null default now()
);

create index if not exists vdc_research_events_study_idx
  on public.vdc_research_events(study_id,occurred_at);

alter table public.vdc_research_studies enable row level security;
alter table public.vdc_research_questionnaires enable row level security;
alter table public.vdc_research_submissions enable row level security;
alter table public.vdc_research_events enable row level security;

-- Research access is deliberately limited to designated VDC roles.
create policy vdc_research_studies_select on public.vdc_research_studies
for select to authenticated using (
  exists (
    select 1 from public.get_my_vdc_role_codes(vdc_research_studies.vdc_id) r
    where r.role_code in ('secretary_general','chairperson','project_officer','mobilisation_officer','auditor')
  )
);

create policy vdc_research_studies_insert on public.vdc_research_studies
for insert to authenticated with check (
  created_by=(select auth.uid())
  and exists (
    select 1 from public.user_accounts ua
    join public.members m on m.id=ua.member_id
    where ua.id=(select auth.uid()) and ua.account_status='active'
      and m.id=created_member_id and m.user_id=(select auth.uid())
      and m.vdc_id=vdc_research_studies.vdc_id and m.status='approved'
  )
  and exists (
    select 1 from public.get_my_vdc_role_codes(vdc_research_studies.vdc_id) r
    where r.role_code in ('secretary_general','project_officer','mobilisation_officer')
  )
);

create policy vdc_research_studies_update_draft on public.vdc_research_studies
for update to authenticated
using (created_by=(select auth.uid()) and status in ('draft','paused'))
with check (created_by=(select auth.uid()) and status in ('draft','paused'));

create policy vdc_research_questionnaires_select on public.vdc_research_questionnaires
for select to authenticated using (
  exists (
    select 1 from public.vdc_research_studies s
    where s.id=study_id and s.vdc_id in (
      select m.vdc_id from public.user_accounts ua
      join public.members m on m.id=ua.member_id
      where ua.id=(select auth.uid()) and ua.account_status='active' and m.status='approved'
    )
  )
);

create policy vdc_research_questionnaires_insert on public.vdc_research_questionnaires
for insert to authenticated with check (
  created_by=(select auth.uid()) and status='draft'
  and exists (
    select 1 from public.vdc_research_studies s
    where s.id=study_id and s.created_by=(select auth.uid())
      and s.status='draft'
  )
);

create policy vdc_research_questionnaires_update_draft on public.vdc_research_questionnaires
for update to authenticated using (
  created_by=(select auth.uid()) and status='draft'
) with check (
  created_by=(select auth.uid()) and status in ('draft','published','retired')
);

-- Raw submissions are visible only to the enumerator and designated oversight roles.
-- Public reports must use verified aggregate outputs, never expose this table directly.
create policy vdc_research_submissions_select on public.vdc_research_submissions
for select to authenticated using (
  enumerator_user_id=(select auth.uid())
  or exists (
    select 1 from public.get_my_vdc_role_codes(vdc_research_submissions.vdc_id) r
    where r.role_code in ('secretary_general','chairperson','auditor')
  )
  or (
    exists (
      select 1 from public.get_my_vdc_role_codes(vdc_research_submissions.vdc_id) r
      where r.role_code in ('project_officer','mobilisation_officer')
    )
    and exists (
      select 1 from public.vdc_research_studies s
      where s.id=study_id and s.created_by=(select auth.uid())
    )
  )
);

create policy vdc_research_submissions_insert on public.vdc_research_submissions
for insert to authenticated with check (
  enumerator_user_id=(select auth.uid())
  and review_status='pending' and reviewed_by is null and reviewed_at is null
  and exists (
    select 1 from public.user_accounts ua
    join public.members m on m.id=ua.member_id
    where ua.id=(select auth.uid()) and ua.account_status='active'
      and m.id=enumerator_member_id and m.user_id=(select auth.uid())
      and m.vdc_id=vdc_research_submissions.vdc_id and m.status='approved'
  )
  and exists (
    select 1 from public.vdc_research_studies s
    join public.vdc_research_questionnaires q on q.study_id=s.id
    where s.id=study_id and s.vdc_id=vdc_research_submissions.vdc_id
      and s.status='active' and q.id=questionnaire_id and q.status='published'
  )
);

-- No client update/delete policy for submissions or event history.
create policy vdc_research_events_select on public.vdc_research_events
for select to authenticated using (
  exists (
    select 1 from public.get_my_vdc_role_codes(vdc_research_events.vdc_id) r
    where r.role_code in ('secretary_general','chairperson','project_officer','mobilisation_officer','auditor')
  )
);

grant select,insert,update on public.vdc_research_studies to authenticated;
grant select,insert,update on public.vdc_research_questionnaires to authenticated;
grant select,insert on public.vdc_research_submissions to authenticated;
grant select on public.vdc_research_events to authenticated;
