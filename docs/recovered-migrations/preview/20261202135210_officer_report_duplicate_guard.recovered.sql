-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261202135210
-- Ledger name: officer_report_duplicate_guard
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- Prevent duplicate officer reports while preserving all existing report and event-history rows.
-- Duplicate identity includes VDC, authoring role, title, report category, period and complete report data.

create or replace function public.prevent_duplicate_vdc_officer_report()
returns trigger
language plpgsql
security definer
set search_path=''
as $$
declare
  v_duplicate_id uuid;
begin
  perform pg_advisory_xact_lock(hashtextextended(
    new.vdc_id::text || '|' || new.created_role_code || '|' ||
    lower(btrim(new.report_title)) || '|' || new.report_type || '|' ||
    new.period_start::text || '|' || new.period_end::text,
    0
  ));

  select r.id into v_duplicate_id
  from public.vdc_officer_reports r
  where r.vdc_id = new.vdc_id
    and r.created_role_code = new.created_role_code
    and lower(btrim(r.report_title)) = lower(btrim(new.report_title))
    and r.report_type = new.report_type
    and r.period_start = new.period_start
    and r.period_end = new.period_end
    and r.report_data = new.report_data
    and r.id is distinct from new.id
  limit 1;

  if v_duplicate_id is not null then
    raise exception 'A report with the same information and reporting period already exists. Open the existing report in the register instead.';
  end if;
  return new;
end;
$$;

drop trigger if exists trg_prevent_duplicate_vdc_officer_report on public.vdc_officer_reports;
create trigger trg_prevent_duplicate_vdc_officer_report
before insert or update of vdc_id, created_role_code, report_title, report_type, period_start, period_end, report_data
on public.vdc_officer_reports
for each row execute function public.prevent_duplicate_vdc_officer_report();

