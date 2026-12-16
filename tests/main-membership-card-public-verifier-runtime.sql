\set ON_ERROR_STOP on
begin;

create schema if not exists extensions;
create extension if not exists pgcrypto with schema extensions;

do $roles$
begin
  if not exists (select 1 from pg_roles where rolname='anon') then create role anon; end if;
  if not exists (select 1 from pg_roles where rolname='authenticated') then create role authenticated; end if;
  if not exists (select 1 from pg_roles where rolname='service_role') then create role service_role; end if;
end
$roles$;

create table public.vdcs(id uuid primary key, vdc_name text not null);
create table public.members(
  id uuid primary key,
  vdc_id uuid not null references public.vdcs(id),
  full_name text not null,
  membership_id text not null,
  status text not null
);
create table public.vdc_membership_cards(
  id uuid primary key,
  vdc_id uuid not null references public.vdcs(id),
  member_id uuid not null references public.members(id),
  card_serial text not null,
  token_hash bytea not null,
  card_status text not null,
  issued_at timestamptz not null default now()
);

insert into public.vdcs values
 ('20000000-0000-4000-8000-000000000001','Synthetic VDC');
insert into public.members(id,vdc_id,full_name,membership_id,status) values
 ('30000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','Synthetic Approved Member','TEST-001','approved'),
 ('30000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000001','Synthetic Pending Member','TEST-002','pending');
insert into public.vdc_membership_cards(id,vdc_id,member_id,card_serial,token_hash,card_status) values
 ('40000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000001','SYN-VALID',extensions.digest(convert_to(repeat('a',64),'UTF8'),'sha256'),'active'),
 ('40000000-0000-4000-8000-000000000002','20000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000001','SYN-REPLACED',extensions.digest(convert_to(repeat('b',64),'UTF8'),'sha256'),'replaced'),
 ('40000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000001','SYN-REVOKED',extensions.digest(convert_to(repeat('c',64),'UTF8'),'sha256'),'revoked'),
 ('40000000-0000-4000-8000-000000000004','20000000-0000-4000-8000-000000000001','30000000-0000-4000-8000-000000000002','SYN-PENDING',extensions.digest(convert_to(repeat('d',64),'UTF8'),'sha256'),'active');

\ir ../docs/main-migrations/20261216120000_minimise_main_public_membership_card_verification_response.sql

do $test$
declare
  v record;
begin
  select * into v from public.verify_vdc_membership_card(repeat('a',64));
  if v.verification_status is distinct from 'VALID' then raise exception 'Active approved card did not verify'; end if;

  select * into v from public.verify_vdc_membership_card(repeat('b',64));
  if v.verification_status is distinct from 'NOT VALID' then raise exception 'Replaced card did not return generic NOT VALID'; end if;

  select * into v from public.verify_vdc_membership_card(repeat('c',64));
  if v.verification_status is distinct from 'NOT VALID' then raise exception 'Revoked card did not return generic NOT VALID'; end if;

  select * into v from public.verify_vdc_membership_card(repeat('d',64));
  if v.verification_status is distinct from 'NOT VALID' then raise exception 'Non-approved member card did not return generic NOT VALID'; end if;

  select * into v from public.verify_vdc_membership_card(repeat('z',64));
  if v.verification_status is distinct from 'NOT VALID' then raise exception 'Unknown token did not return generic NOT VALID'; end if;

  select * into v from public.verify_vdc_membership_card('bad');
  if v.verification_status is distinct from 'NOT VALID' then raise exception 'Malformed token did not return generic NOT VALID'; end if;

  if pg_get_function_result('public.verify_vdc_membership_card(text)'::regprocedure)
       <> 'TABLE(verification_status text)' then
    raise exception 'Main public verifier exposes fields beyond validity status';
  end if;

  if has_function_privilege('anon','public.verify_vdc_membership_card(text)','EXECUTE') is not true then
    raise exception 'Anonymous QR verification grant was not preserved';
  end if;
end
$test$;

rollback;
