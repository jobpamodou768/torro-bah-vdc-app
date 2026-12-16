-- Structural assertions for the identity-read lifecycle policy migration.
-- Run against a disposable database restored from the complete current schema
-- after applying 20261216130000_require_active_vdc_membership_for_identity_reads.sql.

do $test$
declare
  v_table text;
  v_policy text;
  v_expected text[][] := array[
    ['financial_transactions','financial_transactions_view'],
    ['financial_ledger_entries','financial_ledger_entries_view'],
    ['financial_transaction_approvals','financial_transaction_approvals_view'],
    ['financial_transaction_postings','financial_transaction_postings_view'],
    ['financial_action_receipts','financial_action_receipts_read'],
    ['financial_transaction_receipts','financial_transaction_receipts_view'],
    ['research_device_registrations','research_device_registrations_read'],
    ['research_device_key_versions','research_device_key_versions_read'],
    ['research_device_sync_batches','research_device_sync_batches_read'],
    ['research_device_events','research_device_events_read'],
    ['research_governance_authorities','research_governance_authorities_read'],
    ['research_governance_authority_events','research_governance_authority_events_read']
  ];
  v_expr text;
  i integer;
begin
  for i in 1..array_length(v_expected,1) loop
    v_table := v_expected[i][1];
    v_policy := v_expected[i][2];

    select qual into v_expr
    from pg_policies
    where schemaname='public'
      and tablename=v_table
      and policyname=v_policy
      and cmd='SELECT';

    if v_expr is null then
      raise exception 'FAIL: expected SELECT policy %.% not found',v_table,v_policy;
    end if;

    if position('is_approved_vdc_member' in v_expr)=0 then
      raise exception 'FAIL: policy %.% lacks active approved VDC membership guard',v_table,v_policy;
    end if;
  end loop;

  raise notice 'PASS: all 12 finance/research identity-read policies require active approved VDC membership';
end;
$test$;
