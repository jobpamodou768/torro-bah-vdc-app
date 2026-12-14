\set ON_ERROR_STOP on

create role anon;
create role authenticated;
create role service_role;

create schema auth;
create or replace function auth.uid()
returns uuid language sql stable
as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;

create table public.financial_payment_requests (
  id uuid primary key,
  vdc_id uuid not null,
  requested_by uuid not null,
  amount numeric not null,
  currency text not null,
  status text not null,
  verified_by uuid,
  verified_at timestamptz,
  verification_notes text,
  approved_by uuid,
  approved_at timestamptz,
  approval_notes text,
  rejected_by uuid,
  rejected_at timestamptz,
  rejection_reason text,
  updated_at timestamptz not null default now()
);
create table public.financial_approvals (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null,
  payment_request_id uuid not null,
  approval_stage text not null,
  decision text not null,
  officer_id uuid not null,
  acted_under_delegation boolean not null,
  delegation_id uuid,
  comments text,
  decision_date timestamptz not null,
  created_at timestamptz not null default now()
);
create table public.financial_approval_limits (
  vdc_id uuid not null,
  approved_by uuid not null,
  currency text not null,
  maximum_amount numeric not null,
  effective_from date not null,
  effective_until date
);

create or replace function public.has_vdc_financial_permission(uuid,text)
returns boolean language sql stable security definer set search_path to ''
as $$ select $2 = any(string_to_array(coalesce(current_setting('test.permissions',true),''),',')) $$;
create or replace function public.can_use_financial_delegation_for_action(uuid,uuid,uuid,uuid,text)
returns boolean language sql stable security definer set search_path to ''
as $$ select false $$;

create or replace function public.validate_financial_approval()
returns trigger language plpgsql security definer set search_path to ''
as $$ begin return new; end $$;
create trigger validate_financial_approval_trigger
before insert on public.financial_approvals
for each row execute function public.validate_financial_approval();

create function public.record_financial_approval(uuid,text,text,text,uuid)
returns uuid language sql security definer set search_path to ''
as $$ select null::uuid $$;

grant select,insert on public.financial_approvals to authenticated;

\i supabase/migrations/20261214100400_lock_legacy_financial_approval_workflow.sql

insert into public.financial_payment_requests
  (id,vdc_id,requested_by,amount,currency,status)
values
  ('10000000-0000-0000-0000-000000000001',
   '20000000-0000-0000-0000-000000000001',
   '30000000-0000-0000-0000-000000000001',500,'GMD','pending_verification'),
  ('10000000-0000-0000-0000-000000000002',
   '20000000-0000-0000-0000-000000000001',
   '30000000-0000-0000-0000-000000000001',250,'GMD','pending_verification');

insert into public.financial_approval_limits
  (vdc_id,approved_by,currency,maximum_amount,effective_from,effective_until)
values
  ('20000000-0000-0000-0000-000000000001',
   '50000000-0000-0000-0000-000000000001','GMD',1000,current_date,null);

do $$
declare
  caught boolean := false;
begin
  -- Secretary General verifies the request.
  perform set_config('request.jwt.claim.sub','40000000-0000-0000-0000-000000000001',false);
  perform set_config('test.permissions','verify_payments',false);
  perform public.record_financial_approval(
    '10000000-0000-0000-0000-000000000001','verification','verified',null,null
  );

  -- The same officer must not make the final decision.
  begin
    perform public.record_financial_approval(
      '10000000-0000-0000-0000-000000000001','final_approval','approved',null,null
    );
  exception when others then
    caught := sqlerrm = 'The verifier cannot make the final decision on the same request.';
    if not caught then raise; end if;
  end;
  if not caught then raise exception 'FAIL: verifier was allowed to make the final decision'; end if;

  -- The trigger independently blocks the same verifier even if a direct
  -- table INSERT grant is accidentally restored later.
  caught := false;
  begin
    insert into public.financial_approvals
      (vdc_id,payment_request_id,approval_stage,decision,officer_id,
       acted_under_delegation,delegation_id,comments,decision_date)
    values
      ('20000000-0000-0000-0000-000000000001',
       '10000000-0000-0000-0000-000000000001',
       'final_approval','approved',
       '40000000-0000-0000-0000-000000000001',false,null,null,now());
  exception when others then
    caught := sqlerrm = 'The verifier cannot make the final decision on the same request.';
    if not caught then raise; end if;
  end;
  if not caught then raise exception 'FAIL: trigger did not block verifier self-approval'; end if;

  -- A distinct Chairperson with a valid limit can approve.
  perform set_config('request.jwt.claim.sub','50000000-0000-0000-0000-000000000001',false);
  perform set_config('test.permissions','approve_payments',false);
  perform public.record_financial_approval(
    '10000000-0000-0000-0000-000000000001','final_approval','approved',null,null
  );

  if (select status from public.financial_payment_requests
      where id='10000000-0000-0000-0000-000000000001') <> 'approved' then
    raise exception 'FAIL: independent Chairperson approval did not complete';
  end if;

  -- Final approval cannot be inserted before verification.
  caught := false;
  begin
    insert into public.financial_approvals
      (vdc_id,payment_request_id,approval_stage,decision,officer_id,
       acted_under_delegation,delegation_id,comments,decision_date)
    values
      ('20000000-0000-0000-0000-000000000001',
       '10000000-0000-0000-0000-000000000002',
       'final_approval','approved',
       '50000000-0000-0000-0000-000000000001',false,null,null,now());
  exception when others then
    caught := sqlerrm = 'Only verified requests awaiting final approval may receive a final decision.';
    if not caught then raise; end if;
  end;
  if not caught then raise exception 'FAIL: final approval was allowed before verification'; end if;

  if has_table_privilege('authenticated','public.financial_approvals','INSERT') then
    raise exception 'FAIL: authenticated retains direct INSERT on financial_approvals';
  end if;
  if exists (
    select 1 from pg_policies
    where schemaname='public' and tablename='financial_approvals'
      and policyname='financial_approvals_insert'
  ) then
    raise exception 'FAIL: obsolete direct-insert policy remains';
  end if;
end $$;

select 'PASS: legacy finance workflow enforces distinct verifier/approver, request-state sequencing, and RPC-only client writes' as result;
