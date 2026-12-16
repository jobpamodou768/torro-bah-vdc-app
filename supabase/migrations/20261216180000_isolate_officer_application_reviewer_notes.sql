-- Applicant status is delivered through an allowlisted RPC, not broad table SELECT.
-- Reviewer notes remain available only to VDC-authorised reviewers/managers.

drop policy if exists vdc_officer_position_applications_select on public.vdc_officer_position_applications;
create policy vdc_officer_position_applications_select
on public.vdc_officer_position_applications
for select to authenticated
using (
  has_vdc_permission('manage_members', vdc_id)
  or has_vdc_permission('approve_members', vdc_id)
);

create or replace function public.get_my_vdc_officer_application_status()
returns table (
  application_id uuid,
  vacancy_id uuid,
  applicant_user_id uuid,
  application_status text,
  submitted_at timestamptz,
  reviewed_at timestamptz,
  position_title text
)
language sql
stable
security definer
set search_path = ''
as $function$
  select
    a.id,
    a.vacancy_id,
    a.applicant_user_id,
    a.application_status,
    a.submitted_at,
    a.reviewed_at,
    v.position_title
  from public.vdc_officer_position_applications a
  join public.vdc_officer_vacancies v
    on v.id = a.vacancy_id
   and v.vdc_id = a.vdc_id
  where a.applicant_user_id = (select auth.uid())
    and private.is_approved_vdc_member(a.vdc_id)
  order by a.submitted_at desc;
$function$;

revoke all on function public.get_my_vdc_officer_application_status() from public, anon;
grant execute on function public.get_my_vdc_officer_application_status() to authenticated;
