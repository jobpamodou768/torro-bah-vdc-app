-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130131612
-- Ledger name: 20261130190000_financial_transaction_action_receipts
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- Immutable audit receipts for the financial transaction workflow.
-- Separate from payment-request receipts because transactions have their own lifecycle.
create table if not exists public.financial_transaction_action_receipts (
  id uuid primary key default gen_random_uuid(),
  receipt_number text not null unique,
  transaction_id uuid not null,
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  event_type text not null check (event_type in (
    'transaction_created','transaction_submitted','verification_completed',
    'approval_completed','transaction_rejected','transaction_posted'
  )),
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  recipient_user_id uuid references auth.users(id) on delete restrict,
  action_decision text,
  action_comments text,
  transaction_snapshot jsonb not null,
  created_at timestamptz not null default now(),
  constraint financial_transaction_receipts_transaction_fkey
    foreign key (transaction_id, vdc_id)
    references public.financial_transactions(id, vdc_id) on delete restrict
);

create index if not exists financial_transaction_receipts_actor_idx
  on public.financial_transaction_action_receipts(vdc_id, actor_user_id, created_at desc);
create index if not exists financial_transaction_receipts_recipient_idx
  on public.financial_transaction_action_receipts(vdc_id, recipient_user_id, created_at desc);
create index if not exists financial_transaction_receipts_transaction_idx
  on public.financial_transaction_action_receipts(transaction_id, created_at);

alter table public.financial_transaction_action_receipts enable row level security;
revoke all on public.financial_transaction_action_receipts from anon, public;
revoke insert, update, delete, truncate, references, trigger
  on public.financial_transaction_action_receipts from authenticated;
grant select on public.financial_transaction_action_receipts to authenticated;

drop policy if exists financial_transaction_receipts_view on public.financial_transaction_action_receipts;
create policy financial_transaction_receipts_view
on public.financial_transaction_action_receipts
for select to authenticated
using (
  actor_user_id = (select auth.uid())
  or recipient_user_id = (select auth.uid())
  or public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  or public.has_vdc_financial_permission(vdc_id, 'verify_payments')
  or public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  or public.has_vdc_financial_permission(vdc_id, 'reject_payments')
  or public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

create or replace function public.write_financial_transaction_receipt(
  target_transaction_id uuid,
  target_event_type text,
  target_decision text default null,
  target_comments text default null
) returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_tx public.financial_transactions%rowtype;
  v_actor uuid := auth.uid();
begin
  if v_actor is null then
    raise exception 'Authenticated actor is required to record a transaction receipt.';
  end if;
  if target_event_type not in (
    'transaction_created','transaction_submitted','verification_completed',
    'approval_completed','transaction_rejected','transaction_posted'
  ) then
    raise exception 'Invalid financial transaction receipt event.';
  end if;

  select * into v_tx
  from public.financial_transactions
  where id = target_transaction_id
  for share;

  if not found then
    raise exception 'Financial transaction not found for receipt.';
  end if;

  insert into public.financial_transaction_action_receipts (
    receipt_number, transaction_id, vdc_id, event_type,
    actor_user_id, recipient_user_id, action_decision,
    action_comments, transaction_snapshot
  ) values (
    'TB-TXN-' || to_char(clock_timestamp() at time zone 'UTC','YYYYMMDDHH24MISSMS')
      || '-' || upper(substr(replace(gen_random_uuid()::text,'-',''),1,8)),
    v_tx.id, v_tx.vdc_id, target_event_type,
    v_actor, v_tx.created_by, target_decision,
    nullif(btrim(target_comments), ''),
    to_jsonb(v_tx)
  );
end;
$$;

revoke all on function public.write_financial_transaction_receipt(uuid,text,text,text) from public, anon, authenticated;

create or replace function public.capture_financial_transaction_created_receipt()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  perform public.write_financial_transaction_receipt(new.id, 'transaction_created', 'draft', null);
  return new;
end;
$$;

create or replace function public.capture_financial_transaction_status_receipt()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event text;
begin
  if old.status is distinct from new.status then
    v_event := case
      when old.status = 'draft' and new.status = 'pending_verification' then 'transaction_submitted'
      when old.status = 'approved' and new.status = 'posted' then 'transaction_posted'
      else null
    end;
    if v_event is not null then
      perform public.write_financial_transaction_receipt(new.id, v_event, new.status, null);
    end if;
  end if;
  return new;
end;
$$;

create or replace function public.capture_financial_transaction_approval_receipt()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_event text;
begin
  v_event := case
    when new.approval_stage = 'verification' and new.decision = 'verified' then 'verification_completed'
    when new.approval_stage = 'approval' and new.decision = 'approved' then 'approval_completed'
    when new.decision = 'rejected' then 'transaction_rejected'
    else null
  end;
  if v_event is not null then
    perform public.write_financial_transaction_receipt(
      new.transaction_id, v_event, new.decision, new.comments
    );
  end if;
  return new;
end;
$$;

drop trigger if exists financial_transaction_created_receipt on public.financial_transactions;
create trigger financial_transaction_created_receipt
after insert on public.financial_transactions
for each row execute function public.capture_financial_transaction_created_receipt();

drop trigger if exists financial_transaction_status_receipt on public.financial_transactions;
create trigger financial_transaction_status_receipt
after update of status on public.financial_transactions
for each row execute function public.capture_financial_transaction_status_receipt();

drop trigger if exists financial_transaction_approval_receipt on public.financial_transaction_approvals;
create trigger financial_transaction_approval_receipt
after insert on public.financial_transaction_approvals
for each row execute function public.capture_financial_transaction_approval_receipt();

