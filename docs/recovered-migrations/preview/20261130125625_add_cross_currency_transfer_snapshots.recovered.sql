-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130125625
-- Ledger name: add_cross_currency_transfer_snapshots
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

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
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.financial_transactions'::regclass
      and conname='financial_transactions_destination_currency_fkey'
  ) then
    alter table public.financial_transactions
      add constraint financial_transactions_destination_currency_fkey
      foreign key (destination_currency)
      references public.currency_catalog(currency_code);
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid='public.financial_transactions'::regclass
      and conname='financial_transactions_exchange_rate_id_fkey'
  ) then
    alter table public.financial_transactions
      add constraint financial_transactions_exchange_rate_id_fkey
      foreign key (exchange_rate_id)
      references public.vdc_exchange_rates(id);
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid='public.financial_transactions'::regclass
      and conname='financial_transactions_destination_amount_positive'
  ) then
    alter table public.financial_transactions
      add constraint financial_transactions_destination_amount_positive
      check (destination_amount is null or destination_amount > 0);
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid='public.financial_transactions'::regclass
      and conname='financial_transactions_exchange_rate_positive'
  ) then
    alter table public.financial_transactions
      add constraint financial_transactions_exchange_rate_positive
      check (exchange_rate is null or exchange_rate > 0);
  end if;

  if not exists (
    select 1 from pg_constraint
    where conrelid='public.financial_transactions'::regclass
      and conname='financial_transactions_transfer_fx_snapshot_check'
  ) then
    alter table public.financial_transactions
      add constraint financial_transactions_transfer_fx_snapshot_check
      check (
        (
          transaction_type <> 'transfer'
          and destination_amount is null
          and destination_currency is null
          and exchange_rate is null
          and exchange_rate_id is null
          and exchange_rate_effective_at is null
          and exchange_rate_source is null
          and exchange_rate_reference is null
        )
        or
        (
          transaction_type = 'transfer'
          and destination_currency is not null
          and destination_amount is not null
          and (
            (
              destination_currency = currency
              and destination_amount = amount
              and exchange_rate = 1
              and exchange_rate_id is null
              and exchange_rate_effective_at is null
              and exchange_rate_source is null
            )
            or
            (
              destination_currency <> currency
              and exchange_rate > 0
              and exchange_rate_id is not null
              and exchange_rate_effective_at is not null
              and nullif(btrim(exchange_rate_source), '') is not null
            )
          )
        )
      );
  end if;
end $$;

comment on column public.financial_transactions.destination_amount is
  'Explicit amount credited to the destination account for a transfer; never inferred silently.';
comment on column public.financial_transactions.exchange_rate_id is
  'Reference to the VDC rate record used; the other exchange_rate_* columns preserve the immutable posting snapshot.';
comment on column public.financial_transactions.exchange_rate is
  'Explicit source-to-destination rate snapshot for a cross-currency transfer; 1 for same-currency transfers.';

commit;

