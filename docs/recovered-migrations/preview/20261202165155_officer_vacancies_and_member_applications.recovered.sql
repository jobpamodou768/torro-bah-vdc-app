-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261202165155
-- Ledger name: officer_vacancies_and_member_applications
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

create table if not exists public.vdc_officer_vacancies (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  role_id uuid references public.roles(id) on delete restrict,
  custom_position_id uuid references public.vdc_custom_positions(id) on delete restrict,
  position_title text not null check (length(btrim(position_title)) between 2 and 120),
  description text,
  eligibility_criteria text,
  application_open_date date not null default current_date,
  application_close_date date,
  vacancy_status text not null default 'draft' check (vacancy_status in ('draft','open','closed','filled','cancelled')),
  published_by uuid references auth.users(id) on delete restrict,
  published_at timestamptz,
  created_by uuid not null default auth.uid() references auth.users(id) on delete restrict,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint vdc_officer_vacancy_one_position_chk check ((role_id is not null)::int + (custom_position_id is not null)::int = 1),
  constraint vdc_officer_vacancy_dates_chk check (application_close_date is null or application_close_date >= application_open_date),
  constraint vdc_officer_vacancies_id_vdc_unique unique (id, vdc_id)
);
create table if not exists public.vdc_officer_position_applications (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  vacancy_id uuid not null,
  applicant_member_id uuid not null references public.members(id) on delete restrict,
  applicant_user_id uuid not null default auth.uid() references auth.users(id) on delete restrict,
  motivation_statement text not null check (length(btrim(motivation_statement)) between 20 and 5000),
  relevant_experience text,
  qualifications text,
  application_status text not null default 'submitted' check (application_status in ('submitted','under_review','shortlisted','selected','not_selected','withdrawn')),
  submitted_at timestamptz not null default now(),
  reviewed_by uuid references auth.users(id) on delete restrict,
  reviewed_at timestamptz,
  review_notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint vdc_officer_position_application_once unique (vacancy_id, applicant_member_id),
  constraint vdc_officer_position_application_vdc_match foreign key (vacancy_id, vdc_id) references public.vdc_officer_vacancies(id, vdc_id) on delete restrict
);
create index if not exists vdc_officer_vacancies_open_idx on public.vdc_officer_vacancies(vdc_id, vacancy_status, application_close_date);
create index if not exists vdc_officer_position_applications_vacancy_idx on public.vdc_officer_position_applications(vacancy_id, submitted_at desc);
create index if not exists vdc_officer_position_applications_applicant_idx on public.vdc_officer_position_applications(applicant_user_id, submitted_at desc);
alter table public.vdc_officer_vacancies enable row level security;
alter table public.vdc_officer_position_applications enable row level security;
revoke all on public.vdc_officer_vacancies from anon, authenticated;
revoke all on public.vdc_officer_position_applications from anon, authenticated;
grant select, insert, update on public.vdc_officer_vacancies to authenticated;
grant select, insert, update on public.vdc_officer_position_applications to authenticated;
create policy vdc_officer_vacancies_select on public.vdc_officer_vacancies for select to authenticated using (
  public.has_vdc_permission('view_members', vdc_id)
  or public.has_vdc_permission('manage_members', vdc_id)
  or (vacancy_status = 'open' and exists (
    select 1 from public.members m where m.vdc_id = vdc_officer_vacancies.vdc_id
    and m.user_id = (select auth.uid()) and m.status = 'approved'
  ))
);
create policy vdc_officer_vacancies_insert on public.vdc_officer_vacancies for insert to authenticated with check (
  public.has_vdc_permission('manage_members', vdc_id) and created_by = (select auth.uid())
  and vacancy_status = 'draft' and published_by is null and published_at is null
);
create policy vdc_officer_vacancies_update on public.vdc_officer_vacancies for update to authenticated
using (public.has_vdc_permission('manage_members', vdc_id))
with check (public.has_vdc_permission('manage_members', vdc_id));
create policy vdc_officer_position_applications_select on public.vdc_officer_position_applications for select to authenticated using (
  applicant_user_id = (select auth.uid())
  or public.has_vdc_permission('manage_members', vdc_id)
  or public.has_vdc_permission('approve_members', vdc_id)
);
create policy vdc_officer_position_applications_insert on public.vdc_officer_position_applications for insert to authenticated with check (
  applicant_user_id = (select auth.uid()) and application_status = 'submitted'
  and reviewed_by is null and reviewed_at is null
  and exists (
    select 1 from public.members m
    join public.vdc_officer_vacancies v on v.id = vdc_officer_position_applications.vacancy_id
      and v.vdc_id = vdc_officer_position_applications.vdc_id
    where m.id = vdc_officer_position_applications.applicant_member_id
      and m.vdc_id = vdc_officer_position_applications.vdc_id
      and m.user_id = (select auth.uid()) and m.status = 'approved'
      and v.vacancy_status = 'open' and v.application_open_date <= current_date
      and (v.application_close_date is null or v.application_close_date >= current_date)
  )
);
create policy vdc_officer_position_applications_update on public.vdc_officer_position_applications for update to authenticated
using (public.has_vdc_permission('manage_members', vdc_id))
with check (public.has_vdc_permission('manage_members', vdc_id));
comment on table public.vdc_officer_vacancies is 'Officer vacancies published by authorised VDC membership managers. Vacancy publication does not itself appoint an officer.';
comment on table public.vdc_officer_position_applications is 'Applications by currently approved VDC members for published vacancies. Selection does not itself activate officer appointments or system permissions.';

