-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130133027
-- Ledger name: 20261130194000_validate_financial_transaction_currency_precision
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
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

