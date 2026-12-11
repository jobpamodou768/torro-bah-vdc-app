-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261203011914
-- Ledger name: approved_member_vacancy_access_and_notifications
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- Approved-member access and in-app vacancy notices.
-- Uses user_accounts.member_id as the authoritative login-to-member link.

create schema if not exists private;
grant usage on schema private to authenticated;

create or replace function private.is_approved_vdc_member(p_vdc_id uuid)
returns boolean
language sql
stable
security definer
set search_path = ''
as $func$
  select exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id = ua.member_id
    where ua.id = (select auth.uid())
      and ua.account_status = 'active'
      and m.vdc_id = p_vdc_id
      and m.status = 'approved'
  );
$func$;

revoke all on function private.is_approved_vdc_member(uuid) from public, anon;
grant execute on function private.is_approved_vdc_member(uuid) to authenticated;

drop policy if exists vdc_officer_vacancies_select on public.vdc_officer_vacancies;
create policy vdc_officer_vacancies_select on public.vdc_officer_vacancies
for select to authenticated using (
  public.has_vdc_permission('view_members', vdc_id)
  or public.has_vdc_permission('manage_members', vdc_id)
  or (vacancy_status = 'open' and private.is_approved_vdc_member(vdc_id))
);

drop policy if exists vdc_officer_position_applications_insert on public.vdc_officer_position_applications;
create policy vdc_officer_position_applications_insert on public.vdc_officer_position_applications
for insert to authenticated with check (
  applicant_user_id = (select auth.uid())
  and application_status = 'submitted'
  and reviewed_by is null
  and reviewed_at is null
  and private.is_approved_vdc_member(vdc_id)
  and exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id = ua.member_id
    join public.vdc_officer_vacancies v
      on v.id = vdc_officer_position_applications.vacancy_id
     and v.vdc_id = vdc_officer_position_applications.vdc_id
    where ua.id = (select auth.uid())
      and ua.account_status = 'active'
      and m.id = vdc_officer_position_applications.applicant_member_id
      and m.vdc_id = vdc_officer_position_applications.vdc_id
      and m.status = 'approved'
      and v.vacancy_status = 'open'
      and v.application_open_date <= current_date
      and (v.application_close_date is null or v.application_close_date >= current_date)
  )
);

create table if not exists public.vdc_officer_vacancy_notifications (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  vacancy_id uuid not null references public.vdc_officer_vacancies(id) on delete cascade,
  member_id uuid not null references public.members(id) on delete restrict,
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  message text not null,
  created_at timestamptz not null default now(),
  read_at timestamptz,
  constraint vdc_officer_vacancy_notification_once unique (vacancy_id, user_id)
);

create index if not exists vdc_officer_vacancy_notifications_user_idx
  on public.vdc_officer_vacancy_notifications(user_id, created_at desc);

alter table public.vdc_officer_vacancy_notifications enable row level security;
revoke all on public.vdc_officer_vacancy_notifications from anon, authenticated;
grant select on public.vdc_officer_vacancy_notifications to authenticated;

drop policy if exists vdc_officer_vacancy_notifications_select_own on public.vdc_officer_vacancy_notifications;
create policy vdc_officer_vacancy_notifications_select_own
on public.vdc_officer_vacancy_notifications
for select to authenticated
using (user_id = (select auth.uid()));

create or replace function private.notify_approved_members_of_officer_vacancy()
returns trigger
language plpgsql
security definer
set search_path = ''
as $func$
begin
  if new.vacancy_status = 'open'
     and old.vacancy_status is distinct from 'open' then
    insert into public.vdc_officer_vacancy_notifications
      (vdc_id, vacancy_id, member_id, user_id, title, message)
    select
      new.vdc_id,
      new.id,
      m.id,
      ua.id,
      'New VDC officer vacancy',
      'A new vacancy has been published: ' || new.position_title ||
      '. Review the responsibilities, eligibility criteria and application dates in Officer Opportunities.'
    from public.members m
    join public.user_accounts ua on ua.member_id = m.id
    where m.vdc_id = new.vdc_id
      and m.status = 'approved'
      and ua.account_status = 'active'
    on conflict (vacancy_id, user_id) do nothing;
  end if;
  return new;
end;
$func$;

drop trigger if exists trg_notify_approved_members_officer_vacancy on public.vdc_officer_vacancies;
create trigger trg_notify_approved_members_officer_vacancy
after update of vacancy_status on public.vdc_officer_vacancies
for each row
execute function private.notify_approved_members_of_officer_vacancy();

comment on table public.vdc_officer_vacancy_notifications is
'Private in-app vacancy publication notices delivered to active accounts linked to approved VDC members.';

revoke all on function private.notify_approved_members_of_officer_vacancy() from public, anon, authenticated;

