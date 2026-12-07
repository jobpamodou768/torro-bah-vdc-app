-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261201022857
-- Ledger name: secure_membership_card_history_access
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

revoke select on public.membership_card_issues from authenticated;
drop policy if exists membership_card_issues_authorised_read on public.membership_card_issues;

create or replace function public.get_vdc_membership_card_history(target_member_id uuid)
returns table (
  issue_id uuid,
  card_serial text,
  card_status text,
  issued_at timestamptz,
  issued_by uuid,
  issue_reason text
)
language plpgsql
stable
security definer
set search_path = ''
as $$
declare target_vdc uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  select m.vdc_id into target_vdc from public.members m where m.id=target_member_id;
  if target_vdc is null then raise exception 'Member record not found'; end if;
  if not (public.has_vdc_permission('manage_members',target_vdc) or public.has_vdc_permission('audit_records',target_vdc)) then
    raise exception 'You do not have permission to view membership card history';
  end if;
  return query
    select ci.id,ci.card_serial,ci.status,ci.issued_at,ci.issued_by,ci.issue_reason
      from public.membership_card_issues ci
     where ci.member_id=target_member_id and ci.vdc_id=target_vdc
     order by ci.issued_at desc;
end;
$$;
revoke all on function public.get_vdc_membership_card_history(uuid) from public,anon;
grant execute on function public.get_vdc_membership_card_history(uuid) to authenticated;

