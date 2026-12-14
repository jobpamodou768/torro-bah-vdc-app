-- Financial debt records have no authenticated approval/update workflow yet.
-- Permit clients to create draft proposals only; prevent direct status promotion,
-- retrospective amendment, or deletion until a separately tested workflow exists.
revoke update, delete on table public.financial_debts from public, anon, authenticated;
drop policy if exists financial_debts_update on public.financial_debts;

create or replace function public.protect_financial_debt_record()
returns trigger
language plpgsql
set search_path to ''
as $function$
begin
  if current_user in ('postgres', 'service_role') then
    if tg_op = 'DELETE' then
      return old;
    end if;
    return new;
  end if;

  if tg_op = 'INSERT' then
    if auth.uid() is null
       or new.created_by is distinct from auth.uid()
       or new.status is distinct from 'draft' then
      raise exception 'Authenticated users may create only their own draft debt records.';
    end if;
    return new;
  end if;

  raise exception 'Financial debt records cannot be changed or deleted directly. Use an authorised debt workflow.';
end;
$function$;

drop trigger if exists protect_financial_debt_record_trigger on public.financial_debts;
create trigger protect_financial_debt_record_trigger
before insert or update or delete on public.financial_debts
for each row execute function public.protect_financial_debt_record();

revoke all on function public.protect_financial_debt_record() from public, anon, authenticated;
