-- Aggregate-only Research reporting acceptance tests.
-- Synthetic identities/data only; run in disposable PostgreSQL CI.
begin;

insert into public.research_studies(id,vdc_id,study_code,title,purpose,status,created_by)
values(
 '33000000-0000-4000-8000-000000000017',
 '20000000-0000-4000-8000-000000000002',
 'REPORT-CI-017','Synthetic aggregate reporting study',
 'Synthetic-only test of privacy-safe aggregate Research reports.','approved',
 '10000000-0000-4000-8000-000000000001'
) on conflict(id) do nothing;

insert into public.research_instruments(
 id,vdc_id,study_id,instrument_code,instrument_version,title,purpose,question_schema,
 status,created_by,approved_by,approved_at,content_digest
) values(
 '34000000-0000-4000-8000-000000000017',
 '20000000-0000-4000-8000-000000000002',
 '33000000-0000-4000-8000-000000000017',
 'REPORT-CI-017','1.0','Synthetic aggregate reporting questionnaire',
 'Synthetic questionnaire for aggregate-only reporting acceptance tests.',
 '[{"id":"q_households","label":"Households interviewed","type":"integer","required":true},{"id":"q_access","label":"Reliable water access","type":"boolean","required":true},{"id":"q_source","label":"Main water source","type":"single_choice","required":false,"options":["Tap","Borehole","Well"]},{"id":"q_note","label":"Private field note","type":"text","required":true},{"id":"q_area","label":"Areas covered","type":"multi_choice","required":true,"options":["North","South","Central"]}]'::jsonb,
 'approved','10000000-0000-4000-8000-000000000001',
 '12000000-0000-4000-8000-000000000012',now(),
 public.research_instrument_content_digest(
  'REPORT-CI-017','1.0','Synthetic aggregate reporting questionnaire',
  'Synthetic questionnaire for aggregate-only reporting acceptance tests.',
  '[{"id":"q_households","label":"Households interviewed","type":"integer","required":true},{"id":"q_access","label":"Reliable water access","type":"boolean","required":true},{"id":"q_source","label":"Main water source","type":"single_choice","required":false,"options":["Tap","Borehole","Well"]},{"id":"q_note","label":"Private field note","type":"text","required":true},{"id":"q_area","label":"Areas covered","type":"multi_choice","required":true,"options":["North","South","Central"]}]'::jsonb
 )
) on conflict(id) do nothing;

insert into public.research_fieldwork_authorizations(
 id,vdc_id,study_id,instrument_id,instrument_version,instrument_digest,
 request_no,fieldwork_start,fieldwork_end,safeguards,status,requested_by,decided_by,decided_at
) values(
 '45000000-0000-4000-8000-000000000017',
 '20000000-0000-4000-8000-000000000002',
 '33000000-0000-4000-8000-000000000017',
 '34000000-0000-4000-8000-000000000017','1.0',
 (select content_digest from public.research_instruments where id='34000000-0000-4000-8000-000000000017'),
 'REPORT-FW-CI-017',current_date-1,current_date+5,
 jsonb_build_object(
  'ethics_clearance_ref','ETHICS-REPORT-CI-017',
  'consent_protocol_ref','CONSENT-REPORT-CI-017',
  'approved_instrument_ref','34000000-0000-4000-8000-000000000017',
  'enumerator_plan_ref','ENUM-REPORT-CI-017',
  'safety_plan_ref','SAFETY-REPORT-CI-017'
 ),
 'authorized','10000000-0000-4000-8000-000000000001',
 '12000000-0000-4000-8000-000000000012',now()
) on conflict(id) do nothing;

insert into public.research_fieldwork_authorization_events(
 vdc_id,authorization_id,actor_user_id,event_type,event_data
) values(
 '20000000-0000-4000-8000-000000000002',
 '45000000-0000-4000-8000-000000000017',
 '12000000-0000-4000-8000-000000000012','authorized','{}'::jsonb
);

insert into auth.users(id) values('20000000-0000-4000-8000-000000000027')
on conflict do nothing;
insert into public.members(id,user_id,status,vdc_id)
values('c0000000-0000-4000-8000-000000000027',
 '20000000-0000-4000-8000-000000000027','approved',
 '20000000-0000-4000-8000-000000000002')
on conflict do nothing;
insert into public.user_accounts(id,member_id,account_status)
values('20000000-0000-4000-8000-000000000027',
 'c0000000-0000-4000-8000-000000000027','active')
on conflict(id) do nothing;
insert into public.member_role_assignments(id,member_id,role_id,vdc_id,is_active,start_date,end_date)
values('d0000000-0000-4000-8000-000000000027',
 'c0000000-0000-4000-8000-000000000027',
 'b0000000-0000-4000-8000-000000000014',
 '20000000-0000-4000-8000-000000000002',true,current_date,null)
on conflict do nothing;

insert into public.research_enumerator_assignments(
 id,vdc_id,study_id,fieldwork_authorization_id,enumerator_user_id,assigned_by,
 assignment_start,assignment_end,training_evidence_ref,safeguarding_check_ref,status
) values(
 '46000000-0000-4000-8000-000000000017',
 '20000000-0000-4000-8000-000000000002',
 '33000000-0000-4000-8000-000000000017',
 '45000000-0000-4000-8000-000000000017',
 '20000000-0000-4000-8000-000000000027',
 '10000000-0000-4000-8000-000000000001',
 current_date-1,current_date+5,'TRAINING-REPORT-CI-017','SAFEGUARD-REPORT-CI-017','active'
) on conflict(id) do nothing;

insert into public.research_enumerator_assignment_events(
 vdc_id,assignment_id,actor_user_id,event_type,event_data
) values(
 '20000000-0000-4000-8000-000000000002',
 '46000000-0000-4000-8000-000000000017',
 '10000000-0000-4000-8000-000000000001','assigned','{}'::jsonb
);

set local role authenticated;
do $test$
declare
 v_vdc uuid:='20000000-0000-4000-8000-000000000002';
 v_other_vdc uuid:='21000000-0000-4000-8000-000000000021';
 v_enum uuid:='20000000-0000-4000-8000-000000000027';
 v_sg uuid:='10000000-0000-4000-8000-000000000001';
 v_auditor uuid:='14000000-0000-4000-8000-000000000014';
 v_chair uuid:='12000000-0000-4000-8000-000000000012';
 v_study uuid:='33000000-0000-4000-8000-000000000017';
 v_auth uuid:='45000000-0000-4000-8000-000000000017';
 v_instrument uuid:='34000000-0000-4000-8000-000000000017';
 v_consent uuid;
 v_response uuid;
 v_answer uuid;
 v_correction uuid;
 v_report_before uuid;
 v_report_after uuid;
 v_report jsonb;
 v_digest_before text;
 v_digest_after text;
 v_questions jsonb;
 v_question jsonb;
 v_average numeric;
 v_count integer;
 v_i integer;
 v_answers jsonb;
begin
 -- Six synthetic responses are captured; one participant later withdraws.
 -- Only the five active-consent submissions may enter the report.
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 for v_i in 1..6 loop
  v_consent:=public.research_record_participant_consent(
   v_vdc,v_study,v_auth,'REPORT-PARTICIPANT-'||lpad(v_i::text,3,'0'),
   'CONSENT-REPORT-CI-017','1.0','agreed','written'
  );
  v_answers:=jsonb_build_object(
   'q_households',5,'q_access',true,
   'q_source',case when v_i=1 then 'Tap' when v_i=6 then 'Well' else 'Borehole' end,
   'q_note','Synthetic private free-text answer must never appear in a report',
   'q_area',jsonb_build_array('North','South')
  );
  v_response:=public.research_submit_response(
   v_vdc,v_auth,v_consent,v_answers,'REPORT-IDEMPOTENCY-KEY-'||lpad(v_i::text,3,'0')
  );
  if v_i=1 then
   select id into v_answer from public.research_response_answers
   where submission_id=v_response and question_id='q_households';
  end if;
  if v_i=6 then
   perform public.research_withdraw_participant_consent(
    v_vdc,v_consent,'future_and_existing_data_review','participant'
   );
  end if;
 end loop;

 -- Secretary General can generate aggregate-only report drafts.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_report_before:=public.research_generate_aggregate_report(v_vdc,v_study,v_instrument);
 v_report:=public.research_get_aggregate_report(v_vdc,v_report_before);
 v_digest_before:=v_report->>'source_snapshot_digest';
 if v_digest_before !~ '^[0-9a-f]{64}
  raise exception 'Report did not exclude the withdrawn-consent submission or suppress correctly';
 end if;
 v_questions:=v_report->'report'->'questions';
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_households';
 if (v_question->>'average')::numeric<>5.00 then
  raise exception 'Initial aggregate average does not match the five active-consent responses';
 end if;
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_source';
 if v_question->>'distribution_suppressed'<>'true' or v_question->'distribution' is distinct from 'null'::jsonb then
  raise exception 'Small category cell was not suppressed';
 end if;
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_note';
 if v_question ? 'answer_values' or v_question ? 'free_text' then
  raise exception 'Free-text answer material was included in report output';
 end if;
 if v_report::text like '%Synthetic private free-text answer%' or v_report::text like '%REPORT-PARTICIPANT-%' then
  raise exception 'Report output exposed raw free text or participant references';
 end if;

 -- Secretary General cannot perform Auditor review or Chairperson endorsement.
 begin
  perform public.research_review_aggregate_report(v_vdc,v_report_before,'approved',
   'Synthetic attempt by the report preparer to perform the independent Auditor review.');
  raise exception 'Report preparer performed independent Auditor review';
 exception when insufficient_privilege then null;
 end;
 begin
  perform public.research_endorse_aggregate_report(v_vdc,v_report_before,'endorsed',
   'Synthetic attempt by the report preparer to endorse their own report for publication.');
  raise exception 'Report preparer endorsed their own report';
 exception when insufficient_privilege then null;
 end;

 -- Auditor independently reviews; Chairperson alone can endorse after approval.
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 perform public.research_review_aggregate_report(v_vdc,v_report_before,'approved',
  'Synthetic Auditor review confirms aggregate calculation, consent exclusion and small-cell suppression.');
 begin
  perform public.research_generate_aggregate_report(v_vdc,v_study,v_instrument);
  raise exception 'Auditor unexpectedly generated an aggregate report';
 exception when insufficient_privilege then null;
 end;
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_endorse_aggregate_report(v_vdc,v_report_before,'endorsed',
  'Synthetic Chairperson endorsement after independent Auditor review; this does not publish externally.');
 begin
  perform public.research_review_aggregate_report(v_vdc,v_report_before,'approved',
   'Synthetic Chairperson attempt to perform the independent Auditor review.');
  raise exception 'Chairperson unexpectedly reviewed the report as Auditor';
 exception when insufficient_privilege then null;
 end;

 -- Correct one answer through the governed correction workflow. A new report
 -- uses the latest approved revision; the original report snapshot stays unchanged.
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 v_correction:=public.research_request_response_correction(
  v_vdc,
  (select id from public.research_response_submissions
   where idempotency_key='REPORT-IDEMPOTENCY-KEY-001'),
  v_answer,'8'::jsonb,
  'Synthetic correction: source verification confirms the first numeric entry was transposed.'
 );
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 perform public.research_review_response_correction(
  v_vdc,v_correction,'recommend_approval',
  'Synthetic Auditor confirms the proposed correction against the source verification note.'
 );
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 perform public.research_decide_response_correction(
  v_vdc,v_correction,'approved',
  'Synthetic Secretary General approval following the independent Auditor recommendation.'
 );
 v_report_after:=public.research_generate_aggregate_report(v_vdc,v_study,v_instrument);
 v_report:=public.research_get_aggregate_report(v_vdc,v_report_after);
 v_digest_after:=v_report->>'source_snapshot_digest';
 if v_digest_after !~ '^[0-9a-f]{64}
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_households';
 if (v_question->>'average')::numeric<>5.60 then
  raise exception 'New aggregate report did not use the latest approved answer revision';
 end if;
 v_report:=public.research_get_aggregate_report(v_vdc,v_report_before);
 v_questions:=v_report->'report'->'questions';
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_households';
 if (v_question->>'average')::numeric<>5.00 then
  raise exception 'Prior immutable report snapshot changed after answer correction';
 end if;

 -- Report tables expose no direct client reads/writes; all access is via scoped RPCs.
 if has_table_privilege('authenticated','public.research_aggregate_report_runs','SELECT')
  or has_table_privilege('authenticated','public.research_aggregate_report_runs','INSERT')
  or has_table_privilege('authenticated','public.research_aggregate_report_reviews','SELECT')
  or has_table_privilege('authenticated','public.research_aggregate_report_endorsements','UPDATE')
  or has_table_privilege('authenticated','public.research_aggregate_report_events','DELETE') then
  raise exception 'Direct client access to aggregate report history is present';
 end if;
 select count(*) into v_count from public.research_list_aggregate_reports(v_vdc);
 if v_count<>2 then raise exception 'Authorised report catalogue did not return both immutable report runs'; end if;
 begin
  perform * from public.research_list_aggregate_reports(v_other_vdc);
  raise exception 'Cross-VDC report listing was accepted';
 exception when insufficient_privilege then null;
 end;
 if to_regprocedure('public.research_publish_aggregate_report(uuid,uuid)') is not null then
  raise exception 'Public report publication endpoint must remain absent in this release';
 end if;
end
$test$;

-- Report run, review, endorsement and event records are append-only.
reset role;
do $immutable$
begin
 begin
  update public.research_aggregate_report_runs set report_payload='{}'::jsonb;
  raise exception 'Aggregate report snapshot was mutable';
 exception when sqlstate '55000' then null;
 end;
 begin
  delete from public.research_aggregate_report_events;
  raise exception 'Aggregate report audit history was deletable';
 exception when sqlstate '55000' then null;
 end;
end
$immutable$;

rollback;
 then raise exception 'Report source snapshot digest is missing or invalid'; end if;
 if v_report->'report'->>'respondent_count' is distinct from '5' then
  raise exception 'Report did not exclude the withdrawn-consent submission or suppress correctly';
 end if;
 v_questions:=v_report->'report'->'questions';
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_households';
 if (v_question->>'average')::numeric<>5.00 then
  raise exception 'Initial aggregate average does not match the five active-consent responses';
 end if;
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_source';
 if v_question->>'distribution_suppressed'<>'true' or v_question->'distribution' is distinct from 'null'::jsonb then
  raise exception 'Small category cell was not suppressed';
 end if;
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_note';
 if v_question ? 'answer_values' or v_question ? 'free_text' then
  raise exception 'Free-text answer material was included in report output';
 end if;
 if v_report::text like '%Synthetic private free-text answer%' or v_report::text like '%REPORT-PARTICIPANT-%' then
  raise exception 'Report output exposed raw free text or participant references';
 end if;

 -- Secretary General cannot perform Auditor review or Chairperson endorsement.
 begin
  perform public.research_review_aggregate_report(v_vdc,v_report_before,'approved',
   'Synthetic attempt by the report preparer to perform the independent Auditor review.');
  raise exception 'Report preparer performed independent Auditor review';
 exception when insufficient_privilege then null;
 end;
 begin
  perform public.research_endorse_aggregate_report(v_vdc,v_report_before,'endorsed',
   'Synthetic attempt by the report preparer to endorse their own report for publication.');
  raise exception 'Report preparer endorsed their own report';
 exception when insufficient_privilege then null;
 end;

 -- Auditor independently reviews; Chairperson alone can endorse after approval.
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 perform public.research_review_aggregate_report(v_vdc,v_report_before,'approved',
  'Synthetic Auditor review confirms aggregate calculation, consent exclusion and small-cell suppression.');
 begin
  perform public.research_generate_aggregate_report(v_vdc,v_study,v_instrument);
  raise exception 'Auditor unexpectedly generated an aggregate report';
 exception when insufficient_privilege then null;
 end;
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_endorse_aggregate_report(v_vdc,v_report_before,'endorsed',
  'Synthetic Chairperson endorsement after independent Auditor review; this does not publish externally.');
 begin
  perform public.research_review_aggregate_report(v_vdc,v_report_before,'approved',
   'Synthetic Chairperson attempt to perform the independent Auditor review.');
  raise exception 'Chairperson unexpectedly reviewed the report as Auditor';
 exception when insufficient_privilege then null;
 end;

 -- Correct one answer through the governed correction workflow. A new report
 -- uses the latest approved revision; the original report snapshot stays unchanged.
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 v_correction:=public.research_request_response_correction(
  v_vdc,
  (select id from public.research_response_submissions
   where idempotency_key='REPORT-IDEMPOTENCY-KEY-001'),
  v_answer,'8'::jsonb,
  'Synthetic correction: source verification confirms the first numeric entry was transposed.'
 );
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 perform public.research_review_response_correction(
  v_vdc,v_correction,'recommend_approval',
  'Synthetic Auditor confirms the proposed correction against the source verification note.'
 );
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 perform public.research_decide_response_correction(
  v_vdc,v_correction,'approved',
  'Synthetic Secretary General approval following the independent Auditor recommendation.'
 );
 v_report_after:=public.research_generate_aggregate_report(v_vdc,v_study,v_instrument);
 v_report:=public.research_get_aggregate_report(v_vdc,v_report_after);
 v_questions:=v_report->'report'->'questions';
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_households';
 if (v_question->>'average')::numeric<>5.60 then
  raise exception 'New aggregate report did not use the latest approved answer revision';
 end if;
 v_report:=public.research_get_aggregate_report(v_vdc,v_report_before);
 v_questions:=v_report->'report'->'questions';
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_households';
 if (v_question->>'average')::numeric<>5.00 then
  raise exception 'Prior immutable report snapshot changed after answer correction';
 end if;

 -- Report tables expose no direct client reads/writes; all access is via scoped RPCs.
 if has_table_privilege('authenticated','public.research_aggregate_report_runs','SELECT')
  or has_table_privilege('authenticated','public.research_aggregate_report_runs','INSERT')
  or has_table_privilege('authenticated','public.research_aggregate_report_reviews','SELECT')
  or has_table_privilege('authenticated','public.research_aggregate_report_endorsements','UPDATE')
  or has_table_privilege('authenticated','public.research_aggregate_report_events','DELETE') then
  raise exception 'Direct client access to aggregate report history is present';
 end if;
 select count(*) into v_count from public.research_list_aggregate_reports(v_vdc);
 if v_count<>2 then raise exception 'Authorised report catalogue did not return both immutable report runs'; end if;
 begin
  perform * from public.research_list_aggregate_reports(v_other_vdc);
  raise exception 'Cross-VDC report listing was accepted';
 exception when insufficient_privilege then null;
 end;
 if to_regprocedure('public.research_publish_aggregate_report(uuid,uuid)') is not null then
  raise exception 'Public report publication endpoint must remain absent in this release';
 end if;
end
$test$;

-- Report run, review, endorsement and event records are append-only.
reset role;
do $immutable$
begin
 begin
  update public.research_aggregate_report_runs set report_payload='{}'::jsonb;
  raise exception 'Aggregate report snapshot was mutable';
 exception when sqlstate '55000' then null;
 end;
 begin
  delete from public.research_aggregate_report_events;
  raise exception 'Aggregate report audit history was deletable';
 exception when sqlstate '55000' then null;
 end;
end
$immutable$;

rollback;
 or v_digest_after=v_digest_before then
  raise exception 'Correction did not produce a distinct reproducible source snapshot digest';
 end if;
 v_questions:=v_report->'report'->'questions';
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_households';
 if (v_question->>'average')::numeric<>5.60 then
  raise exception 'New aggregate report did not use the latest approved answer revision';
 end if;
 v_report:=public.research_get_aggregate_report(v_vdc,v_report_before);
 v_questions:=v_report->'report'->'questions';
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_households';
 if (v_question->>'average')::numeric<>5.00 then
  raise exception 'Prior immutable report snapshot changed after answer correction';
 end if;

 -- Report tables expose no direct client reads/writes; all access is via scoped RPCs.
 if has_table_privilege('authenticated','public.research_aggregate_report_runs','SELECT')
  or has_table_privilege('authenticated','public.research_aggregate_report_runs','INSERT')
  or has_table_privilege('authenticated','public.research_aggregate_report_reviews','SELECT')
  or has_table_privilege('authenticated','public.research_aggregate_report_endorsements','UPDATE')
  or has_table_privilege('authenticated','public.research_aggregate_report_events','DELETE') then
  raise exception 'Direct client access to aggregate report history is present';
 end if;
 select count(*) into v_count from public.research_list_aggregate_reports(v_vdc);
 if v_count<>2 then raise exception 'Authorised report catalogue did not return both immutable report runs'; end if;
 begin
  perform * from public.research_list_aggregate_reports(v_other_vdc);
  raise exception 'Cross-VDC report listing was accepted';
 exception when insufficient_privilege then null;
 end;
 if to_regprocedure('public.research_publish_aggregate_report(uuid,uuid)') is not null then
  raise exception 'Public report publication endpoint must remain absent in this release';
 end if;
end
$test$;

-- Report run, review, endorsement and event records are append-only.
reset role;
do $immutable$
begin
 begin
  update public.research_aggregate_report_runs set report_payload='{}'::jsonb;
  raise exception 'Aggregate report snapshot was mutable';
 exception when sqlstate '55000' then null;
 end;
 begin
  delete from public.research_aggregate_report_events;
  raise exception 'Aggregate report audit history was deletable';
 exception when sqlstate '55000' then null;
 end;
end
$immutable$;

rollback;
 then raise exception 'Report source snapshot digest is missing or invalid'; end if;
 if v_report->'report'->>'respondent_count' is distinct from '5' then
  raise exception 'Report did not exclude the withdrawn-consent submission or suppress correctly';
 end if;
 v_questions:=v_report->'report'->'questions';
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_households';
 if (v_question->>'average')::numeric<>5.00 then
  raise exception 'Initial aggregate average does not match the five active-consent responses';
 end if;
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_source';
 if v_question->>'distribution_suppressed'<>'true' or v_question->'distribution' is distinct from 'null'::jsonb then
  raise exception 'Small category cell was not suppressed';
 end if;
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_note';
 if v_question ? 'answer_values' or v_question ? 'free_text' then
  raise exception 'Free-text answer material was included in report output';
 end if;
 if v_report::text like '%Synthetic private free-text answer%' or v_report::text like '%REPORT-PARTICIPANT-%' then
  raise exception 'Report output exposed raw free text or participant references';
 end if;

 -- Secretary General cannot perform Auditor review or Chairperson endorsement.
 begin
  perform public.research_review_aggregate_report(v_vdc,v_report_before,'approved',
   'Synthetic attempt by the report preparer to perform the independent Auditor review.');
  raise exception 'Report preparer performed independent Auditor review';
 exception when insufficient_privilege then null;
 end;
 begin
  perform public.research_endorse_aggregate_report(v_vdc,v_report_before,'endorsed',
   'Synthetic attempt by the report preparer to endorse their own report for publication.');
  raise exception 'Report preparer endorsed their own report';
 exception when insufficient_privilege then null;
 end;

 -- Auditor independently reviews; Chairperson alone can endorse after approval.
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 perform public.research_review_aggregate_report(v_vdc,v_report_before,'approved',
  'Synthetic Auditor review confirms aggregate calculation, consent exclusion and small-cell suppression.');
 begin
  perform public.research_generate_aggregate_report(v_vdc,v_study,v_instrument);
  raise exception 'Auditor unexpectedly generated an aggregate report';
 exception when insufficient_privilege then null;
 end;
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_endorse_aggregate_report(v_vdc,v_report_before,'endorsed',
  'Synthetic Chairperson endorsement after independent Auditor review; this does not publish externally.');
 begin
  perform public.research_review_aggregate_report(v_vdc,v_report_before,'approved',
   'Synthetic Chairperson attempt to perform the independent Auditor review.');
  raise exception 'Chairperson unexpectedly reviewed the report as Auditor';
 exception when insufficient_privilege then null;
 end;

 -- Correct one answer through the governed correction workflow. A new report
 -- uses the latest approved revision; the original report snapshot stays unchanged.
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 v_correction:=public.research_request_response_correction(
  v_vdc,
  (select id from public.research_response_submissions
   where idempotency_key='REPORT-IDEMPOTENCY-KEY-001'),
  v_answer,'8'::jsonb,
  'Synthetic correction: source verification confirms the first numeric entry was transposed.'
 );
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 perform public.research_review_response_correction(
  v_vdc,v_correction,'recommend_approval',
  'Synthetic Auditor confirms the proposed correction against the source verification note.'
 );
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 perform public.research_decide_response_correction(
  v_vdc,v_correction,'approved',
  'Synthetic Secretary General approval following the independent Auditor recommendation.'
 );
 v_report_after:=public.research_generate_aggregate_report(v_vdc,v_study,v_instrument);
 v_report:=public.research_get_aggregate_report(v_vdc,v_report_after);
 v_questions:=v_report->'report'->'questions';
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_households';
 if (v_question->>'average')::numeric<>5.60 then
  raise exception 'New aggregate report did not use the latest approved answer revision';
 end if;
 v_report:=public.research_get_aggregate_report(v_vdc,v_report_before);
 v_questions:=v_report->'report'->'questions';
 select value into v_question from jsonb_array_elements(v_questions) where value->>'question_id'='q_households';
 if (v_question->>'average')::numeric<>5.00 then
  raise exception 'Prior immutable report snapshot changed after answer correction';
 end if;

 -- Report tables expose no direct client reads/writes; all access is via scoped RPCs.
 if has_table_privilege('authenticated','public.research_aggregate_report_runs','SELECT')
  or has_table_privilege('authenticated','public.research_aggregate_report_runs','INSERT')
  or has_table_privilege('authenticated','public.research_aggregate_report_reviews','SELECT')
  or has_table_privilege('authenticated','public.research_aggregate_report_endorsements','UPDATE')
  or has_table_privilege('authenticated','public.research_aggregate_report_events','DELETE') then
  raise exception 'Direct client access to aggregate report history is present';
 end if;
 select count(*) into v_count from public.research_list_aggregate_reports(v_vdc);
 if v_count<>2 then raise exception 'Authorised report catalogue did not return both immutable report runs'; end if;
 begin
  perform * from public.research_list_aggregate_reports(v_other_vdc);
  raise exception 'Cross-VDC report listing was accepted';
 exception when insufficient_privilege then null;
 end;
 if to_regprocedure('public.research_publish_aggregate_report(uuid,uuid)') is not null then
  raise exception 'Public report publication endpoint must remain absent in this release';
 end if;
end
$test$;

-- Report run, review, endorsement and event records are append-only.
reset role;
do $immutable$
begin
 begin
  update public.research_aggregate_report_runs set report_payload='{}'::jsonb;
  raise exception 'Aggregate report snapshot was mutable';
 exception when sqlstate '55000' then null;
 end;
 begin
  delete from public.research_aggregate_report_events;
  raise exception 'Aggregate report audit history was deletable';
 exception when sqlstate '55000' then null;
 end;
end
$immutable$;

rollback;
