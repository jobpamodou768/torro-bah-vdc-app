-- Apply after ALL Research schema/table/policy drafts have been loaded.
-- This includes the external statistics register policies. Test only in isolated
-- PostgreSQL/Supabase environments; this is not a hosted migration.
begin;

-- Preserve every existing policy expression and AND the active session/device
-- guard into each applicable USING and WITH CHECK expression. Skip a clause
-- already guarded so the patch is safe to re-run in disposable test databases.
do $policy_guard$
declare
 r record;
 v_sql text;
 v_using text;
 v_check text;
begin
 for r in
  select schemaname,tablename,policyname,qual,with_check
  from pg_catalog.pg_policies
  where schemaname='public'
   and tablename like 'research\_%' escape '\'
   and tablename<>'research_device_session_bindings'
 loop
  v_using := null;
  v_check := null;
  if r.qual is not null
   and position('research_active_device_session' in r.qual)=0 then
   v_using := format(
    ' using ((%s) and public.research_active_device_session(vdc_id))',r.qual);
  end if;
  if r.with_check is not null
   and position('research_active_device_session' in r.with_check)=0 then
   v_check := format(
    ' with check ((%s) and public.research_active_device_session(vdc_id))',r.with_check);
  end if;
  if v_using is not null or v_check is not null then
   v_sql := format('alter policy %I on %I.%I',r.policyname,r.schemaname,r.tablename)
    || coalesce(v_using,'') || coalesce(v_check,'');
   execute v_sql;
  end if;
 end loop;
end;
$policy_guard$;

commit;
