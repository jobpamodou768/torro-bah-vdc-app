-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130125645
-- Ledger name: validate_cross_currency_transfer_snapshots
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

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

  select c.minor_unit
    into v_minor_unit
  from public.currency_catalog c
  where c.currency_code = new.destination_currency
    and c.is_active = true;

  if not found then
    raise exception 'Destination currency is inactive or unavailable.';
  end if;

  v_expected_destination_amount :=
    round(new.amount * new.exchange_rate, v_minor_unit);

  if new.destination_amount is distinct from v_expected_destination_amount then
    raise exception 'Destination amount does not match the recorded rate and currency precision. Expected %.',
      v_expected_destination_amount;
  end if;

  return new;
end;
$$;

revoke all on function public.validate_financial_transaction_fx_snapshot()
  from public, anon, authenticated;

drop trigger if exists validate_financial_transaction_fx_snapshot
  on public.financial_transactions;

create trigger validate_financial_transaction_fx_snapshot
before insert or update of
  transaction_type, vdc_id, currency, amount, transaction_date,
  destination_currency, destination_amount, exchange_rate,
  exchange_rate_id, exchange_rate_effective_at,
  exchange_rate_source, exchange_rate_reference
on public.financial_transactions
for each row
execute function public.validate_financial_transaction_fx_snapshot();

commit;

