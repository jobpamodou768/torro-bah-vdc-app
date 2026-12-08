-- HISTORICAL BRANCH CANDIDATE — NOT RECOVERED FROM THE LEDGER PAYLOAD
-- Candidate path: supabase/migrations/20261130123000_multi_currency_foundation.sql
-- Candidate branch: feature/finance-review-receipts
-- Candidate branch head reviewed: 6abc38397b1ebaa517ddd4a41cfbb257e20bcc5a
-- Candidate source blob SHA: cb372683c2ffdeed5fc20daae74e43ea8ca89b24
-- Candidate file commit: 61009aebb47cb42fd80a2d10075784495d6c6191
-- Finance Preview ledger entry: 20261130123000 / multi_currency_foundation
-- The hosted ledger row has statements = NULL, so byte-for-byte identity cannot be established.
-- Current schema and later migrations corroborate the objects in this candidate, but do not prove it was the exact applied text.
-- ARCHIVAL REVIEW ONLY. Do not replay or move into supabase/migrations/ without independent review.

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
