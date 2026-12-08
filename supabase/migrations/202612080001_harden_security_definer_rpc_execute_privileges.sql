-- Harden SECURITY DEFINER function execution in the VDC Preview database.
-- Preserve authenticated access only for existing non-trigger RPCs that already
-- supported the authenticated app; remove inherited PUBLIC/anon access.
-- The QR membership-card verification endpoint remains intentionally public.
-- Trigger functions are never directly executable by API roles.

begin;

do $migration$
declare
  f record;
begin
  for f in
    select
      p.oid,
      n.nspname,
      p.proname,
      oidvectortypes(p.proargtypes) as argument_types,
      exists (
        select 1
        from aclexplode(coalesce(p.proacl, acldefault('f', p.proowner))) acl
        where acl.grantee = 'authenticated'::regrole
          and acl.privilege_type = 'EXECUTE'
      ) as had_explicit_authenticated_execute,
      exists (
        select 1
        from pg_trigger t
        where t.tgfoid = p.oid
          and not t.tgisinternal
      ) as is_trigger_function
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.prokind = 'f'
      and p.prosecdef
  loop
    execute format(
      'revoke execute on function %I.%I(%s) from public, anon, authenticated',
      f.nspname,
      f.proname,
      f.argument_types
    );

    if f.proname = 'verify_vdc_membership_card'
       and f.argument_types = 'text' then
      execute format(
        'grant execute on function %I.%I(%s) to anon, authenticated',
        f.nspname,
        f.proname,
        f.argument_types
      );
    elsif f.had_explicit_authenticated_execute and not f.is_trigger_function then
      execute format(
        'grant execute on function %I.%I(%s) to authenticated',
        f.nspname,
        f.proname,
        f.argument_types
      );
    end if;
  end loop;
end;
$migration$;

commit;
