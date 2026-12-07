-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130125844
-- Ledger name: support_multicurrency_transaction_submission_and_posting
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

begin;

create or replace function public.submit_financial_transaction(target_transaction_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_vdc uuid;
  v_creator uuid;
  v_officer uuid := auth.uid();
  v_status text;
  v_type text;
  v_account_type text;
  v_bank_id uuid;
  v_cashbook_id uuid;
  v_dest_type text;
  v_dest_bank uuid;
  v_dest_cashbook uuid;
  v_amount numeric;
  v_currency text;
  v_destination_amount numeric;
  v_destination_currency text;
  v_date date;
  v_description text;
  v_account_vdc uuid;
  v_active boolean;
  v_account_currency text;
begin
  if v_officer is null then
    raise exception 'Authentication required.';
  end if;

  select vdc_id, created_by, status, transaction_type, account_type,
         bank_account_id, cashbook_id, destination_account_type,
         destination_bank_account_id, destination_cashbook_id, amount,
         currency, destination_amount, destination_currency,
         transaction_date, description
    into v_vdc, v_creator, v_status, v_type, v_account_type,
         v_bank_id, v_cashbook_id, v_dest_type, v_dest_bank,
         v_dest_cashbook, v_amount, v_currency, v_destination_amount,
         v_destination_currency, v_date, v_description
  from public.financial_transactions
  where id = target_transaction_id
  for update;

  if not found then raise exception 'Transaction not found.'; end if;
  if v_creator <> v_officer then raise exception 'Only the transaction creator can submit it.'; end if;
  if v_status <> 'draft' then raise exception 'Only draft transactions can be submitted.'; end if;
  if not public.has_vdc_financial_permission(v_vdc, 'manage_finances') then
    raise exception 'You do not have permission to submit transactions.';
  end if;
  if v_amount is null or v_amount <= 0 or v_date is null
     or nullif(btrim(v_description), '') is null then
    raise exception 'Amount, transaction date and description are required.';
  end if;

  if v_account_type = 'bank' then
    select vdc_id, is_active, currency
      into v_account_vdc, v_active, v_account_currency
    from public.vdc_bank_accounts where id = v_bank_id for update;
  elsif v_account_type = 'cashbook' then
    select vdc_id, is_active, currency
      into v_account_vdc, v_active, v_account_currency
    from public.vdc_cashbooks where id = v_cashbook_id for update;
  else
    raise exception 'Invalid source account type.';
  end if;

  if not found or v_account_vdc <> v_vdc or v_active is distinct from true then
    raise exception 'Source account is missing, inactive or belongs to another VDC.';
  end if;
  if v_account_currency <> v_currency then
    raise exception 'Source account currency does not match the transaction.';
  end if;

  if v_type = 'transfer' then
    if v_destination_amount is null or v_destination_amount <= 0
       or v_destination_currency is null then
      raise exception 'Transfer destination amount and currency are required.';
    end if;

    if v_dest_type = 'bank' then
      select vdc_id, is_active, currency
        into v_account_vdc, v_active, v_account_currency
      from public.vdc_bank_accounts where id = v_dest_bank for update;
    elsif v_dest_type = 'cashbook' then
      select vdc_id, is_active, currency
        into v_account_vdc, v_active, v_account_currency
      from public.vdc_cashbooks where id = v_dest_cashbook for update;
    else
      raise exception 'Invalid destination account type.';
    end if;

    if not found or v_account_vdc <> v_vdc or v_active is distinct from true then
      raise exception 'Destination account is missing, inactive or belongs to another VDC.';
    end if;
    if v_account_currency <> v_destination_currency then
      raise exception 'Destination account currency does not match the transfer destination currency.';
    end if;
    if (v_account_type = 'bank' and v_dest_type = 'bank' and v_bank_id = v_dest_bank)
       or (v_account_type = 'cashbook' and v_dest_type = 'cashbook' and v_cashbook_id = v_dest_cashbook) then
      raise exception 'Source and destination accounts must differ.';
    end if;
  end if;

  update public.financial_transactions
  set status = 'pending_verification', updated_at = now()
  where id = target_transaction_id;

  return true;
end;
$$;

create or replace function public.post_financial_transaction(target_transaction_id uuid)
returns boolean
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_vdc_id uuid;
  v_creator uuid;
  v_officer uuid := auth.uid();
  v_status text;
  v_type text;
  v_account_type text;
  v_bank_id uuid;
  v_cashbook_id uuid;
  v_dest_type text;
  v_dest_bank_id uuid;
  v_dest_cashbook_id uuid;
  v_amount numeric;
  v_currency text;
  v_destination_amount numeric;
  v_destination_currency text;
  v_verifier uuid;
  v_approver uuid;
  v_account_vdc uuid;
  v_active boolean;
  v_account_currency text;
begin
  if v_officer is null then raise exception 'Authentication required.'; end if;

  select vdc_id, created_by, status, transaction_type, account_type,
         bank_account_id, cashbook_id, destination_account_type,
         destination_bank_account_id, destination_cashbook_id, amount,
         currency, destination_amount, destination_currency
    into v_vdc_id, v_creator, v_status, v_type, v_account_type,
         v_bank_id, v_cashbook_id, v_dest_type, v_dest_bank_id,
         v_dest_cashbook_id, v_amount, v_currency,
         v_destination_amount, v_destination_currency
  from public.financial_transactions
  where id = target_transaction_id
  for update;

  if not found then raise exception 'Transaction not found.'; end if;
  if v_status <> 'approved' then raise exception 'Only approved transactions can be posted.'; end if;
  if not public.has_vdc_financial_permission(v_vdc_id, 'manage_finances') then
    raise exception 'You do not have permission to post transactions.';
  end if;
  if v_creator = v_officer then raise exception 'The creator cannot post their own transaction.'; end if;

  select officer_id into v_verifier
  from public.financial_transaction_approvals
  where transaction_id = target_transaction_id
    and approval_stage = 'verification' and decision = 'verified';
  if not found then raise exception 'A verification record is required.'; end if;

  select officer_id into v_approver
  from public.financial_transaction_approvals
  where transaction_id = target_transaction_id
    and approval_stage = 'approval' and decision = 'approved';
  if not found then raise exception 'An approval record is required.'; end if;

  if v_officer in (v_verifier, v_approver) then
    raise exception 'The verifier or approver cannot post the same transaction.';
  end if;

  if v_account_type = 'bank' then
    select vdc_id, is_active, currency
      into v_account_vdc, v_active, v_account_currency
    from public.vdc_bank_accounts where id = v_bank_id for update;
  elsif v_account_type = 'cashbook' then
    select vdc_id, is_active, currency
      into v_account_vdc, v_active, v_account_currency
    from public.vdc_cashbooks where id = v_cashbook_id for update;
  else
    raise exception 'Invalid source account type.';
  end if;

  if not found or v_account_vdc <> v_vdc_id or v_active is distinct from true then
    raise exception 'Source account is missing, inactive or belongs to another VDC.';
  end if;
  if v_account_currency <> v_currency then
    raise exception 'Source account currency does not match the transaction.';
  end if;

  if v_type = 'transfer' then
    if v_destination_amount is null or v_destination_currency is null then
      raise exception 'Transfer destination amount and currency are required.';
    end if;

    if v_dest_type = 'bank' then
      select vdc_id, is_active, currency
        into v_account_vdc, v_active, v_account_currency
      from public.vdc_bank_accounts where id = v_dest_bank_id for update;
    elsif v_dest_type = 'cashbook' then
      select vdc_id, is_active, currency
        into v_account_vdc, v_active, v_account_currency
      from public.vdc_cashbooks where id = v_dest_cashbook_id for update;
    else
      raise exception 'Invalid destination account type.';
    end if;

    if not found or v_account_vdc <> v_vdc_id or v_active is distinct from true then
      raise exception 'Destination account is missing, inactive or belongs to another VDC.';
    end if;
    if v_account_currency <> v_destination_currency then
      raise exception 'Destination account currency does not match the transfer destination currency.';
    end if;
    if v_account_type = v_dest_type
       and ((v_account_type = 'bank' and v_bank_id = v_dest_bank_id)
         or (v_account_type = 'cashbook' and v_cashbook_id = v_dest_cashbook_id)) then
      raise exception 'Source and destination accounts must be different.';
    end if;
  end if;

  insert into public.financial_ledger_entries (
    transaction_id, vdc_id, entry_leg, account_type, bank_account_id,
    cashbook_id, movement_type, amount, currency, posted_by
  ) values (
    target_transaction_id, v_vdc_id, 'primary', v_account_type, v_bank_id,
    v_cashbook_id, case when v_type = 'income' then 'inflow' else 'outflow' end,
    v_amount, v_currency, v_officer
  );

  if v_type = 'transfer' then
    insert into public.financial_ledger_entries (
      transaction_id, vdc_id, entry_leg, account_type, bank_account_id,
      cashbook_id, movement_type, amount, currency, posted_by
    ) values (
      target_transaction_id, v_vdc_id, 'destination', v_dest_type,
      v_dest_bank_id, v_dest_cashbook_id, 'inflow',
      v_destination_amount, v_destination_currency, v_officer
    );
  end if;

  insert into public.financial_transaction_postings (transaction_id, vdc_id, posted_by)
  values (target_transaction_id, v_vdc_id, v_officer);

  update public.financial_transactions
  set status = 'posted', updated_at = now()
  where id = target_transaction_id;

  return true;
end;
$$;

commit;

