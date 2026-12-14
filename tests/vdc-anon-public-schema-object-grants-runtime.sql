\\set ON_ERROR_STOP on

do $roles$
begin
  if not exists(select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
  if not exists(select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
end
$roles$;

begin;

create table public.vdc_custom_positions(id uuid primary key);
create table public.vdc_officer_appointments(id uuid primary key);
create table public.vdc_officer_report_events(id uuid primary key);
create table public.vdc_officer_reports(id uuid primary key);
create sequence public.vdc_officer_acl_probe_seq;

alter table public.vdc_custom_positions enable row level security;
alter table public.vdc_officer_appointments enable row level security;
alter table public.vdc_officer_report_events enable row level security;
alter table public.vdc_officer_reports enable row level security;

grant select,insert,update,delete on
  public.vdc_custom_positions,
  public.vdc_officer_appointments,
  public.vdc_officer_report_events,
  public.vdc_officer_reports to anon;
grant select,insert,update,delete on
  public.vdc_custom_positions,
  public.vdc_officer_appointments,
  public.vdc_officer_report_events,
  public.vdc_officer_reports to authenticated;
grant usage,select,update on sequence public.vdc_officer_acl_probe_seq to anon;

create function public.verify_vdc_membership_card(card_token text)
returns text language sql stable security definer set search_path=''
as $fn$ select 'VALID'::text $fn$;
create function public.vdc_acl_probe()
returns integer language sql security definer set search_path=''
as $fn$ select 1 $fn$;
grant execute on all functions in schema public to anon;

\\ir ../supabase/migrations/20261214101455_revoke_anon_public_schema_object_grants.sql

do $assert$
declare
  t text;
  v_count integer;
begin
  foreach t in array array[
    'vdc_custom_positions',
    'vdc_officer_appointments',
    'vdc_officer_report_events',
    'vdc_officer_reports'
  ] loop
    if has_table_privilege('anon',format('public.%I',t),'SELECT')
      or has_table_privilege('anon',format('public.%I',t),'INSERT') then
      raise exception 'Anonymous access remains on %',t;
    end if;
    if not has_table_privilege('authenticated',format('public.%I',t),'SELECT') then
      raise exception 'Authenticated SELECT was unexpectedly removed from %',t;
    end if;
    if not (select relrowsecurity from pg_class where oid=format('public.%I',t)::regclass) then
      raise exception 'RLS was unexpectedly disabled on %',t;
    end if;
  end loop;

  if has_sequence_privilege('anon','public.vdc_officer_acl_probe_seq','USAGE')
    or has_sequence_privilege('anon','public.vdc_officer_acl_probe_seq','SELECT')
    or has_sequence_privilege('anon','public.vdc_officer_acl_probe_seq','UPDATE') then
    raise exception 'Anonymous sequence access remains';
  end if;

  select count(*) into v_count
  from pg_proc p
  cross join lateral aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
  where p.oid='public.vdc_acl_probe()'::regprocedure
    and a.grantee='anon'::regrole and a.privilege_type='EXECUTE';
  if v_count<>0 then raise exception 'Anonymous direct function grant remains'; end if;

  select count(*) into v_count
  from pg_proc p
  cross join lateral aclexplode(coalesce(p.proacl,acldefault('f',p.proowner))) a
  where p.oid='public.verify_vdc_membership_card(text)'::regprocedure
    and a.grantee='anon'::regrole and a.privilege_type='EXECUTE';
  if v_count=0 then raise exception 'Public membership QR verification was not preserved'; end if;
end
$assert$;

rollback;
