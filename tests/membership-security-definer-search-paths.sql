-- Run after 202612080002_harden_vacancy_rpc_search_paths.sql.
-- All SECURITY DEFINER functions in public must use an empty search_path.

do $test$
declare
  v_unsafe_functions text;
begin
  select string_agg(
    format('%I(%s): %s', p.proname, oidvectortypes(p.proargtypes), coalesce(array_to_string(p.proconfig, ','), '<unset>')),
    '; '
  )
  into v_unsafe_functions
  from pg_proc p
  join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
    and p.prosecdef
    and not exists (
      select 1
      from unnest(coalesce(p.proconfig, array[]::text[])) as cfg(setting)
      where cfg.setting = 'search_path=""'
    );

  if v_unsafe_functions is not null then
    raise exception 'SECURITY DEFINER functions have non-empty or unset search_path: %', v_unsafe_functions;
  end if;
end;
$test$;
