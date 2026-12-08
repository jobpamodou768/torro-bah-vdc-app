-- Run after 202612080001_harden_security_definer_rpc_execute_privileges.sql.
-- Assertions are read-only and use only function ACL metadata.

do $test$
declare
  v_unexpected_anon integer;
  v_executable_triggers integer;
  v_missing_rpc text;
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

  -- SECURITY DEFINER RPCs outside the approved application allowlist must
  -- not inherit authenticated execution merely because PUBLIC had it before.
  select count(*) into v_executable_triggers
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.prokind = 'f'
    and p.prosecdef
    and has_function_privilege('authenticated', p.oid, 'EXECUTE')
    and not exists (
      select 1
      from (values
        ('approve_user_account(uuid)'),
        ('can_post_financial_transaction(uuid)'),
        ('decide_vdc_group_appointment(uuid,text,text)'),
        ('get_financial_account_labels(uuid)'),
        ('get_financial_actor_labels(uuid,uuid[])'),
        ('get_my_vdc_permissions(uuid)'),
        ('get_my_vdc_role_codes(uuid)'),
        ('get_vdc_membership_card_details(uuid)'),
        ('get_vdc_membership_card_history(uuid)'),
        ('has_permission(text)'),
        ('has_vdc_financial_permission(uuid,text)'),
        ('issue_vdc_membership_card(uuid,text)'),
        ('post_financial_transaction(uuid)'),
        ('publish_vdc_officer_vacancy(uuid)'),
        ('record_financial_approval(uuid,text,text,text,uuid)'),
        ('record_financial_transaction_decision(uuid,text,text,uuid)'),
        ('record_financial_transaction_verification(uuid,text,text)'),
        ('record_membership_verification(uuid,text,text)'),
        ('record_officer_appointment_decision(uuid,text,text)'),
        ('review_vdc_officer_position_application(uuid,text,text)'),
        ('review_vdc_officer_report(uuid,text,text)'),
        ('submit_financial_transaction(uuid)'),
        ('can_use_financial_delegation(uuid,uuid,uuid,uuid)'),
        ('can_use_financial_delegation_for_action(uuid,uuid,uuid,uuid,text)'),
        ('can_use_financial_transaction_delegation(uuid,uuid,uuid,uuid,text)'),
        ('can_view_pending_user_account(uuid)'),
        ('has_active_vdc_role(text)'),
        ('has_vdc_permission(text,uuid)'),
        ('has_vdc_role(text,uuid)'),
        ('is_approved_vdc_member(uuid)'),
        ('resubmit_vdc_officer_report(uuid)'),
        ('submit_vdc_officer_report(uuid)'),
        ('verify_vdc_membership_card(text)')
      ) allowed(signature)
      where to_regprocedure('public.' || allowed.signature) = p.oid
    );

  if v_executable_triggers <> 0 then
    raise exception 'Unapproved SECURITY DEFINER functions remain executable by authenticated users: %', v_executable_triggers;
  end if;

  select string_agg(signature, ', ') into v_missing_rpc
  from (values
    ('approve_user_account(uuid)'),
    ('can_post_financial_transaction(uuid)'),
    ('decide_vdc_group_appointment(uuid,text,text)'),
    ('get_financial_account_labels(uuid)'),
    ('get_financial_actor_labels(uuid,uuid[])'),
    ('get_my_vdc_permissions(uuid)'),
    ('get_my_vdc_role_codes(uuid)'),
    ('get_vdc_membership_card_details(uuid)'),
    ('get_vdc_membership_card_history(uuid)'),
    ('has_permission(text)'),
    ('has_vdc_financial_permission(uuid,text)'),
    ('issue_vdc_membership_card(uuid,text)'),
    ('post_financial_transaction(uuid)'),
    ('publish_vdc_officer_vacancy(uuid)'),
    ('record_financial_approval(uuid,text,text,text,uuid)'),
    ('record_financial_transaction_decision(uuid,text,text,uuid)'),
    ('record_financial_transaction_verification(uuid,text,text)'),
    ('record_membership_verification(uuid,text,text)'),
    ('record_officer_appointment_decision(uuid,text,text)'),
    ('review_vdc_officer_position_application(uuid,text,text)'),
    ('review_vdc_officer_report(uuid,text,text)'),
    ('submit_financial_transaction(uuid)'),
    ('verify_vdc_membership_card(text)')
  ) as required(signature)
  where to_regprocedure('public.' || signature) is null
     or not has_function_privilege('authenticated', to_regprocedure('public.' || signature), 'EXECUTE')
     or (
       signature <> 'verify_vdc_membership_card(text)'
       and has_function_privilege('anon', to_regprocedure('public.' || signature), 'EXECUTE')
     );

  if v_missing_rpc is not null then
    raise exception 'Missing or overexposed app RPCs: %', v_missing_rpc;
  end if;


  -- Table grants and RLS are separate controls. Anonymous API roles must not
  -- retain direct privileges on governance tables whose policies are auth-only.
  if has_table_privilege('anon', 'public.vdc_custom_positions', 'SELECT')
     or has_table_privilege('anon', 'public.vdc_officer_appointments', 'INSERT')
     or has_table_privilege('anon', 'public.vdc_officer_report_events', 'SELECT')
     or has_table_privilege('anon', 'public.vdc_officer_reports', 'INSERT') then
    raise exception 'Anonymous table privileges remain on VDC governance data';
  end if;

  if not has_table_privilege('authenticated', 'public.vdc_officer_appointments', 'INSERT')
     or not has_table_privilege('authenticated', 'public.vdc_officer_reports', 'SELECT') then
    raise exception 'Authenticated governance table privileges were unexpectedly removed';
  end if;

  if not has_function_privilege('anon', 'public.verify_vdc_membership_card(text)'::regprocedure, 'EXECUTE') then
    raise exception 'Public QR membership-card verification endpoint was unintentionally disabled';
  end if;
end;
$test$;
