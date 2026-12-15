\set ON_ERROR_STOP on

create role anon;
create role authenticated;
create role service_role;

create schema auth;
create function auth.uid()
returns uuid language sql stable
as $$ select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid $$;

create table public.financial_transactions (
  id uuid primary key,
  vdc_id uuid not null,
  created_by uuid not null,
  status text not null
);
create table public.financial_transaction_approvals (
  transaction_id uuid not null,
  vdc_id uuid not null,
  approval_stage text not null,
  decision text not null,
  officer_id uuid not null,
  decision_date timestamptz not null default now()
);
create table public.financial_transaction_postings (
  transaction_id uuid primary key
);
create table public.user_accounts (
  id uuid primary key, member_id uuid not null, account_status text not null
);
create table public.members (
  id uuid primary key, user_id uuid not null, status text not null, vdc_id uuid not null
);
create table public.member_role_assignments (
  member_id uuid not null, vdc_id uuid not null, role_id uuid not null,
  is_active boolean not null, start_date date not null, end_date date
);
create table public.roles (
  id uuid primary key, role_code text not null, is_active boolean not null
);

create function public.has_vdc_financial_permission(uuid,text)
returns boolean language sql stable security definer set search_path to ''
as $$ select $2 = any(string_to_array(coalesce(current_setting('test.permissions',true),''),',')) $$;

create or replace function public.can_post_financial_transaction(target_transaction_id uuid)
returns boolean
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  v_vdc_id uuid;
  v_creator uuid;
  v_status text;
  v_verifier uuid;
  v_approver uuid;
  v_officer uuid := (select auth.uid());
  v_is_assistant_treasurer boolean := false;
  v_eligible_treasurer_exists boolean := false;
begin
  if v_officer is null then return false; end if;

  select t.vdc_id,t.created_by,t.status
    into v_vdc_id,v_creator,v_status
  from public.financial_transactions t
  where t.id=target_transaction_id;

  if not found or v_status<>'approved' then return false; end if;

  if not (
    public.has_vdc_financial_permission(v_vdc_id,'manage_finances')
    or public.has_vdc_financial_permission(v_vdc_id,'post_financial_transactions')
  ) then
    return false;
  end if;

  if exists (
    select 1 from public.financial_transaction_postings p
    where p.transaction_id=target_transaction_id
  ) then return false; end if;

  select a.officer_id into v_verifier
  from public.financial_transaction_approvals a
  where a.transaction_id=target_transaction_id
    and a.vdc_id=v_vdc_id
    and a.approval_stage='verification'
    and a.decision='verified'
  order by a.decision_date desc limit 1;
  if not found then return false; end if;

  select a.officer_id into v_approver
  from public.financial_transaction_approvals a
  where a.transaction_id=target_transaction_id
    and a.vdc_id=v_vdc_id
    and a.approval_stage='approval'
    and a.decision='approved'
  order by a.decision_date desc limit 1;
  if not found then return false; end if;

  if v_officer=v_creator or v_officer=v_verifier or v_officer=v_approver then
    return false;
  end if;

  select exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id=ua.member_id and m.user_id=ua.id
    join public.member_role_assignments a on a.member_id=m.id and a.vdc_id=m.vdc_id
      and a.is_active=true and a.start_date<=current_date
      and (a.end_date is null or a.end_date>=current_date)
    join public.roles r on r.id=a.role_id and r.is_active=true
    where ua.id=v_officer and ua.account_status='active'
      and m.status='approved' and m.vdc_id=v_vdc_id
      and r.role_code='assistant_treasurer'
  ) and public.has_vdc_financial_permission(v_vdc_id,'post_financial_transactions')
  into v_is_assistant_treasurer;

  if v_is_assistant_treasurer then
    select exists (
      select 1
      from public.user_accounts ua
      join public.members m on m.id=ua.member_id and m.user_id=ua.id
      join public.member_role_assignments a on a.member_id=m.id and a.vdc_id=m.vdc_id
        and a.is_active=true and a.start_date<=current_date
        and (a.end_date is null or a.end_date>=current_date)
      join public.roles r on r.id=a.role_id and r.is_active=true
      where ua.account_status='active' and m.status='approved'
        and m.vdc_id=v_vdc_id and r.role_code='treasurer'
        and ua.id is distinct from v_creator
        and ua.id is distinct from v_verifier
        and ua.id is distinct from v_approver
    ) into v_eligible_treasurer_exists;

    return not v_eligible_treasurer_exists;
  end if;

  return public.has_vdc_financial_permission(v_vdc_id,'manage_finances');
end;
$function$;

insert into public.financial_transactions values
('10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001',
 '30000000-0000-0000-0000-000000000001','approved');
insert into public.financial_transaction_approvals
(transaction_id,vdc_id,approval_stage,decision,officer_id)
values
('10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001',
 'verification','verified','40000000-0000-0000-0000-000000000001'),
('10000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001',
 'approval','approved','50000000-0000-0000-0000-000000000001');

insert into public.roles values
('60000000-0000-0000-0000-000000000001','assistant_treasurer',true),
('60000000-0000-0000-0000-000000000002','treasurer',true);
insert into public.members values
('70000000-0000-0000-0000-000000000001','80000000-0000-0000-0000-000000000001',
 'approved','20000000-0000-0000-0000-000000000001');
insert into public.user_accounts values
('80000000-0000-0000-0000-000000000001','70000000-0000-0000-0000-000000000001','active');
insert into public.member_role_assignments values
('70000000-0000-0000-0000-000000000001','20000000-0000-0000-0000-000000000001',
 '60000000-0000-0000-0000-000000000001',true,current_date,null);

do $$
declare caught boolean := false;
begin
  -- Assistant Treasurer may post only when no eligible Treasurer exists.
  perform set_config('request.jwt.claim.sub','80000000-0000-0000-0000-000000000001',false);
  perform set_config('test.permissions','post_financial_transactions',false);
  if not public.can_post_financial_transaction('10000000-0000-0000-0000-000000000001') then
    raise exception 'FAIL: Assistant Treasurer fallback denied when no eligible Treasurer exists';
  end if;

  -- Add a distinct eligible Treasurer; fallback must now be denied.
  insert into public.members values
  ('70000000-0000-0000-0000-000000000002','80000000-0000-0000-0000-000000000002',
   'approved','20000000-0000-0000-0000-000000000001');
  insert into public.user_accounts values
  ('80000000-0000-0000-0000-000000000002','70000000-0000-0000-0000-000000000002','active');
  insert into public.member_role_assignments values
  ('70000000-0000-0000-0000-000000000002','20000000-0000-0000-0000-000000000001',
   '60000000-0000-0000-0000-000000000002',true,current_date,null);
  if public.can_post_financial_transaction('10000000-0000-0000-0000-000000000001') then
    raise exception 'FAIL: Assistant Treasurer fallback allowed despite eligible Treasurer';
  end if;

  -- A creator, verifier, or approver cannot post the same transaction.
  perform set_config('request.jwt.claim.sub','30000000-0000-0000-0000-000000000001',false);
  perform set_config('test.permissions','manage_finances',false);
  if public.can_post_financial_transaction('10000000-0000-0000-0000-000000000001') then
    raise exception 'FAIL: creator was allowed to post';
  end if;
  perform set_config('request.jwt.claim.sub','40000000-0000-0000-0000-000000000001',false);
  if public.can_post_financial_transaction('10000000-0000-0000-0000-000000000001') then
    raise exception 'FAIL: verifier was allowed to post';
  end if;
  perform set_config('request.jwt.claim.sub','50000000-0000-0000-0000-000000000001',false);
  if public.can_post_financial_transaction('10000000-0000-0000-0000-000000000001') then
    raise exception 'FAIL: approver was allowed to post';
  end if;

  -- Duplicate posting and non-approved state must deny posting.
  perform set_config('request.jwt.claim.sub','80000000-0000-0000-0000-000000000001',false);
  perform set_config('test.permissions','post_financial_transactions',false);
  insert into public.financial_transaction_postings values
  ('10000000-0000-0000-0000-000000000001');
  if public.can_post_financial_transaction('10000000-0000-0000-0000-000000000001') then
    raise exception 'FAIL: already-posted transaction was eligible for posting';
  end if;
  delete from public.financial_transaction_postings;
  update public.financial_transactions set status='pending_approval';
  if public.can_post_financial_transaction('10000000-0000-0000-0000-000000000001') then
    raise exception 'FAIL: non-approved transaction was eligible for posting';
  end if;
end $$;

select 'PASS: Assistant Treasurer fallback, eligible Treasurer precedence, actor separation, approval state and duplicate-posting guards' as result;
