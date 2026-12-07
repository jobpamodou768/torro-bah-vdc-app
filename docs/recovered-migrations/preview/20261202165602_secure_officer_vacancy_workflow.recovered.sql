-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261202165602
-- Ledger name: secure_officer_vacancy_workflow
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- Lock vacancy publication and application decisions behind audited RPCs.
drop policy if exists vdc_officer_vacancies_update on public.vdc_officer_vacancies;
drop policy if exists vdc_officer_position_applications_update on public.vdc_officer_position_applications;
revoke update on public.vdc_officer_vacancies from authenticated;
revoke update on public.vdc_officer_position_applications from authenticated;

create or replace function public.publish_vdc_officer_vacancy(p_vacancy_id uuid)
returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare v public.vdc_officer_vacancies%rowtype;
begin
  select * into v from public.vdc_officer_vacancies where id=p_vacancy_id for update;
  if not found then raise exception 'Vacancy not found.'; end if;
  if not public.has_vdc_permission('manage_members',v.vdc_id) then
    raise exception 'You are not authorised to publish officer vacancies.';
  end if;
  if v.vacancy_status <> 'draft' then raise exception 'Only draft vacancies can be published.'; end if;
  if v.application_close_date is not null and v.application_close_date < current_date then
    raise exception 'The closing date must be today or in the future.';
  end if;
  update public.vdc_officer_vacancies
    set vacancy_status='open',published_by=auth.uid(),published_at=now(),updated_at=now()
    where id=p_vacancy_id;
  return 'open';
end;
$$;

create or replace function public.review_vdc_officer_position_application(
  p_application_id uuid,
  p_decision text,
  p_notes text default null
)
returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare a public.vdc_officer_position_applications%rowtype;
begin
  select * into a from public.vdc_officer_position_applications where id=p_application_id for update;
  if not found then raise exception 'Application not found.'; end if;
  if not public.has_vdc_permission('approve_members',a.vdc_id) then
    raise exception 'You are not authorised to review officer applications.';
  end if;
  if a.applicant_user_id=auth.uid() then raise exception 'Applicants cannot review their own applications.'; end if;
  if a.application_status not in ('submitted','under_review','shortlisted') then
    raise exception 'This application is no longer open for review.';
  end if;
  if p_decision not in ('under_review','shortlisted','selected','not_selected') then
    raise exception 'Invalid application decision.';
  end if;
  if p_decision='not_selected' and nullif(btrim(coalesce(p_notes,'')),'') is null then
    raise exception 'A written reason is required when an application is not selected.';
  end if;
  update public.vdc_officer_position_applications
    set application_status=p_decision,reviewed_by=auth.uid(),reviewed_at=now(),
        review_notes=nullif(btrim(coalesce(p_notes,'')),''),
        updated_at=now()
    where id=p_application_id;
  return p_decision;
end;
$$;

revoke all on function public.publish_vdc_officer_vacancy(uuid) from public, anon;
revoke all on function public.review_vdc_officer_position_application(uuid,text,text) from public, anon;
grant execute on function public.publish_vdc_officer_vacancy(uuid) to authenticated;
grant execute on function public.review_vdc_officer_position_application(uuid,text,text) to authenticated;

comment on function public.publish_vdc_officer_vacancy(uuid) is
'Publishes a draft officer vacancy after checking manage_members permission.';
comment on function public.review_vdc_officer_position_application(uuid,text,text) is
'Records an authorised, independent review decision for an officer position application. Selection does not appoint the member.';

