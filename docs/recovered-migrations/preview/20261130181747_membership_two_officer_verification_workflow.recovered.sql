-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130181747
-- Ledger name: membership_two_officer_verification_workflow
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

-- Allow a VDC Secretary General to register an applicant who does not yet have an app login.
alter table public.membership_applications
  add column if not exists submitted_by uuid references auth.users(id);
alter table public.membership_applications
  alter column applicant_user_id drop not null;

-- The submitter is always recorded; applicant_user_id is optional for assisted registration.
alter table public.membership_applications
  add constraint membership_applications_submitter_required
  check (submitted_by is not null or applicant_user_id is not null);

drop policy if exists membership_applications_scoped_select on public.membership_applications;
drop policy if exists membership_applications_scoped_insert on public.membership_applications;
drop policy if exists membership_applications_scoped_update on public.membership_applications;

create policy membership_applications_scoped_select on public.membership_applications
for select to authenticated
using (
  applicant_user_id = (select auth.uid())
  or submitted_by = (select auth.uid())
  or public.has_vdc_permission('manage_members', vdc_id)
  or public.has_vdc_permission('approve_members', vdc_id)
);

create policy membership_applications_scoped_insert on public.membership_applications
for insert to authenticated
with check (
  submitted_by = (select auth.uid())
  and application_status = 'pending'
  and vdc_id is not null
  and (
    applicant_user_id = (select auth.uid())
    or (
      applicant_user_id is null
      and public.has_vdc_permission('manage_members', vdc_id)
    )
  )
);

-- Decisions can only be recorded through this validated RPC.
drop policy if exists membership_verifications_secretary_insert on public.membership_verifications;
drop policy if exists membership_verifications_chairperson_insert on public.membership_verifications;

create or replace function public.record_membership_verification(
  p_application_id uuid,
  p_decision text,
  p_comments text default null
)
returns text
language plpgsql
security definer
set search_path = ''
as $$
declare
  target_vdc uuid;
  secretary_role boolean;
  chairperson_role boolean;
  selected_officer_role text;
  resulting_status text;
begin
  if auth.uid() is null then
    raise exception 'Sign-in required';
  end if;
  if p_decision not in ('approved','rejected') then
    raise exception 'Decision must be approved or rejected';
  end if;
  if p_decision = 'rejected' and nullif(btrim(coalesce(p_comments,'')), '') is null then
    raise exception 'A written reason is required when rejecting an application';
  end if;

  select vdc_id into target_vdc
  from public.membership_applications
  where id = p_application_id and application_status = 'pending';

  if target_vdc is null then
    raise exception 'Pending membership application not found';
  end if;

  secretary_role := public.has_vdc_role('secretary_general', target_vdc);
  chairperson_role := public.has_vdc_role('chairperson', target_vdc);

  if secretary_role and chairperson_role then
    raise exception 'Separate Secretary General and Chairperson accounts are required for verification';
  elsif secretary_role then
    selected_officer_role := 'secretary';
  elsif chairperson_role then
    selected_officer_role := 'chairperson';
  else
    raise exception 'You are not authorised to verify membership applications for this VDC';
  end if;

  insert into public.membership_verifications
    (application_id, officer_role, decision, comments, verified_by, verification_method)
  values
    (p_application_id, selected_officer_role, p_decision, nullif(btrim(p_comments),''), auth.uid(), 'in_app');

  if p_decision = 'rejected' then
    update public.membership_applications
    set application_status = 'rejected',
        rejection_reason = nullif(btrim(p_comments),''),
        reviewed_by = auth.uid(),
        reviewed_at = now(),
        decision_date = now()
    where id = p_application_id and application_status = 'pending';
  elsif exists (
    select 1
    from public.membership_verifications s
    join public.membership_verifications c
      on c.application_id = s.application_id
     and c.verified_by <> s.verified_by
    where s.application_id = p_application_id
      and s.officer_role = 'secretary' and s.decision = 'approved'
      and c.officer_role = 'chairperson' and c.decision = 'approved'
  ) then
    update public.membership_applications
    set application_status = 'approved',
        reviewed_by = auth.uid(),
        reviewed_at = now(),
        decision_date = now()
    where id = p_application_id and application_status = 'pending';
  end if;

  select application_status into resulting_status
  from public.membership_applications where id = p_application_id;

  return resulting_status;
end;
$$;

revoke all on function public.record_membership_verification(uuid,text,text) from public;
grant execute on function public.record_membership_verification(uuid,text,text) to authenticated;

