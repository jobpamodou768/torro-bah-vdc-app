#!/usr/bin/env bash
set -euo pipefail

FULL_SCHEMA="${1:?Usage: finance-preview-schema-contract.sh FULL_SCHEMA.sql APPLICATION_SCHEMA.sql}"
APP_SCHEMA="${2:?Usage: finance-preview-schema-contract.sh FULL_SCHEMA.sql APPLICATION_SCHEMA.sql}"

fail() { printf 'FAIL: %s\n' "$1" >&2; exit 1; }
pass() { printf 'PASS: %s\n' "$1"; }
contains() {
  local file="$1" needle="$2" label="$3"
  grep -Fiq -- "$needle" "$file" || fail "$label (missing: $needle)"
}
function_ddl() {
  local name="$1"
  awk -v marker="CREATE FUNCTION public.${name}(" '
    index($0, marker) { capture=1 }
    capture { print }
    capture && index($0, "$$;") { exit }
  ' "$FULL_SCHEMA"
}
function_check() {
  local name="$1" ddl
  shift
  ddl="$(function_ddl "$name")"
  [[ -n "$ddl" ]] || fail "function public.${name} is absent from current Preview schema"
  grep -Fiq 'SECURITY DEFINER' <<<"$ddl" || fail "public.${name} is not SECURITY DEFINER"
  grep -Fiq "SET search_path TO ''" <<<"$ddl" || fail "public.${name} does not pin an empty search_path"
  for needle in "$@"; do
    grep -Fiq -- "$needle" <<<"$ddl" || fail "public.${name} missing required control: $needle"
  done
  pass "public.${name}: SECURITY DEFINER, empty search_path and required lifecycle controls"
}

# Exact effective function definitions from the read-only Preview schema export.
function_check submit_financial_transaction \
  'FOR UPDATE' \
  'Only the transaction creator can submit it.' \
  'Only draft transactions can be submitted.' \
  "'manage_finances'" \
  "'pending_verification'" \
  'public.vdc_enabled_currencies' \
  'Source and destination accounts must differ.'

function_check record_financial_transaction_verification \
  'pending_verification' \
  "'verify_payments'" \
  'The transaction creator cannot verify their own transaction.' \
  'A verification decision already exists.' \
  'Rejection comments are required.' \
  'pending_approval'

function_check record_financial_transaction_decision \
  'pending_approval' \
  "'approve_payments'" \
  "'reject_payments'" \
  'The transaction creator cannot decide on their own transaction.' \
  'The verifier cannot decide on the same transaction.' \
  'An approval decision already exists.' \
  'public.can_use_financial_transaction_delegation' \
  'public.financial_approval_limits' \
  'l.maximum_amount >= v_amount'

function_check can_use_financial_transaction_delegation \
  "target_permission IN ('approve_payments', 'reject_payments')" \
  'target_officer_id = auth.uid()' \
  "t.status = 'pending_approval'" \
  'd.delegated_officer = target_officer_id' \
  'd.delegated_permission = target_permission' \
  "d.status = 'active'" \
  'd.currency = t.currency' \
  'CURRENT_DATE BETWEEN d.start_date AND d.end_date' \
  'd.maximum_amount >= t.amount' \
  'l.maximum_amount >= d.maximum_amount'

function_check can_post_financial_transaction \
  "v_status<>'approved'" \
  'public.financial_transaction_postings' \
  'v_officer=v_creator' \
  'v_officer=v_verifier' \
  'v_officer=v_approver' \
  "r.role_code='assistant_treasurer'" \
  "r.role_code='treasurer'" \
  'return not v_eligible_treasurer_exists'

function_check post_financial_transaction \
  'FOR UPDATE' \
  "v_status<>'approved'" \
  'already has a posting record' \
  'public.can_post_financial_transaction' \
  'v_officer=v_verifier' \
  'v_officer=v_approver' \
  'public.financial_ledger_entries' \
  'public.financial_transaction_postings' \
  "status='posted'"

# Critical table-level protections and state integrity constraints.
for table in financial_transactions financial_transaction_approvals financial_transaction_postings financial_ledger_entries financial_delegations financial_approval_limits; do
  contains "$APP_SCHEMA" "ALTER TABLE public.${table} ENABLE ROW LEVEL SECURITY;" "${table} RLS enabled"
done
contains "$APP_SCHEMA" 'ADD CONSTRAINT financial_transaction_postings_unique UNIQUE (transaction_id);' 'one posting record per transaction'
contains "$APP_SCHEMA" 'ADD CONSTRAINT financial_ledger_entries_transaction_id_entry_leg_key UNIQUE (transaction_id, entry_leg);' 'unique ledger leg per transaction'
contains "$APP_SCHEMA" 'CREATE TRIGGER protect_financial_ledger_entry_trigger BEFORE DELETE OR UPDATE ON public.financial_ledger_entries' 'ledger update/delete protection trigger'
contains "$APP_SCHEMA" 'CREATE TRIGGER protect_financial_transaction_trigger BEFORE INSERT OR DELETE OR UPDATE ON public.financial_transactions' 'transaction integrity trigger'
pass 'finance RLS, unique posting/ledger constraints and immutability triggers'

# Authenticated API roles may read ledger/posting history but may not write it directly.
contains "$APP_SCHEMA" 'GRANT SELECT ON TABLE public.financial_ledger_entries TO authenticated;' 'authenticated ledger read-only grant'
contains "$APP_SCHEMA" 'GRANT SELECT ON TABLE public.financial_transaction_postings TO authenticated;' 'authenticated posting read-only grant'
if grep -Ei 'GRANT (INSERT|UPDATE|DELETE|TRUNCATE|ALL).*ON TABLE public\.(financial_ledger_entries|financial_transaction_postings) TO authenticated' "$APP_SCHEMA"; then
  fail 'authenticated has a direct write grant on ledger entries or transaction postings'
fi
for fn in submit_financial_transaction record_financial_transaction_verification record_financial_transaction_decision post_financial_transaction can_post_financial_transaction can_use_financial_transaction_delegation; do
  grep -Fiq "REVOKE ALL ON FUNCTION public.${fn}(" "$APP_SCHEMA" || fail "PUBLIC execute not explicitly revoked from ${fn}"
done
if grep -Ei 'GRANT .*FUNCTION public\.(submit_financial_transaction|record_financial_transaction_verification|record_financial_transaction_decision|post_financial_transaction|can_post_financial_transaction|can_use_financial_transaction_delegation).* TO anon' "$APP_SCHEMA"; then
  fail 'anon has an execute grant on a finance lifecycle function'
fi
pass 'finance function EXECUTE ACLs and direct ledger/posting write boundaries'

printf '\nFinance Preview schema contract: PASS\n'
printf 'Scope: static inspection of current schema-only exports; no RPC execution and no data writes.\n'
