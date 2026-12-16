-- Minimal disposable fixture for personal VDC history SELECT policy migration.
create role authenticated nologin;
create schema auth;
create schema private;
create or replace function auth.uid() returns uuid language sql stable as $$ select null::uuid $$;
create or replace function private.is_approved_vdc_member(uuid) returns boolean language sql stable as $$ select false $$;
create or replace function public.has_vdc_permission(text,uuid) returns boolean language sql stable as $$ select false $$;
grant usage on schema auth,private to authenticated;
grant execute on function auth.uid() to authenticated;

create table public.user_accounts(id uuid primary key,account_status text);
create table public.membership_applications(id uuid,vdc_id uuid,applicant_user_id uuid,submitted_by uuid);
create table public.vdc_officer_position_applications(id uuid,vdc_id uuid,applicant_user_id uuid);
create table public.vdc_officer_termination_requests(id uuid,vdc_id uuid,requested_by uuid);
create table public.vdc_officer_vacancy_notifications(id uuid,vdc_id uuid,user_id uuid);

do $fixture$
begin
  alter table public.membership_applications enable row level security;
  alter table public.vdc_officer_position_applications enable row level security;
  alter table public.vdc_officer_termination_requests enable row level security;
  alter table public.vdc_officer_vacancy_notifications enable row level security;
  create policy membership_applications_scoped_select on public.membership_applications for select to authenticated using (true);
  create policy vdc_officer_position_applications_select on public.vdc_officer_position_applications for select to authenticated using (true);
  create policy vdc_officer_termination_requests_select on public.vdc_officer_termination_requests for select to authenticated using (true);
  create policy vdc_officer_vacancy_notifications_select_own on public.vdc_officer_vacancy_notifications for select to authenticated using (true);
end;
$fixture$;
