-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261201033014
-- Ledger name: harden_membership_verification_authorization
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

create or replace function public.record_membership_verification(
  p_application_id uuid,
  p_decision text,
  p_comments text default null
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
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

  if p_decision = 'rejected'
     and nullif(btrim(coalesce(p_comments,'')), '') is null then
    raise exception 'A written reason is required when rejecting an application';
  end if;

  select vdc_id
    into target_vdc
  from public.membership_applications
  where id = p_application_id
    and application_status = 'pending'
  for update;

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

  if not public.has_vdc_permission('approve_members', target_vdc) then
    raise exception 'Your account does not have the approve_members permission for this VDC';
  end if;

  insert into public.membership_verifications
    (application_id, officer_role, decision, comments, verified_by, verification_method)
  values
    (p_application_id, selected_officer_role, p_decision,
     nullif(btrim(p_comments),''), auth.uid(), 'in_app');

  if p_decision = 'rejected' then
    update public.membership_applications
    set application_status = 'rejected',
        rejection_reason = nullif(btrim(p_comments),''),
        reviewed_by = auth.uid(),
        reviewed_at = now(),
        decision_date = now()
    where id = p_application_id
      and application_status = 'pending';

  elsif exists (
    select 1
    from public.membership_verifications s
    join public.membership_verifications c
      on c.application_id = s.application_id
     and c.verified_by <> s.verified_by
    where s.application_id = p_application_id
      and s.officer_role = 'secretary'
      and s.decision = 'approved'
      and c.officer_role = 'chairperson'
      and c.decision = 'approved'
  ) then
    update public.membership_applications
    set application_status = 'approved',
        reviewed_by = auth.uid(),
        reviewed_at = now(),
        decision_date = now()
    where id = p_application_id
      and application_status = 'pending';
  end if;

  select application_status
    into resulting_status
  from public.membership_applications
  where id = p_application_id;

  return resulting_status;
end;
$function$;

revoke all on function public.record_membership_verification(uuid,text,text) from public, anon;
grant execute on function public.record_membership_verification(uuid,text,text) to authenticated;

