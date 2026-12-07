-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261204051903
-- Ledger name: refine_posting_eligibility_read_check
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

create or replace function public.can_post_financial_transaction(target_transaction_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  v_vdc_id uuid;
  v_creator uuid;
  v_status text;
  v_verifier uuid;
  v_approver uuid;
  v_officer uuid := (select auth.uid());
  v_is_assistant_treasurer boolean := false;
  v_treasurer_exists boolean := false;
  v_eligible_treasurer_exists boolean := false;
begin
  if v_officer is null then return false; end if;

  select t.vdc_id,t.created_by,t.status
    into v_vdc_id,v_creator,v_status
  from public.financial_transactions t
  where t.id=target_transaction_id;

  if not found or v_status<>'approved' then return false; end if;

  if not (
    public.has_vdc_financial_permission(v_vdc_id,'manage_finances')
    or public.has_vdc_financial_permission(v_vdc_id,'post_financial_transactions')
  ) then
    return false;
  end if;

  if exists (
    select 1 from public.financial_transaction_postings p
    where p.transaction_id=target_transaction_id
  ) then return false; end if;

  select a.officer_id into v_verifier
  from public.financial_transaction_approvals a
  where a.transaction_id=target_transaction_id
    and a.vdc_id=v_vdc_id
    and a.approval_stage='verification'
    and a.decision='verified'
  order by a.decision_date desc limit 1;
  if not found then return false; end if;

  select a.officer_id into v_approver
  from public.financial_transaction_approvals a
  where a.transaction_id=target_transaction_id
    and a.vdc_id=v_vdc_id
    and a.approval_stage='approval'
    and a.decision='approved'
  order by a.decision_date desc limit 1;
  if not found then return false; end if;

  if v_officer=v_creator or v_officer=v_verifier or v_officer=v_approver then
    return false;
  end if;

  select exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id=ua.member_id and m.user_id=ua.id
    join public.member_role_assignments a on a.member_id=m.id and a.vdc_id=m.vdc_id
      and a.is_active=true and a.start_date<=current_date
      and (a.end_date is null or a.end_date>=current_date)
    join public.roles r on r.id=a.role_id and r.is_active=true
    where ua.id=v_officer and ua.account_status='active'
      and m.status='approved' and m.vdc_id=v_vdc_id
      and r.role_code='assistant_treasurer'
  ) and public.has_vdc_financial_permission(v_vdc_id,'post_financial_transactions')
  into v_is_assistant_treasurer;

  if v_is_assistant_treasurer then
    select exists (
      select 1
      from public.user_accounts ua
      join public.members m on m.id=ua.member_id and m.user_id=ua.id
      join public.member_role_assignments a on a.member_id=m.id and a.vdc_id=m.vdc_id
        and a.is_active=true and a.start_date<=current_date
        and (a.end_date is null or a.end_date>=current_date)
      join public.roles r on r.id=a.role_id and r.is_active=true
      where ua.account_status='active' and m.status='approved'
        and m.vdc_id=v_vdc_id and r.role_code='treasurer'
    ) into v_treasurer_exists;
    if not v_treasurer_exists then return false; end if;

    select exists (
      select 1
      from public.user_accounts ua
      join public.members m on m.id=ua.member_id and m.user_id=ua.id
      join public.member_role_assignments a on a.member_id=m.id and a.vdc_id=m.vdc_id
        and a.is_active=true and a.start_date<=current_date
        and (a.end_date is null or a.end_date>=current_date)
      join public.roles r on r.id=a.role_id and r.is_active=true
      where ua.account_status='active' and m.status='approved'
        and m.vdc_id=v_vdc_id and r.role_code='treasurer'
        and ua.id is distinct from v_creator
        and ua.id is distinct from v_verifier
        and ua.id is distinct from v_approver
    ) into v_eligible_treasurer_exists;

    return not v_eligible_treasurer_exists;
  end if;

  return public.has_vdc_financial_permission(v_vdc_id,'manage_finances');
end;
$function$;

revoke all on function public.can_post_financial_transaction(uuid) from public,anon;
grant execute on function public.can_post_financial_transaction(uuid) to authenticated,service_role;

