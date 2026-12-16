\set ON_ERROR_STOP on
begin;

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;
create schema if not exists auth;

do $roles$
begin
  if not exists (select 1 from pg_roles where rolname='anon') then create role anon; end if;
  if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
  if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role; end if;
end
$roles$;

create table auth.users(id uuid primary key);

create or replace function auth.uid()
returns uuid
language sql stable
as $$
  select nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;

create table public.vdcs(
  id uuid primary key,
  vdc_name text not null,
  district text,
  region text,
  country text
);

create table public.members(
  id uuid primary key,
  vdc_id uuid not null references public.vdcs(id),
  full_name text not null,
  membership_id text not null,
  status text not null,
  photo_path text not null
);

create table public.test_vdc_permissions(
  user_id uuid not null,
  vdc_id uuid not null,
  permission_code text not null,
  primary key(user_id,vdc_id,permission_code)
);

create or replace function public.has_vdc_permission(required_permission text, target_vdc uuid)
returns boolean
language sql stable
as $$
  select exists(
    select 1 from public.test_vdc_permissions p
    where p.user_id = auth.uid()
      and p.vdc_id = target_vdc
      and p.permission_code = required_permission
  )
$$;

create sequence public.membership_card_issues_card_sequence_seq;

create table public.membership_card_issues(
  id uuid primary key default gen_random_uuid(),
  card_sequence bigint not null default nextval('public.membership_card_issues_card_sequence_seq'),
  card_serial text unique,
  vdc_id uuid not null references public.vdcs(id),
  member_id uuid not null references public.members(id),
  verification_token uuid not null default gen_random_uuid() unique,
  status text not null default 'active' check(status in ('active','superseded','revoked')),
  issued_at timestamptz not null default now(),
  issued_by uuid not null references auth.users(id),
  issue_reason text,
  created_at timestamptz not null default now(),
  unique(card_sequence)
);

-- Old signatures exist so the migration must safely replace their return types.
create function public.issue_vdc_membership_card(uuid,text)
returns table(issue_id uuid,card_serial text,verification_token uuid,issued_at timestamptz,member_name text,membership_number text,vdc_name text,vdc_district text,vdc_region text,vdc_country text)
language sql as $$ select null::uuid,null::text,null::uuid,null::timestamptz,null::text,null::text,null::text,null::text,null::text,null::text where false $$;

create function public.get_vdc_membership_card_details(uuid)
returns table(issue_id uuid,member_id uuid,member_name text,membership_number text,member_photo_path text,member_status text,vdc_name text,vdc_district text,vdc_region text,vdc_country text,card_serial text,verification_token uuid,card_status text,issued_at timestamptz,issue_reason text)
language sql as $$ select null::uuid,null::uuid,null::text,null::text,null::text,null::text,null::text,null::text,null::text,null::text,null::text,null::uuid,null::text,null::timestamptz,null::text where false $$;

create function public.verify_vdc_membership_card(text)
returns table(card_serial text,vdc_name text,member_name text,membership_number text,verification_status text,issued_at timestamptz)
language sql as $$ select null::text,null::text,null::text,null::text,null::text,null::timestamptz where false $$;

insert into auth.users(id) values
 ('10000000-0000-4000-8000-000000000001'),
 ('10000000-0000-4000-8000-000000000002'),
 ('10000000-0000-4000-8000-000000000003');

insert into public.vdcs(id,vdc_name,district,region,country) values
 ('20000000-0000-4000-8000-000000000001','Test VDC A','District A','Region A','The Gambia'),
 ('20000000-0000-4000-8000-000000000002','Test VDC B','District B','Region B','The Gambia');

insert into public.members(id,vdc_id,full_name,membership_id,status,photo_path) values
 ('30000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','Synthetic Member A','TEST-A-001','approved','synthetic/a.jpg'),
 ('30000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000002','Synthetic Member B','TEST-B-001','approved','synthetic/b.jpg');

insert into public.test_vdc_permissions values
 ('10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','manage_members'),
 ('10000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000001','audit_records'),
 ('10000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000002','manage_members');

-- A pre-existing UUID card must survive the migration and remain verifiable.
insert into public.membership_card_issues(
  id,card_sequence,card_serial,vdc_id,member_id,verification_token,status,issued_by,issue_reason
) values (
  '40000000-0000-4000-8000-000000000001',1,'TBVDC-CARD-2026-000001',
  '20000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000001',
  '50000000-0000-4000-8000-000000000001','active',
  '10000000-0000-4000-8000-000000000001','Initial legacy issue'
);
select setval('public.membership_card_issues_card_sequence_seq',1,true);

\ir ../docs/preview-migrations/202612160003_restrict_membership_card_qr_token_to_membership_managers.sql
\ir ../docs/preview-migrations/202612160004_minimise_public_membership_card_verification_response.sql

do $test$
declare
  manager_id constant uuid := '10000000-0000-4000-8000-000000000001';
  auditor_id constant uuid := '10000000-0000-4000-8000-000000000002';
  other_vdc_manager constant uuid := '10000000-0000-4000-8000-000000000003';
  vdc_a constant uuid := '20000000-0000-4000-8000-000000000001';
  vdc_b constant uuid := '20000000-0000-4000-8000-000000000002';
  member_a constant uuid := '30000000-0000-4000-8000-000000000001';
  legacy_id constant uuid := '40000000-0000-4000-8000-000000000001';
  legacy_token constant text := '50000000-0000-4000-8000-000000000001';
  issued record;
  detail record;
  verified record;
  stored_hash bytea;
  denied boolean := false;
begin
  perform set_config('request.jwt.claim.sub',manager_id::text,true);

  select * into verified from public.verify_vdc_membership_card(legacy_token);
  if verified.verification_status is distinct from 'VALID' then
    raise exception 'Legacy UUID card did not remain valid after migration';
  end if;

  select * into detail from public.get_vdc_membership_card_details(legacy_id);
  if detail.verification_token is distinct from legacy_token then
    raise exception 'Membership manager could not retrieve active legacy QR for reprint';
  end if;

  perform set_config('request.jwt.claim.sub',auditor_id::text,true);
  select * into detail from public.get_vdc_membership_card_details(legacy_id);
  if detail.card_serial is distinct from 'TBVDC-CARD-2026-000001'
     or detail.verification_token is not null then
    raise exception 'Auditor metadata access or QR-token withholding failed';
  end if;

  begin
    perform * from public.get_vdc_membership_card_details(
      '40000000-0000-4000-8000-000000000099'
    );
  exception when others then
    denied := true;
  end;
  if not denied then
    raise exception 'Auditor should not be able to access a card outside their VDC';
  end if;

  perform set_config('request.jwt.claim.sub',manager_id::text,true);
  begin
    select * into issued
      from public.issue_vdc_membership_card(member_a,null);
    raise exception 'Reissue without a written reason should have failed';
  exception when others then
    if sqlerrm not like '%written reason is required%' then raise; end if;
  end;

  select * into issued
    from public.issue_vdc_membership_card(member_a,'Synthetic security regression replacement');

  if issued.verification_token is null
     or length(issued.verification_token) <> 64
     or issued.verification_token !~ '^[0-9a-f]{64}$' then
    raise exception 'New issue did not return a 256-bit hexadecimal token exactly once';
  end if;

  select token_hash into stored_hash
    from public.membership_card_issues
   where id=issued.issue_id;

  if stored_hash is null or octet_length(stored_hash) <> 32
     or stored_hash <> extensions.digest(convert_to(issued.verification_token,'UTF8'),'sha256') then
    raise exception 'New QR token hash was not stored correctly';
  end if;

  if exists(
    select 1 from public.membership_card_issues
    where id=issued.issue_id and verification_token is not null
  ) then
    raise exception 'New raw QR token was stored in the legacy plaintext column';
  end if;

  select * into verified
    from public.verify_vdc_membership_card(issued.verification_token);
  if verified.verification_status is distinct from 'VALID' then
    raise exception 'New hashed QR token failed public verification';
  end if;

  select * into detail
    from public.get_vdc_membership_card_details(issued.issue_id);
  if detail.verification_token is not null then
    raise exception 'Card-details RPC exposed a new hashed QR token';
  end if;

  select * into verified from public.verify_vdc_membership_card(legacy_token);
  if verified.verification_status is distinct from 'NOT VALID' then
    raise exception 'Superseded legacy card did not report NOT VALID';
  end if;

  select * into verified from public.verify_vdc_membership_card('not-a-real-token');
  if verified.verification_status is distinct from 'NOT VALID' then
    raise exception 'Unknown token did not return the same generic NOT VALID response';
  end if;

  if pg_get_function_result('public.verify_vdc_membership_card(text)'::regprocedure)
       <> 'TABLE(verification_status text)' then
    raise exception 'Public verifier exposes fields beyond validity status';
  end if;

  perform set_config('request.jwt.claim.sub',other_vdc_manager::text,true);
  denied := false;
  begin
    perform * from public.get_vdc_membership_card_details(issued.issue_id);
  exception when others then
    denied := true;
  end;
  if not denied then
    raise exception 'Cross-VDC card-details access was not denied';
  end if;

  if has_function_privilege('anon','public.verify_vdc_membership_card(text)','EXECUTE') is not true
     or has_function_privilege('authenticated','public.issue_vdc_membership_card(uuid,text)','EXECUTE') is not true then
    raise exception 'Expected RPC execute grants are missing';
  end if;
end
$test$;

rollback;
