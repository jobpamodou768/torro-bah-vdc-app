-- Additional synthetic negative-path checks for active account, membership,
-- authorization/assignment dates and approved instrument status.
-- Every test rolls its temporary state change back.
\set ON_ERROR_STOP on

begin;
update public.user_accounts set account_status='inactive'
where id='20000000-0000-4000-8000-000000000021';
set local role authenticated;
set local request.jwt.claim.sub='20000000-0000-4000-8000-000000000021';
do $test$
begin
 perform public.research_submit_response(
  '20000000-0000-4000-8000-000000000002','45000000-0000-4000-8000-000000000016',
  (select id from public.research_participant_consents where participant_ref='RESP-CONCURRENCY-PARTICIPANT-001'),
  jsonb_build_object('q_households',1,'q_access',true),'RESP-NEGATIVE-INACTIVE-ACCOUNT'
 );
 raise exception 'Inactive account submitted a respondent response';
exception when insufficient_privilege then null;
end
$test$;
reset role;
rollback;

begin;
update public.members set status='suspended'
where user_id='20000000-0000-4000-8000-000000000021'
 and vdc_id='20000000-0000-4000-8000-000000000002';
set local role authenticated;
set local request.jwt.claim.sub='20000000-0000-4000-8000-000000000021';
do $test$
begin
 perform public.research_submit_response(
  '20000000-0000-4000-8000-000000000002','45000000-0000-4000-8000-000000000016',
  (select id from public.research_participant_consents where participant_ref='RESP-CONCURRENCY-PARTICIPANT-001'),
  jsonb_build_object('q_households',1,'q_access',true),'RESP-NEGATIVE-SUSPENDED-MEMBER'
 );
 raise exception 'Suspended VDC membership submitted a respondent response';
exception when insufficient_privilege then null;
end
$test$;
reset role;
rollback;

begin;
update public.research_fieldwork_authorizations set fieldwork_end=current_date-1
where id='45000000-0000-4000-8000-000000000016';
set local role authenticated;
set local request.jwt.claim.sub='20000000-0000-4000-8000-000000000021';
do $test$
begin
 perform public.research_submit_response(
  '20000000-0000-4000-8000-000000000002','45000000-0000-4000-8000-000000000016',
  (select id from public.research_participant_consents where participant_ref='RESP-CONCURRENCY-PARTICIPANT-001'),
  jsonb_build_object('q_households',1,'q_access',true),'RESP-NEGATIVE-EXPIRED-FIELDWORK'
 );
 raise exception 'Expired fieldwork authorization submitted a respondent response';
exception when insufficient_privilege then null;
end
$test$;
reset role;
rollback;

begin;
update public.research_enumerator_assignments set assignment_end=current_date-1
where id='46000000-0000-4000-8000-000000000016';
set local role authenticated;
set local request.jwt.claim.sub='20000000-0000-4000-8000-000000000021';
do $test$
begin
 perform public.research_submit_response(
  '20000000-0000-4000-8000-000000000002','45000000-0000-4000-8000-000000000016',
  (select id from public.research_participant_consents where participant_ref='RESP-CONCURRENCY-PARTICIPANT-001'),
  jsonb_build_object('q_households',1,'q_access',true),'RESP-NEGATIVE-EXPIRED-ASSIGNMENT'
 );
 raise exception 'Expired enumerator assignment submitted a respondent response';
exception when insufficient_privilege then null;
end
$test$;
reset role;
rollback;

begin;
update public.research_instruments set status='retired'
where id='34000000-0000-4000-8000-000000000016';
set local role authenticated;
set local request.jwt.claim.sub='20000000-0000-4000-8000-000000000021';
do $test$
begin
 perform public.research_submit_response(
  '20000000-0000-4000-8000-000000000002','45000000-0000-4000-8000-000000000016',
  (select id from public.research_participant_consents where participant_ref='RESP-CONCURRENCY-PARTICIPANT-001'),
  jsonb_build_object('q_households',1,'q_access',true),'RESP-NEGATIVE-RETIRED-INSTRUMENT'
 );
 raise exception 'Retired questionnaire accepted a respondent response';
exception when insufficient_privilege then null;
end
$test$;
reset role;
rollback;

do $contract$
begin
 if exists(select 1 from public.research_response_submissions
  where idempotency_key like 'RESP-NEGATIVE-%') then
  raise exception 'A denied negative-path response left a submission row';
 end if;
end
$contract$;
