-- Minimal disposable PostgreSQL fixture for officer-report mutation guard tests.
-- This is not a replacement for restoring the full Preview schema.

create role anon nologin;
create role authenticated nologin;
create role service_role nologin bypassrls;

create schema auth;
create or replace function auth.uid()
returns uuid
language sql
stable
as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;
grant usage on schema auth to authenticated;
grant execute on function auth.uid() to authenticated, service_role;
grant usage on schema auth to service_role;

create table public.vdc_officer_reports (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null,
  report_title text not null,
  report_type text not null,
  reporting_period_type text not null,
  period_start date not null,
  period_end date not null,
  report_data jsonb not null default '{}'::jsonb,
  confidentiality text not null default 'standard',
  status text not null default 'draft',
  created_by uuid not null,
  created_member_id uuid not null,
  created_role_code text not null,
  submitted_at timestamptz,
  secretary_reviewed_by uuid,
  secretary_reviewed_at timestamptz,
  secretary_review_notes text,
  chair_reviewed_by uuid,
  chair_reviewed_at timestamptz,
  chair_review_notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.vdc_officer_reports enable row level security;
create policy officer_report_insert on public.vdc_officer_reports
for insert to authenticated
with check (created_by = (select auth.uid()) and status = 'draft');
create policy officer_report_select on public.vdc_officer_reports
for select to authenticated
using (created_by = (select auth.uid()));
create policy officer_report_update on public.vdc_officer_reports
for update to authenticated
using (created_by = (select auth.uid()) and status in ('draft','needs_clarification'))
with check (created_by = (select auth.uid()) and status in ('draft','needs_clarification'));

grant select, insert, update on public.vdc_officer_reports to authenticated;
grant select, insert, update, delete on public.vdc_officer_reports to service_role;

create or replace function public.submit_vdc_officer_report(p_report_id uuid)
returns void
language plpgsql
security definer
set search_path to ''
as $$
begin
  update public.vdc_officer_reports
  set status = 'submitted', submitted_at = now(), updated_at = now()
  where id = p_report_id
    and created_by = (select auth.uid())
    and status = 'draft';
  if not found then raise exception 'submit fixture rejected'; end if;
end;
$$;

create or replace function public.resubmit_vdc_officer_report(p_report_id uuid)
returns void
language plpgsql
security definer
set search_path to ''
as $$
begin
  update public.vdc_officer_reports
  set status = 'submitted', submitted_at = now(), updated_at = now()
  where id = p_report_id
    and created_by = (select auth.uid())
    and status = 'needs_clarification';
  if not found then raise exception 'resubmit fixture rejected'; end if;
end;
$$;

create or replace function public.review_vdc_officer_report(
  p_report_id uuid, p_decision text, p_comments text default null
)
returns void
language plpgsql
security definer
set search_path to ''
as $$
begin
  update public.vdc_officer_reports
  set status = case when p_decision = 'needs_clarification'
                    then 'needs_clarification' else 'under_review' end,
      secretary_reviewed_by = (select auth.uid()),
      secretary_reviewed_at = now(),
      secretary_review_notes = nullif(btrim(p_comments), ''),
      updated_at = now()
  where id = p_report_id and status = 'submitted';
  if not found then raise exception 'review fixture rejected'; end if;
end;
$$;

grant execute on function public.submit_vdc_officer_report(uuid) to authenticated;
grant execute on function public.resubmit_vdc_officer_report(uuid) to authenticated;
grant execute on function public.review_vdc_officer_report(uuid,text,text) to authenticated;
