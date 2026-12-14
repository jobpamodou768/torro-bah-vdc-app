\set ON_ERROR_STOP on

do $roles$
begin
  if not exists(select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
  if not exists(select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
  if not exists(select 1 from pg_roles where rolname='service_role') then create role service_role nologin; end if;
end
$roles$;

create table public.vdc_custom_positions(id bigint primary key);
create table public.vdc_officer_appointments(id bigint primary key);
create table public.vdc_officer_reports(id bigint primary key);
create table public.vdc_officer_report_events(id bigint generated always as identity, report_id bigint not null);

alter table public.vdc_custom_positions enable row level security;
alter table public.vdc_officer_appointments enable row level security;
alter table public.vdc_officer_reports enable row level security;
alter table public.vdc_officer_report_events enable row level security;

grant all privileges on all tables in schema public to anon, authenticated, service_role;

create function public.test_officer_report_event_trigger()
returns trigger language plpgsql security definer set search_path=''
as $trigger$
begin
  insert into public.vdc_officer_report_events(report_id) values (new.id);
  return new;
end
$trigger$;
create trigger test_officer_report_event
after insert on public.vdc_officer_reports
for each row execute function public.test_officer_report_event_trigger();

create function public.record_officer_appointment_decision(uuid,text,text)
returns boolean language sql security definer set search_path=''
as $fn$ select true $fn$;
create function public.submit_vdc_officer_report(bigint)
returns boolean language sql security definer set search_path=''
as $fn$ select true $fn$;
grant execute on function public.record_officer_appointment_decision(uuid,text,text) to authenticated;
grant execute on function public.submit_vdc_officer_report(bigint) to authenticated;

\ir ../supabase/migrations/20261214100100_restrict_vdc_officer_authenticated_table_privileges.sql

do $assert$
declare
  v_table text;
  v_priv text;
begin
  foreach v_table in array array[
    'vdc_custom_positions','vdc_officer_appointments',
    'vdc_officer_reports','vdc_officer_report_events'
  ] loop
    foreach v_priv in array array['SELECT','INSERT','UPDATE','DELETE','TRUNCATE','REFERENCES','TRIGGER','MAINTAIN'] loop
      if has_table_privilege('anon',format('public.%I',v_table),v_priv) then
        raise exception 'anon retains % on %',v_priv,v_table;
      end if;
    end loop;
  end loop;

  if not has_table_privilege('authenticated','public.vdc_custom_positions','SELECT')
    or not has_table_privilege('authenticated','public.vdc_custom_positions','INSERT')
    or has_table_privilege('authenticated','public.vdc_custom_positions','UPDATE')
    or has_table_privilege('authenticated','public.vdc_custom_positions','DELETE') then
    raise exception 'Custom-position privilege allowlist is incorrect';
  end if;

  if not has_table_privilege('authenticated','public.vdc_officer_appointments','SELECT')
    or not has_table_privilege('authenticated','public.vdc_officer_appointments','INSERT')
    or has_table_privilege('authenticated','public.vdc_officer_appointments','UPDATE')
    or has_table_privilege('authenticated','public.vdc_officer_appointments','DELETE') then
    raise exception 'Officer-appointment privilege allowlist is incorrect';
  end if;

  if not has_table_privilege('authenticated','public.vdc_officer_reports','SELECT')
    or not has_table_privilege('authenticated','public.vdc_officer_reports','INSERT')
    or not has_table_privilege('authenticated','public.vdc_officer_reports','UPDATE')
    or has_table_privilege('authenticated','public.vdc_officer_reports','DELETE') then
    raise exception 'Officer-report privilege allowlist is incorrect';
  end if;

  if not has_table_privilege('authenticated','public.vdc_officer_report_events','SELECT')
    or has_table_privilege('authenticated','public.vdc_officer_report_events','INSERT')
    or has_table_privilege('authenticated','public.vdc_officer_report_events','UPDATE')
    or has_table_privilege('authenticated','public.vdc_officer_report_events','DELETE') then
    raise exception 'Officer-report-event privilege allowlist is incorrect';
  end if;

  if not has_table_privilege('service_role','public.vdc_custom_positions','DELETE')
    or not has_table_privilege('service_role','public.vdc_officer_appointments','UPDATE')
    or not has_table_privilege('service_role','public.vdc_officer_reports','DELETE')
    or not has_table_privilege('service_role','public.vdc_officer_report_events','INSERT') then
    raise exception 'service_role privileges were changed';
  end if;

  if not has_function_privilege('authenticated','public.record_officer_appointment_decision(uuid,text,text)','EXECUTE')
    or not has_function_privilege('authenticated','public.submit_vdc_officer_report(bigint)','EXECUTE') then
    raise exception 'Protected workflow RPC execution was lost';
  end if;
end
$assert$;

-- A protected trigger must still append an event when direct event-table INSERT
-- is unavailable to authenticated clients.
insert into public.vdc_officer_reports(id) values (9001);
do $trigger_check$
begin
  if not exists(select 1 from public.vdc_officer_report_events where report_id=9001) then
    raise exception 'SECURITY DEFINER report event trigger did not append history';
  end if;
end
$trigger_check$;

rollback;
