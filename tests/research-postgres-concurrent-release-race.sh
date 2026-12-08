#!/usr/bin/env bash
set -euo pipefail

: "${PGHOST:?PGHOST is required}"
: "${PGUSER:?PGUSER is required}"
: "${PGDATABASE:?PGDATABASE is required}"

psql -X -v ON_ERROR_STOP=1 -f tests/research-postgres-concurrent-release-setup.sql
cleanup() {
  psql -X -v ON_ERROR_STOP=1 -c "drop schema if exists research_concurrent_release_test cascade" >/dev/null
}
trap cleanup EXIT

out_a="$(mktemp)"
out_b="$(mktemp)"
cleanup_files() { rm -f "$out_a" "$out_b"; }
trap 'cleanup_files; cleanup' EXIT

query="select research_concurrent_release_test.attempt_release('SYN-VDC-RACE','synthetic-household',array['SYN-RACE-UNIT-01'])"
psql -X -v ON_ERROR_STOP=1 -c "$query" >"$out_a" 2>&1 &
pid_a=$!
sleep 0.25
psql -X -v ON_ERROR_STOP=1 -c "$query" >"$out_b" 2>&1 &
pid_b=$!

set +e
wait "$pid_a"; status_a=$?
wait "$pid_b"; status_b=$?
set -e

successes=0
failures=0
[[ "$status_a" -eq 0 ]] && successes=$((successes + 1)) || failures=$((failures + 1))
[[ "$status_b" -eq 0 ]] && successes=$((successes + 1)) || failures=$((failures + 1))

if [[ "$successes" -ne 1 || "$failures" -ne 1 ]]; then
  echo "Expected exactly one successful and one rejected concurrent release."
  cat "$out_a" "$out_b"
  exit 1
fi
if ! grep -q "OVERLAPPING_COHORT_BLOCKED" "$out_a" "$out_b"; then
  echo "The losing session did not fail with the expected overlap reason."
  cat "$out_a" "$out_b"
  exit 1
fi

count="$(psql -X -At -v ON_ERROR_STOP=1 -c "select count(*) from research_concurrent_release_test.release_history")"
if [[ "$count" != "1" ]]; then
  echo "Expected exactly one immutable history row; found $count"
  exit 1
fi

echo "PASS: two independent sessions raced on the same synthetic cohort; exactly one release committed and one was blocked."
