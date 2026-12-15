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
('40000000-0000-4000-8000-000000000003','50000000-0000-4000-8000-000000000003','10000000-0000-4000-8000-000000000001',true,current_date),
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

ROLLBACK;

SELECT 'finance transaction lifecycle runtime: PASS (synthetic local fixture rolled back)' AS result;
