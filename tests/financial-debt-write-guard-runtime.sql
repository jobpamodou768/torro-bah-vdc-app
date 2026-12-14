\set ON_ERROR_STOP on

create role anon;
create role authenticated;
create role service_role bypassrls;

create schema auth;
create or replace function auth.uid()
returns uuid language sql stable
as $uid$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $uid$;
grant usage on schema auth to anon, authenticated, service_role;
grant execute on function auth.uid() to anon, authenticated, service_role;

create table public.financial_debts (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null,
  debt_direction text not null,
  debt_category text not null,
  counterparty_name text not null,
  description text not null,
  principal_amount numeric not null,
  currency text not null default 'GMD',
  status text not null default 'draft',
  created_by uuid not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

alter table public.financial_debts enable row level security;
grant select, insert, update, delete on public.financial_debts to authenticated;
grant all on public.financial_debts to service_role;
create policy financial_debts_insert on public.financial_debts
  for insert to authenticated
  with check (created_by = auth.uid());
create policy financial_debts_update on public.financial_debts
  for update to authenticated
  using (true) with check (true);

\i supabase/migrations/20261214100500_lock_financial_debt_direct_writes.sql

-- Authenticated users may create their own draft only.
set role authenticated;
select set_config('request.jwt.claim.sub','40000000-0000-0000-0000-000000000001',false);
insert into public.financial_debts
  (vdc_id,debt_direction,debt_category,counterparty_name,description,principal_amount,created_by)
values
  ('20000000-0000-0000-0000-000000000001','payable','loan','Test lender','Draft debt',500,
   '40000000-0000-0000-0000-000000000001');

do $test$
declare caught boolean := false;
begin
  begin
    insert into public.financial_debts
      (vdc_id,debt_direction,debt_category,counterparty_name,description,principal_amount,status,created_by)
    values
      ('20000000-0000-0000-0000-000000000001','payable','loan','Test lender','Attempted promotion',500,'active',
       '40000000-0000-0000-0000-000000000001');
  exception when others then
    caught := sqlerrm = 'Authenticated users may create only their own draft debt records.';
    if not caught then raise; end if;
  end;
  if not caught then raise exception 'FAIL: authenticated user promoted a debt directly to active'; end if;

  if has_table_privilege('authenticated','public.financial_debts','UPDATE') then
    raise exception 'FAIL: authenticated retains direct UPDATE on financial_debts';
  end if;
  if has_table_privilege('authenticated','public.financial_debts','DELETE') then
    raise exception 'FAIL: authenticated retains direct DELETE on financial_debts';
  end if;
  if exists (select 1 from pg_policies where schemaname='public'
      and tablename='financial_debts' and policyname='financial_debts_update') then
    raise exception 'FAIL: obsolete debt update policy remains';
  end if;
end
$test$;
reset role;

-- Trusted backend access is retained; service_role can perform controlled
-- workflow writes while authenticated clients cannot mutate history.
set role service_role;
insert into public.financial_debts
  (vdc_id,debt_direction,debt_category,counterparty_name,description,principal_amount,status,created_by)
values
  ('20000000-0000-0000-0000-000000000001','payable','loan','Backend lender','Approved backend record',500,'active',
   '40000000-0000-0000-0000-000000000001');
update public.financial_debts set status='settled'
where counterparty_name='Backend lender';
reset role;

do $test$
begin
  if not has_table_privilege('service_role','public.financial_debts','INSERT')
     or not has_table_privilege('service_role','public.financial_debts','UPDATE')
     or not has_table_privilege('service_role','public.financial_debts','DELETE') then
    raise exception 'FAIL: service_role privileges were not preserved';
  end if;
  if (select status from public.financial_debts where counterparty_name='Backend lender') <> 'settled' then
    raise exception 'FAIL: trusted backend workflow update did not work';
  end if;
end
$test$;

select 'PASS: debt records are draft-only for authenticated creation; direct client mutation is blocked and service_role access is preserved' as result;
