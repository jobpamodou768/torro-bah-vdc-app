-- Disposable PostgreSQL runtime proof that trigger-only functions are not API-callable
-- while existing triggers continue to invoke them after EXECUTE is revoked.
begin;

do $roles$
begin
  if not exists(select 1 from pg_roles where rolname='anon') then create role anon nologin; end if;
  if not exists(select 1 from pg_roles where rolname='authenticated') then create role authenticated nologin; end if;
end;
$roles$;

create table public.research_trigger_acl_subject(id integer primary key);
create table public.research_trigger_acl_events(event_name text not null);

create or replace function public.research_governance_authority_event_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
  insert into public.research_trigger_acl_events(event_name) values ('research_authority_trigger_fired');
  return new;
end;
$function$;

create or replace function public.validate_member_role_assignment()
returns trigger language plpgsql set search_path=''
as $function$
begin
  insert into public.research_trigger_acl_events(event_name) values ('member_role_trigger_fired');
  return new;
end;
$function$;

create trigger research_trigger_acl_subject_authority
after insert on public.research_trigger_acl_subject
for each row execute function public.research_governance_authority_event_immutable();

create trigger research_trigger_acl_subject_member_role
after insert on public.research_trigger_acl_subject
for each row execute function public.validate_member_role_assignment();

grant insert on public.research_trigger_acl_subject to authenticated;
grant select on public.research_trigger_acl_events to authenticated;
grant insert on public.research_trigger_acl_events to authenticated;

\ir ../supabase/migrations/202612100012_revoke_research_authority_trigger_execute.sql
\ir ../supabase/migrations/202612100013_revoke_member_role_trigger_execute.sql

do $assert_acl$
begin
  if has_function_privilege('anon','public.research_governance_authority_event_immutable()','EXECUTE')
    or has_function_privilege('authenticated','public.research_governance_authority_event_immutable()','EXECUTE') then
    raise exception 'Research authority trigger function remains directly executable by API roles';
  end if;
  if has_function_privilege('anon','public.validate_member_role_assignment()','EXECUTE')
    or has_function_privilege('authenticated','public.validate_member_role_assignment()','EXECUTE') then
    raise exception 'Member-role trigger function remains directly executable by API roles';
  end if;
end;
$assert_acl$;

set role authenticated;
do $denied$
begin
  begin
    perform public.research_governance_authority_event_immutable();
    raise exception 'Direct authority trigger function invocation unexpectedly succeeded';
  exception when insufficient_privilege then null;
  end;
  begin
    perform public.validate_member_role_assignment();
    raise exception 'Direct member-role trigger function invocation unexpectedly succeeded';
  exception when insufficient_privilege then null;
  end;
end;
$denied$;

insert into public.research_trigger_acl_subject(id) values (1);
reset role;

do $trigger_fires$
declare n integer;
begin
  select count(*) into n from public.research_trigger_acl_events;
  if n <> 2 then raise exception 'Existing trigger invocation failed after EXECUTE revocation; got % events',n; end if;
end;
$trigger_fires$;

rollback;
