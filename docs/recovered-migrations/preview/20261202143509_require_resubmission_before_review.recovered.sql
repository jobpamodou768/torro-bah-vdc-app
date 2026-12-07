-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261202143509
-- Ledger name: require_resubmission_before_review
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- Require Auditor resubmission before Secretary General review.
-- Existing reports and event history are preserved; this only tightens the review RPC.
create or replace function public.review_vdc_officer_report(
  p_report_id uuid,
  p_decision text,
  p_comments text default null
)
returns public.vdc_officer_reports
language plpgsql
security definer
set search_path=''
as $$
declare
  v_report public.vdc_officer_reports;
  v_roles text[];
begin
  if p_decision is null then
    raise exception 'A review decision is required';
  end if;

  select * into v_report
  from public.vdc_officer_reports
  where id=p_report_id
    and vdc_id in (
      select m.vdc_id
      from public.user_accounts ua
      join public.members m on m.id=ua.member_id
      where ua.id=(select auth.uid())
        and ua.account_status='active'
        and m.status='approved'
    )
  for update;

  if not found then
    raise exception 'Report not found or you do not belong to its VDC';
  end if;

  if v_report.created_by=(select auth.uid()) then
    raise exception 'An officer cannot review or acknowledge their own report';
  end if;

  select coalesce(array_agg(r.role_code),array[]::text[])
  into v_roles
  from public.get_my_vdc_role_codes(v_report.vdc_id) r;

  if 'secretary_general'=any(v_roles) then
    -- A report awaiting clarification must first be revised and resubmitted
    -- by its author. The Secretary General may only review submitted reports.
    if p_decision not in ('reviewed','needs_clarification')
       or v_report.status<>'submitted' then
      raise exception 'Secretary General review is available only after the officer submits or resubmits the report';
    end if;

    update public.vdc_officer_reports
    set status=case when p_decision='reviewed' then 'under_review' else 'needs_clarification' end,
        secretary_reviewed_by=(select auth.uid()),
        secretary_reviewed_at=now(),
        secretary_review_notes=nullif(btrim(p_comments),''),
        updated_at=now()
    where id=p_report_id
    returning * into v_report;

    return v_report;

  elsif 'chairperson'=any(v_roles) then
    if p_decision not in ('acknowledged','needs_clarification')
       or v_report.status<>'under_review' then
      raise exception 'Chairperson acknowledgement is not available before Secretary General review';
    end if;

    if v_report.secretary_reviewed_by=(select auth.uid()) then
      raise exception 'The Secretary General reviewer cannot also acknowledge the same report';
    end if;

    update public.vdc_officer_reports
    set status=case when p_decision='acknowledged' then 'acknowledged' else 'needs_clarification' end,
        chair_reviewed_by=(select auth.uid()),
        chair_reviewed_at=now(),
        chair_review_notes=nullif(btrim(p_comments),''),
        updated_at=now()
    where id=p_report_id
    returning * into v_report;

    return v_report;
  else
    raise exception 'Only the Secretary General or Chairperson may review officer reports';
  end if;
end;
$$;

revoke all on function public.review_vdc_officer_report(uuid,text,text) from public;
grant execute on function public.review_vdc_officer_report(uuid,text,text) to authenticated;

