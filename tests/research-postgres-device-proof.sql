-- Disposable PostgreSQL test only. Never run against a hosted VDC database.
begin;

insert into auth.users(id) values
 ('a1010101-0101-4101-8101-a10101010101')
on conflict do nothing;
insert into public.vdcs(id) values
 ('a2020202-0202-4202-8202-a20202020202')
on conflict do nothing;

insert into public.research_device_registrations(
 id,vdc_id,user_id,device_label,platform,key_algorithm,public_key_jwk,
 public_key_fingerprint,proof_algorithm,proof_signing_public_key_jwk,
 proof_signing_fingerprint,assurance_level,status
) values
 ('a3030303-0303-4303-8303-a30303030303',
  'a2020202-0202-4202-8202-a20202020202',
  'a1010101-0101-4101-8101-a10101010101',
  'Synthetic device proof lockout','pwa','ECDH-P256',
  '{"kty":"EC","crv":"P-256","x":"AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA","y":"BBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBBB"}',
  repeat('a',64),'ECDSA-P256-SHA256',
  '{"kty":"EC","crv":"P-256","x":"CCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCCC","y":"DDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDDD"}',
  repeat('b',64),'browser_non_hardware','pending_proof');

insert into public.research_device_enrolment_challenges(
 id,device_registration_id,vdc_id,user_id,challenge_value,key_fingerprint,
 proof_signing_fingerprint,created_at,expires_at
) values
 ('a4040404-0404-4404-8404-a40404040404',
  'a3030303-0303-4303-8303-a30303030303',
  'a2020202-0202-4202-8202-a20202020202',
  'a1010101-0101-4101-8101-a10101010101',
  'synthetic-device-challenge-lockout-000000000000000000000000000000',
  repeat('a',64),repeat('b',64),now(),now()+interval '5 minutes'),
 ('a5050505-0505-4505-8505-a50505050505',
  'a3030303-0303-4303-8303-a30303030303',
  'a2020202-0202-4202-8202-a20202020202',
  'a1010101-0101-4101-8101-a10101010101',
  'synthetic-device-challenge-expired-000000000000000000000000000000',
  repeat('a',64),repeat('b',64),now()-interval '10 minutes',now()-interval '5 minutes');

-- Authenticated clients cannot invoke the service-only failure recorder.
set local request.jwt.claim.role='authenticated';
do $test$
begin
 perform public.research_fail_device_proof(
  'a4040404-0404-4404-8404-a40404040404',
  'a3030303-0303-4303-8303-a30303030303'
 );
 raise exception 'Authenticated caller unexpectedly invoked service-only proof recorder';
exception when insufficient_privilege then
 null;
end;
$test$;

-- The trusted verifier service may record invalid signatures, up to the five-attempt limit.
set local request.jwt.claim.role='service_role';
select public.research_fail_device_proof(
 'a4040404-0404-4404-8404-a40404040404',
 'a3030303-0303-4303-8303-a30303030303'
);
select public.research_fail_device_proof(
 'a4040404-0404-4404-8404-a40404040404',
 'a3030303-0303-4303-8303-a30303030303'
);
select public.research_fail_device_proof(
 'a4040404-0404-4404-8404-a40404040404',
 'a3030303-0303-4303-8303-a30303030303'
);
select public.research_fail_device_proof(
 'a4040404-0404-4404-8404-a40404040404',
 'a3030303-0303-4303-8303-a30303030303'
);
select public.research_fail_device_proof(
 'a4040404-0404-4404-8404-a40404040404',
 'a3030303-0303-4303-8303-a30303030303'
);

do $test$
declare v_attempts integer; v_consumed timestamptz; v_result text; v_events integer;
begin
 select attempt_count,consumed_at,verification_result
 into v_attempts,v_consumed,v_result
 from public.research_device_enrolment_challenges
 where id='a4040404-0404-4404-8404-a40404040404';
 select count(*) into v_events from public.research_device_events
 where device_registration_id='a3030303-0303-4303-8303-a30303030303'
  and event_type='proof_failed';
 if v_attempts<>5 or v_consumed is null or v_result<>'invalid' or v_events<>5 then
  raise exception 'Five-attempt proof lockout invariant failed: attempts %, consumed %, result %, events %',
   v_attempts,v_consumed,v_result,v_events;
 end if;
 begin
  perform public.research_fail_device_proof(
   'a4040404-0404-4404-8404-a40404040404',
   'a3030303-0303-4303-8303-a30303030303'
  );
  raise exception 'Consumed challenge unexpectedly accepted another failure';
 exception when sqlstate '55000' then
  null;
 end;
end;
$test$;

-- Expired challenges are terminally invalidated and cannot be retried.
select public.research_fail_device_proof(
 'a5050505-0505-4505-8505-a50505050505',
 'a3030303-0303-4303-8303-a30303030303'
);

do $test$
declare v_attempts integer; v_consumed timestamptz; v_result text;
begin
 select attempt_count,consumed_at,verification_result
 into v_attempts,v_consumed,v_result
 from public.research_device_enrolment_challenges
 where id='a5050505-0505-4505-8505-a50505050505';
 if v_attempts<>0 or v_consumed is null or v_result<>'expired' then
  raise exception 'Expired challenge was not terminally invalidated';
 end if;
end;
$test$;

rollback;
