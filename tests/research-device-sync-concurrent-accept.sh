#!/usr/bin/env bash
set -euo pipefail

PSQL=(psql -h 127.0.0.1 -U postgres -d research_test -X -v ON_ERROR_STOP=1)
A_LOG=/tmp/research-sync-accept-a.log
B_LOG=/tmp/research-sync-accept-b.log

set +e
"${PSQL[@]}" -f tests/research-device-sync-concurrent-accept.sql >"$A_LOG" 2>&1 &
PID_A=$!
"${PSQL[@]}" -f tests/research-device-sync-concurrent-accept.sql >"$B_LOG" 2>&1 &
PID_B=$!
wait "$PID_A"
STATUS_A=$?
wait "$PID_B"
STATUS_B=$?
set -e

if [[ "$STATUS_A" -eq 0 && "$STATUS_B" -eq 0 ]]; then
  echo "Both concurrent accepts succeeded; single-use challenge was not enforced."
  cat "$A_LOG" "$B_LOG"
  exit 1
fi
if [[ "$STATUS_A" -ne 0 && "$STATUS_B" -ne 0 ]]; then
  echo "Neither concurrent accept succeeded."
  cat "$A_LOG" "$B_LOG"
  exit 1
fi

if [[ "$STATUS_A" -ne 0 ]]; then
  grep -q "SYNC_CHALLENGE_INVALID_OR_CONSUMED" "$A_LOG" || {
    echo "First session failed for an unexpected reason."
    cat "$A_LOG"
    exit 1
  }
fi
if [[ "$STATUS_B" -ne 0 ]]; then
  grep -q "SYNC_CHALLENGE_INVALID_OR_CONSUMED" "$B_LOG" || {
    echo "Second session failed for an unexpected reason."
    cat "$B_LOG"
    exit 1
  }
fi

"${PSQL[@]}" <<'SQL'
do $assert$
declare
  v_interview uuid;
  v_challenge uuid;
  v_batch uuid;
  v_count integer;
begin
  select interview_id,challenge_id,client_batch_id
  into v_interview,v_challenge,v_batch
  from research_sync_test.fixture
  where fixture_key='single-race';

  select count(*) into v_count
  from public.research_response_batches
  where interview_id=v_interview and client_batch_id=v_batch;
  if v_count<>1 then
    raise exception 'SYNC_CONCURRENCY_EXPECTED_ONE_BATCH_FOUND_%',v_count;
  end if;

  select count(*) into v_count
  from public.research_responses
  where interview_id=v_interview;
  if v_count<>1 then
    raise exception 'SYNC_CONCURRENCY_EXPECTED_ONE_RESPONSE_FOUND_%',v_count;
  end if;

  if (select revision_number from public.research_interviews where id=v_interview)<>2 then
    raise exception 'SYNC_CONCURRENCY_REVISION_INCREMENTED_MORE_THAN_ONCE';
  end if;
  if not exists (
    select 1 from public.research_device_sync_challenges
    where id=v_challenge and consumed_at is not null
  ) then
    raise exception 'SYNC_CONCURRENCY_CHALLENGE_NOT_CONSUMED';
  end if;
  select count(*) into v_count
  from public.research_device_events
  where device_registration_id=(select device_id from research_sync_test.fixture where fixture_key='single-race')
    and event_type='sync_batch_accepted';
  if v_count<>1 then
    raise exception 'SYNC_CONCURRENCY_EXPECTED_ONE_ACCEPT_EVENT_FOUND_%',v_count;
  end if;
end;
$assert$;
SQL

echo "Concurrent device sync acceptance test passed: exactly one session committed."
