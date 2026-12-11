-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261202121220
-- Ledger name: officer_reporting_workflow_separation
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

create or replace function public.submit_vdc_officer_report(p_report_id uuid)
returns public.vdc_officer_reports language plpgsql security definer set search_path=''
as $$
declare v_report public.vdc_officer_reports;
begin
  select * into v_report from public.vdc_officer_reports
  where id=p_report_id and created_by=(select auth.uid()) and status='draft' for update;
  if not found then raise exception 'Report not found, not owned by you, or not in draft status'; end if;
  if not exists (select 1 from public.get_my_vdc_role_codes(v_report.vdc_id) r where r.role_code=v_report.created_role_code) then
    raise exception 'Your officer appointment is no longer active for this report';
  end if;
  if length(btrim(v_report.report_title))<3 or v_report.period_end<v_report.period_start
     or jsonb_typeof(v_report.report_data)<>'object' then
    raise exception 'Complete the report details before submission';
  end if;
  update public.vdc_officer_reports
  set status='submitted',submitted_at=now(),updated_at=now()
  where id=p_report_id returning * into v_report;
  return v_report;
end;
$$;

create or replace function public.resubmit_vdc_officer_report(p_report_id uuid)
returns public.vdc_officer_reports language plpgsql security definer set search_path=''
as $$
declare v_report public.vdc_officer_reports;
begin
  select * into v_report from public.vdc_officer_reports
  where id=p_report_id and created_by=(select auth.uid()) and status='needs_clarification' for update;
  if not found then raise exception 'Report not found, not owned by you, or not awaiting clarification'; end if;
  if not exists (select 1 from public.get_my_vdc_role_codes(v_report.vdc_id) r where r.role_code=v_report.created_role_code) then
    raise exception 'Your officer appointment is no longer active for this report';
  end if;
  update public.vdc_officer_reports
  set status='submitted',submitted_at=now(),updated_at=now()
  where id=p_report_id returning * into v_report;
  return v_report;
end;
$$;

create or replace function public.review_vdc_officer_report(p_report_id uuid,p_decision text,p_comments text default null)
returns public.vdc_officer_reports language plpgsql security definer set search_path=''
as $$
declare v_report public.vdc_officer_reports; v_roles text[];
begin
  if p_decision is null then raise exception 'A review decision is required'; end if;
  select * into v_report from public.vdc_officer_reports
  where id=p_report_id
    and vdc_id in (
      select m.vdc_id from public.user_accounts ua
      join public.members m on m.id=ua.member_id
      where ua.id=(select auth.uid()) and ua.account_status='active' and m.status='approved'
    )
  for update;
  if not found then raise exception 'Report not found or you do not belong to its VDC'; end if;
  if v_report.created_by=(select auth.uid()) then raise exception 'An officer cannot review or acknowledge their own report'; end if;
  select coalesce(array_agg(r.role_code),array[]::text[]) into v_roles
  from public.get_my_vdc_role_codes(v_report.vdc_id) r;

  if 'secretary_general'=any(v_roles) then
    if p_decision not in ('reviewed','needs_clarification') or v_report.status not in ('submitted','needs_clarification') then
      raise exception 'Secretary General review is not available at this stage';
    end if;
    update public.vdc_officer_reports
    set status=case when p_decision='reviewed' then 'under_review' else 'needs_clarification' end,
        secretary_reviewed_by=(select auth.uid()),secretary_reviewed_at=now(),
        secretary_review_notes=nullif(btrim(p_comments),''),updated_at=now()
    where id=p_report_id returning * into v_report;
    return v_report;
  elsif 'chairperson'=any(v_roles) then
    if p_decision not in ('acknowledged','needs_clarification') or v_report.status<>'under_review' then
      raise exception 'Chairperson acknowledgement is not available before Secretary General review';
    end if;
    if v_report.secretary_reviewed_by=(select auth.uid()) then
      raise exception 'The Secretary General reviewer cannot also acknowledge the same report';
    end if;
    update public.vdc_officer_reports
    set status=case when p_decision='acknowledged' then 'acknowledged' else 'needs_clarification' end,
        chair_reviewed_by=(select auth.uid()),chair_reviewed_at=now(),
        chair_review_notes=nullif(btrim(p_comments),''),updated_at=now()
    where id=p_report_id returning * into v_report;
    return v_report;
  else
    raise exception 'Only the Secretary General or Chairperson may review officer reports';
  end if;
end;
$$;

