# Recovered historical Preview migration sources — finance and related foundation

**Recovery date:** 15 December 2026  
**Source branch:** `feature/finance-review-receipts`  
**Source branch commit:** `6abc38397b1ebaa517ddd4a41cfbb257e20bcc5a`  
**Purpose:** Preserve historical migration SQL for audit and reconstruction.  

> **Important — archive only.** This Markdown file is not an executable migration. These files are copied verbatim from the historical feature branch. Do not paste them into `supabase/migrations`, replay them, or mark them applied based on filename similarity. Preview ledger versions/names differ for some entries. Reconcile each file's exact effect against the current Preview schema and ledger before any future migration planning. The original core transaction tables and initial lifecycle RPC definitions are not included in this 19-file source set; they were introduced through Preview bulk baseline entries and remain an unresolved source-recovery item.


---

## 20261130102000_financial_action_receipts.sql

```sql
-- Durable, VDC-scoped receipts and in-app rejection notifications for finance actions.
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

```

---

## 20261130113000_tighten_financial_action_receipt_privileges.sql

```sql
-- Restrict client privileges on immutable financial action receipts.
-- RLS remains the row-level control; table grants now expose read-only access.
REVOKE ALL PRIVILEGES ON TABLE public.financial_action_receipts FROM anon, authenticated;
GRANT SELECT ON TABLE public.financial_action_receipts TO authenticated;

```

---

## 20261130113500_create_membership_number_sequence.sql

```sql
-- Recreate the production membership-number sequence on a fresh environment.
CREATE SEQUENCE IF NOT EXISTS public.membership_number_seq
  AS bigint
  START WITH 1
  INCREMENT BY 1
  MINVALUE 1
  NO MAXVALUE
  CACHE 1;

```

---

## 20261130114000_harden_function_execution_and_search_paths.sql

```sql
-- Harden membership functions and remove mutable search_path settings.
ALTER FUNCTION public.approve_user_account(uuid) SET search_path = '';
ALTER FUNCTION public.has_permission(text) SET search_path = '';
ALTER FUNCTION public.register_approved_applicant() SET search_path = '';

REVOKE EXECUTE ON FUNCTION public.has_permission(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_permission(text) TO authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.register_approved_applicant() FROM PUBLIC, anon, authenticated;

-- Pin search_path on membership trigger functions.
ALTER FUNCTION public.assign_membership_id() SET search_path = '';
ALTER FUNCTION public.protect_membership_id() SET search_path = '';
ALTER FUNCTION public.check_membership_verification() SET search_path = '';
ALTER FUNCTION public.protect_verification_decision() SET search_path = '';

-- Trigger functions are invoked by table triggers, not by direct RPC calls.
REVOKE ALL PRIVILEGES ON FUNCTION public.check_delegation_issuer() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.protect_financial_approval_limits() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.protect_vdc_document() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_delegation_authority() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_financial_approval() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_financial_delegation() FROM PUBLIC, anon, authenticated;
REVOKE ALL PRIVILEGES ON FUNCTION public.validate_vdc_document_links() FROM PUBLIC, anon, authenticated;

REVOKE EXECUTE ON FUNCTION public.has_vdc_permission(text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_vdc_permission(text, uuid) TO authenticated;

-- The membership-number trigger needs USAGE only for authenticated inserts.
REVOKE ALL PRIVILEGES ON SEQUENCE public.membership_number_seq FROM PUBLIC, anon;
GRANT USAGE ON SEQUENCE public.membership_number_seq TO authenticated;

```

---

## 20261130115000_apply_authenticated_table_privilege_allowlist.sql

```sql
-- Least-privilege Data API grants derived from the explicit RLS policy commands.
-- Run after table creation, RLS enablement, and policy creation.
REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM anon;
REVOKE ALL PRIVILEGES ON ALL TABLES IN SCHEMA public FROM authenticated;

DO $grant_policy_allowlist$
DECLARE
  policy_row record;
BEGIN
  FOR policy_row IN
    SELECT schemaname, tablename,
           string_agg(DISTINCT
             CASE cmd
               WHEN 'ALL' THEN 'SELECT, INSERT, UPDATE, DELETE'
               ELSE cmd
             END, ', ' ORDER BY
             CASE cmd
               WHEN 'ALL' THEN 'SELECT, INSERT, UPDATE, DELETE'
               ELSE cmd
             END
           ) AS allowed_privileges
    FROM pg_policies
    WHERE schemaname = 'public'
      AND roles @> ARRAY['authenticated'::name]
    GROUP BY schemaname, tablename
  LOOP
    EXECUTE format(
      'GRANT %s ON TABLE %I.%I TO authenticated',
      policy_row.allowed_privileges,
      policy_row.schemaname,
      policy_row.tablename
    );
  END LOOP;
END
$grant_policy_allowlist$;

```

---

## 20261130120000_explicit_function_execute_allowlist.sql

```sql
-- Explicit EXECUTE allowlist for public SECURITY DEFINER/RLS helper functions.
-- All public functions are private by default; only these authenticated workflows/helpers
-- are exposed through the Data API. Trigger functions remain non-callable directly.
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.approve_user_account(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_use_financial_delegation(uuid, uuid, uuid, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_use_financial_delegation_for_action(uuid, uuid, uuid, uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_use_financial_transaction_delegation(uuid, uuid, uuid, uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.decide_vdc_group_appointment(uuid, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_active_vdc_role(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_permission(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_vdc_financial_permission(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.has_vdc_permission(text, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.post_financial_transaction(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_financial_approval(uuid, text, text, text, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_financial_transaction_decision(uuid, text, text, uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_financial_transaction_verification(uuid, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.submit_financial_transaction(uuid) TO authenticated;

```

---

## 20261130121000_secure_financial_actor_labels.sql

```sql
CREATE OR REPLACE FUNCTION public.get_financial_actor_labels(
  target_vdc_id uuid,
  target_user_ids uuid[]
)
RETURNS TABLE (
  user_id uuid,
  full_name text,
  role_names text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $function$
DECLARE
  finance_reviewer boolean;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign-in required';
  END IF;

  finance_reviewer := COALESCE(
    public.has_vdc_financial_permission(target_vdc_id, 'manage_finances')
    OR public.has_vdc_financial_permission(target_vdc_id, 'verify_payments')
    OR public.has_vdc_financial_permission(target_vdc_id, 'approve_payments')
    OR public.has_vdc_financial_permission(target_vdc_id, 'reject_payments')
    OR public.has_vdc_financial_permission(target_vdc_id, 'audit_records'),
    false
  );

  IF NOT finance_reviewer AND NOT EXISTS (
    SELECT 1
    FROM public.financial_action_receipts r
    WHERE r.vdc_id = target_vdc_id
      AND (r.actor_user_id = auth.uid() OR r.recipient_user_id = auth.uid())
      AND (
        r.actor_user_id = ANY(COALESCE(target_user_ids, ARRAY[]::uuid[]))
        OR r.recipient_user_id = ANY(COALESCE(target_user_ids, ARRAY[]::uuid[]))
      )
  ) THEN
    RAISE EXCEPTION 'Not authorised to view financial actor details for this VDC';
  END IF;

  RETURN QUERY
  WITH allowed_users AS (
    SELECT unnest(COALESCE(target_user_ids, ARRAY[]::uuid[])) AS id
    WHERE finance_reviewer
    UNION
    SELECT r.actor_user_id
    FROM public.financial_action_receipts r
    WHERE NOT finance_reviewer
      AND r.vdc_id = target_vdc_id
      AND (r.actor_user_id = auth.uid() OR r.recipient_user_id = auth.uid())
      AND r.actor_user_id = ANY(COALESCE(target_user_ids, ARRAY[]::uuid[]))
    UNION
    SELECT r.recipient_user_id
    FROM public.financial_action_receipts r
    WHERE NOT finance_reviewer
      AND r.vdc_id = target_vdc_id
      AND (r.actor_user_id = auth.uid() OR r.recipient_user_id = auth.uid())
      AND r.recipient_user_id = ANY(COALESCE(target_user_ids, ARRAY[]::uuid[]))
  )
  SELECT
    m.user_id,
    m.full_name,
    COALESCE(
      string_agg(DISTINCT ro.role_name, ', ' ORDER BY ro.role_name),
      'VDC role not available'
    )
  FROM public.members m
  LEFT JOIN public.member_role_assignments a
    ON a.member_id = m.id
   AND a.vdc_id = m.vdc_id
   AND a.is_active = true
   AND (a.end_date IS NULL OR a.end_date >= CURRENT_DATE)
  LEFT JOIN public.roles ro ON ro.id = a.role_id AND ro.is_active = true
  WHERE m.vdc_id = target_vdc_id
    AND m.user_id IN (SELECT allowed_users.id FROM allowed_users)
    AND m.user_id = ANY(COALESCE(target_user_ids, ARRAY[]::uuid[]))
  GROUP BY m.user_id, m.full_name;
END;
$function$;

REVOKE ALL PRIVILEGES ON FUNCTION public.get_financial_actor_labels(uuid, uuid[]) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_financial_actor_labels(uuid, uuid[]) TO authenticated;

```

---

## 20261130123000_multi_currency_foundation.sql

```sql
begin;

-- Global supported currency catalogue. This initial list is extendable.
create table if not exists public.currency_catalog (
  currency_code text primary key,
  currency_name text not null,
  minor_unit smallint not null check (minor_unit between 0 and 4),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  constraint currency_catalog_code_format check (currency_code ~ '^[A-Z]{3}$')
);
insert into public.currency_catalog(currency_code,currency_name,minor_unit) values
 ('GMD','Gambian dalasi',2),('USD','United States dollar',2),
 ('EUR','Euro',2),('GBP','Pound sterling',2),
 ('XOF','West African CFA franc',0),('XAF','Central African CFA franc',0),
 ('NGN','Nigerian naira',2),('GHS','Ghanaian cedi',2),
 ('ZAR','South African rand',2),('CAD','Canadian dollar',2),
 ('AUD','Australian dollar',2),('CNY','Chinese yuan renminbi',2),
 ('JPY','Japanese yen',0),('CHF','Swiss franc',2),('AED','UAE dirham',2)
on conflict (currency_code) do nothing;

-- Per-VDC settings and explicit currency enablement.
create table if not exists public.vdc_currency_settings (
  vdc_id uuid primary key references public.vdcs(id) on delete restrict,
  main_currency text not null references public.currency_catalog(currency_code),
  updated_by uuid references auth.users(id) on delete set null,
  updated_at timestamptz not null default now()
);
create table if not exists public.vdc_enabled_currencies (
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  currency_code text not null references public.currency_catalog(currency_code),
  is_enabled boolean not null default true,
  enabled_by uuid references auth.users(id) on delete set null,
  enabled_at timestamptz not null default now(),
  disabled_by uuid references auth.users(id) on delete set null,
  disabled_at timestamptz,
  primary key (vdc_id,currency_code),
  constraint vdc_enabled_currency_state check (
    (is_enabled and disabled_at is null) or (not is_enabled and disabled_at is not null)
  )
);

-- Append-only, VDC-scoped, directional exchange-rate history.
create table if not exists public.vdc_exchange_rates (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  source_currency text not null references public.currency_catalog(currency_code),
  target_currency text not null references public.currency_catalog(currency_code),
  rate numeric(24,12) not null check (rate > 0),
  effective_at timestamptz not null,
  rate_source text not null,
  reference_note text,
  recorded_by uuid not null references auth.users(id) on delete restrict,
  recorded_at timestamptz not null default now(),
  constraint exchange_rate_distinct_currencies check (source_currency <> target_currency),
  constraint exchange_rate_source_nonblank check (length(btrim(rate_source)) > 0)
);
create index if not exists vdc_exchange_rates_lookup_idx
on public.vdc_exchange_rates(vdc_id,source_currency,target_currency,effective_at desc);

-- Cashbooks now have a fixed currency; existing rows default to GMD.
alter table public.vdc_cashbooks add column if not exists currency text not null default 'GMD';
alter table public.vdc_cashbooks add constraint vdc_cashbooks_currency_catalog_fkey
  foreign key (currency) references public.currency_catalog(currency_code) not valid;
alter table public.vdc_cashbooks validate constraint vdc_cashbooks_currency_catalog_fkey;

-- Currency values on existing financial records must exist in the catalogue.
alter table public.financial_delegations drop constraint if exists delegation_currency_check;
alter table public.financial_delegations add constraint financial_delegations_currency_catalog_fkey
  foreign key (currency) references public.currency_catalog(currency_code) not valid;
alter table public.financial_delegations validate constraint financial_delegations_currency_catalog_fkey;

alter table public.financial_approval_limits add constraint financial_approval_limits_currency_catalog_fkey
  foreign key (currency) references public.currency_catalog(currency_code) not valid;
alter table public.financial_approval_limits validate constraint financial_approval_limits_currency_catalog_fkey;

alter table public.financial_payment_requests add constraint financial_payment_requests_currency_catalog_fkey
  foreign key (currency) references public.currency_catalog(currency_code) not valid;
alter table public.financial_payment_requests validate constraint financial_payment_requests_currency_catalog_fkey;

alter table public.financial_transactions add constraint financial_transactions_currency_catalog_fkey
  foreign key (currency) references public.currency_catalog(currency_code) not valid;
alter table public.financial_transactions validate constraint financial_transactions_currency_catalog_fkey;

alter table public.financial_ledger_entries add constraint financial_ledger_entries_currency_catalog_fkey
  foreign key (currency) references public.currency_catalog(currency_code) not valid;
alter table public.financial_ledger_entries validate constraint financial_ledger_entries_currency_catalog_fkey;

alter table public.financial_debts add constraint financial_debts_currency_catalog_fkey
  foreign key (currency) references public.currency_catalog(currency_code) not valid;
alter table public.financial_debts validate constraint financial_debts_currency_catalog_fkey;

alter table public.vdc_bank_accounts add constraint vdc_bank_accounts_currency_catalog_fkey
  foreign key (currency) references public.currency_catalog(currency_code) not valid;
alter table public.vdc_bank_accounts validate constraint vdc_bank_accounts_currency_catalog_fkey;

-- A VDC's main currency must be enabled before it can be selected.
create or replace function public.validate_vdc_currency_configuration()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if not exists (select 1 from public.currency_catalog c
    where c.currency_code = new.main_currency and c.is_active) then
    raise exception 'Main currency must be active in the currency catalogue.';
  end if;
  if not exists (select 1 from public.vdc_enabled_currencies e
    where e.vdc_id = new.vdc_id and e.currency_code = new.main_currency and e.is_enabled) then
    raise exception 'The VDC main currency must first be enabled for that VDC.';
  end if;
  new.updated_at := now();
  return new;
end;
$$;
drop trigger if exists validate_vdc_currency_settings on public.vdc_currency_settings;
create trigger validate_vdc_currency_settings before insert or update of vdc_id,main_currency
on public.vdc_currency_settings for each row execute function public.validate_vdc_currency_configuration();

create or replace function public.prevent_disabling_vdc_main_currency()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if old.is_enabled and not new.is_enabled and exists (
    select 1 from public.vdc_currency_settings s
    where s.vdc_id=old.vdc_id and s.main_currency=old.currency_code
  ) then
    raise exception 'The VDC main currency cannot be disabled. Select another enabled main currency first.';
  end if;
  if not old.is_enabled and new.is_enabled then
    new.disabled_at := null; new.disabled_by := null;
    new.enabled_at := now(); new.enabled_by := auth.uid();
  elsif old.is_enabled and not new.is_enabled then
    new.disabled_at := now(); new.disabled_by := auth.uid();
  end if;
  return new;
end;
$$;
drop trigger if exists prevent_disabling_vdc_main_currency on public.vdc_enabled_currencies;
create trigger prevent_disabling_vdc_main_currency before update of is_enabled
on public.vdc_enabled_currencies for each row execute function public.prevent_disabling_vdc_main_currency();

create or replace function public.validate_vdc_enabled_currency_row()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if not exists (select 1 from public.currency_catalog c
    where c.currency_code=new.currency_code and c.is_active) then
    raise exception 'Currency is not active in the currency catalogue.';
  end if;
  return new;
end;
$$;
drop trigger if exists validate_vdc_enabled_currency_row on public.vdc_enabled_currencies;
create trigger validate_vdc_enabled_currency_row before insert or update of currency_code
on public.vdc_enabled_currencies for each row execute function public.validate_vdc_enabled_currency_row();

create or replace function public.validate_record_vdc_currency()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if not exists (select 1 from public.vdc_enabled_currencies e
    where e.vdc_id=new.vdc_id and e.currency_code=new.currency and e.is_enabled) then
    raise exception 'Currency is not enabled for this VDC.';
  end if;
  return new;
end;
$$;
-- The same database-side guard covers every financial record with (vdc_id,currency).
drop trigger if exists validate_vdc_bank_account_currency on public.vdc_bank_accounts;
create trigger validate_vdc_bank_account_currency before insert or update of vdc_id,currency
on public.vdc_bank_accounts for each row execute function public.validate_record_vdc_currency();
drop trigger if exists validate_vdc_cashbook_currency on public.vdc_cashbooks;
create trigger validate_vdc_cashbook_currency before insert or update of vdc_id,currency
on public.vdc_cashbooks for each row execute function public.validate_record_vdc_currency();
drop trigger if exists validate_financial_delegation_currency on public.financial_delegations;
create trigger validate_financial_delegation_currency before insert or update of vdc_id,currency
on public.financial_delegations for each row execute function public.validate_record_vdc_currency();
drop trigger if exists validate_financial_approval_limit_currency on public.financial_approval_limits;
create trigger validate_financial_approval_limit_currency before insert or update of vdc_id,currency
on public.financial_approval_limits for each row execute function public.validate_record_vdc_currency();
drop trigger if exists validate_financial_payment_request_currency on public.financial_payment_requests;
create trigger validate_financial_payment_request_currency before insert or update of vdc_id,currency
on public.financial_payment_requests for each row execute function public.validate_record_vdc_currency();
drop trigger if exists validate_financial_transaction_currency on public.financial_transactions;
create trigger validate_financial_transaction_currency before insert or update of vdc_id,currency
on public.financial_transactions for each row execute function public.validate_record_vdc_currency();
drop trigger if exists validate_financial_ledger_entry_currency on public.financial_ledger_entries;
create trigger validate_financial_ledger_entry_currency before insert or update of vdc_id,currency
on public.financial_ledger_entries for each row execute function public.validate_record_vdc_currency();
drop trigger if exists validate_financial_debt_currency on public.financial_debts;
create trigger validate_financial_debt_currency before insert or update of vdc_id,currency
on public.financial_debts for each row execute function public.validate_record_vdc_currency();

create or replace function public.validate_vdc_exchange_rate_currencies()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  if not exists (select 1 from public.vdc_enabled_currencies e
    where e.vdc_id=new.vdc_id and e.currency_code=new.source_currency and e.is_enabled)
  or not exists (select 1 from public.vdc_enabled_currencies e
    where e.vdc_id=new.vdc_id and e.currency_code=new.target_currency and e.is_enabled) then
    raise exception 'Both exchange-rate currencies must be enabled for this VDC.';
  end if;
  return new;
end;
$$;
drop trigger if exists validate_vdc_exchange_rate_currencies on public.vdc_exchange_rates;
create trigger validate_vdc_exchange_rate_currencies before insert or update of vdc_id,source_currency,target_currency
on public.vdc_exchange_rates for each row execute function public.validate_vdc_exchange_rate_currencies();

create or replace function public.prevent_exchange_rate_mutation()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  raise exception 'Exchange-rate records are append-only. Record a corrected rate as a new entry; do not edit or delete history.';
end;
$$;
drop trigger if exists prevent_exchange_rate_update on public.vdc_exchange_rates;
create trigger prevent_exchange_rate_update before update or delete
on public.vdc_exchange_rates for each row execute function public.prevent_exchange_rate_mutation();

-- RLS and least-privilege client grants.
alter table public.currency_catalog enable row level security;
alter table public.vdc_currency_settings enable row level security;
alter table public.vdc_enabled_currencies enable row level security;
alter table public.vdc_exchange_rates enable row level security;

drop policy if exists currency_catalog_authenticated_read on public.currency_catalog;
create policy currency_catalog_authenticated_read on public.currency_catalog
for select to authenticated using (is_active);

drop policy if exists vdc_currency_settings_read on public.vdc_currency_settings;
create policy vdc_currency_settings_read on public.vdc_currency_settings for select to authenticated using (
  public.has_vdc_financial_permission(vdc_id,'manage_finances')
  or public.has_vdc_financial_permission(vdc_id,'verify_payments')
  or public.has_vdc_financial_permission(vdc_id,'approve_payments')
  or public.has_vdc_financial_permission(vdc_id,'audit_records')
);
drop policy if exists vdc_currency_settings_insert on public.vdc_currency_settings;
create policy vdc_currency_settings_insert on public.vdc_currency_settings for insert to authenticated with check (
  updated_by=(select auth.uid()) and public.has_vdc_financial_permission(vdc_id,'manage_finances')
);
drop policy if exists vdc_currency_settings_update on public.vdc_currency_settings;
create policy vdc_currency_settings_update on public.vdc_currency_settings for update to authenticated using (
  public.has_vdc_financial_permission(vdc_id,'manage_finances')
) with check (updated_by=(select auth.uid()) and public.has_vdc_financial_permission(vdc_id,'manage_finances'));

drop policy if exists vdc_enabled_currencies_read on public.vdc_enabled_currencies;
create policy vdc_enabled_currencies_read on public.vdc_enabled_currencies for select to authenticated using (
  public.has_vdc_financial_permission(vdc_id,'manage_finances')
  or public.has_vdc_financial_permission(vdc_id,'verify_payments')
  or public.has_vdc_financial_permission(vdc_id,'approve_payments')
  or public.has_vdc_financial_permission(vdc_id,'audit_records')
);
drop policy if exists vdc_enabled_currencies_insert on public.vdc_enabled_currencies;
create policy vdc_enabled_currencies_insert on public.vdc_enabled_currencies for insert to authenticated with check (
  enabled_by=(select auth.uid()) and public.has_vdc_financial_permission(vdc_id,'manage_finances')
);
drop policy if exists vdc_enabled_currencies_update on public.vdc_enabled_currencies;
create policy vdc_enabled_currencies_update on public.vdc_enabled_currencies for update to authenticated using (
  public.has_vdc_financial_permission(vdc_id,'manage_finances')
) with check (public.has_vdc_financial_permission(vdc_id,'manage_finances'));

drop policy if exists vdc_exchange_rates_read on public.vdc_exchange_rates;
create policy vdc_exchange_rates_read on public.vdc_exchange_rates for select to authenticated using (
  public.has_vdc_financial_permission(vdc_id,'manage_finances')
  or public.has_vdc_financial_permission(vdc_id,'verify_payments')
  or public.has_vdc_financial_permission(vdc_id,'approve_payments')
  or public.has_vdc_financial_permission(vdc_id,'audit_records')
);
drop policy if exists vdc_exchange_rates_insert on public.vdc_exchange_rates;
create policy vdc_exchange_rates_insert on public.vdc_exchange_rates for insert to authenticated with check (
  recorded_by=(select auth.uid()) and public.has_vdc_financial_permission(vdc_id,'manage_finances')
);

revoke all on public.currency_catalog,public.vdc_currency_settings,public.vdc_enabled_currencies,public.vdc_exchange_rates from public,anon,authenticated;
grant select on public.currency_catalog to authenticated;
grant select,insert,update on public.vdc_currency_settings to authenticated;
grant select,insert,update on public.vdc_enabled_currencies to authenticated;
grant select,insert on public.vdc_exchange_rates to authenticated;

revoke all on function public.validate_vdc_currency_configuration() from public,anon,authenticated;
revoke all on function public.prevent_disabling_vdc_main_currency() from public,anon,authenticated;
revoke all on function public.validate_vdc_enabled_currency_row() from public,anon,authenticated;
revoke all on function public.validate_record_vdc_currency() from public,anon,authenticated;
revoke all on function public.validate_vdc_exchange_rate_currencies() from public,anon,authenticated;
revoke all on function public.prevent_exchange_rate_mutation() from public,anon,authenticated;

commit;

```

---

## 20261130125625_add_cross_currency_transfer_snapshots.sql

```sql
begin;

alter table public.financial_transactions
  add column if not exists destination_amount numeric,
  add column if not exists destination_currency text,
  add column if not exists exchange_rate numeric,
  add column if not exists exchange_rate_id uuid,
  add column if not exists exchange_rate_effective_at timestamptz,
  add column if not exists exchange_rate_source text,
  add column if not exists exchange_rate_reference text;

do $$
begin
  if not exists (select 1 from pg_constraint where conrelid='public.financial_transactions'::regclass and conname='financial_transactions_destination_currency_fkey') then
    alter table public.financial_transactions add constraint financial_transactions_destination_currency_fkey foreign key (destination_currency) references public.currency_catalog(currency_code);
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.financial_transactions'::regclass and conname='financial_transactions_exchange_rate_id_fkey') then
    alter table public.financial_transactions add constraint financial_transactions_exchange_rate_id_fkey foreign key (exchange_rate_id) references public.vdc_exchange_rates(id);
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.financial_transactions'::regclass and conname='financial_transactions_destination_amount_positive') then
    alter table public.financial_transactions add constraint financial_transactions_destination_amount_positive check (destination_amount is null or destination_amount > 0);
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.financial_transactions'::regclass and conname='financial_transactions_exchange_rate_positive') then
    alter table public.financial_transactions add constraint financial_transactions_exchange_rate_positive check (exchange_rate is null or exchange_rate > 0);
  end if;
  if not exists (select 1 from pg_constraint where conrelid='public.financial_transactions'::regclass and conname='financial_transactions_transfer_fx_snapshot_check') then
    alter table public.financial_transactions add constraint financial_transactions_transfer_fx_snapshot_check check (
      (transaction_type <> 'transfer' and destination_amount is null and destination_currency is null and exchange_rate is null and exchange_rate_id is null and exchange_rate_effective_at is null and exchange_rate_source is null and exchange_rate_reference is null)
      or
      (transaction_type = 'transfer' and destination_currency is not null and destination_amount is not null and (
        (destination_currency = currency and destination_amount = amount and exchange_rate = 1 and exchange_rate_id is null and exchange_rate_effective_at is null and exchange_rate_source is null)
        or
        (destination_currency <> currency and exchange_rate > 0 and exchange_rate_id is not null and exchange_rate_effective_at is not null and nullif(btrim(exchange_rate_source), '') is not null)
      ))
    );
  end if;
end $$;

comment on column public.financial_transactions.destination_amount is 'Explicit amount credited to the destination account for a transfer; never inferred silently.';
comment on column public.financial_transactions.exchange_rate_id is 'Reference to the VDC rate record used; the other exchange_rate_* columns preserve the immutable posting snapshot.';
comment on column public.financial_transactions.exchange_rate is 'Explicit source-to-destination rate snapshot for a cross-currency transfer; 1 for same-currency transfers.';

commit;

```

---

## 20261130125645_validate_cross_currency_transfer_snapshots.sql

```sql
begin;

create or replace function public.validate_financial_transaction_fx_snapshot()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_rate public.vdc_exchange_rates%rowtype;
  v_minor_unit smallint;
  v_expected_destination_amount numeric;
begin
  if new.transaction_type <> 'transfer' then
    return new;
  end if;

  if not exists (
    select 1 from public.vdc_enabled_currencies ec
    where ec.vdc_id = new.vdc_id
      and ec.currency_code = new.destination_currency
      and ec.is_enabled = true
  ) then
    raise exception 'Destination currency is not enabled for this VDC.';
  end if;

  if new.destination_currency = new.currency then
    if new.destination_amount is distinct from new.amount
       or new.exchange_rate is distinct from 1::numeric
       or new.exchange_rate_id is not null
       or new.exchange_rate_effective_at is not null
       or new.exchange_rate_source is not null
       or new.exchange_rate_reference is not null then
      raise exception 'Same-currency transfers must use equal amounts and rate 1, without an exchange-rate record.';
    end if;
    return new;
  end if;

  if new.exchange_rate_id is null then
    raise exception 'A recorded exchange-rate entry is required for a cross-currency transfer.';
  end if;

  select *
    into v_rate
  from public.vdc_exchange_rates r
  where r.id = new.exchange_rate_id
    and r.vdc_id = new.vdc_id
    and r.source_currency = new.currency
    and r.target_currency = new.destination_currency
    and r.rate = new.exchange_rate
    and r.effective_at = new.exchange_rate_effective_at
    and r.rate_source = new.exchange_rate_source
    and r.reference_note is not distinct from new.exchange_rate_reference
    and r.effective_at::date <= new.transaction_date
  for share;

  if not found then
    raise exception 'The exchange-rate snapshot does not match an effective rate recorded for this VDC.';
  end if;

  select c.minor_unit into v_minor_unit
  from public.currency_catalog c
  where c.currency_code = new.destination_currency
    and c.is_active = true;

  if not found then
    raise exception 'Destination currency is inactive or unavailable.';
  end if;

  v_expected_destination_amount := round(new.amount * new.exchange_rate, v_minor_unit);

  if new.destination_amount is distinct from v_expected_destination_amount then
    raise exception 'Destination amount does not match the recorded rate and currency precision. Expected %.', v_expected_destination_amount;
  end if;

  return new;
end;
$$;

revoke all on function public.validate_financial_transaction_fx_snapshot() from public, anon, authenticated;

drop trigger if exists validate_financial_transaction_fx_snapshot on public.financial_transactions;

create trigger validate_financial_transaction_fx_snapshot
before insert or update of transaction_type, vdc_id, currency, amount, transaction_date,
  destination_currency, destination_amount, exchange_rate, exchange_rate_id,
  exchange_rate_effective_at, exchange_rate_source, exchange_rate_reference
on public.financial_transactions
for each row execute function public.validate_financial_transaction_fx_snapshot();

commit;

```

---

## 20261130125755_remove_gmd_only_financial_trigger_checks.sql

```sql
begin;
create or replace function public.protect_financial_approval_limits()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
 if tg_op in ('UPDATE','DELETE') then raise exception 'Approval limits cannot be edited or deleted. Record a new formal resolution.'; end if;
 if new.recorded_by is distinct from auth.uid() then raise exception 'The recording officer must be the logged-in user.'; end if;
 if not exists(select 1 from public.vdc_enabled_currencies ec where ec.vdc_id=new.vdc_id and ec.currency_code=new.currency and ec.is_enabled)
    or new.maximum_amount<=0 or new.resolution_date>new.effective_from
    or btrim(coalesce(new.resolution_reference,''))='' or btrim(coalesce(new.decision_summary,''))='' then
   raise exception 'Invalid financial approval limit, currency or resolution details.';
 end if;
 if not exists(select 1 from public.members m join public.user_accounts ua on ua.member_id=m.id
   join public.member_role_assignments mra on mra.member_id=m.id and mra.vdc_id=m.vdc_id
   join public.roles r on r.id=mra.role_id join public.role_permissions rp on rp.role_id=r.id
   join public.permissions p on p.id=rp.permission_id
   where m.user_id=new.approved_by and m.vdc_id=new.vdc_id and m.status='approved'
   and ua.account_status='active' and mra.is_active and mra.start_date<=new.effective_from
   and (mra.end_date is null or mra.end_date>=new.effective_from)
   and r.role_code='chairperson' and p.permission_code='approve_payments') then
   raise exception 'The approving officer must be an active, authorised Chairperson of this VDC.';
 end if;
 return new;
end $$;

create or replace function public.validate_delegation_authority()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
 if new.delegated_permission='approve_payments' then
  if new.maximum_amount is null or new.maximum_amount<=0 or not exists(
   select 1 from public.financial_approval_limits l where l.vdc_id=new.vdc_id
    and l.resolution_reference=new.authority_reference and l.approved_by=new.delegating_officer
    and l.currency=new.currency and l.maximum_amount>=new.maximum_amount
    and l.resolution_date<=new.start_date and l.effective_from<=new.start_date
    and (l.effective_until is null or l.effective_until>=new.end_date)) then
   raise exception 'Approval delegation requires valid Chairperson-approved monetary authority in the same currency.';
  end if;
 elsif new.delegated_permission='reject_payments' then
  if new.maximum_amount is not null or nullif(btrim(coalesce(new.authority_reference,'')),'') is null then
   raise exception 'Rejection delegation requires no monetary limit and a written authority reference.';
  end if;
 else raise exception 'Unsupported delegation permission.';
 end if;
 return new;
end $$;

create or replace function public.validate_financial_delegation()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
 if tg_op='INSERT' then
  if new.recorded_by is distinct from auth.uid() or new.status is distinct from 'active'
   or new.delegated_permission not in ('approve_payments','reject_payments')
   or not exists(select 1 from public.vdc_enabled_currencies ec where ec.vdc_id=new.vdc_id and ec.currency_code=new.currency and ec.is_enabled)
   or new.start_date is null or new.end_date is null or new.end_date<new.start_date
   or new.delegating_officer=new.delegated_officer
   or nullif(btrim(coalesce(new.delegation_reason,'')),'') is null
   or nullif(btrim(coalesce(new.authority_reference,'')),'') is null
   or (new.delegated_permission='approve_payments' and (new.maximum_amount is null or new.maximum_amount<=0))
   or (new.delegated_permission='reject_payments' and new.maximum_amount is not null) then
   raise exception 'Invalid delegation details or currency.';
  end if;
  if not public.has_vdc_financial_permission(new.vdc_id,'approve_payments') then raise exception 'Chairperson approval permission required.'; end if;
  if not exists(select 1 from public.members m join public.user_accounts ua on ua.member_id=m.id
   join public.member_role_assignments a on a.member_id=m.id and a.vdc_id=m.vdc_id
   join public.roles r on r.id=a.role_id join public.role_permissions rp on rp.role_id=r.id
   join public.permissions p on p.id=rp.permission_id where m.user_id=new.delegating_officer
   and m.vdc_id=new.vdc_id and m.status='approved' and ua.account_status='active' and a.is_active
   and a.start_date<=current_date and (a.end_date is null or a.end_date>=current_date)
   and r.role_code='chairperson' and p.permission_code=new.delegated_permission) then
   raise exception 'Chairperson is not authorised for this permission.';
  end if;
  if not exists(select 1 from public.members m join public.user_accounts ua on ua.member_id=m.id
   join public.member_role_assignments a on a.member_id=m.id and a.vdc_id=m.vdc_id
   join public.roles r on r.id=a.role_id where m.user_id=new.delegated_officer and m.vdc_id=new.vdc_id
   and m.status='approved' and ua.account_status='active' and a.is_active and a.start_date<=new.start_date
   and (a.end_date is null or a.end_date>=new.end_date) and r.role_code='vice_chairperson') then
   raise exception 'Delegate must be an active Vice Chairperson.';
  end if;
  if exists(select 1 from public.financial_delegations d where d.vdc_id=new.vdc_id
   and d.delegated_officer=new.delegated_officer and d.delegated_permission=new.delegated_permission
   and d.status='active' and d.start_date<=new.end_date and d.end_date>=new.start_date) then
   raise exception 'Overlapping active delegation for this permission.';
  end if;
  return new;
 elsif tg_op='UPDATE' then
  if old.status<>'active' or new.status<>'revoked' or new.revoked_by is distinct from auth.uid()
   or nullif(btrim(coalesce(new.revocation_reason,'')),'') is null
   or new.vdc_id is distinct from old.vdc_id
   or new.delegating_officer is distinct from old.delegating_officer
   or new.delegated_officer is distinct from old.delegated_officer
   or new.delegation_reason is distinct from old.delegation_reason
   or new.authority_reference is distinct from old.authority_reference
   or new.start_date is distinct from old.start_date or new.end_date is distinct from old.end_date
   or new.recorded_by is distinct from old.recorded_by
   or new.delegated_permission is distinct from old.delegated_permission
   or new.maximum_amount is distinct from old.maximum_amount or new.currency is distinct from old.currency then
   raise exception 'Only a controlled delegation revocation is permitted.';
  end if;
  new.revoked_at:=coalesce(new.revoked_at,now()); return new;
 end if;
 raise exception 'Unsupported delegation operation.';
end $$;

create or replace function public.validate_financial_approval()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare v_required_permission text;
begin
 if new.officer_id is distinct from auth.uid() then raise exception 'Approval officer must be the logged-in user.'; end if;
 if new.acted_under_delegation is distinct from (new.delegation_id is not null) then raise exception 'Delegation details are inconsistent.'; end if;
 if new.decision='rejected' and nullif(btrim(new.comments),'') is null then raise exception 'A written rejection reason is required.'; end if;
 if new.approval_stage='verification' then
  if new.acted_under_delegation or not public.has_vdc_financial_permission(new.vdc_id,'verify_payments')
    or new.decision not in ('verified','rejected') then raise exception 'Unauthorised verification action.'; end if;
 elsif new.approval_stage='final_approval' then
  if new.decision not in ('approved','rejected') then raise exception 'Invalid final approval decision.'; end if;
  if new.decision='approved' then v_required_permission:='approve_payments'; else v_required_permission:='reject_payments'; end if;
  if new.acted_under_delegation then
   if not public.can_use_financial_delegation_for_action(new.vdc_id,new.payment_request_id,new.delegation_id,new.officer_id,v_required_permission) then
    raise exception 'No valid delegation for this decision.';
   end if;
  else
   if not public.has_vdc_financial_permission(new.vdc_id,v_required_permission) then raise exception 'Required final decision permission is missing.'; end if;
   if new.decision='approved' and not exists(select 1 from public.financial_payment_requests pr
    join public.financial_approval_limits l on l.vdc_id=pr.vdc_id
    where pr.id=new.payment_request_id and pr.vdc_id=new.vdc_id and l.approved_by=new.officer_id
    and l.currency=pr.currency and l.maximum_amount>=pr.amount and l.effective_from<=current_date
    and (l.effective_until is null or l.effective_until>=current_date)) then
    raise exception 'No valid approval limit in the request currency covers this payment.';
   end if;
  end if;
 else raise exception 'Invalid approval stage.';
 end if;
 if exists(select 1 from public.financial_payment_requests pr where pr.id=new.payment_request_id
  and pr.vdc_id=new.vdc_id and pr.requested_by=new.officer_id) then
  raise exception 'An officer cannot approve their own request.';
 end if;
 return new;
end $$;
commit;

```

---

## 20261130125820_make_delegations_and_approvals_currency_aware.sql

```sql
begin;
do $$
declare v_oid regprocedure; v_def text; v_new text;
begin
 v_oid:='public.can_use_financial_delegation(uuid,uuid,uuid,uuid)'::regprocedure;
 v_def:=pg_get_functiondef(v_oid);
 v_new:=regexp_replace(v_def,'AND[[:space:]]+d\.currency[[:space:]]*=[[:space:]]*''GMD''[[:space:]]+AND[[:space:]]+pr\.currency[[:space:]]*=[[:space:]]*''GMD''','AND d.currency = pr.currency','gi');
 v_new:=regexp_replace(v_new,'AND[[:space:]]+l\.currency[[:space:]]*=[[:space:]]*''GMD''','AND l.currency = d.currency','gi');
 if v_new=v_def or position('GMD' in v_new)>0 then raise exception 'Unexpected currency replacement in can_use_financial_delegation'; end if; execute v_new;

 v_oid:='public.can_use_financial_delegation_for_action(uuid,uuid,uuid,uuid,text)'::regprocedure;
 v_def:=pg_get_functiondef(v_oid);
 v_new:=regexp_replace(v_def,'AND[[:space:]]+d\.currency[[:space:]]*=[[:space:]]*''GMD''[[:space:]]+AND[[:space:]]+pr\.currency[[:space:]]*=[[:space:]]*''GMD''','AND d.currency = pr.currency','gi');
 v_new:=regexp_replace(v_new,'AND[[:space:]]+l\.currency[[:space:]]*=[[:space:]]*''GMD''','AND l.currency = d.currency','gi');
 if v_new=v_def or position('GMD' in v_new)>0 then raise exception 'Unexpected currency replacement in can_use_financial_delegation_for_action'; end if; execute v_new;

 v_oid:='public.can_use_financial_transaction_delegation(uuid,uuid,uuid,uuid,text)'::regprocedure;
 v_def:=pg_get_functiondef(v_oid);
 v_new:=regexp_replace(v_def,'AND[[:space:]]+t\.currency[[:space:]]*=[[:space:]]*''GMD''','','gi');
 v_new:=regexp_replace(v_new,'AND[[:space:]]+d\.currency[[:space:]]*=[[:space:]]*''GMD''','AND d.currency = t.currency','gi');
 v_new:=regexp_replace(v_new,'AND[[:space:]]+l\.currency[[:space:]]*=[[:space:]]*''GMD''','AND l.currency = d.currency','gi');
 if v_new=v_def or position('GMD' in v_new)>0 then raise exception 'Unexpected currency replacement in can_use_financial_transaction_delegation'; end if; execute v_new;

 v_oid:='public.record_financial_approval(uuid,text,text,text,uuid)'::regprocedure;
 v_def:=pg_get_functiondef(v_oid);
 v_new:=regexp_replace(v_def,'IF[[:space:]]+v_request\.currency[[:space:]]*<>[[:space:]]*''GMD''[[:space:]]+THEN[[:space:]]+RAISE[[:space:]]+EXCEPTION[[:space:]]+''Only GMD requests are supported\.'';[[:space:]]+END IF;','','gi');
 v_new:=regexp_replace(v_new,'AND[[:space:]]+l\.currency[[:space:]]*=[[:space:]]*''GMD''','AND l.currency = v_request.currency','gi');
 if v_new=v_def or position('GMD' in v_new)>0 then raise exception 'Unexpected currency replacement in record_financial_approval'; end if; execute v_new;

 v_oid:='public.record_financial_transaction_decision(uuid,text,text,uuid)'::regprocedure;
 v_def:=pg_get_functiondef(v_oid);
 v_new:=regexp_replace(v_def,'AND[[:space:]]+l\.currency[[:space:]]*=[[:space:]]*''GMD''','AND l.currency = (SELECT t.currency FROM public.financial_transactions t WHERE t.id = target_transaction_id)','gi');
 v_new:=replace(v_new,'No valid GMD approval limit covers this transaction.','No valid approval limit covers this transaction in its currency.');
 if v_new=v_def or position('GMD' in v_new)>0 then raise exception 'Unexpected currency replacement in record_financial_transaction_decision'; end if; execute v_new;
end $$;
commit;

```

---

## 20261130125844_support_multicurrency_transaction_submission_and_posting.sql

```sql
begin;

create or replace function public.submit_financial_transaction(target_transaction_id uuid)
returns boolean language plpgsql security definer set search_path = ''
as $$
declare
 v_vdc uuid; v_creator uuid; v_officer uuid:=auth.uid(); v_status text; v_type text;
 v_account_type text; v_bank_id uuid; v_cashbook_id uuid; v_dest_type text;
 v_dest_bank uuid; v_dest_cashbook uuid; v_amount numeric; v_currency text;
 v_destination_amount numeric; v_destination_currency text; v_date date;
 v_description text; v_account_vdc uuid; v_active boolean; v_account_currency text;
begin
 if v_officer is null then raise exception 'Authentication required.'; end if;
 select vdc_id,created_by,status,transaction_type,account_type,bank_account_id,cashbook_id,
  destination_account_type,destination_bank_account_id,destination_cashbook_id,amount,currency,
  destination_amount,destination_currency,transaction_date,description
 into v_vdc,v_creator,v_status,v_type,v_account_type,v_bank_id,v_cashbook_id,v_dest_type,
  v_dest_bank,v_dest_cashbook,v_amount,v_currency,v_destination_amount,v_destination_currency,v_date,v_description
 from public.financial_transactions where id=target_transaction_id for update;
 if not found then raise exception 'Transaction not found.'; end if;
 if v_creator<>v_officer then raise exception 'Only the transaction creator can submit it.'; end if;
 if v_status<>'draft' then raise exception 'Only draft transactions can be submitted.'; end if;
 if not public.has_vdc_financial_permission(v_vdc,'manage_finances') then raise exception 'You do not have permission to submit transactions.'; end if;
 if v_amount is null or v_amount<=0 or v_date is null or nullif(btrim(v_description),'') is null then
  raise exception 'Amount, transaction date and description are required.';
 end if;
 if v_account_type='bank' then
  select vdc_id,is_active,currency into v_account_vdc,v_active,v_account_currency from public.vdc_bank_accounts where id=v_bank_id for update;
 elsif v_account_type='cashbook' then
  select vdc_id,is_active,currency into v_account_vdc,v_active,v_account_currency from public.vdc_cashbooks where id=v_cashbook_id for update;
 else raise exception 'Invalid source account type.';
 end if;
 if not found or v_account_vdc<>v_vdc or v_active is distinct from true then raise exception 'Source account is missing, inactive or belongs to another VDC.'; end if;
 if v_account_currency<>v_currency then raise exception 'Source account currency does not match the transaction.'; end if;
 if v_type='transfer' then
  if v_destination_amount is null or v_destination_amount<=0 or v_destination_currency is null then
   raise exception 'Transfer destination amount and currency are required.';
  end if;
  if v_dest_type='bank' then
   select vdc_id,is_active,currency into v_account_vdc,v_active,v_account_currency from public.vdc_bank_accounts where id=v_dest_bank for update;
  elsif v_dest_type='cashbook' then
   select vdc_id,is_active,currency into v_account_vdc,v_active,v_account_currency from public.vdc_cashbooks where id=v_dest_cashbook for update;
  else raise exception 'Invalid destination account type.';
  end if;
  if not found or v_account_vdc<>v_vdc or v_active is distinct from true then raise exception 'Destination account is missing, inactive or belongs to another VDC.'; end if;
  if v_account_currency<>v_destination_currency then raise exception 'Destination account currency does not match the transfer destination currency.'; end if;
  if (v_account_type='bank' and v_dest_type='bank' and v_bank_id=v_dest_bank)
   or (v_account_type='cashbook' and v_dest_type='cashbook' and v_cashbook_id=v_dest_cashbook) then
   raise exception 'Source and destination accounts must differ.';
  end if;
 end if;
 update public.financial_transactions set status='pending_verification',updated_at=now() where id=target_transaction_id;
 return true;
end $$;

create or replace function public.post_financial_transaction(target_transaction_id uuid)
returns boolean language plpgsql security definer set search_path = ''
as $$
declare
 v_vdc_id uuid; v_creator uuid; v_officer uuid:=auth.uid(); v_status text; v_type text;
 v_account_type text; v_bank_id uuid; v_cashbook_id uuid; v_dest_type text;
 v_dest_bank_id uuid; v_dest_cashbook_id uuid; v_amount numeric; v_currency text;
 v_destination_amount numeric; v_destination_currency text; v_verifier uuid; v_approver uuid;
 v_account_vdc uuid; v_active boolean; v_account_currency text;
begin
 if v_officer is null then raise exception 'Authentication required.'; end if;
 select vdc_id,created_by,status,transaction_type,account_type,bank_account_id,cashbook_id,
  destination_account_type,destination_bank_account_id,destination_cashbook_id,amount,currency,
  destination_amount,destination_currency
 into v_vdc_id,v_creator,v_status,v_type,v_account_type,v_bank_id,v_cashbook_id,v_dest_type,
  v_dest_bank_id,v_dest_cashbook_id,v_amount,v_currency,v_destination_amount,v_destination_currency
 from public.financial_transactions where id=target_transaction_id for update;
 if not found then raise exception 'Transaction not found.'; end if;
 if v_status<>'approved' then raise exception 'Only approved transactions can be posted.'; end if;
 if not public.has_vdc_financial_permission(v_vdc_id,'manage_finances') then raise exception 'You do not have permission to post transactions.'; end if;
 if v_creator=v_officer then raise exception 'The creator cannot post their own transaction.'; end if;
 select officer_id into v_verifier from public.financial_transaction_approvals
  where transaction_id=target_transaction_id and approval_stage='verification' and decision='verified';
 if not found then raise exception 'A verification record is required.'; end if;
 select officer_id into v_approver from public.financial_transaction_approvals
  where transaction_id=target_transaction_id and approval_stage='approval' and decision='approved';
 if not found then raise exception 'An approval record is required.'; end if;
 if v_officer in (v_verifier,v_approver) then raise exception 'The verifier or approver cannot post the same transaction.'; end if;
 if v_account_type='bank' then
  select vdc_id,is_active,currency into v_account_vdc,v_active,v_account_currency from public.vdc_bank_accounts where id=v_bank_id for update;
 elsif v_account_type='cashbook' then
  select vdc_id,is_active,currency into v_account_vdc,v_active,v_account_currency from public.vdc_cashbooks where id=v_cashbook_id for update;
 else raise exception 'Invalid source account type.'; end if;
 if not found or v_account_vdc<>v_vdc_id or v_active is distinct from true then raise exception 'Source account is missing, inactive or belongs to another VDC.'; end if;
 if v_account_currency<>v_currency then raise exception 'Source account currency does not match the transaction.'; end if;
 if v_type='transfer' then
  if v_destination_amount is null or v_destination_currency is null then raise exception 'Transfer destination amount and currency are required.'; end if;
  if v_dest_type='bank' then
   select vdc_id,is_active,currency into v_account_vdc,v_active,v_account_currency from public.vdc_bank_accounts where id=v_dest_bank_id for update;
  elsif v_dest_type='cashbook' then
   select vdc_id,is_active,currency into v_account_vdc,v_active,v_account_currency from public.vdc_cashbooks where id=v_dest_cashbook_id for update;
  else raise exception 'Invalid destination account type.'; end if;
  if not found or v_account_vdc<>v_vdc_id or v_active is distinct from true then raise exception 'Destination account is missing, inactive or belongs to another VDC.'; end if;
  if v_account_currency<>v_destination_currency then raise exception 'Destination account currency does not match the transfer destination currency.'; end if;
  if v_account_type=v_dest_type and ((v_account_type='bank' and v_bank_id=v_dest_bank_id) or (v_account_type='cashbook' and v_cashbook_id=v_dest_cashbook_id)) then
   raise exception 'Source and destination accounts must be different.';
  end if;
 end if;
 insert into public.financial_ledger_entries(transaction_id,vdc_id,entry_leg,account_type,bank_account_id,cashbook_id,movement_type,amount,currency,posted_by)
 values(target_transaction_id,v_vdc_id,'primary',v_account_type,v_bank_id,v_cashbook_id,
  case when v_type='income' then 'inflow' else 'outflow' end,v_amount,v_currency,v_officer);
 if v_type='transfer' then
  insert into public.financial_ledger_entries(transaction_id,vdc_id,entry_leg,account_type,bank_account_id,cashbook_id,movement_type,amount,currency,posted_by)
  values(target_transaction_id,v_vdc_id,'destination',v_dest_type,v_dest_bank_id,v_dest_cashbook_id,
   'inflow',v_destination_amount,v_destination_currency,v_officer);
 end if;
 insert into public.financial_transaction_postings(transaction_id,vdc_id,posted_by) values(target_transaction_id,v_vdc_id,v_officer);
 update public.financial_transactions set status='posted',updated_at=now() where id=target_transaction_id;
 return true;
end $$;
commit;

```

---

## 20261130130155_protect_enabled_currencies_used_by_open_finance.sql

```sql
begin;
create or replace function public.prevent_disabling_vdc_main_currency()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
 if old.is_enabled and not new.is_enabled then
  if exists(select 1 from public.vdc_currency_settings s where s.vdc_id=old.vdc_id and s.main_currency=old.currency_code) then
   raise exception 'The VDC main currency cannot be disabled. Select another enabled main currency first.';
  end if;
  if exists(select 1 from public.vdc_bank_accounts a where a.vdc_id=old.vdc_id and a.currency=old.currency_code and a.is_active)
   or exists(select 1 from public.vdc_cashbooks a where a.vdc_id=old.vdc_id and a.currency=old.currency_code and a.is_active) then
   raise exception 'Currency cannot be disabled while an active bank account or cashbook uses it.';
  end if;
  if exists(select 1 from public.financial_payment_requests r where r.vdc_id=old.vdc_id and r.currency=old.currency_code
    and r.status in ('draft','pending_verification','pending_approval','approved')) then
   raise exception 'Currency cannot be disabled while payment requests remain open.';
  end if;
  if exists(select 1 from public.financial_transactions t where t.vdc_id=old.vdc_id
    and (t.currency=old.currency_code or t.destination_currency=old.currency_code)
    and t.status in ('draft','pending_verification','pending_approval','approved')) then
   raise exception 'Currency cannot be disabled while transactions remain unposted or awaiting a decision.';
  end if;
  if exists(select 1 from public.financial_delegations d where d.vdc_id=old.vdc_id and d.currency=old.currency_code
    and d.status='active' and current_date between d.start_date and d.end_date) then
   raise exception 'Currency cannot be disabled while an active delegation uses it.';
  end if;
  if exists(select 1 from public.financial_approval_limits l where l.vdc_id=old.vdc_id and l.currency=old.currency_code
    and l.effective_from<=current_date and (l.effective_until is null or l.effective_until>=current_date)) then
   raise exception 'Currency cannot be disabled while a current approval limit uses it.';
  end if;
 end if;
 if not old.is_enabled and new.is_enabled then
  new.disabled_at:=null; new.disabled_by:=null; new.enabled_at:=now(); new.enabled_by:=auth.uid();
 elsif old.is_enabled and not new.is_enabled then
  new.disabled_at:=now(); new.disabled_by:=auth.uid();
 end if;
 return new;
end $$;

do $$
declare v_oid regprocedure; v_def text; v_new text; v_guard text;
begin
 v_guard := $guard$PERFORM 1 FROM public.vdc_enabled_currencies ec WHERE ec.vdc_id = VDCVAR AND ec.currency_code = v_currency AND ec.is_enabled = true FOR SHARE;
IF NOT FOUND THEN RAISE EXCEPTION 'Transaction currency is not enabled for this VDC.'; END IF;
IF v_type = 'transfer' THEN
 PERFORM 1 FROM public.vdc_enabled_currencies ec WHERE ec.vdc_id = VDCVAR AND ec.currency_code = v_destination_currency AND ec.is_enabled = true FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Destination currency is not enabled for this VDC.'; END IF;
END IF;
$guard$;
 v_oid:='public.submit_financial_transaction(uuid)'::regprocedure;
 v_def:=pg_get_functiondef(v_oid);
 v_new:=regexp_replace(v_def,'IF[[:space:]]+v_account_type[[:space:]]*=[[:space:]]*''bank''[[:space:]]+THEN',replace(v_guard,'VDCVAR','v_vdc') || 'IF v_account_type = ''bank'' THEN','i');
 if v_new=v_def then raise exception 'Could not add currency lock checks to submit_financial_transaction.'; end if;
 execute v_new;
 v_oid:='public.post_financial_transaction(uuid)'::regprocedure;
 v_def:=pg_get_functiondef(v_oid);
 v_new:=regexp_replace(v_def,'IF[[:space:]]+v_account_type[[:space:]]*=[[:space:]]*''bank''[[:space:]]+THEN',replace(v_guard,'VDCVAR','v_vdc_id') || 'IF v_account_type = ''bank'' THEN','i');
 if v_new=v_def then raise exception 'Could not add currency lock checks to post_financial_transaction.'; end if;
 execute v_new;
end $$;
commit;

```

---

## 20261130142000_allow_verifiers_and_rejectors_to_review_finance_accounts.sql

```sql
-- Allow officers authorised to verify or reject financial actions to inspect
-- the account and currency details attached to those actions. This is read-only.
DROP POLICY IF EXISTS bank_accounts_view ON public.vdc_bank_accounts;
CREATE POLICY bank_accounts_view
ON public.vdc_bank_accounts
FOR SELECT
TO authenticated
USING (
  has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR has_vdc_financial_permission(vdc_id, 'verify_payments')
  OR has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR has_vdc_financial_permission(vdc_id, 'reject_payments')
  OR has_vdc_financial_permission(vdc_id, 'audit_records')
);

DROP POLICY IF EXISTS cashbooks_view ON public.vdc_cashbooks;
CREATE POLICY cashbooks_view
ON public.vdc_cashbooks
FOR SELECT
TO authenticated
USING (
  has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR has_vdc_financial_permission(vdc_id, 'verify_payments')
  OR has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR has_vdc_financial_permission(vdc_id, 'reject_payments')
  OR has_vdc_financial_permission(vdc_id, 'audit_records')
);

DROP POLICY IF EXISTS vdc_currency_settings_read ON public.vdc_currency_settings;
CREATE POLICY vdc_currency_settings_read
ON public.vdc_currency_settings
FOR SELECT
TO authenticated
USING (
  has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR has_vdc_financial_permission(vdc_id, 'verify_payments')
  OR has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR has_vdc_financial_permission(vdc_id, 'reject_payments')
  OR has_vdc_financial_permission(vdc_id, 'audit_records')
);

DROP POLICY IF EXISTS vdc_enabled_currencies_read ON public.vdc_enabled_currencies;
CREATE POLICY vdc_enabled_currencies_read
ON public.vdc_enabled_currencies
FOR SELECT
TO authenticated
USING (
  has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR has_vdc_financial_permission(vdc_id, 'verify_payments')
  OR has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR has_vdc_financial_permission(vdc_id, 'reject_payments')
  OR has_vdc_financial_permission(vdc_id, 'audit_records')
);

DROP POLICY IF EXISTS vdc_exchange_rates_read ON public.vdc_exchange_rates;
CREATE POLICY vdc_exchange_rates_read
ON public.vdc_exchange_rates
FOR SELECT
TO authenticated
USING (
  has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR has_vdc_financial_permission(vdc_id, 'verify_payments')
  OR has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR has_vdc_financial_permission(vdc_id, 'reject_payments')
  OR has_vdc_financial_permission(vdc_id, 'audit_records')
);

```

---

## 20261130190000_financial_transaction_action_receipts.sql

```sql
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

```

---

## 20261130190500_revoke_transaction_receipt_trigger_function_execute.sql

```sql
-- Trigger-only SECURITY DEFINER helpers must not be callable through PostgREST RPC.
revoke all on function public.capture_financial_transaction_created_receipt() from public, anon, authenticated;
revoke all on function public.capture_financial_transaction_status_receipt() from public, anon, authenticated;
revoke all on function public.capture_financial_transaction_approval_receipt() from public, anon, authenticated;

```

---

## 20261130194000_validate_financial_transaction_currency_precision.sql

```sql
-- Enforce each currency's minor-unit precision at the database boundary.
-- This protects income, expenditure and transfer amounts from direct API bypasses.
create or replace function public.validate_financial_transaction_currency_precision()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_source_minor smallint;
  v_destination_minor smallint;
begin
  select c.minor_unit into v_source_minor
  from public.currency_catalog c
  where c.currency_code = new.currency and c.is_active = true;

  if not found then
    raise exception 'Transaction currency is inactive or unavailable.';
  end if;

  if new.amount is null or new.amount <= 0
     or new.amount <> round(new.amount, v_source_minor) then
    raise exception 'Source amount must be positive and respect the % minor-unit precision for %.',
      v_source_minor, new.currency;
  end if;

  if new.transaction_type = 'transfer' then
    select c.minor_unit into v_destination_minor
    from public.currency_catalog c
    where c.currency_code = new.destination_currency and c.is_active = true;

    if not found then
      raise exception 'Destination currency is inactive or unavailable.';
    end if;

    if new.destination_amount is null or new.destination_amount <= 0
       or new.destination_amount <> round(new.destination_amount, v_destination_minor) then
      raise exception 'Destination amount must be positive and respect the % minor-unit precision for %.',
        v_destination_minor, new.destination_currency;
    end if;
  end if;

  return new;
end;
$$;

revoke all on function public.validate_financial_transaction_currency_precision() from public, anon, authenticated;

drop trigger if exists validate_financial_transaction_currency_precision on public.financial_transactions;
create trigger validate_financial_transaction_currency_precision
before insert or update of amount, currency, destination_amount, destination_currency, transaction_type
on public.financial_transactions
for each row execute function public.validate_financial_transaction_currency_precision();

```

---

## 20261130202000_restrict_finance_account_visibility_by_role.sql

```sql
-- Tighten financial account visibility and expose only role-scoped references to reviewers.
DROP POLICY IF EXISTS bank_accounts_view ON public.vdc_bank_accounts;
CREATE POLICY bank_accounts_view ON public.vdc_bank_accounts
FOR SELECT TO authenticated
USING (public.has_vdc_financial_permission(vdc_id, 'manage_finances') OR public.has_vdc_financial_permission(vdc_id, 'audit_records'));
DROP POLICY IF EXISTS cashbooks_view ON public.vdc_cashbooks;
CREATE POLICY cashbooks_view ON public.vdc_cashbooks
FOR SELECT TO authenticated
USING (public.has_vdc_financial_permission(vdc_id, 'manage_finances') OR public.has_vdc_financial_permission(vdc_id, 'audit_records'));
DROP POLICY IF EXISTS vdc_currency_settings_read ON public.vdc_currency_settings;
CREATE POLICY vdc_currency_settings_read ON public.vdc_currency_settings
FOR SELECT TO authenticated
USING (public.has_vdc_financial_permission(vdc_id, 'manage_finances') OR public.has_vdc_financial_permission(vdc_id, 'audit_records'));
DROP POLICY IF EXISTS vdc_enabled_currencies_read ON public.vdc_enabled_currencies;
CREATE POLICY vdc_enabled_currencies_read ON public.vdc_enabled_currencies
FOR SELECT TO authenticated
USING (public.has_vdc_financial_permission(vdc_id, 'manage_finances') OR public.has_vdc_financial_permission(vdc_id, 'audit_records'));
DROP POLICY IF EXISTS vdc_exchange_rates_read ON public.vdc_exchange_rates;
CREATE POLICY vdc_exchange_rates_read ON public.vdc_exchange_rates
FOR SELECT TO authenticated
USING (public.has_vdc_financial_permission(vdc_id, 'manage_finances') OR public.has_vdc_financial_permission(vdc_id, 'audit_records'));

CREATE OR REPLACE FUNCTION public.get_financial_account_labels(target_vdc_id uuid)
RETURNS TABLE (account_type text, account_id uuid, account_label text, institution_label text, currency text, is_active boolean, purpose text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
BEGIN
  IF (SELECT auth.uid()) IS NULL OR NOT (
    public.has_vdc_financial_permission(target_vdc_id, 'view_finances')
    OR public.has_vdc_financial_permission(target_vdc_id, 'audit_records')
  ) THEN
    RAISE EXCEPTION 'You are not authorised to view financial account references.' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
    SELECT 'bank'::text, b.id, b.account_name, b.bank_name, b.currency, b.is_active, NULL::text
    FROM public.vdc_bank_accounts b WHERE b.vdc_id = target_vdc_id
    UNION ALL
    SELECT 'cashbook'::text, c.id, c.cashbook_name, NULL::text, c.currency, c.is_active, c.purpose
    FROM public.vdc_cashbooks c WHERE c.vdc_id = target_vdc_id;
END;
$function$;
REVOKE ALL ON FUNCTION public.get_financial_account_labels(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_financial_account_labels(uuid) TO authenticated;

CREATE OR REPLACE FUNCTION public.get_my_vdc_role_codes(target_vdc_id uuid)
RETURNS TABLE (role_code text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = ''
AS $function$
  SELECT DISTINCT r.role_code
  FROM public.user_accounts ua
  JOIN public.members m ON m.id = ua.member_id
  JOIN public.member_role_assignments a ON a.member_id = m.id AND a.vdc_id = m.vdc_id
  JOIN public.roles r ON r.id = a.role_id
  WHERE ua.id = (SELECT auth.uid()) AND ua.account_status = 'active'
    AND m.status = 'approved' AND m.vdc_id = target_vdc_id
    AND a.is_active = true
    AND (a.start_date IS NULL OR a.start_date <= CURRENT_DATE)
    AND (a.end_date IS NULL OR a.end_date >= CURRENT_DATE)
    AND r.is_active = true;
$function$;
REVOKE ALL ON FUNCTION public.get_my_vdc_role_codes(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_vdc_role_codes(uuid) TO authenticated;

```
