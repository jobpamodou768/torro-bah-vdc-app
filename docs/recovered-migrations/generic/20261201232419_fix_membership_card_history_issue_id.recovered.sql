-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: generic (epijlomphuouyrucwcqg)
-- Ledger version: 20261201232419
-- Ledger name: fix_membership_card_history_issue_id
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
drop function if exists public.get_vdc_membership_card_history(uuid);
create function public.get_vdc_membership_card_history(target_member_id uuid)
returns table(issue_id uuid, card_serial text, card_status text, issued_at timestamptz, issue_reason text)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_vdc_id uuid;
begin
  if (select auth.uid()) is null then
    raise exception 'Authentication required';
  end if;

  select m.vdc_id into v_vdc_id
  from public.members m
  where m.id = target_member_id;

  if v_vdc_id is null
     or not public.has_vdc_permission('issue_membership_cards', v_vdc_id) then
    raise exception 'You do not have permission to view this card history';
  end if;

  return query
  select c.id, c.card_serial, c.card_status, c.issued_at, c.issue_reason
  from public.vdc_membership_cards c
  where c.member_id = target_member_id
    and c.vdc_id = v_vdc_id
  order by c.issued_at desc;
end;
$function$;

revoke all on function public.get_vdc_membership_card_history(uuid) from public, anon;
grant execute on function public.get_vdc_membership_card_history(uuid) to authenticated;
