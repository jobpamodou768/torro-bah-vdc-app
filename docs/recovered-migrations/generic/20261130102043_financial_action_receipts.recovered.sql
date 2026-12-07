-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: generic (epijlomphuouyrucwcqg)
-- Ledger version: 20261130102043
-- Ledger name: financial_action_receipts
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

create table if not exists public.financial_action_receipts (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null,
  payment_request_id uuid not null references public.financial_payment_requests(id) on delete restrict,
  receipt_number text not null unique,
  event_type text not null check (event_type in ('request_submitted','verification_completed','approval_completed','request_rejected')),
  actor_user_id uuid not null,
  recipient_user_id uuid,
  action_decision text,
  action_comments text,
  request_snapshot jsonb not null,
  created_at timestamptz not null default now()
);

create index if not exists financial_action_receipts_request_created_idx
  on public.financial_action_receipts(payment_request_id, created_at desc);
create index if not exists financial_action_receipts_recipient_created_idx
  on public.financial_action_receipts(recipient_user_id, created_at desc);

alter table public.financial_action_receipts enable row level security;

drop policy if exists financial_action_receipts_read on public.financial_action_receipts;
create policy financial_action_receipts_read
on public.financial_action_receipts
for select
to authenticated
using (
  actor_user_id = (select auth.uid())
  or recipient_user_id = (select auth.uid())
  or public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  or public.has_vdc_financial_permission(vdc_id, 'verify_payments')
  or public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  or public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

create or replace function public.create_financial_request_receipt()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_receipt_id uuid := gen_random_uuid();
begin
  insert into public.financial_action_receipts (
    id, vdc_id, payment_request_id, receipt_number, event_type,
    actor_user_id, recipient_user_id, request_snapshot
  )
  values (
    v_receipt_id, new.vdc_id, new.id,
    'TB-RCP-' || to_char(coalesce(new.created_at, now()), 'YYYY') || '-' || upper(substr(replace(v_receipt_id::text, '-', ''), 1, 8)),
    'request_submitted', new.requested_by, new.requested_by,
    jsonb_build_object(
      'request_number', new.request_number,
      'request_title', new.request_title,
      'purpose', new.purpose,
      'amount', new.amount,
      'currency', new.currency,
      'request_date', new.request_date,
      'required_date', new.required_date,
      'budget_reference', new.budget_reference,
      'requested_by', new.requested_by
    )
  );
  return new;
end;
$$;

drop trigger if exists financial_payment_request_receipt on public.financial_payment_requests;
create trigger financial_payment_request_receipt
after insert on public.financial_payment_requests
for each row execute function public.create_financial_request_receipt();

create or replace function public.create_financial_decision_receipt()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_request public.financial_payment_requests%rowtype;
  v_receipt_id uuid := gen_random_uuid();
  v_event_type text;
begin
  select * into v_request
  from public.financial_payment_requests
  where id = new.payment_request_id;

  if not found then
    raise exception 'Cannot create financial receipt: payment request not found.';
  end if;

  if new.decision = 'rejected' then
    v_event_type := 'request_rejected';
  elsif new.approval_stage = 'verification' then
    v_event_type := 'verification_completed';
  else
    v_event_type := 'approval_completed';
  end if;

  insert into public.financial_action_receipts (
    id, vdc_id, payment_request_id, receipt_number, event_type,
    actor_user_id, recipient_user_id, action_decision, action_comments,
    request_snapshot
  )
  values (
    v_receipt_id, new.vdc_id, new.payment_request_id,
    'TB-RCP-' || to_char(coalesce(new.decision_date, now()), 'YYYY') || '-' || upper(substr(replace(v_receipt_id::text, '-', ''), 1, 8)),
    v_event_type, new.officer_id, v_request.requested_by, new.decision, new.comments,
    jsonb_build_object(
      'request_number', v_request.request_number,
      'request_title', v_request.request_title,
      'purpose', v_request.purpose,
      'amount', v_request.amount,
      'currency', v_request.currency,
      'request_date', v_request.request_date,
      'required_date', v_request.required_date,
      'budget_reference', v_request.budget_reference,
      'requested_by', v_request.requested_by
    )
  );
  return new;
end;
$$;

drop trigger if exists financial_approval_receipt on public.financial_approvals;
create trigger financial_approval_receipt
after insert on public.financial_approvals
for each row execute function public.create_financial_decision_receipt();

revoke all on public.financial_action_receipts from anon;
grant select on public.financial_action_receipts to authenticated;
revoke all on function public.create_financial_request_receipt() from public, anon, authenticated;
revoke all on function public.create_financial_decision_receipt() from public, anon, authenticated;

