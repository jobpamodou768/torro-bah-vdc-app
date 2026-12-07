-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261203013619
-- Ledger name: 20261203140000_officer_vacancy_filled_notifications
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

alter table public.vdc_officer_appointments
  add column if not exists source_vacancy_id uuid
  references public.vdc_officer_vacancies(id) on delete set null;

alter table public.vdc_officer_vacancy_notifications
  add column if not exists notification_type text not null default 'vacancy_published';

create unique index if not exists vdc_officer_vacancy_notifications_event_unique
  on public.vdc_officer_vacancy_notifications(vacancy_id, user_id, notification_type);

create or replace function public.validate_officer_appointment_vacancy_link()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v public.vdc_officer_vacancies%rowtype;
begin
  if new.source_vacancy_id is null then
    return new;
  end if;

  select * into v
  from public.vdc_officer_vacancies
  where id = new.source_vacancy_id
  for share;

  if not found then
    raise exception 'The linked officer vacancy could not be found.';
  end if;

  if v.vdc_id <> new.vdc_id then
    raise exception 'The linked vacancy belongs to a different VDC.';
  end if;

  if v.role_id is distinct from new.role_id
     or v.custom_position_id is distinct from new.custom_position_id then
    raise exception 'The appointment position does not match the linked vacancy.';
  end if;

  if not exists (
    select 1
    from public.vdc_officer_position_applications a
    where a.vacancy_id = new.source_vacancy_id
      and a.applicant_member_id = new.member_id
      and a.application_status = 'selected'
  ) then
    raise exception 'Only the selected applicant for this vacancy can be linked to its appointment.';
  end if;

  return new;
end;
$$;

drop trigger if exists validate_officer_appointment_vacancy_link
  on public.vdc_officer_appointments;
create trigger validate_officer_appointment_vacancy_link
before insert or update of source_vacancy_id, vdc_id, member_id, role_id, custom_position_id
on public.vdc_officer_appointments
for each row execute function public.validate_officer_appointment_vacancy_link();

create or replace function public.notify_members_when_officer_vacancy_filled()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_title text;
begin
  if old.status <> 'pending' or new.status <> 'approved'
     or new.source_vacancy_id is null then
    return new;
  end if;

  update public.vdc_officer_vacancies
     set vacancy_status = 'filled',
         updated_at = now()
   where id = new.source_vacancy_id
     and vdc_id = new.vdc_id
     and vacancy_status = 'open'
  returning position_title into v_title;

  if v_title is null then
    raise exception 'The linked vacancy is not open; the appointment cannot complete its vacancy notification.';
  end if;

  insert into public.vdc_officer_vacancy_notifications
    (vdc_id, vacancy_id, member_id, user_id, title, message, notification_type)
  select n.vdc_id, n.vacancy_id, n.member_id, n.user_id,
         'Vacancy filled',
         'The ' || v_title || ' position has now been filled following formal appointment approval. Thank you for your interest.',
         'vacancy_filled'
    from public.vdc_officer_vacancy_notifications n
   where n.vacancy_id = new.source_vacancy_id
     and n.notification_type = 'vacancy_published'
  on conflict (vacancy_id, user_id, notification_type) do nothing;

  return new;
end;
$$;

drop trigger if exists notify_members_when_officer_vacancy_filled
  on public.vdc_officer_appointments;
create trigger notify_members_when_officer_vacancy_filled
after update of status on public.vdc_officer_appointments
for each row execute function public.notify_members_when_officer_vacancy_filled();

