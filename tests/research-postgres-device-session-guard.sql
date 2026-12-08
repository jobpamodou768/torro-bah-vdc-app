-- Disposable PostgreSQL runtime test for the service-only Auth session guard.
-- Synthetic Auth session rows only; never run against hosted Supabase.
begin;

insert into auth.users(id)
values ('a9000000-0000-4000-8000-000000000001')
on conflict (id) do nothing;

insert into auth.sessions(id,user_id)
values ('a9000000-0000-4000-8000-000000000002','a9000000-0000-4000-8000-000000000001')
on conflict (id) do nothing;

do $$
declare v_allowed boolean;
begin
  perform set_config('request.jwt.claims','{"role":"authenticated"}',true);
  begin
    perform public.research_device_auth_session_active(
      'a9000000-0000-4000-8000-000000000002',
      'a9000000-0000-4000-8000-000000000001'
    );
    raise exception 'Authenticated role unexpectedly executed the service-only session guard';
  exception when insufficient_privilege then
    null;
  end;

  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  select public.research_device_auth_session_active(
    'a9000000-0000-4000-8000-000000000002',
    'a9000000-0000-4000-8000-000000000001'
  ) into v_allowed;
  if v_allowed is distinct from true then
    raise exception 'Existing Auth session was not recognised as active';
  end if;

  delete from auth.sessions
  where id='a9000000-0000-4000-8000-000000000002'
    and user_id='a9000000-0000-4000-8000-000000000001';

  select public.research_device_auth_session_active(
    'a9000000-0000-4000-8000-000000000002',
    'a9000000-0000-4000-8000-000000000001'
  ) into v_allowed;
  if v_allowed is distinct from false then
    raise exception 'Deleted Auth session was not rejected';
  end if;
end $$;

rollback;
