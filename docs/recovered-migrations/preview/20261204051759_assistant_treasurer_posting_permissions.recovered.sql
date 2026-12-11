-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261204051759
-- Ledger name: assistant_treasurer_posting_permissions
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- REDACTED: fixed identifiers and/or personal membership details replaced with placeholders.
-- This redacted copy is intentionally NOT executable; consult the secured hosted ledger for controlled review.

insert into public.roles (role_code, role_name, description, is_active)
values ('assistant_treasurer','Assistant Treasurer',
'Supports the Treasurer, monitors VDC financial records and posts approved transactions only when every active Treasurer is disqualified from posting that transaction. Cannot prepare, verify, approve, reject, administer or audit transactions.',true)
on conflict (role_code) do update
set role_name=excluded.role_name, description=excluded.description, is_active=true;

insert into public.permissions (permission_code, permission_name, description)
values ('post_financial_transactions','Post Approved Financial Transactions',
'Allows the specifically appointed Assistant Treasurer to post an approved transaction only when all active Treasurers are disqualified from posting it, and only when the Assistant Treasurer is not its creator, verifier or approver.')
on conflict (permission_code) do update
set permission_name=excluded.permission_name, description=excluded.description;

delete from public.role_permissions rp
using public.roles r, public.permissions p
where rp.role_id=r.id and rp.permission_id=p.id
  and r.role_code='assistant_treasurer'
  and p.permission_code not in ('view_finances','view_reports','post_financial_transactions');

insert into public.role_permissions(role_id,permission_id)
select r.id,p.id
from public.roles r join public.permissions p
  on p.permission_code in ('view_finances','view_reports','post_financial_transactions')
where r.role_code='assistant_treasurer'
on conflict(role_id,permission_id) do nothing;

do $$
declare v_member_count integer;
begin
  select count(*) into v_member_count
  from public.members m
  join public.user_accounts ua on ua.member_id=m.id and ua.id=m.user_id
  where m.membership_id='[REDACTED_MEMBERSHIP_NUMBER]'
    and m.vdc_id='[REDACTED_VDC_UUID]'::uuid
    and m.status='approved' and ua.account_status='active';
  if v_member_count<>1 then
    raise exception 'Preview appointment stopped: [REDACTED_MEMBERSHIP_NUMBER] must resolve to exactly one approved member with an active linked account.';
  end if;
end $$;

insert into public.member_role_assignments
  (member_id,role_id,start_date,end_date,is_active,vdc_id,notes)
select m.id,r.id,current_date,null,true,m.vdc_id,
 'Preview-only Assistant Treasurer appointment authorised for system testing on 2026-12-04. This assignment grants no authority in the Main Supabase project or outside Preview.'
from public.members m
join public.user_accounts ua on ua.member_id=m.id and ua.id=m.user_id
join public.roles r on r.role_code='assistant_treasurer' and r.is_active=true
where m.membership_id='[REDACTED_MEMBERSHIP_NUMBER]'
  and m.vdc_id='[REDACTED_VDC_UUID]'::uuid
  and m.status='approved' and ua.account_status='active'
  and not exists (
    select 1 from public.member_role_assignments existing
    where existing.member_id=m.id and existing.role_id=r.id
      and existing.vdc_id=m.vdc_id and existing.is_active=true
      and (existing.end_date is null or existing.end_date>=current_date)
  );

drop policy if exists financial_transactions_view on public.financial_transactions;
create policy financial_transactions_view on public.financial_transactions
for select to authenticated using (
  created_by=(select auth.uid())
  or public.has_vdc_financial_permission(vdc_id,'manage_finances')
  or public.has_vdc_financial_permission(vdc_id,'view_finances')
  or public.has_vdc_financial_permission(vdc_id,'verify_payments')
  or public.has_vdc_financial_permission(vdc_id,'approve_payments')
  or public.has_vdc_financial_permission(vdc_id,'reject_payments')
  or public.has_vdc_financial_permission(vdc_id,'audit_records')
);

drop policy if exists financial_transaction_approvals_view on public.financial_transaction_approvals;
create policy financial_transaction_approvals_view on public.financial_transaction_approvals
for select to authenticated using (
  exists (select 1 from public.financial_transactions t
    where t.id=financial_transaction_approvals.transaction_id
      and t.vdc_id=financial_transaction_approvals.vdc_id
      and t.created_by=(select auth.uid()))
  or public.has_vdc_financial_permission(vdc_id,'manage_finances')
  or public.has_vdc_financial_permission(vdc_id,'view_finances')
  or public.has_vdc_financial_permission(vdc_id,'verify_payments')
  or public.has_vdc_financial_permission(vdc_id,'approve_payments')
  or public.has_vdc_financial_permission(vdc_id,'reject_payments')
  or public.has_vdc_financial_permission(vdc_id,'audit_records')
);

drop policy if exists financial_ledger_entries_view on public.financial_ledger_entries;
create policy financial_ledger_entries_view on public.financial_ledger_entries
for select to authenticated using (
  public.has_vdc_financial_permission(vdc_id,'manage_finances')
  or public.has_vdc_financial_permission(vdc_id,'view_finances')
  or public.has_vdc_financial_permission(vdc_id,'audit_records')
  or exists (select 1 from public.financial_transactions t
    where t.id=financial_ledger_entries.transaction_id
      and t.vdc_id=financial_ledger_entries.vdc_id
      and t.created_by=(select auth.uid()))
);

drop policy if exists financial_transaction_postings_view on public.financial_transaction_postings;
create policy financial_transaction_postings_view on public.financial_transaction_postings
for select to authenticated using (
  public.has_vdc_financial_permission(vdc_id,'manage_finances')
  or public.has_vdc_financial_permission(vdc_id,'view_finances')
  or public.has_vdc_financial_permission(vdc_id,'audit_records')
  or public.has_vdc_financial_permission(vdc_id,'approve_payments')
  or public.has_vdc_financial_permission(vdc_id,'reject_payments')
  or exists (select 1 from public.financial_transactions t
    where t.id=financial_transaction_postings.transaction_id
      and t.vdc_id=financial_transaction_postings.vdc_id
      and t.created_by=(select auth.uid()))
);

drop policy if exists payment_requests_view on public.financial_payment_requests;
create policy payment_requests_view on public.financial_payment_requests
for select to authenticated using (
  public.has_vdc_financial_permission(vdc_id,'manage_finances')
  or public.has_vdc_financial_permission(vdc_id,'view_finances')
  or public.has_vdc_financial_permission(vdc_id,'verify_payments')
  or public.has_vdc_financial_permission(vdc_id,'approve_payments')
  or public.has_vdc_financial_permission(vdc_id,'audit_records')
);

drop policy if exists financial_approvals_view on public.financial_approvals;
create policy financial_approvals_view on public.financial_approvals
for select to authenticated using (
  public.has_vdc_financial_permission(vdc_id,'manage_finances')
  or public.has_vdc_financial_permission(vdc_id,'view_finances')
  or public.has_vdc_financial_permission(vdc_id,'verify_payments')
  or public.has_vdc_financial_permission(vdc_id,'approve_payments')
  or public.has_vdc_financial_permission(vdc_id,'audit_records')
);

drop policy if exists financial_transaction_receipts_view on public.financial_transaction_action_receipts;
create policy financial_transaction_receipts_view on public.financial_transaction_action_receipts
for select to authenticated using (
  actor_user_id=(select auth.uid()) or recipient_user_id=(select auth.uid())
  or public.has_vdc_financial_permission(vdc_id,'manage_finances')
  or public.has_vdc_financial_permission(vdc_id,'view_finances')
  or public.has_vdc_financial_permission(vdc_id,'verify_payments')
  or public.has_vdc_financial_permission(vdc_id,'approve_payments')
  or public.has_vdc_financial_permission(vdc_id,'reject_payments')
  or public.has_vdc_financial_permission(vdc_id,'audit_records')
);

drop policy if exists financial_action_receipts_read on public.financial_action_receipts;
create policy financial_action_receipts_read on public.financial_action_receipts
for select to authenticated using (
  actor_user_id=(select auth.uid()) or recipient_user_id=(select auth.uid())
  or public.has_vdc_financial_permission(vdc_id,'manage_finances')
  or public.has_vdc_financial_permission(vdc_id,'view_finances')
  or public.has_vdc_financial_permission(vdc_id,'approve_payments')
  or public.has_vdc_financial_permission(vdc_id,'audit_records')
);

create or replace function public.get_financial_account_labels(target_vdc_id uuid)
returns table(account_type text,account_id uuid,account_label text,institution_label text,currency text,is_active boolean,purpose text)
language plpgsql stable security definer set search_path to ''
as $function$
begin
  if (select auth.uid()) is null or not (
    public.has_vdc_financial_permission(target_vdc_id,'manage_finances')
    or public.has_vdc_financial_permission(target_vdc_id,'view_finances')
    or public.has_vdc_financial_permission(target_vdc_id,'audit_records')
    or public.has_vdc_financial_permission(target_vdc_id,'approve_payments')
    or public.has_vdc_financial_permission(target_vdc_id,'reject_payments')
  ) then
    raise exception 'You are not authorised to view financial account references.' using errcode='42501';
  end if;
  return query
    select 'bank'::text,b.id,b.account_name,b.bank_name,b.currency,b.is_active,null::text
    from public.vdc_bank_accounts b where b.vdc_id=target_vdc_id
    union all
    select 'cashbook'::text,c.id,c.cashbook_name,null::text,c.currency,c.is_active,c.purpose
    from public.vdc_cashbooks c where c.vdc_id=target_vdc_id;
end;
$function$;

create or replace function public.get_financial_actor_labels(target_vdc_id uuid,target_user_ids uuid[])
returns table(user_id uuid,full_name text,role_names text)
language plpgsql security definer set search_path to ''
as $function$
declare finance_reviewer boolean;
begin
  if (select auth.uid()) is null then raise exception 'Sign-in required'; end if;
  finance_reviewer:=coalesce(
    public.has_vdc_financial_permission(target_vdc_id,'manage_finances')
    or public.has_vdc_financial_permission(target_vdc_id,'view_finances')
    or public.has_vdc_financial_permission(target_vdc_id,'verify_payments')
    or public.has_vdc_financial_permission(target_vdc_id,'approve_payments')
    or public.has_vdc_financial_permission(target_vdc_id,'reject_payments')
    or public.has_vdc_financial_permission(target_vdc_id,'audit_records'),false
  );
  if not finance_reviewer and not exists (
    select 1 from public.financial_action_receipts r
    where r.vdc_id=target_vdc_id
      and (r.actor_user_id=(select auth.uid()) or r.recipient_user_id=(select auth.uid()))
      and (r.actor_user_id=any(coalesce(target_user_ids,array[]::uuid[]))
        or r.recipient_user_id=any(coalesce(target_user_ids,array[]::uuid[])))
  ) then raise exception 'Not authorised to view financial actor details for this VDC'; end if;
  return query
  with allowed_users as (
    select unnest(coalesce(target_user_ids,array[]::uuid[])) as id where finance_reviewer
    union
    select r.actor_user_id from public.financial_action_receipts r
    where not finance_reviewer and r.vdc_id=target_vdc_id
      and (r.actor_user_id=(select auth.uid()) or r.recipient_user_id=(select auth.uid()))
      and r.actor_user_id=any(coalesce(target_user_ids,array[]::uuid[]))
    union
    select r.recipient_user_id from public.financial_action_receipts r
    where not finance_reviewer and r.vdc_id=target_vdc_id
      and (r.actor_user_id=(select auth.uid()) or r.recipient_user_id=(select auth.uid()))
      and r.recipient_user_id=any(coalesce(target_user_ids,array[]::uuid[]))
  )
  select m.user_id,m.full_name,
    coalesce(string_agg(distinct ro.role_name,', ' order by ro.role_name),'VDC role not available')
  from public.members m
  left join public.member_role_assignments a on a.member_id=m.id and a.vdc_id=m.vdc_id
    and a.is_active=true and (a.end_date is null or a.end_date>=current_date)
  left join public.roles ro on ro.id=a.role_id and ro.is_active=true
  where m.vdc_id=target_vdc_id
    and m.user_id in (select allowed_users.id from allowed_users)
    and m.user_id=any(coalesce(target_user_ids,array[]::uuid[]))
  group by m.user_id,m.full_name;
end;
$function$;

create or replace function public.can_post_financial_transaction(target_transaction_id uuid)
returns boolean language plpgsql security definer set search_path to ''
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
  select t.vdc_id,t.created_by,t.status into v_vdc_id,v_creator,v_status
  from public.financial_transactions t where t.id=target_transaction_id for update;
  if not found or v_status<>'approved' then return false; end if;
  if exists (select 1 from public.financial_transaction_postings p where p.transaction_id=target_transaction_id) then return false; end if;

  select a.officer_id into v_verifier
  from public.financial_transaction_approvals a
  where a.transaction_id=target_transaction_id and a.vdc_id=v_vdc_id
    and a.approval_stage='verification' and a.decision='verified'
  order by a.decision_date desc limit 1;
  if not found then return false; end if;

  select a.officer_id into v_approver
  from public.financial_transaction_approvals a
  where a.transaction_id=target_transaction_id and a.vdc_id=v_vdc_id
    and a.approval_stage='approval' and a.decision='approved'
  order by a.decision_date desc limit 1;
  if not found then return false; end if;

  if v_officer=v_creator or v_officer=v_verifier or v_officer=v_approver then return false; end if;

  select exists (
    select 1 from public.user_accounts ua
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
      select 1 from public.user_accounts ua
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
      select 1 from public.user_accounts ua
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

create or replace function public.post_financial_transaction(target_transaction_id uuid)
returns boolean language plpgsql security definer set search_path to ''
as $function$
declare
  v_vdc_id uuid; v_creator uuid; v_officer uuid := (select auth.uid());
  v_status text; v_type text; v_account_type text; v_bank_id uuid; v_cashbook_id uuid;
  v_dest_type text; v_dest_bank_id uuid; v_dest_cashbook_id uuid;
  v_amount numeric; v_currency text; v_destination_amount numeric; v_destination_currency text;
  v_verifier uuid; v_approver uuid; v_account_vdc uuid; v_active boolean; v_account_currency text;
begin
  if v_officer is null then raise exception 'Authentication required.'; end if;

  select t.vdc_id,t.created_by,t.status,t.transaction_type,t.account_type,
    t.bank_account_id,t.cashbook_id,t.destination_account_type,
    t.destination_bank_account_id,t.destination_cashbook_id,t.amount,
    t.currency,t.destination_amount,t.destination_currency
  into v_vdc_id,v_creator,v_status,v_type,v_account_type,v_bank_id,v_cashbook_id,
    v_dest_type,v_dest_bank_id,v_dest_cashbook_id,v_amount,v_currency,
    v_destination_amount,v_destination_currency
  from public.financial_transactions t where t.id=target_transaction_id for update;

  if not found then raise exception 'Transaction not found.'; end if;
  if v_status<>'approved' then raise exception 'Only approved transactions can be posted.'; end if;
  if exists (select 1 from public.financial_transaction_postings p where p.transaction_id=target_transaction_id) then
    raise exception 'This transaction already has a posting record.';
  end if;
  if not public.can_post_financial_transaction(target_transaction_id) then
    raise exception 'You are not eligible to post this transaction. The creator, verifier and approver are disqualified; the Assistant Treasurer may act only when every active Treasurer is disqualified.';
  end if;
  if v_creator=v_officer then raise exception 'The creator cannot post their own transaction.'; end if;

  select a.officer_id into v_verifier
  from public.financial_transaction_approvals a
  where a.transaction_id=target_transaction_id and a.vdc_id=v_vdc_id
    and a.approval_stage='verification' and a.decision='verified'
  order by a.decision_date desc limit 1;
  if not found then raise exception 'A verification record is required.'; end if;

  select a.officer_id into v_approver
  from public.financial_transaction_approvals a
  where a.transaction_id=target_transaction_id and a.vdc_id=v_vdc_id
    and a.approval_stage='approval' and a.decision='approved'
  order by a.decision_date desc limit 1;
  if not found then raise exception 'An approval record is required.'; end if;

  if v_officer=v_verifier or v_officer=v_approver then
    raise exception 'The verifier or approver cannot post the same transaction.';
  end if;

  perform 1 from public.vdc_enabled_currencies ec
  where ec.vdc_id=v_vdc_id and ec.currency_code=v_currency and ec.is_enabled=true for share;
  if not found then raise exception 'Transaction currency is not enabled for this VDC.'; end if;

  if v_type='transfer' then
    perform 1 from public.vdc_enabled_currencies ec
    where ec.vdc_id=v_vdc_id and ec.currency_code=v_destination_currency and ec.is_enabled=true for share;
    if not found then raise exception 'Destination currency is not enabled for this VDC.'; end if;
  end if;

  if v_account_type='bank' then
    select b.vdc_id,b.is_active,b.currency into v_account_vdc,v_active,v_account_currency
    from public.vdc_bank_accounts b where b.id=v_bank_id for update;
  elsif v_account_type='cashbook' then
    select c.vdc_id,c.is_active,c.currency into v_account_vdc,v_active,v_account_currency
    from public.vdc_cashbooks c where c.id=v_cashbook_id for update;
  else raise exception 'Invalid source account type.';
  end if;
  if not found or v_account_vdc<>v_vdc_id or v_active is distinct from true then
    raise exception 'Source account is missing, inactive or belongs to another VDC.';
  end if;
  if v_account_currency<>v_currency then raise exception 'Source account currency does not match the transaction.'; end if;

  if v_type='transfer' then
    if v_destination_amount is null or v_destination_currency is null then
      raise exception 'Transfer destination amount and currency are required.';
    end if;
    if v_dest_type='bank' then
      select b.vdc_id,b.is_active,b.currency into v_account_vdc,v_active,v_account_currency
      from public.vdc_bank_accounts b where b.id=v_dest_bank_id for update;
    elsif v_dest_type='cashbook' then
      select c.vdc_id,c.is_active,c.currency into v_account_vdc,v_active,v_account_currency
      from public.vdc_cashbooks c where c.id=v_dest_cashbook_id for update;
    else raise exception 'Invalid destination account type.';
    end if;
    if not found or v_account_vdc<>v_vdc_id or v_active is distinct from true then
      raise exception 'Destination account is missing, inactive or belongs to another VDC.';
    end if;
    if v_account_currency<>v_destination_currency then
      raise exception 'Destination account currency does not match the transfer destination currency.';
    end if;
    if v_account_type=v_dest_type and (
      (v_account_type='bank' and v_bank_id=v_dest_bank_id)
      or (v_account_type='cashbook' and v_cashbook_id=v_dest_cashbook_id)
    ) then raise exception 'Source and destination accounts must be different.'; end if;
  end if;

  insert into public.financial_ledger_entries
    (transaction_id,vdc_id,entry_leg,account_type,bank_account_id,cashbook_id,movement_type,amount,currency,posted_by)
  values (target_transaction_id,v_vdc_id,'primary',v_account_type,v_bank_id,v_cashbook_id,
    case when v_type='income' then 'inflow' else 'outflow' end,v_amount,v_currency,v_officer);

  if v_type='transfer' then
    insert into public.financial_ledger_entries
      (transaction_id,vdc_id,entry_leg,account_type,bank_account_id,cashbook_id,movement_type,amount,currency,posted_by)
    values (target_transaction_id,v_vdc_id,'destination',v_dest_type,v_dest_bank_id,v_dest_cashbook_id,
      'inflow',v_destination_amount,v_destination_currency,v_officer);
  end if;

  insert into public.financial_transaction_postings(transaction_id,vdc_id,posted_by)
  values (target_transaction_id,v_vdc_id,v_officer);

  update public.financial_transactions set status='posted',updated_at=now()
  where id=target_transaction_id;
  return true;
end;
$function$;

revoke all on function public.post_financial_transaction(uuid) from public,anon;
grant execute on function public.post_financial_transaction(uuid) to authenticated,service_role;

revoke insert,update,delete,truncate
on public.financial_ledger_entries,public.financial_transaction_postings
from authenticated,anon;

