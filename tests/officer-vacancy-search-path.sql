-- Run after 202612110001_pin_officer_vacancy_rpc_search_path.sql.
-- Verifies the effective function-level configuration in the PostgreSQL
-- catalogue rather than relying only on source-text checks.
do $test$
declare
  v_bad text;
begin
  select string_agg(p.oid::regprocedure::text, ', ')
    into v_bad
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.oid in (
      'public.publish_vdc_officer_vacancy(uuid)'::regprocedure,
      'public.review_vdc_officer_position_application(uuid,text,text)'::regprocedure
    )
    and (
      not p.prosecdef
      or coalesce(p.proconfig, array[]::text[])
         @> array['search_path=""']::text[] = false
    );

  if v_bad is not null then
    raise exception 'Officer-vacancy SECURITY DEFINER RPCs are not pinned to an empty search_path: %', v_bad;
  end if;
end;
$test$;
