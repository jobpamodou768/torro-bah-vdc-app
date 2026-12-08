\set ON_ERROR_STOP on

-- Disposable PostgreSQL ACL contract test.
-- This fixture uses synthetic stub functions/tables only. It does not connect
-- to either hosted Supabase project or contain member/finance data.

DO $roles$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='anon') THEN CREATE ROLE anon NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='authenticated') THEN CREATE ROLE authenticated NOLOGIN; END IF;
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname='service_role') THEN CREATE ROLE service_role NOLOGIN; END IF;
END
$roles$;

CREATE SCHEMA IF NOT EXISTS auth;
CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid LANGUAGE sql STABLE AS $$
  SELECT nullif(current_setting('request.jwt.claim.sub', true), '')::uuid
$$;

CREATE TABLE public.acl_trigger_calls(name text NOT NULL);
CREATE TABLE public.vdc_officer_reports(id integer PRIMARY KEY);
CREATE TABLE public.vdc_officer_appointments(id integer PRIMARY KEY);
CREATE TABLE public.members(id integer PRIMARY KEY);
CREATE TABLE public.user_accounts(id uuid PRIMARY KEY, member_id uuid, account_status text);
CREATE TABLE public.vdc_documents(id uuid PRIMARY KEY, vdc_id uuid);
CREATE TABLE public.financial_approvals(
  id integer PRIMARY KEY,
  vdc_id uuid, payment_request_id uuid, delegation_id uuid, officer_id uuid, decision text
);

-- Trigger-only functions. Their bodies record execution so the test can prove
-- trigger invocation still works after API-role EXECUTE is revoked.
CREATE OR REPLACE FUNCTION public.log_vdc_officer_report_event()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$ BEGIN INSERT INTO public.acl_trigger_calls VALUES ('log_vdc_officer_report_event'); RETURN NEW; END $$;
CREATE OR REPLACE FUNCTION public.notify_members_when_officer_vacancy_filled()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$ BEGIN INSERT INTO public.acl_trigger_calls VALUES ('notify_members_when_officer_vacancy_filled'); RETURN NEW; END $$;
CREATE OR REPLACE FUNCTION public.prevent_duplicate_vdc_officer_report()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$ BEGIN INSERT INTO public.acl_trigger_calls VALUES ('prevent_duplicate_vdc_officer_report'); RETURN NEW; END $$;
CREATE OR REPLACE FUNCTION public.record_member_status_history()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$ BEGIN INSERT INTO public.acl_trigger_calls VALUES ('record_member_status_history'); RETURN NEW; END $$;
CREATE OR REPLACE FUNCTION public.validate_officer_appointment_vacancy_link()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=''
AS $$ BEGIN INSERT INTO public.acl_trigger_calls VALUES ('validate_officer_appointment_vacancy_link'); RETURN NEW; END $$;

CREATE TRIGGER acl_report_log BEFORE INSERT ON public.vdc_officer_reports
FOR EACH ROW EXECUTE FUNCTION public.log_vdc_officer_report_event();
CREATE TRIGGER acl_report_duplicate BEFORE INSERT ON public.vdc_officer_reports
FOR EACH ROW EXECUTE FUNCTION public.prevent_duplicate_vdc_officer_report();
CREATE TRIGGER acl_appointment_notify BEFORE INSERT ON public.vdc_officer_appointments
FOR EACH ROW EXECUTE FUNCTION public.notify_members_when_officer_vacancy_filled();
CREATE TRIGGER acl_appointment_validate BEFORE INSERT ON public.vdc_officer_appointments
FOR EACH ROW EXECUTE FUNCTION public.validate_officer_appointment_vacancy_link();
CREATE TRIGGER acl_member_history BEFORE INSERT ON public.members
FOR EACH ROW EXECUTE FUNCTION public.record_member_status_history();

-- RLS helpers and internal-only helper stubs.
CREATE OR REPLACE FUNCTION public.can_view_pending_user_account(uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$ SELECT true $$;
CREATE OR REPLACE FUNCTION public.is_approved_vdc_member(uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$ SELECT true $$;
CREATE OR REPLACE FUNCTION public.has_vdc_permission(text, uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$ SELECT true $$;
CREATE OR REPLACE FUNCTION public.has_vdc_financial_permission(uuid, text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$ SELECT true $$;
CREATE OR REPLACE FUNCTION public.can_use_financial_delegation_for_action(uuid, uuid, uuid, uuid, text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$ SELECT true $$;
CREATE OR REPLACE FUNCTION public.has_vdc_role(text, uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$ SELECT true $$;
CREATE OR REPLACE FUNCTION public.has_active_vdc_role(text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$ SELECT public.has_vdc_role($1, '00000000-0000-0000-0000-000000000001'::uuid) $$;
CREATE OR REPLACE FUNCTION public.can_use_financial_delegation(uuid, uuid, uuid, uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$ SELECT true $$;
CREATE OR REPLACE FUNCTION public.can_use_financial_transaction_delegation(uuid, uuid, uuid, uuid, text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$ SELECT true $$;

-- User-facing RPC stubs.
CREATE OR REPLACE FUNCTION public.submit_vdc_officer_report(uuid)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$ SELECT true $$;
CREATE OR REPLACE FUNCTION public.resubmit_vdc_officer_report(uuid)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$ SELECT true $$;
CREATE OR REPLACE FUNCTION public.review_vdc_officer_report(uuid, text, text)
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path='' AS $$ SELECT true $$;
CREATE OR REPLACE FUNCTION public.verify_vdc_membership_card(text)
RETURNS TABLE(verification_status text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=''
AS $$ SELECT 'VALID'::text WHERE $1 IS NOT NULL $$;

-- SECURITY DEFINER wrappers prove owner-context nested calls continue to work.
CREATE OR REPLACE FUNCTION public.record_membership_verification()
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path=''
AS $$ SELECT public.has_vdc_role('secretary_general', '00000000-0000-0000-0000-000000000001'::uuid) $$;
CREATE OR REPLACE FUNCTION public.record_financial_transaction_decision()
RETURNS boolean LANGUAGE sql SECURITY DEFINER SET search_path=''
AS $$ SELECT public.can_use_financial_transaction_delegation(
  '00000000-0000-0000-0000-000000000001'::uuid,
  '00000000-0000-0000-0000-000000000002'::uuid,
  '00000000-0000-0000-0000-000000000003'::uuid,
  '00000000-0000-0000-0000-000000000004'::uuid,
  'approve_payments'
) $$;

-- Simulate the authenticated-only RLS helper grants already present in Preview.
REVOKE ALL ON FUNCTION public.has_vdc_permission(text, uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_vdc_permission(text, uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.has_vdc_financial_permission(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_vdc_financial_permission(uuid, text) TO authenticated;
REVOKE ALL ON FUNCTION public.can_use_financial_delegation_for_action(uuid, uuid, uuid, uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_use_financial_delegation_for_action(uuid, uuid, uuid, uuid, text) TO authenticated;
REVOKE ALL ON FUNCTION public.record_membership_verification() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.record_financial_transaction_decision() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.record_membership_verification() TO authenticated;
GRANT EXECUTE ON FUNCTION public.record_financial_transaction_decision() TO authenticated;

ALTER TABLE public.user_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vdc_documents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_approvals ENABLE ROW LEVEL SECURITY;
CREATE POLICY acl_pending_account_read ON public.user_accounts
FOR SELECT TO authenticated USING (can_view_pending_user_account(member_id));
CREATE POLICY acl_approved_member_document_read ON public.vdc_documents
FOR SELECT TO authenticated USING (is_approved_vdc_member(vdc_id));
CREATE POLICY acl_delegated_approval_insert ON public.financial_approvals
FOR INSERT TO authenticated WITH CHECK (
  can_use_financial_delegation_for_action(vdc_id, payment_request_id, delegation_id, officer_id, 'approve_payments')
);

INSERT INTO public.user_accounts VALUES ('00000000-0000-0000-0000-000000000010','00000000-0000-0000-0000-000000000011','pending');
INSERT INTO public.vdc_documents VALUES ('00000000-0000-0000-0000-000000000020','00000000-0000-0000-0000-000000000021');

-- Apply the exact draft ACL proposal under test.
\i docs/sql-drafts/preview-security-definer-execute-allowlist.draft.sql

DO $acl$
DECLARE
  fn text;
BEGIN
  FOREACH fn IN ARRAY ARRAY[
    'public.log_vdc_officer_report_event()',
    'public.notify_members_when_officer_vacancy_filled()',
    'public.prevent_duplicate_vdc_officer_report()',
    'public.record_member_status_history()',
    'public.validate_officer_appointment_vacancy_link()',
    'public.has_vdc_role(text,uuid)',
    'public.can_use_financial_delegation(uuid,uuid,uuid,uuid)',
    'public.can_use_financial_transaction_delegation(uuid,uuid,uuid,uuid,text)',
    'public.has_active_vdc_role(text)'
  ] LOOP
    IF has_function_privilege('anon', fn, 'EXECUTE')
       OR has_function_privilege('authenticated', fn, 'EXECUTE')
       OR has_function_privilege('service_role', fn, 'EXECUTE') THEN
      RAISE EXCEPTION 'Unexpected API-role EXECUTE remains on internal function %', fn;
    END IF;
  END LOOP;

  FOREACH fn IN ARRAY ARRAY[
    'public.can_view_pending_user_account(uuid)',
    'public.is_approved_vdc_member(uuid)',
    'public.submit_vdc_officer_report(uuid)',
    'public.resubmit_vdc_officer_report(uuid)',
    'public.review_vdc_officer_report(uuid,text,text)',
    'public.can_use_financial_delegation_for_action(uuid,uuid,uuid,uuid,text)'
  ] LOOP
    IF NOT has_function_privilege('authenticated', fn, 'EXECUTE') THEN
      RAISE EXCEPTION 'Authenticated execution missing for required RLS/client function %', fn;
    END IF;
    IF has_function_privilege('anon', fn, 'EXECUTE') THEN
      RAISE EXCEPTION 'Anonymous execution remains on authenticated-only function %', fn;
    END IF;
  END LOOP;

  IF NOT has_function_privilege('anon','public.verify_vdc_membership_card(text)','EXECUTE')
     OR NOT has_function_privilege('authenticated','public.verify_vdc_membership_card(text)','EXECUTE') THEN
    RAISE EXCEPTION 'Public card verification grant was not preserved';
  END IF;
END
$acl$;

GRANT SELECT ON public.user_accounts, public.vdc_documents TO authenticated;
GRANT INSERT ON public.financial_approvals TO authenticated;
GRANT INSERT ON public.vdc_officer_reports, public.vdc_officer_appointments, public.members TO authenticated;
GRANT SELECT ON public.acl_trigger_calls TO postgres;

SET ROLE authenticated;
SELECT count(*) FROM public.user_accounts;
SELECT count(*) FROM public.vdc_documents;
INSERT INTO public.financial_approvals(id,vdc_id,payment_request_id,delegation_id,officer_id,decision)
VALUES (1,
  '00000000-0000-0000-0000-000000000001',
  '00000000-0000-0000-0000-000000000002',
  '00000000-0000-0000-0000-000000000003',
  '00000000-0000-0000-0000-000000000004',
  'approved'
);
SELECT public.submit_vdc_officer_report('00000000-0000-0000-0000-000000000030'::uuid);
SELECT public.resubmit_vdc_officer_report('00000000-0000-0000-0000-000000000030'::uuid);
SELECT public.review_vdc_officer_report('00000000-0000-0000-0000-000000000030'::uuid,'approved','synthetic test');
SELECT public.record_membership_verification();
SELECT public.record_financial_transaction_decision();
INSERT INTO public.vdc_officer_reports VALUES (1);
INSERT INTO public.vdc_officer_appointments VALUES (1);
INSERT INTO public.members VALUES (1);
RESET ROLE;

SET ROLE anon;
SELECT * FROM public.verify_vdc_membership_card('synthetic-long-random-token-for-test');
RESET ROLE;

DO $triggers$
BEGIN
  IF (SELECT count(*) FROM public.acl_trigger_calls) <> 5 THEN
    RAISE EXCEPTION 'Expected all five trigger functions to fire after API EXECUTE revocation';
  END IF;
END
$triggers$;

SELECT 'PASS: preview SECURITY DEFINER ACL draft contract, RLS helpers, nested calls and trigger execution' AS result;
