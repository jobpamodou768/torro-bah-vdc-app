\set ON_ERROR_STOP on
begin;

create table public.financial_approval_limits (
  id uuid primary key default gen_random_uuid(),
  recorded_by uuid not null,
  approved_by uuid not null
);

-- A valid, independent officer pair already exists before the migration.
insert into public.financial_approval_limits(recorded_by,approved_by)
values ('10000000-0000-4000-8000-000000000001',
        '10000000-0000-4000-8000-000000000002');

\ir ../supabase/migrations/202612160001_enforce_independent_financial_limit_officers.sql

do $test$
declare
  rejected boolean := false;
begin
  begin
    insert into public.financial_approval_limits(recorded_by,approved_by)
    values ('10000000-0000-4000-8000-000000000003',
            '10000000-0000-4000-8000-000000000003');
  exception when check_violation then
    rejected := true;
  end;

  if not rejected then
    raise exception 'The same account was able to record and approve a financial limit';
  end if;

  insert into public.financial_approval_limits(recorded_by,approved_by)
  values ('10000000-0000-4000-8000-000000000004',
          '10000000-0000-4000-8000-000000000005');

  if (select count(*) from public.financial_approval_limits) <> 2 then
    raise exception 'Valid independent approval-limit officers were not preserved';
  end if;
end
$test$;

rollback;
