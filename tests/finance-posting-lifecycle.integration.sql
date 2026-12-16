-- Synthetic lifecycle integration test against the exact Preview schema export.
-- Runs only in disposable PostgreSQL 17 CI. No Preview data or hosted Auth is used.
\set ON_ERROR_STOP on

DO $$
DECLARE
  vdc uuid := '10000000-0000-4000-8000-000000000001';
  creator uuid := '20000000-0000-4000-8000-000000000001';
  verifier uuid := '20000000-0000-4000-8000-000000000002';
  approver uuid := '20000000-0000-4000-8000-000000000003';
  poster uuid := '20000000-0000-4000-8000-000000000004';
  treasurer uuid := '20000000-0000-4000-8000-000000000005';
  creator_member uuid := '30000000-0000-4000-8000-000000000001';
  verifier_member uuid := '30000000-0000-4000-8000-000000000002';
  approver_member uuid := '30000000-0000-4000-8000-000000000003';
  poster_member uuid := '30000000-0000-4000-8000-000000000004';
  treasurer_member uuid := '30000000-0000-4000-8000-000000000005';
  creator_role uuid := '40000000-0000-4000-8000-000000000001';
  verifier_role uuid := '40000000-0000-4000-8000-000000000002';
  approver_role uuid := '40000000-0000-4000-8000-000000000003';
  poster_role uuid := '40000000-0000-4000-8000-000000000004';
  treasurer_role uuid := '40000000-0000-4000-8000-000000000005';
  account_id uuid := '50000000-0000-4000-8000-000000000001';
  txn uuid := '60000000-0000-4000-8000-000000000001';
  perm_id uuid;
  role_id uuid;
BEGIN
  INSERT INTO public.vdcs(id,vdc_code,vdc_name) VALUES(vdc,'CI-FIN-01','Synthetic Finance Test VDC');
  INSERT INTO public.currency_catalog(currency_code,currency_name,minor_unit) VALUES('GMD','Gambian dalasi',2);
  INSERT INTO public.vdc_enabled_currencies(vdc_id,currency_code,is_enabled) VALUES(vdc,'GMD',true);
  INSERT INTO public.vdc_currency_settings(vdc_id,main_currency) VALUES(vdc,'GMD');

  INSERT INTO auth.users(id,email) VALUES
    (creator,'creator@example.invalid'),(verifier,'verifier@example.invalid'),
    (approver,'approver@example.invalid'),(poster,'poster@example.invalid'),
    (treasurer,'treasurer@example.invalid');

  INSERT INTO public.members(id,full_name,status,user_id,vdc_id) VALUES
    (creator_member,'Synthetic Treasurer Creator','approved',creator,vdc),
    (verifier_member,'Synthetic Secretary Verifier','approved',verifier,vdc),
    (approver_member,'Synthetic Chairperson Approver','approved',approver,vdc),
    (poster_member,'Synthetic Assistant Treasurer Poster','approved',poster,vdc),
    (treasurer_member,'Synthetic Eligible Treasurer','approved',treasurer,vdc);

  INSERT INTO public.user_accounts(id,member_id,account_status) VALUES
    (creator,creator_member,'active'),(verifier,verifier_member,'active'),
    (approver,approver_member,'active'),(poster,poster_member,'active'),
    (treasurer,treasurer_member,'active');

  INSERT INTO public.roles(id,role_code,role_name) VALUES
    (creator_role,'treasurer','Treasurer'),
    (verifier_role,'secretary_general','Secretary General'),
    (approver_role,'chairperson','Chairperson'),
    (poster_role,'assistant_treasurer','Assistant Treasurer');

  INSERT INTO public.member_role_assignments(member_id,role_id,vdc_id,is_active,start_date) VALUES
    (creator_member,creator_role,vdc,true,current_date),
    (verifier_member,verifier_role,vdc,true,current_date),
    (approver_member,approver_role,vdc,true,current_date),
    (poster_member,poster_role,vdc,true,current_date),
    (treasurer_member,creator_role,vdc,true,current_date);

  INSERT INTO public.permissions(id,permission_code,permission_name) VALUES
    ('70000000-0000-4000-8000-000000000001','manage_finances','Manage finances'),
    ('70000000-0000-4000-8000-000000000002','verify_payments','Verify payments'),
    ('70000000-0000-4000-8000-000000000003','approve_payments','Approve payments'),
    ('70000000-0000-4000-8000-000000000004','post_financial_transactions','Post transactions');

  INSERT INTO public.role_permissions(role_id,permission_id) VALUES
    (creator_role,'70000000-0000-4000-8000-000000000001'),
    (verifier_role,'70000000-0000-4000-8000-000000000002'),
    (approver_role,'70000000-0000-4000-8000-000000000003'),
    (poster_role,'70000000-0000-4000-8000-000000000004');

  INSERT INTO public.vdc_cashbooks(id,vdc_id,cashbook_name,currency,created_by)
    VALUES(account_id,vdc,'Synthetic GMD Cashbook','GMD',creator);

  -- The approval-limit audit trigger requires the approving Chairperson to be
  -- the logged-in officer recording the limit; keep the Treasurer as transaction creator.
  PERFORM set_config('request.jwt.claim.sub',approver::text,true);
  INSERT INTO public.financial_approval_limits(
    vdc_id,maximum_amount,currency,resolution_reference,resolution_date,
    effective_from,approved_by,recorded_by,decision_summary
  ) VALUES(vdc,10000,'GMD','CI-RES-001',current_date,current_date,approver,approver,
    'Synthetic Chairperson-approved approval limit for lifecycle testing');

  PERFORM set_config('request.jwt.claim.sub',creator::text,true);
  INSERT INTO public.financial_transactions(
    id,vdc_id,transaction_type,account_type,cashbook_id,amount,currency,
    transaction_date,description,status,created_by
  ) VALUES(txn,vdc,'expense','cashbook',account_id,500,'GMD',current_date,
    'Synthetic lifecycle acceptance transaction','draft',creator);

  -- Exercise the real RPC lifecycle; do not forge an approved status or
  -- insert approval rows directly. Each decision is made by its own officer.
  SET ROLE authenticated;
  PERFORM set_config('request.jwt.claim.sub',creator::text,true);
  PERFORM public.submit_financial_transaction(txn);
  PERFORM set_config('request.jwt.claim.sub',verifier::text,true);
  PERFORM public.record_financial_transaction_verification(txn,'verified',NULL);
  PERFORM set_config('request.jwt.claim.sub',approver::text,true);
  PERFORM public.record_financial_transaction_decision(txn,'approved',NULL,NULL);
  RESET ROLE;

  -- The eligible Treasurer blocks the Assistant Treasurer fallback.
  PERFORM set_config('request.jwt.claim.sub',poster::text,true);
  IF public.can_post_financial_transaction(txn) THEN
    RAISE EXCEPTION 'Assistant Treasurer incorrectly eligible while a distinct eligible Treasurer exists';
  END IF;

  -- Disable the separate eligible Treasurer role; fallback should now be available.
  UPDATE public.member_role_assignments SET is_active=false WHERE member_id=treasurer_member;
  IF NOT public.can_post_financial_transaction(txn) THEN
    RAISE EXCEPTION 'Assistant Treasurer fallback should be allowed when no eligible Treasurer exists';
  END IF;

  -- Creator, verifier and approver remain disqualified from posting.
  PERFORM set_config('request.jwt.claim.sub',creator::text,true);
  IF public.can_post_financial_transaction(txn) THEN RAISE EXCEPTION 'Creator must not post'; END IF;
  PERFORM set_config('request.jwt.claim.sub',verifier::text,true);
  IF public.can_post_financial_transaction(txn) THEN RAISE EXCEPTION 'Verifier must not post'; END IF;
  PERFORM set_config('request.jwt.claim.sub',approver::text,true);
  IF public.can_post_financial_transaction(txn) THEN RAISE EXCEPTION 'Approver must not post'; END IF;

  PERFORM set_config('request.jwt.claim.sub',poster::text,true);
  IF public.post_financial_transaction(txn) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'Assistant Treasurer posting RPC did not return true';
  END IF;

  IF (SELECT status FROM public.financial_transactions WHERE id=txn) <> 'posted' THEN
    RAISE EXCEPTION 'Transaction did not reach posted status';
  END IF;
  IF (SELECT count(*) FROM public.financial_ledger_entries WHERE transaction_id=txn) <> 1 THEN
    RAISE EXCEPTION 'Expected exactly one ledger entry for synthetic expense';
  END IF;
  IF (SELECT count(*) FROM public.financial_transaction_postings WHERE transaction_id=txn) <> 1 THEN
    RAISE EXCEPTION 'Expected exactly one posting record';
  END IF;
  IF (SELECT count(*) FROM public.financial_transaction_action_receipts
      WHERE transaction_id=txn AND event_type='transaction_posted') <> 1 THEN
    RAISE EXCEPTION 'Expected exactly one posted receipt';
  END IF;

  BEGIN
    PERFORM public.post_financial_transaction(txn);
    RAISE EXCEPTION 'Duplicate posting unexpectedly succeeded';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM = 'Duplicate posting unexpectedly succeeded' THEN RAISE; END IF;
    -- The RPC checks the terminal status before checking the posting row;
    -- either guard must reject a second posting after the first succeeded.
    IF SQLERRM NOT LIKE '%Only approved transactions can be posted%'
       AND SQLERRM NOT LIKE '%already has a posting record%' THEN
      RAISE;
    END IF;
  END;
END
$$;


-- Prepare a second, fully approved synthetic transaction for a genuine
-- two-session posting race in the disposable CI database.
RESET ROLE;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',false);
INSERT INTO public.financial_transactions(
  id,vdc_id,transaction_type,account_type,cashbook_id,amount,currency,
  transaction_date,description,status,created_by
) VALUES (
  '60000000-0000-4000-8000-000000000002',
  '10000000-0000-4000-8000-000000000001','expense','cashbook',
  '50000000-0000-4000-8000-000000000001',350,'GMD',current_date,
  'Synthetic concurrent posting race','draft',
  '20000000-0000-4000-8000-000000000001'
);
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000001',false);
SELECT public.submit_financial_transaction('60000000-0000-4000-8000-000000000002');
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000002',false);
SELECT public.record_financial_transaction_verification('60000000-0000-4000-8000-000000000002','verified',NULL);
SELECT set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000003',false);
SELECT public.record_financial_transaction_decision('60000000-0000-4000-8000-000000000002','approved',NULL,NULL);
RESET ROLE;

CREATE TABLE public.finance_posting_race_ready (
  session_name text PRIMARY KEY,
  ready_at timestamptz NOT NULL DEFAULT clock_timestamp()
);
GRANT INSERT ON public.finance_posting_race_ready TO authenticated;

SELECT 'Finance synthetic posting lifecycle: PASS' AS result;
