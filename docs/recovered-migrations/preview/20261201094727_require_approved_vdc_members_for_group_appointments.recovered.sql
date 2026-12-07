-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261201094727
-- Ledger name: require_approved_vdc_members_for_group_appointments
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
  select g.vdc_id
    into group_vdc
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

    if member_status is distinct from 'approved' then
      raise exception 'Only approved VDC members can be assigned as formal group members';
    end if;
  end if;

  return new;
end;
$function$;

