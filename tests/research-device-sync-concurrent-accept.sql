-- One participant in the two-session race. The shell harness launches this
-- file twice at nearly the same time against the same single-use challenge.
select set_config('request.jwt.claim.role','service_role',false);
select a.saved_count,a.new_revision
from research_sync_test.fixture f
cross join lateral public.research_accept_device_sync_batch(
  f.actor_user_id,f.challenge_id,f.nonce,f.payload
) a
where f.fixture_key='single-race';
