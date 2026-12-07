-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261202121339
-- Ledger name: officer_reporting_version_snapshots
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

alter table public.vdc_officer_report_events
  add column if not exists report_snapshot jsonb;

create or replace function public.log_vdc_officer_report_event()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event text;
  v_note text;
  v_from text;
  v_to text;
begin
  if tg_op = 'INSERT' then
    v_event := 'draft_created';
    v_from := null;
    v_to := new.status;
  else
    v_from := old.status;
    v_to := new.status;
    if old.status = 'draft' and new.status = 'submitted' then
      v_event := 'submitted';
    elsif old.status = 'needs_clarification' and new.status = 'submitted' then
      v_event := 'resubmitted';
    elsif new.status = 'under_review' then
      v_event := 'secretary_reviewed';
      v_note := new.secretary_review_notes;
    elsif new.status = 'acknowledged' then
      v_event := 'chair_acknowledged';
      v_note := new.chair_review_notes;
    elsif new.status = 'needs_clarification' then
      v_event := 'clarification_requested';
      v_note := coalesce(new.chair_review_notes,new.secretary_review_notes);
    else
      v_event := 'draft_updated';
    end if;
  end if;

  insert into public.vdc_officer_report_events
    (report_id,vdc_id,event_type,from_status,to_status,event_note,actor_user_id,report_snapshot)
  values
    (new.id,new.vdc_id,v_event,v_from,v_to,v_note,(select auth.uid()),to_jsonb(new));
  return new;
end;
$$;

