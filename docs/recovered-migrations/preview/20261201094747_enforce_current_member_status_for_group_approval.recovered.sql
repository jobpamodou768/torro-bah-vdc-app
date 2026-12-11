-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261201094747
-- Ledger name: enforce_current_member_status_for_group_approval
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

create or replace function public.validate_vdc_group_member_scope()
returns trigger
language plpgsql
set search_path to ''
as $function$
declare
  group_vdc uuid;
  member_vdc uuid;
  member_status text;
begin
  select g.vdc_id into group_vdc
    from public.vdc_groups g
   where g.id = new.group_id;

  if group_vdc is null or group_vdc <> new.vdc_id then
    raise exception 'Group and membership VDC do not match';
  end if;

  if new.member_id is not null then
    select m.vdc_id, m.status
      into member_vdc, member_status
      from public.members m
     where m.id = new.member_id;

    if member_vdc is null or member_vdc <> new.vdc_id then
      raise exception 'Member and group VDC do not match';
    end if;

    if (tg_op = 'INSERT' or new.member_id is distinct from old.member_id)
       and member_status is distinct from 'approved' then
      raise exception 'Only approved VDC members can be assigned as formal group members';
    end if;
  end if;

  return new;
end;
$function$;

create or replace function public.decide_vdc_group_appointment(
  p_membership_id uuid,
  p_decision text,
  p_notes text default null
)
returns void
language plpgsql
security definer
set search_path to ''
as $function$
declare
  target_vdc uuid;
  submitting_user uuid;
  target_member_id uuid;
  member_status text;
begin
  if (select auth.uid()) is null then
    raise exception 'Authentication required';
  end if;

  if p_decision not in ('approved','rejected') then
    raise exception 'Invalid appointment decision';
  end if;

  if p_decision = 'rejected' and nullif(btrim(p_notes), '') is null then
    raise exception 'A written reason is required for rejection';
  end if;

  select vdc_id, appointed_by, member_id
    into target_vdc, submitting_user, target_member_id
    from public.vdc_group_members
   where id = p_membership_id and approval_status = 'pending'
   for update;

  if target_vdc is null then
    raise exception 'Pending appointment not found';
  end if;

  if submitting_user = (select auth.uid()) then
    raise exception 'You cannot approve or reject your own group appointment';
  end if;

  if not public.has_vdc_permission('approve_group_appointments', target_vdc) then
    raise exception 'You are not authorised to decide group appointments';
  end if;

  if p_decision = 'approved' and target_member_id is not null then
    select m.status into member_status
      from public.members m
     where m.id = target_member_id and m.vdc_id = target_vdc
     for share;

    if member_status is distinct from 'approved' then
      raise exception 'Only a currently approved VDC member can receive an approved group appointment';
    end if;
  end if;

  update public.vdc_group_members
     set approval_status = p_decision,
         approved_by = (select auth.uid()),
         approved_at = now(),
         approval_notes = case when p_decision = 'rejected' then btrim(p_notes) else null end
   where id = p_membership_id and approval_status = 'pending';
end;
$function$;

