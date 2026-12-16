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


-- Main trigger-only function ACL regression (same disposable PostgreSQL job).
do $roles$
begin
 if not exists(select 1 from pg_roles where rolname='anon') then create role anon; end if;
 if not exists(select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
 if not exists(select 1 from pg_roles where rolname='service_role') then create role service_role; end if;
end
$roles$;

create table public.trigger_acl_probe(id integer primary key, note text);
create table public.trigger_acl_probe_receipts(probe_id integer not null);

do $setup$
declare
 v_name text;
 v_names text[]:=array[
  'assign_membership_id','check_membership_verification',
  'protect_debt_repayment_history','protect_financial_ledger_entry',
  'protect_financial_transaction','protect_membership_id',
  'protect_new_payment_request','protect_verification_decision',
  'validate_financial_debt_repayment','validate_payment_request_member',
  'validate_vdc_group_member_scope'
 ];
begin
 foreach v_name in array v_names loop
  execute format(
   'create function public.%I() returns trigger language plpgsql as $body$ begin insert into public.trigger_acl_probe_receipts(probe_id) values (new.id); return new; end $body$',
   v_name
  );
  execute format('grant execute on function public.%I() to service_role',v_name);
  execute format(
   'create trigger %I before insert on public.trigger_acl_probe for each row execute function public.%I()',
   v_name||'_probe',v_name
  );
 end loop;
end
$setup$;

grant insert on public.trigger_acl_probe to authenticated;
grant select, insert on public.trigger_acl_probe_receipts to authenticated;

\ir ../supabase/migrations/20261216130000_revoke_main_trigger_only_function_execute.sql

do $assert_acl$
declare
 v_name text;
 v_names text[]:=array[
  'assign_membership_id','check_membership_verification',
  'protect_debt_repayment_history','protect_financial_ledger_entry',
  'protect_financial_transaction','protect_membership_id',
  'protect_new_payment_request','protect_verification_decision',
  'validate_financial_debt_repayment','validate_payment_request_member',
  'validate_vdc_group_member_scope'
 ];
 v_proc regprocedure;
begin
 foreach v_name in array v_names loop
  v_proc:=format('public.%I()',v_name)::regprocedure;
  if has_function_privilege('anon',v_proc,'EXECUTE')
   or has_function_privilege('authenticated',v_proc,'EXECUTE')
   or exists (
    select 1 from pg_proc p, lateral aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
    where p.oid=v_proc and a.grantee=0 and a.privilege_type='EXECUTE'
   ) then
   raise exception 'PUBLIC/anon/authenticated retains trigger-only EXECUTE: %',v_proc;
  end if;
  if not has_function_privilege('service_role',v_proc,'EXECUTE') then
   raise exception 'Existing service_role EXECUTE grant was not preserved: %',v_proc;
  end if;
 end loop;
 if (select count(*) from pg_trigger where tgrelid='public.trigger_acl_probe'::regclass and not tgisinternal)<>11 then
  raise exception 'Expected all 11 pre-existing triggers to remain attached';
 end if;
end
$assert_acl$;

set role authenticated;
insert into public.trigger_acl_probe(id,note) values (1,'trigger must still run');
reset role;

do $assert_trigger$
begin
 if (select count(*) from public.trigger_acl_probe_receipts where probe_id=1)<>11 then
  raise exception 'One or more trigger functions failed after EXECUTE revocation';
 end if;
end
$assert_trigger$;
