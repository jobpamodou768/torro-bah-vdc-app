-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261202120848
-- Ledger name: officer_reporting_foundation
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

create table if not exists public.vdc_officer_reports (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  report_title text not null check (length(btrim(report_title)) between 3 and 200),
  report_type text not null check (length(btrim(report_type)) between 2 and 100),
  reporting_period_type text not null check (reporting_period_type in ('monthly','quarterly','annual','special')),
  period_start date not null,
  period_end date not null,
  report_data jsonb not null default '{}'::jsonb check (jsonb_typeof(report_data) = 'object'),
  confidentiality text not null default 'standard' check (confidentiality in ('standard','restricted')),
  status text not null default 'draft' check (status in ('draft','submitted','under_review','needs_clarification','acknowledged')),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_member_id uuid not null references public.members(id) on delete restrict,
  created_role_code text not null,
  submitted_at timestamptz,
  secretary_reviewed_by uuid references auth.users(id) on delete restrict,
  secretary_reviewed_at timestamptz,
  secretary_review_notes text,
  chair_reviewed_by uuid references auth.users(id) on delete restrict,
  chair_reviewed_at timestamptz,
  chair_review_notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint vdc_officer_reports_period_check check (period_end >= period_start)
);

create index if not exists vdc_officer_reports_vdc_status_period_idx
  on public.vdc_officer_reports (vdc_id, status, period_start desc);
create index if not exists vdc_officer_reports_creator_idx
  on public.vdc_officer_reports (created_by, created_at desc);

create table if not exists public.vdc_officer_report_events (
  id uuid primary key default gen_random_uuid(),
  report_id uuid not null references public.vdc_officer_reports(id) on delete restrict,
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  event_type text not null check (event_type in ('draft_created','draft_updated','submitted','resubmitted','secretary_reviewed','clarification_requested','chair_acknowledged')),
  from_status text,
  to_status text,
  event_note text,
  actor_user_id uuid references auth.users(id) on delete restrict,
  occurred_at timestamptz not null default now()
);
create index if not exists vdc_officer_report_events_report_idx
  on public.vdc_officer_report_events (report_id, occurred_at);

alter table public.vdc_officer_reports enable row level security;
alter table public.vdc_officer_report_events enable row level security;

drop policy if exists vdc_officer_reports_select on public.vdc_officer_reports;
create policy vdc_officer_reports_select on public.vdc_officer_reports
for select to authenticated
using (
  exists (
    select 1 from public.get_my_vdc_permissions(vdc_id) p
    where p.permission_code = 'view_reports'
  )
  and (
    confidentiality = 'standard'
    or created_by = (select auth.uid())
    or exists (
      select 1 from public.get_my_vdc_role_codes(vdc_id) r
      where r.role_code in ('secretary_general','chairperson','auditor')
    )
  )
);

drop policy if exists vdc_officer_reports_insert on public.vdc_officer_reports;
create policy vdc_officer_reports_insert on public.vdc_officer_reports
for insert to authenticated
with check (
  created_by = (select auth.uid())
  and status = 'draft'
  and exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id = ua.member_id
    where ua.id = (select auth.uid())
      and ua.account_status = 'active'
      and m.id = created_member_id
      and m.user_id = (select auth.uid())
      and m.vdc_id = vdc_id
      and m.status = 'approved'
  )
  and exists (
    select 1 from public.get_my_vdc_role_codes(vdc_id) r
    where r.role_code = created_role_code
      and r.role_code not in ('general_member','restricted_reviewer')
  )
);

drop policy if exists vdc_officer_reports_update_draft on public.vdc_officer_reports;
create policy vdc_officer_reports_update_draft on public.vdc_officer_reports
for update to authenticated
using (
  created_by = (select auth.uid())
  and status in ('draft','needs_clarification')
)
with check (
  created_by = (select auth.uid())
  and status in ('draft','needs_clarification')
  and exists (
    select 1 from public.get_my_vdc_role_codes(vdc_id) r
    where r.role_code = created_role_code
  )
);

drop policy if exists vdc_officer_reports_no_delete on public.vdc_officer_reports;
-- Deliberately no DELETE policy: official reports cannot be deleted through normal authenticated access.

drop policy if exists vdc_officer_report_events_select on public.vdc_officer_report_events;
create policy vdc_officer_report_events_select on public.vdc_officer_report_events
for select to authenticated
using (
  exists (
    select 1 from public.vdc_officer_reports r
    where r.id = report_id and r.vdc_id = vdc_id
  )
);
-- Deliberately no INSERT, UPDATE or DELETE policies on the event log.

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
    (report_id,vdc_id,event_type,from_status,to_status,event_note,actor_user_id)
  values
    (new.id,new.vdc_id,v_event,v_from,v_to,v_note,(select auth.uid()));
  return new;
end;
$$;

drop trigger if exists trg_log_vdc_officer_report_event on public.vdc_officer_reports;
create trigger trg_log_vdc_officer_report_event
after insert or update on public.vdc_officer_reports
for each row execute function public.log_vdc_officer_report_event();

create or replace function public.submit_vdc_officer_report(p_report_id uuid)
returns public.vdc_officer_reports
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_report public.vdc_officer_reports;
begin
  select * into v_report
  from public.vdc_officer_reports
  where id = p_report_id
    and created_by = (select auth.uid())
    and status = 'draft'
  for update;

  if not found then
    raise exception 'Report not found, not owned by you, or not in draft status';
  end if;
  if length(btrim(v_report.report_title)) < 3
     or v_report.period_end < v_report.period_start
     or jsonb_typeof(v_report.report_data) <> 'object' then
    raise exception 'Complete the report details before submission';
  end if;

  update public.vdc_officer_reports
  set status = 'submitted', submitted_at = now(), updated_at = now()
  where id = p_report_id
  returning * into v_report;

  return v_report;
end;
$$;

create or replace function public.resubmit_vdc_officer_report(p_report_id uuid)
returns public.vdc_officer_reports
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_report public.vdc_officer_reports;
begin
  select * into v_report
  from public.vdc_officer_reports
  where id = p_report_id
    and created_by = (select auth.uid())
    and status = 'needs_clarification'
  for update;

  if not found then
    raise exception 'Report not found, not owned by you, or not awaiting clarification';
  end if;

  update public.vdc_officer_reports
  set status = 'submitted', submitted_at = now(), updated_at = now()
  where id = p_report_id
  returning * into v_report;

  return v_report;
end;
$$;

create or replace function public.review_vdc_officer_report(
  p_report_id uuid,
  p_decision text,
  p_comments text default null
)
returns public.vdc_officer_reports
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_report public.vdc_officer_reports;
  v_roles text[];
begin
  select * into v_report
  from public.vdc_officer_reports
  where id = p_report_id
    and vdc_id in (
      select m.vdc_id
      from public.user_accounts ua
      join public.members m on m.id = ua.member_id
      where ua.id = (select auth.uid())
        and ua.account_status = 'active'
        and m.status = 'approved'
    )
  for update;

  if not found then
    raise exception 'Report not found or you do not belong to its VDC';
  end if;

  select coalesce(array_agg(r.role_code), array[]::text[])
  into v_roles
  from public.get_my_vdc_role_codes(v_report.vdc_id) r;

  if 'secretary_general' = any(v_roles) then
    if p_decision not in ('reviewed','needs_clarification')
       or v_report.status not in ('submitted','needs_clarification') then
      raise exception 'Secretary General review is not available at this stage';
    end if;

    update public.vdc_officer_reports
    set status = case when p_decision = 'reviewed' then 'under_review' else 'needs_clarification' end,
        secretary_reviewed_by = (select auth.uid()),
        secretary_reviewed_at = now(),
        secretary_review_notes = nullif(btrim(p_comments),''),
        updated_at = now()
    where id = p_report_id
    returning * into v_report;
    return v_report;
  elsif 'chairperson' = any(v_roles) then
    if p_decision not in ('acknowledged','needs_clarification')
       or v_report.status <> 'under_review' then
      raise exception 'Chairperson acknowledgement is not available before Secretary General review';
    end if;

    update public.vdc_officer_reports
    set status = case when p_decision = 'acknowledged' then 'acknowledged' else 'needs_clarification' end,
        chair_reviewed_by = (select auth.uid()),
        chair_reviewed_at = now(),
        chair_review_notes = nullif(btrim(p_comments),''),
        updated_at = now()
    where id = p_report_id
    returning * into v_report;
    return v_report;
  else
    raise exception 'Only the Secretary General or Chairperson may review officer reports';
  end if;
end;
$$;

revoke all on function public.submit_vdc_officer_report(uuid) from public;
revoke all on function public.resubmit_vdc_officer_report(uuid) from public;
revoke all on function public.review_vdc_officer_report(uuid,text,text) from public;
grant execute on function public.submit_vdc_officer_report(uuid) to authenticated;
grant execute on function public.resubmit_vdc_officer_report(uuid) to authenticated;
grant execute on function public.review_vdc_officer_report(uuid,text,text) to authenticated;

grant select, insert, update on public.vdc_officer_reports to authenticated;
grant select on public.vdc_officer_report_events to authenticated;

