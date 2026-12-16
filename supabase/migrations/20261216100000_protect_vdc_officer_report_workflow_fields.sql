-- Protect VDC officer-report workflow and reviewer metadata.
-- This migration is intended for controlled deployment after disposable tests.
-- SECURITY DEFINER report workflow functions are required to remain owned by postgres;
-- their trusted execution context is distinguished from authenticated direct table writes.

do $preflight$
declare
  v_count integer;
  v_writer_count integer;
begin
  if to_regclass('public.vdc_officer_reports') is null then
    raise exception 'Required table public.vdc_officer_reports does not exist';
  end if;

  select count(*) into v_count
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  join pg_roles r on r.oid = p.proowner
  where n.nspname = 'public'
    and (
      (p.proname = 'submit_vdc_officer_report'
        and pg_get_function_identity_arguments(p.oid) = 'p_report_id uuid')
      or
      (p.proname = 'resubmit_vdc_officer_report'
        and pg_get_function_identity_arguments(p.oid) = 'p_report_id uuid')
      or
      (p.proname = 'review_vdc_officer_report'
        and pg_get_function_identity_arguments(p.oid) =
          'p_report_id uuid, p_decision text, p_comments text')
    )
    and p.prosecdef
    and r.rolname = 'postgres'
    and coalesce(array_to_string(p.proconfig, ','), '') like '%search_path=%';

  if v_count <> 3 then
    raise exception
      'Expected all three officer-report workflow RPCs to be SECURITY DEFINER, postgres-owned and search_path-pinned; found % of 3',
      v_count;
  end if;

  -- Fail closed if another public function is added that directly updates this table.
  select count(*) into v_writer_count
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.prokind = 'f'
    and pg_get_functiondef(p.oid) ilike '%update public.vdc_officer_reports%';

  if v_writer_count <> 3 then
    raise exception
      'Unexpected officer-report update writer inventory: expected 3 direct workflow writers, found %',
      v_writer_count;
  end if;
end;
$preflight$;

create or replace function public.protect_vdc_officer_report_mutations()
returns trigger
language plpgsql
set search_path to ''
as $function$
begin
  -- The only trusted workflow writers are the postgres-owned, SECURITY DEFINER
  -- submit/resubmit/review RPCs checked by the migration preflight. Direct
  -- authenticated and service-role table writes do not run with current_user=postgres.
  if current_user = 'postgres' then
    if tg_op = 'DELETE' then
      return old;
    end if;
    return new;
  end if;

  if tg_op = 'DELETE' then
    raise exception 'Officer reports cannot be deleted through direct table access';
  end if;

  if tg_op = 'INSERT' then
    if (select auth.uid()) is null
       or new.created_by is distinct from (select auth.uid())
       or new.status is distinct from 'draft'
       or new.submitted_at is not null
       or new.secretary_reviewed_by is not null
       or new.secretary_reviewed_at is not null
       or new.secretary_review_notes is not null
       or new.chair_reviewed_by is not null
       or new.chair_reviewed_at is not null
       or new.chair_review_notes is not null then
      raise exception 'Officer reports must be created by the signed-in author as an unsubmitted draft';
    end if;

    new.created_at := now();
    new.updated_at := now();
    return new;
  end if;

  if tg_op = 'UPDATE' then
    if (select auth.uid()) is null
       or old.created_by is distinct from (select auth.uid())
       or new.created_by is distinct from old.created_by
       or new.id is distinct from old.id
       or new.vdc_id is distinct from old.vdc_id
       or new.created_member_id is distinct from old.created_member_id
       or new.created_role_code is distinct from old.created_role_code
       or new.confidentiality is distinct from old.confidentiality
       or new.status is distinct from old.status
       or new.submitted_at is distinct from old.submitted_at
       or new.secretary_reviewed_by is distinct from old.secretary_reviewed_by
       or new.secretary_reviewed_at is distinct from old.secretary_reviewed_at
       or new.secretary_review_notes is distinct from old.secretary_review_notes
       or new.chair_reviewed_by is distinct from old.chair_reviewed_by
       or new.chair_reviewed_at is distinct from old.chair_reviewed_at
       or new.chair_review_notes is distinct from old.chair_review_notes
       or new.created_at is distinct from old.created_at then
      raise exception 'Officer report identity, confidentiality and workflow fields may only be changed by the authorised workflow';
    end if;

    if old.status not in ('draft', 'needs_clarification')
       or new.status not in ('draft', 'needs_clarification') then
      raise exception 'Officer report content can only be edited while draft or awaiting clarification';
    end if;

    new.updated_at := now();
    return new;
  end if;

  raise exception 'Unsupported officer-report mutation operation: %', tg_op;
end;
$function$;

revoke all on function public.protect_vdc_officer_report_mutations()
  from public, anon, authenticated, service_role;

drop trigger if exists trg_protect_vdc_officer_report_mutations
  on public.vdc_officer_reports;

create trigger trg_protect_vdc_officer_report_mutations
before insert or update or delete on public.vdc_officer_reports
for each row execute function public.protect_vdc_officer_report_mutations();

-- Remove table-wide UPDATE. Authors may change only the six report-content fields.
revoke update on table public.vdc_officer_reports from public, anon, authenticated;

grant update (
  report_title,
  report_type,
  reporting_period_type,
  period_start,
  period_end,
  report_data
) on table public.vdc_officer_reports to authenticated;

comment on function public.protect_vdc_officer_report_mutations() is
  'Rejects direct officer-report changes to identity, confidentiality and workflow fields; allows authenticated authors to edit only report content while draft or awaiting clarification. Trusted postgres-owned workflow RPCs perform submission and review transitions.';
