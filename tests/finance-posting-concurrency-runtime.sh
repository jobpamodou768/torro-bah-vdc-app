#!/usr/bin/env bash
set -euo pipefail
PGHOST="${PGHOST:-postgres}"
PGPORT="${PGPORT:-5432}"
PGUSER="${PGUSER:-postgres}"
PGDATABASE="${PGDATABASE:-finance_schema_smoke}"
export PGPASSWORD="${PGPASSWORD:-postgres}"
CONNECTION=( -h "$PGHOST" -p "$PGPORT" -U "$PGUSER" -d "$PGDATABASE" -X -v ON_ERROR_STOP=1 )
TXN="60000000-0000-4000-8000-000000000002"
ACTOR="20000000-0000-4000-8000-000000000004"
LOCK_KEY=741852963
TMP_DIR="$(mktemp -d)"
HOLDER_LOG="$TMP_DIR/holder.log"
A_LOG="$TMP_DIR/session-a.log"
B_LOG="$TMP_DIR/session-b.log"
cleanup() { rm -rf "$TMP_DIR"; }
trap cleanup EXIT

# Hold an exclusive advisory lock until both authenticated sessions have
# announced readiness and are blocked on the corresponding shared lock.
psql "${CONNECTION[@]}" >"$HOLDER_LOG" 2>&1 <<SQL &
SELECT pg_advisory_lock($LOCK_KEY);
SELECT 'RACE_GATE_LOCK_HELD';
DO \$gate\$
DECLARE
  attempts integer := 0;
  ready_count integer := 0;
BEGIN
  LOOP
    SELECT count(*) INTO ready_count FROM public.finance_posting_race_ready;
    EXIT WHEN ready_count = 2;
    attempts := attempts + 1;
    IF attempts > 200 THEN
      RAISE EXCEPTION 'Timed out waiting for both concurrent posting sessions';
    END IF;
    PERFORM pg_sleep(0.05);
  END LOOP;
  PERFORM pg_advisory_unlock($LOCK_KEY);
END
\$gate\$;
SQL
HOLDER_PID=$!
for attempt in {1..100}; do
  if grep -q 'RACE_GATE_LOCK_HELD' "$HOLDER_LOG"; then break; fi
  if ! kill -0 "$HOLDER_PID" 2>/dev/null; then
    cat "$HOLDER_LOG"; exit 1
  fi
  sleep 0.05
done
if ! grep -q 'RACE_GATE_LOCK_HELD' "$HOLDER_LOG"; then
  echo "Timed out waiting for the exclusive race gate to be acquired."
  cat "$HOLDER_LOG"; exit 1
fi

run_poster() {
  local session_name="$1"
  local log_file="$2"
  psql "${CONNECTION[@]}" >"$log_file" 2>&1 <<SQL
SET ROLE authenticated;
SELECT set_config('request.jwt.claim.sub','$ACTOR',false);
INSERT INTO public.finance_posting_race_ready(session_name) VALUES ('$session_name');
SELECT pg_advisory_lock_shared($LOCK_KEY);
SELECT public.post_financial_transaction('$TXN');
SELECT pg_advisory_unlock_shared($LOCK_KEY);
SQL
}
set +e
run_poster "session-a" "$A_LOG" &
A_PID=$!
run_poster "session-b" "$B_LOG" &
B_PID=$!
wait "$A_PID"; A_STATUS=$?
wait "$B_PID"; B_STATUS=$?
wait "$HOLDER_PID"; HOLDER_STATUS=$?
set -e

if [ "$HOLDER_STATUS" -ne 0 ]; then
  cat "$HOLDER_LOG"; exit 1
fi
SUCCESS_COUNT=0
[ "$A_STATUS" -eq 0 ] && SUCCESS_COUNT=$((SUCCESS_COUNT+1))
[ "$B_STATUS" -eq 0 ] && SUCCESS_COUNT=$((SUCCESS_COUNT+1))
if [ "$SUCCESS_COUNT" -ne 1 ]; then
  echo "Expected exactly one concurrent post success; statuses A=$A_STATUS B=$B_STATUS"
  cat "$A_LOG" "$B_LOG"; exit 1
fi
FAILED_LOG="$A_LOG"
[ "$A_STATUS" -eq 0 ] && FAILED_LOG="$B_LOG"
if ! grep -Eqi 'Only approved transactions can be posted|already has a posting record' "$FAILED_LOG"; then
  echo "Losing session did not fail through the expected duplicate/state guard:"
  cat "$FAILED_LOG"; exit 1
fi

psql "${CONNECTION[@]}" <<SQL
DO \$assert\$
DECLARE
  tx_status text;
  posting_count integer;
  ledger_count integer;
  receipt_count integer;
BEGIN
  SELECT status INTO tx_status FROM public.financial_transactions WHERE id='$TXN';
  SELECT count(*) INTO posting_count FROM public.financial_transaction_postings WHERE transaction_id='$TXN';
  SELECT count(*) INTO ledger_count FROM public.financial_ledger_entries WHERE transaction_id='$TXN';
  SELECT count(*) INTO receipt_count FROM public.financial_transaction_action_receipts
    WHERE transaction_id='$TXN' AND event_type='transaction_posted';
  IF tx_status <> 'posted' OR posting_count <> 1 OR ledger_count <> 1 OR receipt_count <> 1 THEN
    RAISE EXCEPTION 'Concurrent posting invariant failed: status %, postings %, ledger %, receipts %',
      tx_status, posting_count, ledger_count, receipt_count;
  END IF;
END
\$assert\$;
DROP TABLE public.finance_posting_race_ready;
SQL

echo "Finance two-session concurrent posting: PASS (one success, one guarded rejection, one ledger/posting/receipt)"
