-- Disposable PostgreSQL fixture for the membership SECURITY DEFINER ACL test.
-- This is synthetic only; it does not represent or modify a hosted VDC database.
create role anon nologin;
create role authenticated nologin;

create table public.vdc_custom_positions(id integer);
create table public.vdc_officer_appointments(id integer);
create table public.vdc_officer_report_events(id integer);
create table public.vdc_officer_reports(id integer);

-- Reproduce the current Preview's direct anon grants; RLS policies in the
-- hosted database are authenticated-only, but table grants should still be least privilege.
grant all privileges on table
  public.vdc_custom_positions,
  public.vdc_officer_appointments,
  public.vdc_officer_report_events,
  public.vdc_officer_reports
to anon;
grant all privileges on table
  public.vdc_custom_positions,
  public.vdc_officer_appointments,
  public.vdc_officer_report_events,
  public.vdc_officer_reports
to authenticated;


do $fixture$
declare
  signature text;
begin
  foreach signature in array array[
    'approve_user_account(uuid)',
    'can_post_financial_transaction(uuid)',
    'decide_vdc_group_appointment(uuid,text,text)',
    'get_financial_account_labels(uuid)',
    'get_financial_actor_labels(uuid,uuid[])',
    'get_my_vdc_permissions(uuid)',
    'get_my_vdc_role_codes(uuid)',
    'get_vdc_membership_card_details(uuid)',
    'get_vdc_membership_card_history(uuid)',
    'has_permission(text)',
    'has_vdc_financial_permission(uuid,text)',
    'issue_vdc_membership_card(uuid,text)',
    'post_financial_transaction(uuid)',
    'publish_vdc_officer_vacancy(uuid)',
    'record_financial_approval(uuid,text,text,text,uuid)',
    'record_financial_transaction_decision(uuid,text,text,uuid)',
    'record_financial_transaction_verification(uuid,text,text)',
    'record_membership_verification(uuid,text,text)',
    'record_officer_appointment_decision(uuid,text,text)',
    'review_vdc_officer_position_application(uuid,text,text)',
    'review_vdc_officer_report(uuid,text,text)',
    'submit_financial_transaction(uuid)',
    'can_use_financial_delegation(uuid,uuid,uuid,uuid)',
    'can_use_financial_delegation_for_action(uuid,uuid,uuid,uuid,text)',
    'can_use_financial_transaction_delegation(uuid,uuid,uuid,uuid,text)',
    'can_view_pending_user_account(uuid)',
    'has_active_vdc_role(text)',
    'has_vdc_permission(text,uuid)',
    'has_vdc_role(text,uuid)',
    'is_approved_vdc_member(uuid)',
    'resubmit_vdc_officer_report(uuid)',
    'submit_vdc_officer_report(uuid)',
    'verify_vdc_membership_card(text)',
    'internal_admin_action()'
  ]
  loop
    execute format(
      'create function public.%s returns boolean language sql security definer as %L',
      signature,
      'select true'
    );
  end loop;

  -- Simulate the pre-migration app contract: only these RPCs had an explicit
  -- authenticated grant. Other SECURITY DEFINER functions have PUBLIC default
  -- EXECUTE only, which must not be mistaken for an explicit app grant.
  foreach signature in array array[
    'approve_user_account(uuid)',
    'can_post_financial_transaction(uuid)',
    'decide_vdc_group_appointment(uuid,text,text)',
    'get_financial_account_labels(uuid)',
    'get_financial_actor_labels(uuid,uuid[])',
    'get_my_vdc_permissions(uuid)',
    'get_my_vdc_role_codes(uuid)',
    'get_vdc_membership_card_details(uuid)',
    'get_vdc_membership_card_history(uuid)',
    'has_permission(text)',
    'has_vdc_financial_permission(uuid,text)',
    'issue_vdc_membership_card(uuid,text)',
    'post_financial_transaction(uuid)',
    'publish_vdc_officer_vacancy(uuid)',
    'record_financial_approval(uuid,text,text,text,uuid)',
    'record_financial_transaction_decision(uuid,text,text,uuid)',
    'record_financial_transaction_verification(uuid,text,text)',
    'record_membership_verification(uuid,text,text)',
    'record_officer_appointment_decision(uuid,text,text)',
    'review_vdc_officer_position_application(uuid,text,text)',
    'review_vdc_officer_report(uuid,text,text)',
    'submit_financial_transaction(uuid)',
    'can_use_financial_delegation(uuid,uuid,uuid,uuid)',
    'can_use_financial_delegation_for_action(uuid,uuid,uuid,uuid,text)',
    'can_use_financial_transaction_delegation(uuid,uuid,uuid,uuid,text)',
    'can_view_pending_user_account(uuid)',
    'has_active_vdc_role(text)',
    'has_vdc_permission(text,uuid)',
    'has_vdc_role(text,uuid)',
    'is_approved_vdc_member(uuid)',
    'resubmit_vdc_officer_report(uuid)',
    'submit_vdc_officer_report(uuid)'
  ]
  loop
    execute format('grant execute on function public.%s to authenticated', signature);
  end loop;
end;
$fixture$;

create table public.acl_trigger_fixture(id integer primary key);
create function public.acl_trigger_fixture_fn()
returns trigger language plpgsql security definer as $trigger$
begin
  return new;
end;
$trigger$;
create trigger acl_trigger_fixture_before_insert
before insert on public.acl_trigger_fixture
for each row execute function public.acl_trigger_fixture_fn();
