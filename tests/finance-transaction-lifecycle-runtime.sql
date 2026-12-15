-- Execute the exact current Preview finance RPC definitions in an isolated local database.
-- All records are synthetic and the enclosing transaction is rolled back.

BEGIN;

INSERT INTO auth.users(id,email) VALUES
('20000000-0000-4000-8000-000000000001','treasurer@test.invalid'),
('20000000-0000-4000-8000-000000000002','secretary@test.invalid'),
('20000000-0000-4000-8000-000000000003','chairperson@test.invalid'),
('20000000-0000-4000-8000-000000000004','assistant.treasurer@test.invalid'),
('20000000-0000-4000-8000-000000000005','auditor.vdc1@test.invalid'),
('20000000-0000-4000-8000-000000000006','auditor.vdc2@test.invalid');

INSERT INTO public.vdcs(id,vdc_code,vdc_name,status)
VALUES
('10000000-0000-4000-8000-000000000001','TEST-FIN-1','Synthetic Finance Test VDC 1','active'),
('10000000-0000-4000-8000-000000000002','TEST-FIN-2','Synthetic Finance Test VDC 2','active');

INSERT INTO public.roles(id,role_code,role_name,is_active) VALUES
('50000000-0000-4000-8000-000000000001','treasurer','Synthetic Treasurer',true),
('50000000-0000-4000-8000-000000000002','secretary_general','Synthetic Secretary General',true),
('50000000-0000-4000-8000-000000000003','chairperson','Synthetic Chairperson',true),
('50000000-0000-4000-8000-000000000004','assistant_treasurer','Synthetic Assistant Treasurer',true),
('50000000-0000-4000-8000-000000000005','auditor','Synthetic Auditor',true);

INSERT INTO public.permissions(id,permission_code,permission_name) VALUES
('60000000-0000-4000-8000-000000000001','manage_finances','Manage finances'),
('60000000-0000-4000-8000-000000000002','verify_payments','Verify payments'),
('60000000-0000-4000-8000-000000000003','approve_payments','Approve payments'),
('60000000-0000-4000-8000-000000000004','reject_payments','Reject payments'),
('60000000-0000-4000-8000-000000000005','post_financial_transactions','Post financial transactions'),
('60000000-0000-4000-8000-000000000006','view_finances','View finances'),
('60000000-0000-4000-8000-000000000007','audit_records','Audit records');

INSERT INTO public.role_permissions(role_id,permission_id) VALUES
('50000000-0000-4000-8000-000000000001','60000000-0000-4000-8000-000000000001'),
('50000000-0000-4000-8000-000000000002','60000000-0000-4000-8000-000000000002'),
('50000000-0000-4000-8000-000000000003','60000000-0000-4000-8000-000000000003'),
('50000000-0000-4000-8000-000000000003','60000000-0000-4000-8000-000000000004'),
('50000000-0000-4000-8000-000000000004','60000000-0000-4000-8000-000000000005'),
('50000000-0000-4000-8000-000000000004','60000000-0000-4000-8000-000000000006'),
('50000000-0000-4000-8000-000000000005','60000000-0000-4000-8000-000000000006'),
('50000000-0000-4000-8000-000000000005','60000000-0000-4000-8000-000000000007');

SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);
INSERT INTO public.members(id,full_name,category,status,membership_id,user_id,vdc_id) VALUES
('40000000-0000-4000-8000-000000000001','Synthetic Treasurer','vdc_executive_member','approved','TEST-FIN-001','20000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001'),
('40000000-0000-4000-8000-000000000002','Synthetic Secretary General','vdc_executive_member','approved','TEST-FIN-002','20000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001'),
('40000000-0000-4000-8000-000000000003','Synthetic Chairperson','vdc_executive_member','approved','TEST-FIN-003','20000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000001'),
('40000000-0000-4000-8000-000000000004','Synthetic Assistant Treasurer','vdc_executive_member','approved','TEST-FIN-004','20000000-0000-4000-8000-000000000004','10000000-0000-4000-8000-000000000001'),
('40000000-0000-4000-8000-000000000005','Synthetic Auditor VDC 1','vdc_executive_member','approved','TEST-FIN-005','20000000-0000-4000-8000-000000000005','10000000-0000-4000-8000-000000000001'),
('40000000-0000-4000-8000-000000000006','Synthetic Auditor VDC 2','vdc_executive_member','approved','TEST-FIN-006','20000000-0000-4000-8000-000000000006','10000000-0000-4000-8000-000000000002');

INSERT INTO public.user_accounts(id,member_id,account_status) VALUES
('20000000-0000-4000-8000-000000000001','40000000-0000-4000-8000-000000000001','active'),
('20000000-0000-4000-8000-000000000002','40000000-0000-4000-8000-000000000002','active'),
('20000000-0000-4000-8000-000000000003','40000000-0000-4000-8000-000000000003','active'),
('20000000-0000-4000-8000-000000000004','40000000-0000-4000-8000-000000000004','active'),
('20000000-0000-4000-8000-000000000005','40000000-0000-4000-8000-000000000005','active'),
('20000000-0000-4000-8000-000000000006','40000000-0000-4000-8000-000000000006','active');

INSERT INTO public.member_role_assignments(member_id,role_id,vdc_id,is_active,start_date) VALUES
('40000000-0000-4000-8000-000000000001','50000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001',true,current_date),
('40000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001',true,current_date),
('40000000-0000-4000-8000-000000000003','50000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000001',true,current_date-40),
('40000000-0000-4000-8000-000000000004','50000000-0000-4000-8000-000000000004','10000000-0000-4000-8000-000000000001',true,current_date),
('40000000-0000-4000-8000-000000000005','50000000-0000-4000-8000-000000000005','10000000-0000-4000-8000-000000000001',true,current_date),
('40000000-0000-4000-8000-000000000006','50000000-0000-4000-8000-000000000005','10000000-0000-4000-8000-000000000002',true,current_date);

INSERT INTO public.currency_catalog(currency_code,currency_name,minor_unit,is_active)
VALUES ('GMD','Gambian dalasi',2,true);

SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);
INSERT INTO public.vdc_enabled_currencies(vdc_id,currency_code,is_enabled,enabled_by)
VALUES ('10000000-0000-4000-8000-000000000001','GMD',true,'20000000-0000-4000-8000-000000000003');

SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
INSERT INTO public.vdc_cashbooks(id,vdc_id,cashbook_name,purpose,currency,is_active,created_by)
VALUES ('70000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','Synthetic test cashbook','Isolated finance regression','GMD',true,'20000000-0000-4000-8000-000000000001');

SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);
INSERT INTO public.financial_approval_limits(
  id,vdc_id,maximum_amount,currency,resolution_reference,resolution_date,
  decision_summary,effective_from,effective_until,approved_by,recorded_by
) VALUES (
  '80000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001',
  10000,'GMD','TEST-RESOLUTION-001',current_date - 1,
  'Synthetic CI test approval limit',current_date,NULL,
  '20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000003'
);

SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
INSERT INTO public.financial_transactions(
  id,vdc_id,transaction_type,account_type,cashbook_id,amount,currency,
  transaction_date,description,status,created_by
) VALUES (
  '30000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001',
  'income','cashbook','70000000-0000-4000-8000-000000000001',
  500,'GMD',current_date,'Synthetic finance lifecycle happy path','draft',
  '20000000-0000-4000-8000-000000000001'
);

-- Creator submits; then the same creator must not verify.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
SELECT public.submit_financial_transaction('30000000-0000-4000-8000-000000000001');
DO $$
BEGIN
  BEGIN
    PERFORM public.record_financial_transaction_verification('30000000-0000-4000-8000-000000000001','verified',NULL);
    RAISE EXCEPTION 'TEST_EXPECTED_CREATOR_VERIFY_DENIAL_NOT_RAISED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_EXPECTED_CREATOR_VERIFY_DENIAL_NOT_RAISED' THEN RAISE; END IF;
    IF position('creator cannot verify' in SQLERRM) = 0 THEN RAISE; END IF;
  END;
END
$$;

-- Secretary General verifies; verifier must not decide final approval.
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',true);
SELECT public.record_financial_transaction_verification('30000000-0000-4000-8000-000000000001','verified',NULL);
DO $$
BEGIN
  BEGIN
    PERFORM public.record_financial_transaction_decision('30000000-0000-4000-8000-000000000001','approved',NULL,NULL);
    RAISE EXCEPTION 'TEST_EXPECTED_VERIFIER_APPROVAL_DENIAL_NOT_RAISED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_EXPECTED_VERIFIER_APPROVAL_DENIAL_NOT_RAISED' THEN RAISE; END IF;
    IF position('verifier cannot decide' in SQLERRM) = 0 THEN RAISE; END IF;
  END;
END
$$;

-- Posting is blocked until the Chairperson's separate approval.
DO $$
BEGIN
  BEGIN
    PERFORM public.post_financial_transaction('30000000-0000-4000-8000-000000000001');
    RAISE EXCEPTION 'TEST_EXPECTED_PREAPPROVAL_POST_DENIAL_NOT_RAISED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_EXPECTED_PREAPPROVAL_POST_DENIAL_NOT_RAISED' THEN RAISE; END IF;
    IF position('Only approved transactions' in SQLERRM) = 0 THEN RAISE; END IF;
  END;
END
$$;

RESET ROLE;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);
SET ROLE authenticated;
SELECT public.record_financial_transaction_decision('30000000-0000-4000-8000-000000000001','approved',NULL,NULL);

-- Creator and approver are not eligible posters; Assistant Treasurer is eligible
-- because the only Treasurer is the creator and therefore disqualified.
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
DO $$
BEGIN
  IF public.can_post_financial_transaction('30000000-0000-4000-8000-000000000001') THEN
    RAISE EXCEPTION 'Creator incorrectly passed posting eligibility.';
  END IF;
END
$$;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);
DO $$
BEGIN
  IF public.can_post_financial_transaction('30000000-0000-4000-8000-000000000001') THEN
    RAISE EXCEPTION 'Approver incorrectly passed posting eligibility.';
  END IF;
END
$$;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000004',true);
DO $$
BEGIN
  IF NOT public.can_post_financial_transaction('30000000-0000-4000-8000-000000000001') THEN
    RAISE EXCEPTION 'Assistant Treasurer fallback should be eligible when no distinct Treasurer remains.';
  END IF;
END
$$;
SELECT public.post_financial_transaction('30000000-0000-4000-8000-000000000001');

-- Duplicate posting must fail without creating another ledger row.
DO $$
BEGIN
  BEGIN
    PERFORM public.post_financial_transaction('30000000-0000-4000-8000-000000000001');
    RAISE EXCEPTION 'TEST_EXPECTED_DUPLICATE_POST_DENIAL_NOT_RAISED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_EXPECTED_DUPLICATE_POST_DENIAL_NOT_RAISED' THEN RAISE; END IF;
    IF position('Only approved transactions can be posted' in SQLERRM) = 0 THEN RAISE; END IF;
  END;
END
$$;

-- Direct authenticated inserts/updates/deletes cannot bypass the posting RPC.
DO $$
BEGIN
  BEGIN
    INSERT INTO public.financial_ledger_entries(
      transaction_id,vdc_id,entry_leg,account_type,cashbook_id,movement_type,
      amount,currency,posted_by
    ) VALUES (
      '30000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001',
      'destination','cashbook','70000000-0000-4000-8000-000000000001',
      'inflow',1,'GMD','20000000-0000-4000-8000-000000000004'
    );
    RAISE EXCEPTION 'TEST_EXPECTED_LEDGER_INSERT_DENIAL_NOT_RAISED';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    UPDATE public.financial_ledger_entries SET amount=amount+1
    WHERE transaction_id='30000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'TEST_EXPECTED_LEDGER_UPDATE_DENIAL_NOT_RAISED';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    DELETE FROM public.financial_ledger_entries
    WHERE transaction_id='30000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'TEST_EXPECTED_LEDGER_DELETE_DENIAL_NOT_RAISED';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
  BEGIN
    INSERT INTO public.financial_transaction_postings(transaction_id,vdc_id,posted_by)
    VALUES ('30000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000004');
    RAISE EXCEPTION 'TEST_EXPECTED_POSTING_INSERT_DENIAL_NOT_RAISED';
  EXCEPTION WHEN insufficient_privilege THEN NULL;
  END;
END
$$;

-- The Auditor may read finance within their own VDC, but not another VDC.
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000005',true);
DO $$
DECLARE visible_count integer;
BEGIN
  SELECT count(*) INTO visible_count FROM public.financial_transactions
  WHERE id='30000000-0000-4000-8000-000000000001';
  IF visible_count <> 1 THEN RAISE EXCEPTION 'Same-VDC Auditor could not read the finance transaction.'; END IF;
END
$$;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000006',true);
DO $$
DECLARE visible_count integer;
BEGIN
  SELECT count(*) INTO visible_count FROM public.financial_transactions
  WHERE id='30000000-0000-4000-8000-000000000001';
  IF visible_count <> 0 THEN RAISE EXCEPTION 'Cross-VDC Auditor read another VDC transaction.'; END IF;
END
$$;

RESET ROLE;

-- Owner-level update/delete attempts must still be stopped by immutable ledger triggers.
DO $$
BEGIN
  BEGIN
    UPDATE public.financial_ledger_entries SET amount=amount+1
    WHERE transaction_id='30000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'TEST_EXPECTED_LEDGER_IMMUTABILITY_TRIGGER_NOT_RAISED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_EXPECTED_LEDGER_IMMUTABILITY_TRIGGER_NOT_RAISED' THEN RAISE; END IF;
    IF position('Ledger entries are permanent' in SQLERRM) = 0 THEN RAISE; END IF;
  END;
  BEGIN
    DELETE FROM public.financial_ledger_entries
    WHERE transaction_id='30000000-0000-4000-8000-000000000001';
    RAISE EXCEPTION 'TEST_EXPECTED_LEDGER_DELETE_TRIGGER_NOT_RAISED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_EXPECTED_LEDGER_DELETE_TRIGGER_NOT_RAISED' THEN RAISE; END IF;
    IF position('Ledger entries are permanent' in SQLERRM) = 0 THEN RAISE; END IF;
  END;
END
$$;

DO $$
DECLARE
  tx_status text;
  posting_count integer;
  ledger_count integer;
  receipt_count integer;
BEGIN
  SELECT status INTO tx_status FROM public.financial_transactions
  WHERE id='30000000-0000-4000-8000-000000000001';
  SELECT count(*) INTO posting_count FROM public.financial_transaction_postings
  WHERE transaction_id='30000000-0000-4000-8000-000000000001';
  SELECT count(*) INTO ledger_count FROM public.financial_ledger_entries
  WHERE transaction_id='30000000-0000-4000-8000-000000000001';
  SELECT count(*) INTO receipt_count FROM public.financial_transaction_action_receipts
  WHERE transaction_id='30000000-0000-4000-8000-000000000001';
  IF tx_status <> 'posted' OR posting_count <> 1 OR ledger_count <> 1 THEN
    RAISE EXCEPTION 'Lifecycle result mismatch: status %, postings %, ledger %',tx_status,posting_count,ledger_count;
  END IF;
  IF receipt_count < 4 THEN
    RAISE EXCEPTION 'Expected lifecycle action receipts; found %',receipt_count;
  END IF;
END
$$;


-- Add a second eligible Treasurer and synthetic Vice Chairpersons for delegation tests.
RESET ROLE;
INSERT INTO auth.users(id,email) VALUES
('20000000-0000-4000-8000-000000000007','treasurer.second@test.invalid'),
('20000000-0000-4000-8000-000000000008','vice.chairperson.one@test.invalid'),
('20000000-0000-4000-8000-000000000009','vice.chairperson.expired@test.invalid'),
('20000000-0000-4000-8000-000000000010','vice.chairperson.currency@test.invalid'),
('20000000-0000-4000-8000-000000000011','vice.chairperson.limit@test.invalid');

INSERT INTO public.roles(id,role_code,role_name,is_active)
VALUES ('50000000-0000-4000-8000-000000000006','vice_chairperson','Synthetic Vice Chairperson',true);

-- Delegated authority is conferred by the Chairperson's recorded delegation;
-- the Vice Chairperson is validated by active role assignment, not direct role grants.

SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);
INSERT INTO public.members(id,full_name,category,status,membership_id,user_id,vdc_id) VALUES
('40000000-0000-4000-8000-000000000007','Synthetic Second Treasurer','vdc_executive_member','approved','TEST-FIN-007','20000000-0000-4000-8000-000000000007','10000000-0000-4000-8000-000000000001'),
('40000000-0000-4000-8000-000000000008','Synthetic Vice Chairperson One','vdc_executive_member','approved','TEST-FIN-008','20000000-0000-4000-8000-000000000008','10000000-0000-4000-8000-000000000001'),
('40000000-0000-4000-8000-000000000009','Synthetic Vice Chairperson Expired','vdc_executive_member','approved','TEST-FIN-009','20000000-0000-4000-8000-000000000009','10000000-0000-4000-8000-000000000001'),
('40000000-0000-4000-8000-000000000010','Synthetic Vice Chairperson Currency','vdc_executive_member','approved','TEST-FIN-010','20000000-0000-4000-8000-000000000010','10000000-0000-4000-8000-000000000001'),
('40000000-0000-4000-8000-000000000011','Synthetic Vice Chairperson Limit','vdc_executive_member','approved','TEST-FIN-011','20000000-0000-4000-8000-000000000011','10000000-0000-4000-8000-000000000001');

INSERT INTO public.user_accounts(id,member_id,account_status) VALUES
('20000000-0000-4000-8000-000000000007','40000000-0000-4000-8000-000000000007','active'),
('20000000-0000-4000-8000-000000000008','40000000-0000-4000-8000-000000000008','active'),
('20000000-0000-4000-8000-000000000009','40000000-0000-4000-8000-000000000009','active'),
('20000000-0000-4000-8000-000000000010','40000000-0000-4000-8000-000000000010','active'),
('20000000-0000-4000-8000-000000000011','40000000-0000-4000-8000-000000000011','active');

INSERT INTO public.member_role_assignments(member_id,role_id,vdc_id,is_active,start_date) VALUES
('40000000-0000-4000-8000-000000000007','50000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001',true,current_date),
('40000000-0000-4000-8000-000000000008','50000000-0000-4000-8000-000000000006','10000000-0000-4000-8000-000000000001',true,current_date-30),
('40000000-0000-4000-8000-000000000009','50000000-0000-4000-8000-000000000006','10000000-0000-4000-8000-000000000001',true,current_date-30),
('40000000-0000-4000-8000-000000000010','50000000-0000-4000-8000-000000000006','10000000-0000-4000-8000-000000000001',true,current_date-30),
('40000000-0000-4000-8000-000000000011','50000000-0000-4000-8000-000000000006','10000000-0000-4000-8000-000000000001',true,current_date-30);

INSERT INTO public.currency_catalog(currency_code,currency_name,minor_unit,is_active)
VALUES ('USD','US dollar',2,true);
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);
INSERT INTO public.vdc_enabled_currencies(vdc_id,currency_code,is_enabled,enabled_by)
VALUES ('10000000-0000-4000-8000-000000000001','USD',true,'20000000-0000-4000-8000-000000000003');

-- Formal limits support the expired-date and wrong-currency negative delegation fixtures.
INSERT INTO public.financial_approval_limits(
  id,vdc_id,maximum_amount,currency,resolution_reference,resolution_date,
  decision_summary,effective_from,effective_until,approved_by,recorded_by
) VALUES
('80000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001',
  10000,'GMD','TEST-RESOLUTION-EXPIRED',current_date-21,
  'Synthetic historical approval limit',current_date-20,NULL,
  '20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000003'),
('80000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000001',
  10000,'USD','TEST-RESOLUTION-USD',current_date-1,
  'Synthetic USD approval limit',current_date,NULL,
  '20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000003');

-- Seed explicit synthetic delegation rows; the function correctly requires a real,
-- active, in-scope delegation record rather than accepting a caller-supplied ID.
INSERT INTO public.financial_delegations(
  id,vdc_id,delegating_officer,delegated_officer,delegation_reason,
  authority_reference,start_date,end_date,status,recorded_by,recorded_at,
  delegated_permission,maximum_amount,currency
) VALUES
('90000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001',
 '20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000008',
 'Synthetic valid approval delegation','TEST-RESOLUTION-001',current_date,current_date+10,
 'active','20000000-0000-4000-8000-000000000003',now(),'approve_payments',500,'GMD'),
('90000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001',
 '20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000009',
 'Synthetic expired approval delegation','TEST-RESOLUTION-EXPIRED',current_date-10,current_date-1,
 'active','20000000-0000-4000-8000-000000000003',now(),'approve_payments',500,'GMD'),
('90000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000001',
 '20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000009',
 'Synthetic revocation approval delegation','TEST-RESOLUTION-001',current_date,current_date+10,
 'active','20000000-0000-4000-8000-000000000003',now(),'approve_payments',500,'GMD'),
('90000000-0000-4000-8000-000000000004','10000000-0000-4000-8000-000000000001',
 '20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000010',
 'Synthetic wrong-currency approval delegation','TEST-RESOLUTION-USD',current_date,current_date+10,
 'active','20000000-0000-4000-8000-000000000003',now(),'approve_payments',500,'USD'),
('90000000-0000-4000-8000-000000000005','10000000-0000-4000-8000-000000000001',
 '20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000011',
 'Synthetic over-limit approval delegation','TEST-RESOLUTION-001',current_date,current_date+10,
 'active','20000000-0000-4000-8000-000000000003',now(),'approve_payments',100,'GMD'),
('90000000-0000-4000-8000-000000000006','10000000-0000-4000-8000-000000000001',
 '20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000008',
 'Synthetic valid rejection delegation','TEST-REJECTION-AUTHORITY-001',current_date,current_date+10,
 'active','20000000-0000-4000-8000-000000000003',now(),'reject_payments',NULL,'GMD');

-- Transaction 2: delegated approval; a distinct eligible Treasurer now exists.
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
INSERT INTO public.financial_transactions(
  id,vdc_id,transaction_type,account_type,cashbook_id,amount,currency,
  transaction_date,description,status,created_by
) VALUES (
  '30000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001',
  'expense','cashbook','70000000-0000-4000-8000-000000000001',
  500,'GMD',current_date,'Synthetic delegated approval test','draft',
  '20000000-0000-4000-8000-000000000001'
);
-- Submit and verify transaction 2 before testing delegated decision eligibility.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
SELECT public.submit_financial_transaction('30000000-0000-4000-8000-000000000002');
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',true);
SELECT public.record_financial_transaction_verification('30000000-0000-4000-8000-000000000002','verified',NULL);

-- Validate positive and negative delegation cases while transaction 2 is pending approval.
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000008',true);
DO $$
DECLARE ok boolean;
BEGIN
  SELECT public.can_use_financial_transaction_delegation(
    '10000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000002',
    '90000000-0000-4000-8000-000000000001',
    '20000000-0000-4000-8000-000000000008',
    'approve_payments'
  ) INTO ok;
  IF NOT ok THEN RAISE EXCEPTION 'Valid approval delegation was rejected.'; END IF;
END
$$;

SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000009',true);
DO $$
DECLARE ok boolean;
BEGIN
  SELECT public.can_use_financial_transaction_delegation(
    '10000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000002',
    '90000000-0000-4000-8000-000000000002',
    '20000000-0000-4000-8000-000000000009',
    'approve_payments'
  ) INTO ok;
  IF ok THEN RAISE EXCEPTION 'Expired delegation was accepted.'; END IF;

  SELECT public.can_use_financial_transaction_delegation(
    '10000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000002',
    '90000000-0000-4000-8000-000000000003',
    '20000000-0000-4000-8000-000000000009',
    'approve_payments'
  ) INTO ok;
  IF NOT ok THEN RAISE EXCEPTION 'Valid revocation-test delegation was rejected before revocation.'; END IF;
END
$$;

-- Revoke the valid test delegation through the controlled revocation trigger.
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);
UPDATE public.financial_delegations
SET status='revoked',revoked_by='20000000-0000-4000-8000-000000000003',
    revoked_at=now(),revocation_reason='Synthetic CI revocation test'
WHERE id='90000000-0000-4000-8000-000000000003';

SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000009',true);
DO $$
DECLARE ok boolean;
BEGIN
  SELECT public.can_use_financial_transaction_delegation(
    '10000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000002',
    '90000000-0000-4000-8000-000000000003',
    '20000000-0000-4000-8000-000000000009',
    'approve_payments'
  ) INTO ok;
  IF ok THEN RAISE EXCEPTION 'Revoked delegation was accepted.'; END IF;
END
$$;

SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000010',true);
DO $$
DECLARE ok boolean;
BEGIN
  SELECT public.can_use_financial_transaction_delegation(
    '10000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000002',
    '90000000-0000-4000-8000-000000000004',
    '20000000-0000-4000-8000-000000000010',
    'approve_payments'
  ) INTO ok;
  IF ok THEN RAISE EXCEPTION 'Wrong-currency delegation was accepted.'; END IF;
END
$$;

SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000011',true);
DO $$
DECLARE ok boolean;
BEGIN
  SELECT public.can_use_financial_transaction_delegation(
    '10000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000002',
    '90000000-0000-4000-8000-000000000005',
    '20000000-0000-4000-8000-000000000011',
    'approve_payments'
  ) INTO ok;
  IF ok THEN RAISE EXCEPTION 'Over-limit delegation was accepted.'; END IF;
END
$$;

-- Valid delegated approval records the delegated actor and delegation ID.
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000008',true);
SELECT public.record_financial_transaction_decision(
  '30000000-0000-4000-8000-000000000002','approved',NULL,
  '90000000-0000-4000-8000-000000000001'
);
RESET ROLE;
SELECT transaction_id, approval_stage, decision, officer_id, acted_under_delegation, delegation_id, comments FROM public.financial_transaction_approvals WHERE transaction_id='30000000-0000-4000-8000-000000000002';
DO $finance$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.financial_transaction_approvals
    WHERE transaction_id='30000000-0000-4000-8000-000000000002'
      AND approval_stage='approval' AND decision='approved'
      AND officer_id='20000000-0000-4000-8000-000000000008'
      AND acted_under_delegation=true
      AND delegation_id='90000000-0000-4000-8000-000000000001'
  ) THEN
    RAISE EXCEPTION 'Delegated approval audit record is incomplete.';
  END IF;
END
$finance$;
SET ROLE authenticated;

-- Assistant Treasurer fallback must be denied when a distinct eligible Treasurer exists.
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000004',true);
DO $finance$
BEGIN
  IF public.can_post_financial_transaction('30000000-0000-4000-8000-000000000002') THEN
    RAISE EXCEPTION 'Assistant Treasurer fallback was allowed despite another eligible Treasurer.';
  END IF;
  BEGIN
    PERFORM public.post_financial_transaction('30000000-0000-4000-8000-000000000002');
    RAISE EXCEPTION 'TEST_EXPECTED_ASSISTANT_FALLBACK_DENIAL_NOT_RAISED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_EXPECTED_ASSISTANT_FALLBACK_DENIAL_NOT_RAISED' THEN RAISE; END IF;
    IF position('not eligible to post' in SQLERRM) = 0 THEN RAISE; END IF;
  END;
END
$finance$;
RESET ROLE;

-- Transaction 3: verification rejection requires a written reason and never reaches the ledger.
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
INSERT INTO public.financial_transactions(
  id,vdc_id,transaction_type,account_type,cashbook_id,amount,currency,
  transaction_date,description,status,created_by
) VALUES (
  '30000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000001',
  'expense','cashbook','70000000-0000-4000-8000-000000000001',
  150,'GMD',current_date,'Synthetic verification rejection test','draft',
  '20000000-0000-4000-8000-000000000001'
);
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
SELECT public.submit_financial_transaction('30000000-0000-4000-8000-000000000003');
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',true);
DO $finance$
BEGIN
  BEGIN
    PERFORM public.record_financial_transaction_verification('30000000-0000-4000-8000-000000000003','rejected',NULL);
    RAISE EXCEPTION 'TEST_EXPECTED_VERIFICATION_REASON_REQUIRED_NOT_RAISED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_EXPECTED_VERIFICATION_REASON_REQUIRED_NOT_RAISED' THEN RAISE; END IF;
    IF position('Rejection comments are required' in SQLERRM) = 0 THEN RAISE; END IF;
  END;
END
$finance$;
SELECT public.record_financial_transaction_verification(
  '30000000-0000-4000-8000-000000000003','rejected','Synthetic verification rejection reason'
);
RESET ROLE;

-- Transaction 4: approval rejection requires a written reason.
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
INSERT INTO public.financial_transactions(
  id,vdc_id,transaction_type,account_type,cashbook_id,amount,currency,
  transaction_date,description,status,created_by
) VALUES (
  '30000000-0000-4000-8000-000000000004','10000000-0000-4000-8000-000000000001',
  'expense','cashbook','70000000-0000-4000-8000-000000000001',
  175,'GMD',current_date,'Synthetic approval rejection test','draft',
  '20000000-0000-4000-8000-000000000001'
);
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
SELECT public.submit_financial_transaction('30000000-0000-4000-8000-000000000004');
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',true);
SELECT public.record_financial_transaction_verification('30000000-0000-4000-8000-000000000004','verified',NULL);
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);
DO $finance$
BEGIN
  BEGIN
    PERFORM public.record_financial_transaction_decision('30000000-0000-4000-8000-000000000004','rejected',NULL,NULL);
    RAISE EXCEPTION 'TEST_EXPECTED_APPROVAL_REASON_REQUIRED_NOT_RAISED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_EXPECTED_APPROVAL_REASON_REQUIRED_NOT_RAISED' THEN RAISE; END IF;
    IF position('Rejection comments are required' in SQLERRM) = 0 THEN RAISE; END IF;
  END;
END
$finance$;
SELECT public.record_financial_transaction_decision(
  '30000000-0000-4000-8000-000000000004','rejected',
  'Synthetic Chairperson rejection reason',NULL
);
RESET ROLE;

-- Transaction 5: valid Vice Chairperson delegated rejection requires no amount cap but a reason.
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
INSERT INTO public.financial_transactions(
  id,vdc_id,transaction_type,account_type,cashbook_id,amount,currency,
  transaction_date,description,status,created_by
) VALUES (
  '30000000-0000-4000-8000-000000000005','10000000-0000-4000-8000-000000000001',
  'expense','cashbook','70000000-0000-4000-8000-000000000001',
  200,'GMD',current_date,'Synthetic delegated rejection test','draft',
  '20000000-0000-4000-8000-000000000001'
);
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
SELECT public.submit_financial_transaction('30000000-0000-4000-8000-000000000005');
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',true);
SELECT public.record_financial_transaction_verification('30000000-0000-4000-8000-000000000005','verified',NULL);
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000008',true);
DO $finance$
DECLARE ok boolean;
BEGIN
  SELECT public.can_use_financial_transaction_delegation(
    '10000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000005',
    '90000000-0000-4000-8000-000000000006',
    '20000000-0000-4000-8000-000000000008',
    'reject_payments'
  ) INTO ok;
  IF NOT ok THEN RAISE EXCEPTION 'Valid delegated rejection was rejected.'; END IF;
END
$finance$;
SELECT public.record_financial_transaction_decision(
  '30000000-0000-4000-8000-000000000005','rejected',
  'Synthetic delegated rejection reason',
  '90000000-0000-4000-8000-000000000006'
);
RESET ROLE;

-- Rejected/delegated-approved transactions must never create ledger or posting rows.
DO $finance$
DECLARE tx uuid; tx_status text;
BEGIN
  FOREACH tx IN ARRAY ARRAY[
    '30000000-0000-4000-8000-000000000002'::uuid,
    '30000000-0000-4000-8000-000000000003'::uuid,
    '30000000-0000-4000-8000-000000000004'::uuid,
    '30000000-0000-4000-8000-000000000005'::uuid
  ] LOOP
    SELECT status INTO tx_status FROM public.financial_transactions WHERE id=tx;
    IF EXISTS (SELECT 1 FROM public.financial_transaction_postings WHERE transaction_id=tx)
       OR EXISTS (SELECT 1 FROM public.financial_ledger_entries WHERE transaction_id=tx) THEN
      RAISE EXCEPTION 'Non-posted transaction % unexpectedly has ledger/posting rows.',tx;
    END IF;
  END LOOP;
  IF (SELECT status FROM public.financial_transactions WHERE id='30000000-0000-4000-8000-000000000003') <> 'rejected'
     OR (SELECT status FROM public.financial_transactions WHERE id='30000000-0000-4000-8000-000000000004') <> 'rejected'
     OR (SELECT status FROM public.financial_transactions WHERE id='30000000-0000-4000-8000-000000000005') <> 'rejected' THEN
    RAISE EXCEPTION 'One or more rejection workflows did not finish in rejected state.';
  END IF;
END
$finance$;

ROLLBACK;

SELECT 'finance transaction lifecycle runtime: PASS (synthetic local fixture rolled back)' AS result;-- Create valid, expired, revocation-test and delegated-rejection rows.
-- Keep the issuer JWT claim and trigger-checked inserts in one transaction.
BEGIN;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);
INSERT INTO public.financial_delegations(
  id,vdc_id,delegating_officer,delegated_officer,delegation_reason,
  authority_reference,start_date,end_date,status,recorded_by,
  delegated_permission,maximum_amount,currency
) VALUES
('90000000-0000-4000-8000-000000000001','10000000-0000-4000-8000-000000000001',
 '20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000008',
 'Synthetic valid approval delegation','TEST-RESOLUTION-001',current_date,current_date+1,
 'active','20000000-0000-4000-8000-000000000003','approve_payments',1000,'GMD'),
('90000000-0000-4000-8000-000000000002','10000000-0000-4000-8000-000000000001',
 '20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000009',
 'Synthetic expired approval delegation','TEST-RESOLUTION-EXPIRED',current_date-10,current_date-1,
 'active','20000000-0000-4000-8000-000000000003','approve_payments',1000,'GMD'),
('90000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000001',
 '20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000009',
 'Synthetic revocation-test delegation','TEST-RESOLUTION-001',current_date,current_date+1,
 'active','20000000-0000-4000-8000-000000000003','approve_payments',1000,'GMD'),
('90000000-0000-4000-8000-000000000004','10000000-0000-4000-8000-000000000001',
 '20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000010',
 'Synthetic wrong currency delegation','TEST-RESOLUTION-USD',current_date,current_date+1,
 'active','20000000-0000-4000-8000-000000000003','approve_payments',1000,'USD'),
('90000000-0000-4000-8000-000000000005','10000000-0000-4000-8000-000000000001',
 '20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000011',
 'Synthetic over-limit delegation','TEST-RESOLUTION-001',current_date,current_date+1,
 'active','20000000-0000-4000-8000-000000000003','approve_payments',100,'GMD'),
('90000000-0000-4000-8000-000000000006','10000000-0000-4000-8000-000000000001',
 '20000000-0000-4000-8000-000000000003','20000000-0000-4000-8000-000000000008',
 'Synthetic valid rejection delegation','TEST-RESOLUTION-REJECT',current_date,current_date+1,
 'active','20000000-0000-4000-8000-000000000003','reject_payments',NULL,'GMD');
COMMIT;

-- Submit and verify transaction 2 before testing delegated decision eligibility.
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
SELECT public.submit_financial_transaction('30000000-0000-4000-8000-000000000002');
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',true);
SELECT public.record_financial_transaction_verification('30000000-0000-4000-8000-000000000002','verified',NULL);

-- Only the valid delegation passes; expired, revoked, wrong-currency and over-limit fail.
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000008',true);
DO $finance$
DECLARE ok boolean;
BEGIN
  SELECT public.can_use_financial_transaction_delegation(
    '10000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000002',
    '90000000-0000-4000-8000-000000000001',
    '20000000-0000-4000-8000-000000000008',
    'approve_payments'
  ) INTO ok;
  IF NOT ok THEN RAISE EXCEPTION 'Valid approval delegation was rejected.'; END IF;

  SELECT public.can_use_financial_transaction_delegation(
    '10000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000002',
    '90000000-0000-4000-8000-000000000002',
    '20000000-0000-4000-8000-000000000008',
    'approve_payments'
  ) INTO ok;
  IF ok THEN RAISE EXCEPTION 'Expired delegation was accepted.'; END IF;

  SELECT public.can_use_financial_transaction_delegation(
    '10000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000002',
    '90000000-0000-4000-8000-000000000003',
    '20000000-0000-4000-8000-000000000008',
    'approve_payments'
  ) INTO ok;
  IF ok THEN RAISE EXCEPTION 'Revoked delegation was accepted.'; END IF;

  SELECT public.can_use_financial_transaction_delegation(
    '10000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000002',
    '90000000-0000-4000-8000-000000000004',
    '20000000-0000-4000-8000-000000000008',
    'approve_payments'
  ) INTO ok;
  IF ok THEN RAISE EXCEPTION 'Wrong-currency delegation was accepted.'; END IF;

  SELECT public.can_use_financial_transaction_delegation(
    '10000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000002',
    '90000000-0000-4000-8000-000000000005',
    '20000000-0000-4000-8000-000000000008',
    'approve_payments'
  ) INTO ok;
  IF ok THEN RAISE EXCEPTION 'Over-limit delegation was accepted.'; END IF;
END
$finance$;

-- Valid delegated approval records the delegated actor and delegation ID.
SELECT public.record_financial_transaction_decision(
  '30000000-0000-4000-8000-000000000002','approved',NULL,
  '90000000-0000-4000-8000-000000000001'
);
RESET ROLE;
SELECT transaction_id, approval_stage, decision, officer_id, acted_under_delegation, delegation_id, comments
FROM public.financial_transaction_approvals
WHERE transaction_id='30000000-0000-4000-8000-000000000002'
ORDER BY created_at DESC;
DO $finance$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.financial_transaction_approvals
    WHERE transaction_id='30000000-0000-4000-8000-000000000002'
      AND approval_stage='approval' AND decision='approved'
      AND officer_id='20000000-0000-4000-8000-000000000008'
      AND acted_under_delegation=true
      AND delegation_id='90000000-0000-4000-8000-000000000001'
  ) THEN
    RAISE EXCEPTION 'Delegated approval audit record is incomplete.';
  END IF;
END
$finance$;
SET ROLE authenticated;

-- Assistant Treasurer fallback must be denied when a distinct eligible Treasurer exists.
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000004',true);
DO $finance$
BEGIN
  IF public.can_post_financial_transaction('30000000-0000-4000-8000-000000000002') THEN
    RAISE EXCEPTION 'Assistant Treasurer fallback was allowed despite another eligible Treasurer.';
  END IF;
  BEGIN
    PERFORM public.post_financial_transaction('30000000-0000-4000-8000-000000000002');
    RAISE EXCEPTION 'TEST_EXPECTED_ASSISTANT_FALLBACK_DENIAL_NOT_RAISED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_EXPECTED_ASSISTANT_FALLBACK_DENIAL_NOT_RAISED' THEN RAISE; END IF;
    IF position('not eligible to post' in SQLERRM) = 0 THEN RAISE; END IF;
  END;
END
$finance$;
RESET ROLE;

-- Transaction 3: verification rejection requires a written reason and never reaches the ledger.
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
INSERT INTO public.financial_transactions(
  id,vdc_id,transaction_type,account_type,cashbook_id,amount,currency,
  transaction_date,description,status,created_by
) VALUES (
  '30000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000001',
  'expense','cashbook','70000000-0000-4000-8000-000000000001',
  150,'GMD',current_date,'Synthetic verification rejection test','draft',
  '20000000-0000-4000-8000-000000000001'
);
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
SELECT public.submit_financial_transaction('30000000-0000-4000-8000-000000000003');
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',true);
DO $finance$
BEGIN
  BEGIN
    PERFORM public.record_financial_transaction_verification('30000000-0000-4000-8000-000000000003','rejected',NULL);
    RAISE EXCEPTION 'TEST_EXPECTED_VERIFICATION_REASON_REQUIRED_NOT_RAISED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_EXPECTED_VERIFICATION_REASON_REQUIRED_NOT_RAISED' THEN RAISE; END IF;
    IF position('Rejection comments are required' in SQLERRM) = 0 THEN RAISE; END IF;
  END;
END
$finance$;
SELECT public.record_financial_transaction_verification(
  '30000000-0000-4000-8000-000000000003','rejected','Synthetic verification rejection reason'
);
RESET ROLE;

-- Transaction 4: approval rejection requires a written reason.
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
INSERT INTO public.financial_transactions(
  id,vdc_id,transaction_type,account_type,cashbook_id,amount,currency,
  transaction_date,description,status,created_by
) VALUES (
  '30000000-0000-4000-8000-000000000004','10000000-0000-4000-8000-000000000001',
  'expense','cashbook','70000000-0000-4000-8000-000000000001',
  175,'GMD',current_date,'Synthetic approval rejection test','draft',
  '20000000-0000-4000-8000-000000000001'
);
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
SELECT public.submit_financial_transaction('30000000-0000-4000-8000-000000000004');
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',true);
SELECT public.record_financial_transaction_verification('30000000-0000-4000-8000-000000000004','verified',NULL);
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',true);
DO $finance$
BEGIN
  BEGIN
    PERFORM public.record_financial_transaction_decision('30000000-0000-4000-8000-000000000004','rejected',NULL,NULL);
    RAISE EXCEPTION 'TEST_EXPECTED_APPROVAL_REASON_REQUIRED_NOT_RAISED';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'TEST_EXPECTED_APPROVAL_REASON_REQUIRED_NOT_RAISED' THEN RAISE; END IF;
    IF position('Rejection comments are required' in SQLERRM) = 0 THEN RAISE; END IF;
  END;
END
$finance$;
SELECT public.record_financial_transaction_decision(
  '30000000-0000-4000-8000-000000000004','rejected',
  'Synthetic Chairperson rejection reason',NULL
);
RESET ROLE;

-- Transaction 5: valid Vice Chairperson delegated rejection requires no amount cap but a reason.
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
INSERT INTO public.financial_transactions(
  id,vdc_id,transaction_type,account_type,cashbook_id,amount,currency,
  transaction_date,description,status,created_by
) VALUES (
  '30000000-0000-4000-8000-000000000005','10000000-0000-4000-8000-000000000001',
  'expense','cashbook','70000000-0000-4000-8000-000000000001',
  200,'GMD',current_date,'Synthetic delegated rejection test','draft',
  '20000000-0000-4000-8000-000000000001'
);
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',true);
SELECT public.submit_financial_transaction('30000000-0000-4000-8000-000000000005');
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',true);
SELECT public.record_financial_transaction_verification('30000000-0000-4000-8000-000000000005','verified',NULL);
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000008',true);
DO $finance$
DECLARE ok boolean;
BEGIN
  SELECT public.can_use_financial_transaction_delegation(
    '10000000-0000-4000-8000-000000000001',
    '30000000-0000-4000-8000-000000000005',
    '90000000-0000-4000-8000-000000000006',
    '20000000-0000-4000-8000-000000000008',
    'reject_payments'
  ) INTO ok;
  IF NOT ok THEN RAISE EXCEPTION 'Valid delegated rejection was rejected.'; END IF;
END
$finance$;
SELECT public.record_financial_transaction_decision(
  '30000000-0000-4000-8000-000000000005','rejected',
  'Synthetic delegated rejection reason',
  '90000000-0000-4000-8000-000000000006'
);
RESET ROLE;

-- Rejected/delegated-approved transactions must never create ledger or posting rows.
DO $finance$
DECLARE tx uuid; tx_status text;
BEGIN
  FOREACH tx IN ARRAY ARRAY[
    '30000000-0000-4000-8000-000000000002'::uuid,
    '30000000-0000-4000-8000-000000000003'::uuid,
    '30000000-0000-4000-8000-000000000004'::uuid,
    '30000000-0000-4000-8000-000000000005'::uuid
  ] LOOP
    SELECT status INTO tx_status FROM public.financial_transactions WHERE id=tx;
    IF EXISTS (SELECT 1 FROM public.financial_transaction_postings WHERE transaction_id=tx)
       OR EXISTS (SELECT 1 FROM public.financial_ledger_entries WHERE transaction_id=tx) THEN
      RAISE EXCEPTION 'Non-posted transaction % unexpectedly has ledger/posting rows.',tx;
    END IF;
  END LOOP;
  IF (SELECT status FROM public.financial_transactions WHERE id='30000000-0000-4000-8000-000000000003') <> 'rejected'
     OR (SELECT status FROM public.financial_transactions WHERE id='30000000-0000-4000-8000-000000000004') <> 'rejected'
     OR (SELECT status FROM public.financial_transactions WHERE id='30000000-0000-4000-8000-000000000005') <> 'rejected' THEN
    RAISE EXCEPTION 'One or more rejection workflows did not finish in rejected state.';
  END IF;
END
$finance$;

ROLLBACK;

SELECT 'finance transaction lifecycle runtime: PASS (synthetic local fixture rolled back)' AS result;
