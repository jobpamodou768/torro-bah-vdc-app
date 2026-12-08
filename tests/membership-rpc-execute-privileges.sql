-- Run after 202612080001_harden_security_definer_rpc_execute_privileges.sql.
-- Assertions are read-only and use only function ACL metadata.

do $test$
declare
  v_unexpected_anon integer;
  v_executable_triggers integer;
begin
  select count(*) into v_unexpected_anon
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.prokind = 'f'
    and p.prosecdef
    and has_function_privilege('anon', p.oid, 'EXECUTE')
    and not (p.proname = 'verify_vdc_membership_card'
             and oidvectortypes(p.proargtypes) = 'text');

  if v_unexpected_anon <> 0 then
    raise exception 'Unexpected anonymous SECURITY DEFINER execution remains: %', v_unexpected_anon;
  end if;

  select count(*) into v_executable_triggers
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.prokind = 'f'
    and p.prosecdef
    and exists (
      select 1 from pg_trigger t
      where t.tgfoid = p.oid and not t.tgisinternal
    )
    and has_function_privilege('authenticated', p.oid, 'EXECUTE');

  if v_executable_triggers <> 0 then
    raise exception 'Trigger functions remain directly executable by authenticated users: %', v_executable_triggers;
  end if;

  if not has_function_privilege('authenticated', 'public.record_membership_verification(uuid,text,text)'::regprocedure, 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.record_officer_appointment_decision(uuid,text,text)'::regprocedure, 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.decide_vdc_group_appointment(uuid,text,text)'::regprocedure, 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.issue_vdc_membership_card(uuid,text)'::regprocedure, 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.get_vdc_membership_card_history(uuid)'::regprocedure, 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.get_my_vdc_permissions(uuid)'::regprocedure, 'EXECUTE')
     or not has_function_privilege('authenticated', 'public.get_my_vdc_role_codes(uuid)'::regprocedure, 'EXECUTE') then
    raise exception 'A required authenticated membership/governance RPC is unavailable';
  end if;

  if not has_function_privilege('anon', 'public.verify_vdc_membership_card(text)'::regprocedure, 'EXECUTE') then
    raise exception 'Public QR membership-card verification endpoint was unintentionally disabled';
  end if;
end;
$test$;
