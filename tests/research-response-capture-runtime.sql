-- Runtime security and behavior tests for online-only respondent response capture.
-- All identities and records are synthetic. Run only in disposable PostgreSQL CI.
begin;

insert into public.research_studies(id,vdc_id,study_code,title,purpose,status,created_by)
values(
 '33000000-0000-4000-8000-000000000015',
 '20000000-0000-4000-8000-000000000002',
 'RESP-CI-015','Synthetic response capture study',
 'Synthetic-only test of secure respondent response submission.','approved',
 '10000000-0000-4000-8000-000000000001'
) on conflict(id) do nothing;

insert into public.research_instruments(
 id,vdc_id,study_id,instrument_code,instrument_version,title,purpose,question_schema,
 status,created_by,approved_by,approved_at,content_digest
) values(
 '34000000-0000-4000-8000-000000000015',
 '20000000-0000-4000-8000-000000000002',
 '33000000-0000-4000-8000-000000000015',
 'RESP-CI-015','1.0','Synthetic response questionnaire',
 'Synthetic questionnaire used only to test trusted response capture.',
 '[{"id":"q_households","label":"How many households were interviewed?","type":"integer","required":true},{"id":"q_access","label":"Is water access reliable?","type":"boolean","required":true},{"id":"q_source","label":"Main water source","type":"single_choice","required":false,"options":["Tap","Borehole","Well"]},{"id":"q_note","label":"Brief field observation","type":"text","required":true},{"id":"q_area","label":"Which areas were covered?","type":"multi_choice","required":true,"options":["North","South","Central"]}]'::jsonb,
 'approved','10000000-0000-4000-8000-000000000001',
 '12000000-0000-4000-8000-000000000012',now(),
 public.research_instrument_content_digest(
  'RESP-CI-015','1.0','Synthetic response questionnaire',
  'Synthetic questionnaire used only to test trusted response capture.',
  '[{"id":"q_households","label":"How many households were interviewed?","type":"integer","required":true},{"id":"q_access","label":"Is water access reliable?","type":"boolean","required":true},{"id":"q_source","label":"Main water source","type":"single_choice","required":false,"options":["Tap","Borehole","Well"]},{"id":"q_note","label":"Brief field observation","type":"text","required":true},{"id":"q_area","label":"Which areas were covered?","type":"multi_choice","required":true,"options":["North","South","Central"]}]'::jsonb
 )
) on conflict(id) do nothing;

insert into public.research_fieldwork_authorizations(
 id,vdc_id,study_id,instrument_id,instrument_version,instrument_digest,
 request_no,fieldwork_start,fieldwork_end,safeguards,status,requested_by,decided_by,decided_at
) values(
 '45000000-0000-4000-8000-000000000015',
 '20000000-0000-4000-8000-000000000002',
 '33000000-0000-4000-8000-000000000015',
 '34000000-0000-4000-8000-000000000015','1.0',
 (select content_digest from public.research_instruments where id='34000000-0000-4000-8000-000000000015'),
 'RESP-FW-CI-015',current_date-1,current_date+5,
 jsonb_build_object(
  'ethics_clearance_ref','ETHICS-RESP-CI-015',
  'consent_protocol_ref','CONSENT-RESP-CI-015',
  'approved_instrument_ref','34000000-0000-4000-8000-000000000015',
  'enumerator_plan_ref','ENUM-RESP-CI-015',
  'safety_plan_ref','SAFETY-RESP-CI-015'
 ),
 'authorized','10000000-0000-4000-8000-000000000001',
 '12000000-0000-4000-8000-000000000012',now()
) on conflict(id) do nothing;

insert into auth.users(id) values('20000000-0000-4000-8000-000000000020')
on conflict do nothing;
insert into public.members(id,user_id,status,vdc_id)
values('c0000000-0000-4000-8000-000000000020',
 '20000000-0000-4000-8000-000000000020','approved',
 '20000000-0000-4000-8000-000000000002')
on conflict do nothing;
insert into public.user_accounts(id,member_id,account_status)
values('20000000-0000-4000-8000-000000000020',
 'c0000000-0000-4000-8000-000000000020','active')
on conflict(id) do nothing;

insert into public.member_role_assignments(id,member_id,role_id,vdc_id,is_active,start_date,end_date)
values('d0000000-0000-4000-8000-000000000020',
 'c0000000-0000-4000-8000-000000000020',
 'b0000000-0000-4000-8000-000000000014',
 '20000000-0000-4000-8000-000000000002',true,current_date,null)
on conflict do nothing;

insert into public.research_enumerator_assignments(
 id,vdc_id,study_id,fieldwork_authorization_id,enumerator_user_id,assigned_by,
 assignment_start,assignment_end,training_evidence_ref,safeguarding_check_ref,status
) values(
 '46000000-0000-4000-8000-000000000015',
 '20000000-0000-4000-8000-000000000002',
 '33000000-0000-4000-8000-000000000015',
 '45000000-0000-4000-8000-000000000015',
 '20000000-0000-4000-8000-000000000020',
 '10000000-0000-4000-8000-000000000001',
 current_date-1,current_date+5,'TRAINING-RESP-CI-015','SAFEGUARD-RESP-CI-015','active'
) on conflict(id) do nothing;

set local role authenticated;
do $test$
declare
 v_vdc uuid:='20000000-0000-4000-8000-000000000002';
 v_enum uuid:='20000000-0000-4000-8000-000000000020';
 v_chair uuid:='12000000-0000-4000-8000-000000000012';
 v_auditor uuid:='14000000-0000-4000-8000-000000000014';
 v_study uuid:='33000000-0000-4000-8000-000000000015';
 v_auth uuid:='45000000-0000-4000-8000-000000000015';
 v_consent uuid;
 v_response uuid;
 v_response2 uuid;
 v_response3 uuid;
 v_retry uuid;
 v_correction_id uuid;
 v_correction_rejected uuid;
 v_correction_blocked uuid;
 v_withdrawn_answer_id uuid;
 v_suspended_answer_id uuid;
 v_revoked_answer_id uuid;
 v_count integer;
 v_answers jsonb:='{"q_households":5,"q_access":true,"q_source":"Borehole","q_note":"Survey completed","q_area":["North","South"]}'::jsonb;
begin
 perform set_config('request.jwt.claim.sub',v_enum::text,true);

 -- Enumerator can read the exact approved questionnaire bound to their own active assignment.
 select count(*) into v_count from public.research_instruments
 where id='34000000-0000-4000-8000-000000000015';
 if v_count<>1 then raise exception 'Assigned enumerator cannot read the approved bound questionnaire'; end if;

 -- A consent must be recorded by an assigned enumerator and bound to the approved instrument.
 v_consent:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'RESP-PARTICIPANT-001','CONSENT-RESP-CI-015','1.0','agreed','written'
 );

 -- Valid submission creates exactly one receipt, answer set and audit event.
 v_response:=public.research_submit_response(
  v_vdc,v_auth,v_consent,v_answers,'RESP-IDEMPOTENCY-KEY-0001'
 );
 select count(*) into v_count from public.research_response_submissions
 where id=v_response and enumerator_user_id=v_enum and consent_id=v_consent
  and participant_ref='RESP-PARTICIPANT-001';
 if v_count<>1 then raise exception 'Trusted response receipt missing or identity was not derived from consent'; end if;
 select count(*) into v_count from public.research_response_answers where submission_id=v_response;
 if v_count<>5 then raise exception 'Expected five validated answer rows'; end if;
 select count(*) into v_count from public.research_response_events
 where submission_id=v_response and actor_user_id=v_enum and event_type='response_submitted';
 if v_count<>1 then raise exception 'Response audit event missing'; end if;

 -- Exact retry returns the same receipt and does not duplicate answers or events.
 v_retry:=public.research_submit_response(
  v_vdc,v_auth,v_consent,v_answers,'RESP-IDEMPOTENCY-KEY-0001'
 );
 if v_retry<>v_response then raise exception 'Idempotent retry returned a different receipt'; end if;
 select count(*) into v_count from public.research_response_submissions
 where enumerator_user_id=v_enum and idempotency_key='RESP-IDEMPOTENCY-KEY-0001';
 if v_count<>1 then raise exception 'Idempotent retry duplicated the submission'; end if;

 -- Required free-text and multi-choice values cannot be blank.
 begin
  perform public.research_submit_response(
   v_vdc,v_auth,v_consent,'{"q_households":5,"q_access":true,"q_note":"   ","q_area":["North"]}'::jsonb,'RESP-IDEMPOTENCY-KEY-0007'
  );
  raise exception 'Blank required text accepted';
 exception when sqlstate '22023' then null;
 end;
 begin
  perform public.research_submit_response(
   v_vdc,v_auth,v_consent,'{"q_households":5,"q_access":true,"q_note":"Completed","q_area":[]}'::jsonb,'RESP-IDEMPOTENCY-KEY-0008'
  );
  raise exception 'Empty required multi-choice answer accepted';
 exception when sqlstate '22023' then null;
 end;

 -- Same key with changed content is rejected.
 begin
  perform public.research_submit_response(
   v_vdc,v_auth,v_consent,'{"q_households":6,"q_access":true}'::jsonb,'RESP-IDEMPOTENCY-KEY-0001'
  );
  raise exception 'Idempotency key accepted changed content';
 exception when unique_violation then null;
 end;

 -- Unknown question, wrong type, and missing required answer are rejected atomically.
 begin
  perform public.research_submit_response(
   v_vdc,v_auth,v_consent,'{"q_households":5,"q_access":true,"q_unknown":"x"}'::jsonb,'RESP-IDEMPOTENCY-KEY-0002'
  );
  raise exception 'Unknown question key accepted';
 exception when sqlstate '22023' then null;
 end;
 begin
  perform public.research_submit_response(
   v_vdc,v_auth,v_consent,'{"q_households":"five","q_access":true}'::jsonb,'RESP-IDEMPOTENCY-KEY-0003'
  );
  raise exception 'Wrong answer type accepted';
 exception when sqlstate '22023' then null;
 end;
 begin
  perform public.research_submit_response(
   v_vdc,v_auth,v_consent,'{"q_access":true}'::jsonb,'RESP-IDEMPOTENCY-KEY-0004'
  );
  raise exception 'Missing required answer accepted';
 exception when sqlstate '22023' then null;
 end;
 select count(*) into v_count from public.research_response_submissions
 where enumerator_user_id=v_enum and idempotency_key in(
  'RESP-IDEMPOTENCY-KEY-0002','RESP-IDEMPOTENCY-KEY-0003','RESP-IDEMPOTENCY-KEY-0004');
 if v_count<>0 then raise exception 'Invalid submission left partial response records'; end if;

 -- Enumerator can read own active, consented response; Chairperson has no raw-response access.
 select count(*) into v_count from public.research_response_submissions where id=v_response;
 if v_count<>1 then raise exception 'Assigned enumerator cannot read own response'; end if;
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 select count(*) into v_count from public.research_response_submissions where id=v_response;
 if v_count<>0 then raise exception 'Chairperson unexpectedly received raw respondent access'; end if;

 -- Auditor has read-only access to the response and audit trail.
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 select count(*) into v_count from public.research_response_submissions where id=v_response;
 if v_count<>1 then raise exception 'Auditor cannot read response submission'; end if;
 select count(*) into v_count from public.research_response_events where submission_id=v_response;
 if v_count<>1 then raise exception 'Auditor cannot read response audit event'; end if;
 begin
  update public.research_response_answers set answer_value='99'::jsonb where submission_id=v_response;
  raise exception 'Auditor directly changed response answers';
 exception when insufficient_privilege then null;
 end;

 -- The Auditor retains controlled read access for withdrawal disposition review.
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 select count(*) into v_count from public.research_response_submissions where id=v_response;
 if v_count<>1 then raise exception 'Auditor lost controlled response access after withdrawal review was requested'; end if;
 select count(*) into v_count from public.research_response_answers where submission_id=v_response;
 if v_count<>5 then raise exception 'Auditor cannot inspect response answers for withdrawal review'; end if;

 -- Withdrawal closes enumerator visibility and blocks future collection.
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 select id into v_withdrawn_answer_id from public.research_response_answers
 where submission_id=v_response and question_id='q_access';
 perform public.research_withdraw_participant_consent(v_vdc,v_consent,'future_and_existing_data_review','participant');

 -- Auditor receives a pending disposition-review case; Chairperson does not.
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 select count(*) into v_count from public.research_response_disposition_cases
 where consent_id=v_consent and status='pending_review';
 if v_count<>1 then raise exception 'Existing-data withdrawal did not open exactly one Auditor review case'; end if;
 perform public.research_record_response_disposition_review(
  v_vdc,(select id from public.research_response_disposition_cases where consent_id=v_consent),
  'retain_restricted_pending_data_controller_decision',
  'Synthetic Auditor review: retain under restricted access pending an authorised data-controller decision.'
 );
 select count(*) into v_count from public.research_response_disposition_reviews r
 join public.research_response_disposition_cases c on c.id=r.case_id
 where c.consent_id=v_consent and r.reviewer_user_id=v_auditor;
 if v_count<>1 then raise exception 'Auditor recommendation was not recorded'; end if;
 select count(*) into v_count from public.research_response_disposition_events e
 where e.event_type='auditor_review_recorded'
 and e.case_id=(select id from public.research_response_disposition_cases where consent_id=v_consent);
 if v_count<>1 then raise exception 'Auditor recommendation event missing'; end if;
 select count(*) into v_count from public.research_response_disposition_cases
 where consent_id=v_consent and status='pending_review';
 if v_count<>1 then raise exception 'Auditor recommendation improperly closed the case'; end if;
 select count(*) into v_count from public.research_response_disposition_events e
 join public.research_response_disposition_cases c on c.id=e.case_id
 where c.consent_id=v_consent and e.event_type='withdrawal_review_opened';
 if v_count<>1 then raise exception 'Withdrawal disposition review event missing'; end if;
 -- Secretary General proposes a safe disposition only after the Auditor review.
 perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
 if not public.has_vdc_permission('propose_research_response_disposition',v_vdc) then
  raise exception 'Secretary General lacks the dedicated disposition proposal permission';
 end if;
 if public.has_vdc_permission('approve_research_response_disposition',v_vdc) then
  raise exception 'Secretary General unexpectedly has independent endorsement permission';
 end if;
 v_retry:=public.research_propose_response_disposition(
  v_vdc,(select id from public.research_response_disposition_cases where consent_id=v_consent),
  'retain_restricted',
  'Synthetic data-controller proposal: retain the existing response under restricted access while applicable retention requirements are confirmed.'
 );
 select count(*) into v_count from public.research_response_disposition_controller_proposals
 where id=v_retry and decision='retain_restricted';
 if v_count<>1 then raise exception 'Secretary General disposition proposal was not recorded'; end if;
 -- The Chairperson can independently endorse, but cannot propose.
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 if not public.has_vdc_permission('approve_research_response_disposition',v_vdc) then
  raise exception 'Chairperson lacks the dedicated disposition approval permission';
 end if;
 if public.has_vdc_permission('propose_research_response_disposition',v_vdc) then
  raise exception 'Chairperson unexpectedly has proposal permission';
 end if;
 perform public.research_decide_response_disposition(
  v_vdc,v_retry,'endorsed',
  'Synthetic independent endorsement: retain under restricted access. This endorsement does not permit deletion or anonymisation.'
 );
 select count(*) into v_count from public.research_response_disposition_controller_endorsements
 where proposal_id=v_retry and decided_by=v_chair and outcome='endorsed';
 if v_count<>1 then raise exception 'Independent Chairperson endorsement was not recorded'; end if;
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 select count(*) into v_count from public.research_response_disposition_events
 where event_type='controller_decision_endorsed'
 and case_id=(select id from public.research_response_disposition_cases where consent_id=v_consent);
 if v_count<>1 then raise exception 'Controller endorsement audit event missing'; end if;
 select count(*) into v_count from public.research_response_submissions where id=v_response;
 if v_count<>1 then raise exception 'Non-destructive disposition unexpectedly altered or deleted respondent data'; end if;
 perform set_config('request.jwt.claim.sub',v_chair::text,true);

 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 select count(*) into v_count from public.research_response_disposition_cases where consent_id=v_consent;
 if v_count<>1 then raise exception 'Chairperson cannot read the pseudonymous case needed for independent disposition approval'; end if;
 select count(*) into v_count from public.research_response_submissions where id=v_response;
 if v_count<>0 then raise exception 'Chairperson unexpectedly received raw respondent response access'; end if;

 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 select count(*) into v_count from public.research_response_submissions where id=v_response;
 if v_count<>0 then raise exception 'Enumerator retained response visibility after consent withdrawal'; end if;
 begin
  perform public.research_submit_response(
   v_vdc,v_auth,v_consent,'{"q_households":7,"q_access":false}'::jsonb,'RESP-IDEMPOTENCY-KEY-0005'
  );
  raise exception 'Response accepted after consent withdrawal';
 exception when insufficient_privilege then null;
 end;
 begin
  perform public.research_request_response_correction(
   v_vdc,v_response,
   v_withdrawn_answer_id,
   'false'::jsonb,
   'Synthetic correction attempt after participant consent withdrawal; this must be denied without changing the response.'
  );
  raise exception 'Correction request was accepted after consent withdrawal';
 exception when insufficient_privilege then null;
 end;

 -- Create a second synthetic consent to exercise assignment and fieldwork revocation separately.
 v_retry:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'RESP-PARTICIPANT-002','CONSENT-RESP-CI-015','1.0','agreed','written'
 );
 v_response2:=public.research_submit_response(
  v_vdc,v_auth,v_retry,v_answers,'RESP-IDEMPOTENCY-KEY-0011'
 );

 -- Controlled correction: original enumerator requests; Auditor reviews; Secretary General decides.
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 if not public.has_vdc_permission('request_research_response_correction',v_vdc) then
  raise exception 'Research enumerator lacks correction-request permission';
 end if;
 v_correction_id:=public.research_request_response_correction(
  v_vdc,v_response2,
  (select id from public.research_response_answers where submission_id=v_response2 and question_id='q_households'),
  '8'::jsonb,
  'Synthetic correction request: the enumerator transposed the household count while entering the original response.'
 );
 -- The approved instrument type is enforced at request time.
 begin
  perform public.research_request_response_correction(
   v_vdc,v_response2,
   (select id from public.research_response_answers where submission_id=v_response2 and question_id='q_households'),
   '"eight"'::jsonb,
   'Synthetic invalid correction request intended to fail the approved integer question schema validation.'
  );
  raise exception 'Correction with wrong answer type was accepted';
 exception when sqlstate '22023' then null;
 end;
 if public.has_vdc_permission('review_research_response_correction',v_vdc)
  or public.has_vdc_permission('approve_research_response_correction',v_vdc) then
  raise exception 'Enumerator unexpectedly has independent correction review or approval authority';
 end if;

 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 if not public.has_vdc_permission('review_research_response_correction',v_vdc) then
  raise exception 'Auditor lacks correction review permission';
 end if;
 if public.has_vdc_permission('approve_research_response_correction',v_vdc) then
  raise exception 'Auditor unexpectedly has Secretary General correction approval permission';
 end if;
 if public.research_get_response_correction_value(v_vdc,v_correction_id)<>'8'::jsonb then
  raise exception 'Auditor cannot retrieve proposed correction value for independent review';
 end if;
 perform public.research_review_response_correction(
  v_vdc,v_correction_id,'recommend_approval',
  'Synthetic Auditor assessment: the proposed integer correction is supported by the field verification note and approved instrument.'
 );

 perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
 if not public.has_vdc_permission('approve_research_response_correction',v_vdc) then
  raise exception 'Secretary General lacks correction decision permission';
 end if;
 if public.has_vdc_permission('review_research_response_correction',v_vdc) then
  raise exception 'Secretary General unexpectedly has Auditor correction review permission';
 end if;
 begin
  perform public.research_get_response_correction_value(v_vdc,v_correction_id);
  raise exception 'Secretary General unexpectedly accessed the proposed respondent answer value';
 exception when insufficient_privilege then null;
 end;
 select count(*) into v_count from public.research_response_effective_answers where submission_id=v_response2;
 if v_count<>0 then raise exception 'Secretary General unexpectedly received raw respondent answer access'; end if;
 perform public.research_decide_response_correction(
  v_vdc,v_correction_id,'approved',
  'Synthetic Secretary General approval after independent Auditor review; preserve the original and append a corrected version.'
 );

 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 select count(*) into v_count from public.research_response_answer_revisions
 where correction_request_id=v_correction_id and revision_number=1 and answer_value='8'::jsonb;
 if v_count<>1 then raise exception 'Approved correction revision was not appended'; end if;
 select count(*) into v_count from public.research_response_answers
 where submission_id=v_response2 and question_id='q_households' and answer_value='5'::jsonb;
 if v_count<>1 then raise exception 'Original respondent answer was modified instead of preserved'; end if;
 select count(*) into v_count from public.research_response_effective_answers
 where submission_id=v_response2 and question_id='q_households'
  and answer_value='8'::jsonb and revision_number=1;
 if v_count<>1 then raise exception 'Effective answer view does not resolve the approved revision'; end if;
 select count(*) into v_count from public.research_response_correction_events
 where request_id=v_correction_id and event_type in(
  'correction_requested','correction_reviewed','correction_approved','answer_revision_appended');
 if v_count<>4 then raise exception 'Correction workflow audit event sequence is incomplete'; end if;

 -- A request cannot be reviewed or decided twice.
 begin
  perform public.research_review_response_correction(
   v_vdc,v_correction_id,'recommend_approval',
   'Synthetic duplicate Auditor review attempt that must be rejected by the unique review constraint.'
  );
  raise exception 'Duplicate Auditor correction review was accepted';
 exception when unique_violation then null;
 end;
 perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
 begin
  perform public.research_decide_response_correction(
   v_vdc,v_correction_id,'approved',
   'Synthetic duplicate Secretary General decision attempt that must be rejected by the unique decision constraint.'
  );
  raise exception 'Duplicate Secretary General correction decision was accepted';
 exception when unique_violation then null;
 end;

 -- Rejection preserves the original value and appends no replacement revision.
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 v_correction_rejected:=public.research_request_response_correction(
  v_vdc,v_response2,
  (select id from public.research_response_answers where submission_id=v_response2 and question_id='q_access'),
  'false'::jsonb,
  'Synthetic correction request proposing a change that the independent Auditor determines is not supported by the verification evidence.'
 );
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 perform public.research_review_response_correction(
  v_vdc,v_correction_rejected,'recommend_rejection',
  'Synthetic Auditor rejection: source verification does not support changing the original water-access answer.'
 );
 perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
 perform public.research_decide_response_correction(
  v_vdc,v_correction_rejected,'rejected',
  'Synthetic Secretary General rejection following the independent Auditor assessment; preserve the original answer.'
 );
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 select count(*) into v_count from public.research_response_answer_revisions
 where correction_request_id=v_correction_rejected;
 if v_count<>0 then raise exception 'Rejected correction unexpectedly created an answer revision'; end if;
 select count(*) into v_count from public.research_response_answers
 where submission_id=v_response2 and question_id='q_access' and answer_value='true'::jsonb;
 if v_count<>1 then raise exception 'Rejected correction modified the original answer'; end if;
 select count(*) into v_count from public.research_response_effective_answers
 where submission_id=v_response2 and question_id='q_access' and answer_value='true'::jsonb
  and revision_number=0;
 if v_count<>1 then raise exception 'Rejected correction changed the effective answer'; end if;

 -- Chairperson has no correction approval permission and cannot read respondent answers.
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 if public.has_vdc_permission('approve_research_response_correction',v_vdc) then
  raise exception 'Chairperson unexpectedly has correction approval permission';
 end if;
 select count(*) into v_count from public.research_response_effective_answers where submission_id=v_response2;
 if v_count<>0 then raise exception 'Chairperson unexpectedly received raw respondent answers'; end if;


 -- Save the answer reference while the assignment is still active; RLS must hide it after suspension.
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 select id into v_suspended_answer_id from public.research_response_answers
 where submission_id=v_response2 and question_id='q_note';
 -- Prepare an otherwise approvable correction, then prove authority revocation blocks final approval.
 v_correction_blocked:=public.research_request_response_correction(
  v_vdc,v_response2,v_suspended_answer_id,
  '"Verified correction"'::jsonb,
  'Synthetic correction pending independent approval; the enumerator assignment will be suspended before the final decision.'
 );
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 perform public.research_review_response_correction(
  v_vdc,v_correction_blocked,'recommend_approval',
  'Synthetic Auditor recommendation: the proposed value is supported by the verification evidence.'
 );
 -- Suspension immediately blocks new capture and the enumerator's response visibility.
 perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
 perform public.research_manage_enumerator_assignment(
  v_vdc,v_study,'46000000-0000-4000-8000-000000000015',null,null,null,null,null,
  'suspend','Suspended for synthetic response security test.');
 perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
 begin
  perform public.research_decide_response_correction(
   v_vdc,v_correction_blocked,'approved',
   'Synthetic approval attempt after the enumerator assignment was suspended; this must be blocked.'
  );
  raise exception 'Correction approval succeeded after assignment suspension';
 exception when insufficient_privilege then null;
 end;
 perform public.research_decide_response_correction(
  v_vdc,v_correction_blocked,'rejected',
  'Synthetic rejection after assignment suspension; the original answer remains unchanged.'
 );
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 begin
  perform public.research_request_response_correction(
   v_vdc,v_response2,
   v_suspended_answer_id,
   '"Corrected observation"'::jsonb,
   'Synthetic correction attempt while the original enumerator assignment is suspended; this must be denied.'
  );
  raise exception 'Correction request was accepted while enumerator assignment was suspended';
 exception when insufficient_privilege then null;
 end;
 begin
  perform public.research_submit_response(
   v_vdc,v_auth,v_retry,'{"q_households":8,"q_access":true,"q_note":"Test","q_area":["North"]}'::jsonb,
   'RESP-IDEMPOTENCY-KEY-0009'
  );
  raise exception 'Suspended enumerator submitted a response';
 exception when insufficient_privilege then null;
 end;
 select count(*) into v_count from public.research_response_submissions where id=v_response2;
 if v_count<>0 then raise exception 'Suspended enumerator retained raw response visibility'; end if;
 select count(*) into v_count from public.research_instruments
 where id='34000000-0000-4000-8000-000000000015';
 if v_count<>0 then raise exception 'Suspended enumerator retained questionnaire access'; end if;

 -- Reinstate the enumerator while fieldwork remains active, then revoke fieldwork.
 perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
 perform public.research_manage_enumerator_assignment(
  v_vdc,v_study,'46000000-0000-4000-8000-000000000015',null,null,null,null,null,
  'reinstate',null);
 -- A pending correction must not be approved if the participant withdraws consent afterwards.
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 v_correction_blocked:=public.research_request_response_correction(
  v_vdc,v_response2,v_suspended_answer_id,
  '"Consent withdrawal race test"'::jsonb,
  'Synthetic correction proposed before participant withdrawal; final approval must recheck current consent.'
 );
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 perform public.research_review_response_correction(
  v_vdc,v_correction_blocked,'recommend_approval',
  'Synthetic Auditor recommendation recorded before participant consent withdrawal.'
 );
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 perform public.research_withdraw_participant_consent(v_vdc,v_retry,'future_collection_only','participant');
 perform set_config('request.jwt.claim.sub','10000000-0000-4000-8000-000000000001',true);
 begin
  perform public.research_decide_response_correction(
   v_vdc,v_correction_blocked,'approved',
   'Synthetic approval after participant withdrawal; must be denied by current-consent recheck.'
  );
  raise exception 'Correction approval succeeded after participant consent withdrawal';
 exception when insufficient_privilege then null;
 end;
 perform public.research_decide_response_correction(
  v_vdc,v_correction_blocked,'rejected',
  'Synthetic rejection after consent withdrawal; preserve the original answer.'
 );
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 select count(*) into v_count from public.research_response_disposition_cases where consent_id=v_retry;
 if v_count<>0 then raise exception 'Future-only withdrawal incorrectly opened an existing-data review case'; end if;
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 v_retry:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'RESP-PARTICIPANT-003','CONSENT-RESP-CI-015','1.0','agreed','written'
 );
 v_response3:=public.research_submit_response(
  v_vdc,v_auth,v_retry,v_answers,'RESP-IDEMPOTENCY-KEY-0012'
 );
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 select id into v_revoked_answer_id from public.research_response_answers
 where submission_id=v_response3 and question_id='q_note';
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_revoke_fieldwork(v_vdc,v_auth,'Fieldwork revoked for synthetic response security test.');
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 begin
  perform public.research_request_response_correction(
   v_vdc,v_response3,
   v_revoked_answer_id,
   '"Corrected after revocation"'::jsonb,
   'Synthetic correction attempt after fieldwork authorization revocation; this must be denied.'
  );
  raise exception 'Correction request was accepted after fieldwork authorization revocation';
 exception when insufficient_privilege then null;
 end;
 begin
  perform public.research_submit_response(
   v_vdc,v_auth,v_retry,'{"q_households":8,"q_access":true,"q_note":"Test","q_area":["North"]}'::jsonb,
   'RESP-IDEMPOTENCY-KEY-0010'
  );
  raise exception 'Revoked fieldwork accepted a response';
 exception when insufficient_privilege then null;
 end;

 -- Cross-VDC response submission is denied even when the caller is a valid enumerator elsewhere.
 begin
  perform public.research_submit_response(
   '21000000-0000-4000-8000-000000000021',v_auth,v_retry,v_answers,'RESP-IDEMPOTENCY-KEY-0006'
  );
  raise exception 'Cross-VDC response submission accepted';
 exception when insufficient_privilege then null;
 end;
 -- A valid response/correction cannot be reached by substituting another VDC identifier.
 begin
  perform public.research_request_response_correction(
   '21000000-0000-4000-8000-000000000021',v_response,
   (select id from public.research_response_answers where submission_id=v_response and question_id='q_households'),
   '6'::jsonb,
   'Synthetic cross-VDC correction attempt; caller belongs to the original VDC only.'
  );
  raise exception 'Cross-VDC correction request accepted';
 exception when insufficient_privilege then null;
 end;
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 begin
  perform public.research_review_response_correction(
   '21000000-0000-4000-8000-000000000021',v_correction_id,'recommend_approval',
   'Synthetic cross-VDC Auditor review attempt; no permission exists in the other VDC.'
  );
  raise exception 'Cross-VDC Auditor correction review accepted';
 exception when insufficient_privilege then null;
 end;
 select count(*) into v_count from public.research_response_submissions
 where vdc_id='21000000-0000-4000-8000-000000000021';
 if v_count<>0 then raise exception 'Auditor read response submissions across VDC boundary'; end if;
end
$test$;
reset role;

-- Table-level security contract: authenticated users cannot write directly; anon cannot read or submit.
do $contract$
declare v_proc regprocedure:=to_regprocedure('public.research_submit_response(uuid,uuid,uuid,jsonb,text)');
begin
 if has_table_privilege('authenticated','public.research_response_submissions','INSERT')
  or has_table_privilege('authenticated','public.research_response_answers','UPDATE')
  or has_table_privilege('authenticated','public.research_response_events','DELETE')
  or has_table_privilege('authenticated','public.research_response_disposition_cases','INSERT')
  or has_table_privilege('authenticated','public.research_response_disposition_cases','UPDATE')
  or has_table_privilege('authenticated','public.research_response_disposition_controller_proposals','INSERT')
  or has_table_privilege('authenticated','public.research_response_disposition_controller_proposals','UPDATE')
  or has_table_privilege('authenticated','public.research_response_disposition_controller_endorsements','INSERT')
  or has_table_privilege('authenticated','public.research_response_disposition_controller_endorsements','DELETE') then
  raise exception 'Direct authenticated response-table write privilege exists';
 end if;
 if has_column_privilege('authenticated','public.research_response_correction_requests','proposed_answer','SELECT') then
  raise exception 'Authenticated table reads expose proposed correction answer values';
 end if;
 if has_table_privilege('authenticated','public.research_response_correction_requests','INSERT')
  or has_table_privilege('authenticated','public.research_response_correction_reviews','INSERT')
  or has_table_privilege('authenticated','public.research_response_correction_decisions','INSERT')
  or has_table_privilege('authenticated','public.research_response_answer_revisions','UPDATE')
  or has_table_privilege('authenticated','public.research_response_correction_events','DELETE')
  or has_table_privilege('authenticated','public.research_response_answer_revisions','TRUNCATE') then
  raise exception 'Direct correction workflow table mutation privilege exists';
 end if;
 if has_function_privilege('anon',v_proc,'EXECUTE') then
  raise exception 'Anonymous response submission privilege exists';
 end if;
 if has_table_privilege('anon','public.research_response_submissions','SELECT') then
  raise exception 'Anonymous response read privilege exists';
 end if;
end
$contract$;

-- Database triggers independently protect answer and event history.
do $immutable$
begin
 begin
  update public.research_response_answers set answer_value='false'::jsonb
  where question_id='q_access';
  raise exception 'Response answer immutability trigger did not fire';
 exception when sqlstate '55000' then null;
 end;
 begin
  delete from public.research_response_events;
  raise exception 'Response event immutability trigger did not fire';
 exception when sqlstate '55000' then null;
 end;
 begin
  update public.research_response_disposition_cases set status='closed';
  raise exception 'Disposition case immutability trigger did not fire';
 exception when sqlstate '55000' then null;
 end;
 begin
  delete from public.research_response_disposition_events;
  raise exception 'Disposition event immutability trigger did not fire';
 exception when sqlstate '55000' then null;
 end;
 begin
  update public.research_response_disposition_controller_proposals set rationale='tampered';
  raise exception 'Controller proposal immutability trigger did not fire';
 exception when sqlstate '55000' then null;
 end;
 begin
  delete from public.research_response_disposition_controller_endorsements;
  raise exception 'Controller endorsement immutability trigger did not fire';
 exception when sqlstate '55000' then null;
 end;
 begin
  update public.research_response_correction_requests set reason='tampered';
  raise exception 'Correction request immutability trigger did not fire';
 exception when sqlstate '55000' then null;
 end;
 begin
  update public.research_response_correction_reviews set rationale='tampered';
  raise exception 'Correction review immutability trigger did not fire';
 exception when sqlstate '55000' then null;
 end;
 begin
  delete from public.research_response_correction_decisions;
  raise exception 'Correction decision immutability trigger did not fire';
 exception when sqlstate '55000' then null;
 end;
 begin
  update public.research_response_answer_revisions set answer_value='999'::jsonb;
  raise exception 'Answer revision immutability trigger did not fire';
 exception when sqlstate '55000' then null;
 end;
 begin
  delete from public.research_response_correction_events;
  raise exception 'Correction event immutability trigger did not fire';
 exception when sqlstate '55000' then null;
 end;
end
$immutable$;

rollback;
