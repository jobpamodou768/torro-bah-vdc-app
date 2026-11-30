# Financial receipts and notifications — implementation draft (NOT APPLIED)

Status: design-only SQL draft. This file has **not** been executed against Supabase.
Target: development branch `finance-review-receipts` only.
Project: Torro Bah VDC Supabase project.

## Important deployment gate

Do not run this script against production until:
1. It has been reviewed against the live schema again.
2. A disposable/staging Supabase project has been used to test all cases in the design document.
3. The user explicitly approves a production migration.

The current finance workflow remains unchanged. In particular, do not replace `record_financial_approval`, its validation trigger, the request protection triggers, or the existing GMD-only guard.

## Confirmed schema facts

- `financial_payment_requests` has request identity, VDC, title, purpose, amount/currency, requester, dates, budget reference, status, decision metadata and payment metadata.
- `financial_approvals` has request/VDC, stage, decision, officer, delegation metadata, comments and decision timestamp.
- Request status is protected by BEFORE INSERT and BEFORE UPDATE triggers.
- Approval inserts are protected by a BEFORE INSERT validation trigger.
- `record_financial_approval(...)` is SECURITY DEFINER with an empty search_path and remains the sole supported decision workflow.
- Active Treasurer assignment is discoverable through `member_role_assignments` → `roles.role_code='treasurer'` → `user_accounts.member_id`; assignments use `is_active`, `start_date`, `end_date`; current account status is `active`.
- `financial_approvals` currently has no authenticated INSERT grant; decision inserts occur through the existing RPC.
- The current approval SELECT policy does not include `reject_payments` by itself. This must be resolved before promising that a rejection-only officer can read the approval history.
- Both source tables have RLS enabled. Do not infer that RLS alone blocks privileged service-role access.

## Implementation principles

1. One immutable receipt per payment-request submission.
2. One immutable receipt per approval decision row.
3. Generate receipts in AFTER triggers on the source tables so the receipt and source action commit or roll back together.
4. Use the existing source request/approval IDs as idempotency keys. Do not make a second decision RPC.
5. Store a JSONB snapshot of the request and action at the time of the event. For decision receipts, the request's status may still be the pre-transition status because the existing RPC inserts the approval row before it updates the request status; this is intentional event-time context. The receipt also records stage and decision explicitly.
6. For a verification-stage rejection, notify only the current active Treasurer for that same VDC, resolved dynamically. Never hard-code a person's name or auth user ID.
7. If no unique active Treasurer with an active linked account can be resolved, keep the rejection and receipt intact and create no guessed recipient. Add an administrative exception/monitoring mechanism before production release.
8. Receipt and notification tables are not directly writable by authenticated clients.
9. RLS must isolate VDCs and notifications. Client-side UI checks are not a security boundary.

## Draft SQL — review and adapt before use

The following is a starting implementation, not a production-ready migration. In particular, confirm the project's role/permission helper functions, policy conventions, and sequence naming before execution.

```sql
begin;

create sequence if not exists public.financial_receipt_number_seq;

create table if not exists public.financial_action_receipts (
  id uuid primary key default gen_random_uuid(),
  receipt_number text not null unique,
  vdc_id uuid not null references public.vdcs(id),
  payment_request_id uuid not null references public.financial_payment_requests(id) on delete restrict,
  approval_id uuid null references public.financial_approvals(id) on delete restrict,
  action_type text not null check (action_type in (
    'request_submitted',
    'verification_approved',
    'verification_rejected',
    'payment_approved',
    'payment_rejected'
  )),
  actor_user_id uuid not null references auth.users(id),
  action_at timestamptz not null default now(),
  snapshot jsonb not null
);

create unique index if not exists financial_action_receipts_one_submission_per_request
  on public.financial_action_receipts (payment_request_id)
  where action_type = 'request_submitted' and approval_id is null;
create unique index if not exists financial_action_receipts_one_receipt_per_approval
  on public.financial_action_receipts (approval_id)
  where approval_id is not null;

create index if not exists financial_action_receipts_vdc_time_idx
  on public.financial_action_receipts (vdc_id, action_at desc);
create index if not exists financial_action_receipts_request_time_idx
  on public.financial_action_receipts (payment_request_id, action_at desc);

create table if not exists public.financial_notification_exceptions (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id),
  payment_request_id uuid not null references public.financial_payment_requests(id) on delete restrict,
  approval_id uuid not null unique references public.financial_approvals(id) on delete restrict,
  eligible_treasurer_account_count integer not null check (eligible_treasurer_account_count <> 1),
  created_at timestamptz not null default now(),
  resolved_at timestamptz null,
  resolution_notes text null
);

create table if not exists public.financial_notifications (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id),
  recipient_user_id uuid not null references auth.users(id),
  payment_request_id uuid not null references public.financial_payment_requests(id) on delete restrict,
  approval_id uuid not null references public.financial_approvals(id) on delete restrict,
  notification_type text not null check (notification_type in ('verification_rejected')),
  title text not null,
  message text not null,
  read_at timestamptz null,
  created_at timestamptz not null default now(),
  constraint financial_notifications_approval_recipient_type_unique
    unique (approval_id, recipient_user_id, notification_type)
);

create index if not exists financial_notifications_recipient_unread_idx
  on public.financial_notifications (recipient_user_id, created_at desc)
  where read_at is null;

alter table public.financial_action_receipts enable row level security;
alter table public.financial_notifications enable row level security;
alter table public.financial_notification_exceptions enable row level security;

revoke all on public.financial_action_receipts from anon, authenticated;
revoke all on public.financial_notifications from anon, authenticated;
revoke all on public.financial_notification_exceptions from anon, authenticated;
grant select on public.financial_notification_exceptions to authenticated;
grant select on public.financial_action_receipts to authenticated;
grant select on public.financial_notifications to authenticated;
grant update (read_at) on public.financial_notifications to authenticated;

drop policy if exists financial_action_receipts_view on public.financial_action_receipts;
create policy financial_action_receipts_view
on public.financial_action_receipts
for select to authenticated
using (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  or public.has_vdc_financial_permission(vdc_id, 'verify_payments')
  or public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  or public.has_vdc_financial_permission(vdc_id, 'reject_payments')
  or public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

-- Rejection officers must be able to inspect the full request and decision history.
-- This broadens SELECT only; it does not grant approval, verification or mutation rights.
drop policy if exists financial_approvals_view on public.financial_approvals;
create policy financial_approvals_view
on public.financial_approvals
for select to authenticated
using (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  or public.has_vdc_financial_permission(vdc_id, 'verify_payments')
  or public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  or public.has_vdc_financial_permission(vdc_id, 'reject_payments')
  or public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

drop policy if exists payment_requests_view on public.financial_payment_requests;
create policy payment_requests_view
on public.financial_payment_requests
for select to authenticated
using (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  or public.has_vdc_financial_permission(vdc_id, 'verify_payments')
  or public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  or public.has_vdc_financial_permission(vdc_id, 'reject_payments')
  or public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

drop policy if exists financial_notification_exceptions_view on public.financial_notification_exceptions;
create policy financial_notification_exceptions_view
on public.financial_notification_exceptions
for select to authenticated
using (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  or public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

drop policy if exists financial_notifications_recipient_view on public.financial_notifications;
create policy financial_notifications_recipient_view
on public.financial_notifications
for select to authenticated
using (recipient_user_id = auth.uid());

drop policy if exists financial_notifications_recipient_read on public.financial_notifications;
create policy financial_notifications_recipient_read
on public.financial_notifications
for update to authenticated
using (recipient_user_id = auth.uid())
with check (recipient_user_id = auth.uid());

create or replace function public.prevent_financial_receipt_mutation()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  raise exception 'Financial action receipts are immutable.';
end;
$function$;

create trigger financial_action_receipts_immutable
before update or delete on public.financial_action_receipts
for each row execute function public.prevent_financial_receipt_mutation();

create or replace function public.prevent_financial_notification_tampering()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  if tg_op = 'DELETE' then
    raise exception 'Financial notifications cannot be deleted.';
  end if;
  if (to_jsonb(new) - 'read_at') is distinct from (to_jsonb(old) - 'read_at') then
    raise exception 'Only the notification read status may be changed.';
  end if;
  return new;
end;
$function$;

create trigger financial_notifications_read_only_fields
before update or delete on public.financial_notifications
for each row execute function public.prevent_financial_notification_tampering();

create or replace function public.make_financial_receipt_number()
returns text
language sql
volatile
set search_path = ''
as $$
  select 'TB-FIN-' || to_char(clock_timestamp(), 'YYYY') || '-' ||
         lpad(nextval('public.financial_receipt_number_seq'::regclass)::text, 8, '0');
$$;

create or replace function public.create_financial_request_submission_receipt()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.financial_action_receipts (
    receipt_number, vdc_id, payment_request_id, approval_id,
    action_type, actor_user_id, action_at, snapshot
  )
  values (
    public.make_financial_receipt_number(),
    new.vdc_id,
    new.id,
    null,
    'request_submitted',
    new.requested_by,
    coalesce(new.created_at, now()),
    jsonb_build_object(
      'request_id', new.id,
      'request_number', new.request_number,
      'request_title', new.request_title,
      'purpose', new.purpose,
      'amount', new.amount,
      'currency', new.currency,
      'requested_by', new.requested_by,
      'request_date', new.request_date,
      'required_date', new.required_date,
      'budget_reference', new.budget_reference,
      'initial_status', new.status,
      'submitted_at', coalesce(new.created_at, now())
    )
  );
  return new;
end;
$$;

create or replace function public.create_financial_approval_receipt_and_notice()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_request public.financial_payment_requests%rowtype;
  v_receipt_number text;
  v_treasurer_user_id uuid;
  v_treasurer_count integer;
  v_action_type text;
  v_title text;
  v_message text;
begin
  select *
    into v_request
    from public.financial_payment_requests
   where id = new.payment_request_id
     and vdc_id = new.vdc_id;

  if not found then
    raise exception 'Matching VDC payment request not found for financial receipt.';
  end if;

  v_action_type :=
    case
      when new.approval_stage = 'verification' and new.decision = 'verified'
        then 'verification_approved'
      when new.approval_stage = 'verification' and new.decision = 'rejected'
        then 'verification_rejected'
      when new.approval_stage = 'final_approval' and new.decision = 'approved'
        then 'payment_approved'
      when new.approval_stage = 'final_approval' and new.decision = 'rejected'
        then 'payment_rejected'
      else null
    end;

  if v_action_type is null then
    raise exception 'Unsupported financial approval event; no receipt can be created.';
  end if;

  v_receipt_number := public.make_financial_receipt_number();

  insert into public.financial_action_receipts (
    receipt_number, vdc_id, payment_request_id, approval_id,
    action_type, actor_user_id, action_at, snapshot
  )
  values (
    v_receipt_number,
    new.vdc_id,
    new.payment_request_id,
    new.id,
    v_action_type,
    new.officer_id,
    coalesce(new.decision_date, now()),
    jsonb_build_object(
      'request_id', v_request.id,
      'request_number', v_request.request_number,
      'request_title', v_request.request_title,
      'purpose', v_request.purpose,
      'amount', v_request.amount,
      'currency', v_request.currency,
      'requester_user_id', v_request.requested_by,
      'request_status_at_decision_insert', v_request.status,
      'approval_id', new.id,
      'approval_stage', new.approval_stage,
      'decision', new.decision,
      'officer_user_id', new.officer_id,
      'acted_under_delegation', new.acted_under_delegation,
      'delegation_id', new.delegation_id,
      'comments', new.comments,
      'decision_at', coalesce(new.decision_date, now())
    )
  );

  if new.approval_stage = 'verification' and new.decision = 'rejected' then
    select count(*), (array_agg(ua.id order by ua.id))[1]
      into v_treasurer_count, v_treasurer_user_id
      from public.member_role_assignments ra
      join public.roles r on r.id = ra.role_id
      join public.user_accounts ua on ua.member_id = ra.member_id
     where r.role_code = 'treasurer'
       and ra.vdc_id = new.vdc_id
       and ra.is_active is true
       and ra.start_date <= current_date
       and (ra.end_date is null or ra.end_date >= current_date)
       and ua.account_status = 'active';

    if v_treasurer_count = 1 then
      v_title := 'Payment request returned for correction';
      v_message :=
        'Request ' || coalesce(v_request.request_number, v_request.id::text) ||
        ' (' || coalesce(v_request.request_title, 'Untitled request') ||
        ') was rejected at Secretary General verification. Reason: ' ||
        coalesce(nullif(btrim(new.comments), ''), 'No reason supplied') ||
        '. Receipt: ' || v_receipt_number || '.';

      insert into public.financial_notifications (
        vdc_id, recipient_user_id, payment_request_id, approval_id,
        notification_type, title, message
      )
      values (
        new.vdc_id, v_treasurer_user_id, new.payment_request_id, new.id,
        'verification_rejected', v_title, v_message
      );
    end if;
    -- If there is no single active Treasurer account, no recipient is guessed.
    -- A separate monitored exception record/alert must be implemented before release.
  end if;

  return new;
end;
$$;

revoke all on function public.make_financial_receipt_number() from public, anon, authenticated;
revoke all on function public.create_financial_request_submission_receipt() from public, anon, authenticated;
revoke all on function public.create_financial_approval_receipt_and_notice() from public, anon, authenticated;
revoke all on function public.prevent_financial_receipt_mutation() from public, anon, authenticated;
revoke all on function public.prevent_financial_notification_tampering() from public, anon, authenticated;

drop trigger if exists financial_request_submission_receipt on public.financial_payment_requests;
create trigger financial_request_submission_receipt
after insert on public.financial_payment_requests
for each row execute function public.create_financial_request_submission_receipt();

drop trigger if exists financial_approval_receipt_and_notice on public.financial_approvals;
create trigger financial_approval_receipt_and_notice
after insert on public.financial_approvals
for each row execute function public.create_financial_approval_receipt_and_notice();

commit;
```

## Mandatory corrections before staging execution

- Partial unique indexes now enforce one submission receipt per request and one decision receipt per approval row, including the NULL-approval submission case.
- Confirm `gen_random_uuid()` availability in this project.
- Confirm `financial_payment_requests.created_at` is populated by its default; if not, event timestamp still falls back to now().
- Treasurer resolution counts eligible accounts and sends only when exactly one is found. Zero/multiple matches create a reviewable exception row; production release still needs an operational owner and resolution procedure.
- The draft extends SELECT access for `reject_payments` officers on requests, approvals and receipts. Verify that the permission helper enforces the correct VDC and that this grants no write capability.
- Check whether request creators should be able to view their own receipts. The current draft permits financial officers/auditors only, matching the existing financial access model; requester self-service is a separate policy decision.
- Review whether notification UPDATE policy plus column-level UPDATE grant is sufficient under the project's grants; explicitly test that only `read_at` can be changed and only by the recipient.
- Verify trigger functions are owned by a trusted database role that can insert into the receipt and notification tables despite RLS. Keep the SECURITY DEFINER search_path empty and schema-qualify all objects.
- Ensure trigger functions do not expose a callable client API. Function execute privileges are revoked from PUBLIC/anon/authenticated; verify service_role and trigger execution behavior in staging.
- Confirm the current request/approval triggers do not have unexpected AFTER triggers or ordering dependencies.

## Staging test matrix

1. Submit a request: exactly one submission receipt; correct VDC, request ID, actor, amount/currency and snapshot.
2. Retry/duplicate insert with same request identity: unique request constraints and receipt uniqueness prevent duplicate receipt.
3. Verify a request: exactly one verification receipt; status transitions via the existing RPC.
4. Reject at verification: exactly one verification rejection receipt and one notification to the one active Treasurer; message contains reason and receipt number.
5. Verify-stage rejection with zero or multiple eligible Treasurer accounts: action and receipt succeed, no arbitrary notification; monitoring must raise an actionable exception.
6. Final approve and final reject: correct receipt types; no Treasurer verification-rejection notification.
7. Re-submit/replay approval: existing status/locking checks reject invalid repeat; no extra receipt.
8. Client attempts to insert/update/delete receipts or create notifications: denied.
9. Non-recipient attempts to read/update notification: denied.
10. Cross-VDC receipt/notification access: denied.
11. User with only `reject_payments`: test approval history read access after policy decision.
12. Receipt snapshot tampering: denied to authenticated users and rejected by the immutable-row trigger, including privileged application roles; verify owner-level administration remains controlled.
13. Forced receipt/notification trigger failure: original request/decision transaction rolls back.
14. Re-run existing finance RLS, separation-of-duties, no-self-approval, rejection-reason, immutable-transaction and GMD-only tests.
15. Confirm app can list receipts/history and mark own notifications read without changing any financial record.
16. Confirm zero/multiple Treasurer matches create a visible exception for finance administrators/auditors and do not block the Secretary's rejection.

No staging or production SQL has been run by saving this draft.
