-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261203013759
-- Ledger name: 20261203143000_allow_multiple_vacancy_notice_events
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

alter table public.vdc_officer_vacancy_notifications
  drop constraint if exists vdc_officer_vacancy_notification_once;

drop index if exists public.vdc_officer_vacancy_notification_once;

create unique index if not exists vdc_officer_vacancy_notifications_event_unique
  on public.vdc_officer_vacancy_notifications(vacancy_id, user_id, notification_type);

