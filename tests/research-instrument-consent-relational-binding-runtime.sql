-- Relational instrument binding + consent lifecycle acceptance tests.
-- Disposable PostgreSQL/Supabase compatibility fixture; synthetic identifiers only.
begin;
set local role authenticated;
do $test$
declare
 v_vdc uuid:='20000000-0000-4000-8000-000000000002';
 v_other uuid:='21000000-0000-4000-8000-000000000021';
 v_sg uuid:='10000000-0000-4000-8000-000000000001';
 v_chair uuid:='12000000-0000-4000-8000-000000000012';
 v_enum uuid:='1a000000-0000-4000-8000-000000000010';
 v_auditor uuid:='14000000-0000-4000-8000-000000000014';
 v_study uuid; v_instrument uuid; v_auth uuid; v_assignment uuid;
 v_consent uuid; v_reconsent uuid; v_no_grace_auth uuid; v_sensitive_instrument uuid; v_aggregate_instrument uuid;
 v_count integer; v_digest text; v_deadline timestamptz;
 v_sensitive_schema jsonb:='[{"id":"health_access","label":"Would you like to disclose whether you have access to health services?","type":"text","required":false,"privacy_class":"sensitive","sensitivity_category":"health","sensitivity_justification":"This is sensitive health-related information and must be protected from direct disclosure.","allow_decline":true}]'::jsonb;
 v_aggregate_schema jsonb:='[{"id":"water_access","label":"Is an improved water source available to this household?","type":"boolean","required":true,"privacy_class":"aggregate_safe","sensitivity_justification":"Low-risk binary access indicator approved for disclosure only in safe aggregates.","allow_decline":true}]'::jsonb;
 v_schema jsonb:='[
  {"id":"water_source","label":"What is the household main water source?","type":"single_choice","required":true,"options":["piped","well","borehole"]},
  {"id":"reliable_access","label":"Is water reliably available?","type":"boolean","required":true}
 ]'::jsonb;
 v_safeguards jsonb;
begin
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_study:=public.research_create_study(v_vdc,'REL-BIND-CI','Relational binding synthetic study',
  'Synthetic CI study for exact instrument binding and consent history safeguards.',null,null,null);
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_approve_study(v_vdc,v_study);

 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_instrument:=public.research_create_instrument(v_vdc,v_study,'REL-INST-01','1.0',
  'Synthetic approved questionnaire','Validate exact questionnaire version binding in CI.',v_schema);
 perform public.research_submit_instrument(v_vdc,v_instrument);
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_decide_instrument(v_vdc,v_instrument,'approve','Reviewed for synthetic CI.');
 select content_digest into v_digest from public.research_instruments where id=v_instrument;
 if v_digest is null or v_digest !~ '^[0-9a-f]{64}
 
 -- The existing v_schema has no privacy metadata; successful creation above verifies legacy protected-default compatibility.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 begin
  perform public.research_create_instrument(v_vdc,v_study,'PRIV-BAD-01','1.0','Required sensitive item',
   'A required sensitive question must be rejected before approval.',
   '[{"id":"health_status","label":"What is your health status?","type":"text","required":true,"privacy_class":"sensitive","sensitivity_category":"health","sensitivity_justification":"Sensitive health data requires strict protection and review.","allow_decline":true}]'::jsonb);
  raise exception 'Required sensitive question was accepted';
 exception when sqlstate '22023' then null; end;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'PRIV-BAD-02','1.0','Sensitive without justification',
   'Sensitive questions require a clear privacy justification.',
   '[{"id":"health_status","label":"Would you like to disclose a health condition?","type":"text","required":false,"privacy_class":"sensitive","sensitivity_category":"health","allow_decline":true}]'::jsonb);
  raise exception 'Sensitive question without justification was accepted';
 exception when sqlstate '22023' then null; end;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'PRIV-BAD-05','1.0','Sensitive without category',
   'Sensitive questions require an explicit category.',
   '[{"id":"health_status","label":"Would you like to disclose a health condition?","type":"text","required":false,"privacy_class":"sensitive","sensitivity_justification":"Sensitive health data requires strict protection and review.","allow_decline":true}]'::jsonb);
  raise exception 'Sensitive question without a category was accepted';
 exception when sqlstate '22023' then null; end;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'PRIV-BAD-03','1.0','Sensitive without decline',
   'Every question must permit a respondent to decline.',
   '[{"id":"health_status","label":"Would you like to disclose a health condition?","type":"text","required":false,"privacy_class":"sensitive","sensitivity_category":"health","sensitivity_justification":"Sensitive health data requires strict protection and review.","allow_decline":false}]'::jsonb);
  raise exception 'Question without decline right was accepted';
 exception when sqlstate '22023' then null; end;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'PRIV-BAD-04','1.0','Unsafe aggregate classification',
   'Free-text responses cannot be marked aggregate-safe.',
   '[{"id":"free_text","label":"Please describe your household circumstances?","type":"text","required":false,"privacy_class":"aggregate_safe","sensitivity_justification":"This free-text response is claimed to be safe for aggregate use.","allow_decline":true}]'::jsonb);
  raise exception 'Free-text aggregate-safe classification was accepted';
 exception when sqlstate '22023' then null; end;

 v_sensitive_instrument:=public.research_create_instrument(v_vdc,v_study,'PRIV-SENSITIVE-01','1.0',
  'Synthetic sensitive question','Test optional sensitive question privacy safeguards.',v_sensitive_schema);
 perform public.research_submit_instrument(v_vdc,v_sensitive_instrument);
 v_aggregate_instrument:=public.research_create_instrument(v_vdc,v_study,'PRIV-AGGREGATE-01','1.0',
  'Synthetic aggregate-safe question','Test explicit aggregate-safe classification safeguards.',v_aggregate_schema);
 perform public.research_submit_instrument(v_vdc,v_aggregate_instrument);
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_decide_instrument(v_vdc,v_sensitive_instrument,'approve','Reviewed sensitive classification and decline safeguards.');
 perform public.research_decide_instrument(v_vdc,v_aggregate_instrument,'approve','Reviewed low-risk aggregate-safe justification.');
 select count(*) into v_count from public.research_instruments
 where id in (v_sensitive_instrument,v_aggregate_instrument) and status='approved';
 if v_count<>2 then raise exception 'Valid privacy-classified instruments failed independent approval'; end if;


 -- Approved questionnaire content and approval cannot be edited or rolled back.
 reset role;
 begin
  update public.research_instruments set question_schema='[]'::jsonb where id=v_instrument;
  raise exception 'Approved instrument content mutation succeeded';
 exception when sqlstate '55000' then null; end;
 begin
  update public.research_instruments set status='draft' where id=v_instrument;
  raise exception 'Approved instrument status rollback succeeded';
 exception when sqlstate '55000' then null; end;
 set local role authenticated;

 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_safeguards:=jsonb_build_object(
  'ethics_clearance_ref','ETHICS-CI-01',
  'consent_protocol_ref','CONSENT-CI-01',
  'approved_instrument_ref',v_instrument::text,
  'enumerator_plan_ref','ENUM-CI-01',
  'safety_plan_ref','SAFETY-CI-01');
 v_auth:=public.research_request_fieldwork(v_vdc,v_study,'REL-FW-001',
  current_date,current_date+7,v_safeguards);
 select count(*) into v_count from public.research_fieldwork_authorizations
 where id=v_auth and instrument_id=v_instrument and instrument_version='1.0' and instrument_digest=v_digest;
 if v_count<>1 then raise exception 'Fieldwork request is not relationally bound to exact approved instrument version'; end if;

 -- A partially populated binding must fail even when the composite FK would otherwise see NULL.
 reset role;
 begin
  update public.research_fieldwork_authorizations set instrument_digest=null where id=v_auth;
  raise exception 'Fieldwork binding accepted a missing digest';
 exception when check_violation then null; end;
 set local role authenticated;

 -- A human-readable code, another VDC instrument, or an unapproved instrument cannot be substituted.
 v_safeguards:=jsonb_set(v_safeguards,'{approved_instrument_ref}',to_jsonb('REL-INST-01'::text));
 begin
  perform public.research_request_fieldwork(v_vdc,v_study,'REL-FW-BAD-01',current_date,current_date+2,v_safeguards);
  raise exception 'Non-UUID instrument reference accepted';
 exception when sqlstate '22023' then null; end;
 v_safeguards:=jsonb_set(v_safeguards,'{approved_instrument_ref}',to_jsonb(v_instrument::text));
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 -- A deadline equal to or earlier than the fieldwork-end boundary must be rejected.
 begin
  perform public.research_decide_fieldwork(v_vdc,v_auth,true,'Invalid deadline test.',
   ((current_date+8)::timestamp at time zone 'UTC'));
  raise exception 'Deadline at the fieldwork-end boundary was accepted';
 exception when sqlstate '22023' then null; end;
 -- A past deadline must also be rejected without changing the pending request.
 begin
  perform public.research_decide_fieldwork(v_vdc,v_auth,true,'Past deadline test.',now()-interval '1 hour');
  raise exception 'Past upload deadline was accepted';
 exception when sqlstate '22023' then null; end;
 v_deadline:=((current_date+9)::timestamp at time zone 'UTC');
 perform public.research_decide_fieldwork(v_vdc,v_auth,true,'Independent approval after exact instrument check.',v_deadline);
 select count(*) into v_count from public.research_fieldwork_authorizations
 where id=v_auth and status='authorized' and instrument_digest=v_digest
  and offline_upload_deadline_at=v_deadline;
 if v_count<>1 then raise exception 'Authorized fieldwork did not retain the explicit UTC upload deadline'; end if;
 select count(*) into v_count from public.research_fieldwork_authorization_events
 where authorization_id=v_auth and event_type='authorized'
  and (event_data->>'offline_upload_deadline_at')::timestamptz=v_deadline;
 if v_count<>1 then raise exception 'Explicit upload deadline is missing from immutable authorization history'; end if;

 -- Omitted deadline means no post-expiry upload grace; no default grace is inferred.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_no_grace_auth:=public.research_request_fieldwork(v_vdc,v_study,'REL-FW-NOGRACE',
  current_date,current_date+1,v_safeguards);
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_decide_fieldwork(v_vdc,v_no_grace_auth,true,'Approved without offline upload grace.');
 select count(*) into v_count from public.research_fieldwork_authorizations
 where id=v_no_grace_auth and status='authorized' and offline_upload_deadline_at is null;
 if v_count<>1 then raise exception 'Missing deadline did not default to no upload grace'; end if;

 -- Assign a real synthetic approved VDC member as enumerator.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_assignment:=public.research_manage_enumerator_assignment(
  v_vdc,v_study,v_auth,v_enum,current_date,current_date+7,
  'TRAINING-CI-01','SAFEGUARD-CI-01','assign',null);
 if v_assignment is null then raise exception 'Synthetic enumerator assignment failed'; end if;

 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 v_consent:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'PSEUDO-CI-0001','CONSENT-CI-01','v1','agreed','written');
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and instrument_id=v_instrument and instrument_version='1.0'
  and instrument_digest=v_digest and consent_decision='agreed';
 if v_count<>1 then raise exception 'Consent is not bound to exact fieldwork instrument'; end if;

 perform public.research_withdraw_participant_consent(
  v_vdc,v_consent,'future_and_existing_data_review','participant');
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and withdrawn_at is not null and withdrawal_scope='future_and_existing_data_review';
 if v_count<>1 then raise exception 'Withdrawal did not preserve original consent record'; end if;

 -- Re-consent is a new history record, never an overwrite of the withdrawn record.
 v_reconsent:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'PSEUDO-CI-0001','CONSENT-CI-01','v2','agreed','accessible_format');
 select count(*) into v_count from public.research_participant_consents
 where vdc_id=v_vdc and study_id=v_study and participant_ref='PSEUDO-CI-0001';
 if v_count<>2 then raise exception 'Re-consent did not create a distinct history record'; end if;
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and withdrawn_at is not null and consent_version='v1';
 if v_count<>1 then raise exception 'Original withdrawn consent history was overwritten'; end if;

 -- A second active agreement for the same pseudonymous participant is prohibited.
 begin
  perform public.research_record_participant_consent(
   v_vdc,v_study,v_auth,'PSEUDO-CI-0001','CONSENT-CI-01','v3','agreed','written');
  raise exception 'Duplicate active agreement was accepted';
 exception when unique_violation then null; end;

 -- Consent record and event history are append-only except one-way withdrawal.
 reset role;
 begin
  update public.research_participant_consents set consent_decision='declined' where id=v_reconsent;
  raise exception 'Consent decision mutation succeeded';
 exception when sqlstate '55000' then null; end;
 begin
  delete from public.research_participant_consents where id=v_consent;
  raise exception 'Consent history deletion succeeded';
 exception when sqlstate '55000' then null; end;
 begin
  delete from public.research_participant_consent_events where consent_id=v_consent;
  raise exception 'Consent event deletion succeeded';
 exception when sqlstate '55000' then null; end;

 -- Exact composite foreign keys prevent cross-VDC/study/version/digest substitution.
 select count(*) into v_count from pg_constraint
 where conname in ('research_fieldwork_instrument_exact_fk','research_consent_instrument_exact_fk')
  and contype='f';
 if v_count<>2 then raise exception 'Exact relational instrument foreign keys are missing'; end if;
 if to_regclass('public.research_responses') is not null
  or to_regclass('public.research_respondent_responses') is not null
  or to_regprocedure('public.research_submit_response(uuid,uuid,uuid,jsonb)') is not null then
  raise exception 'Respondent-response storage or submission endpoint must not exist'; end if;
end
$test$;
rollback;
 then
  raise exception 'Approved instrument content digest missing or invalid'; end if;
 if public.research_instrument_content_digest('REL-INST-01','1.0',
  'Synthetic approved questionnaire','Validate exact questionnaire version binding in CI.',
  jsonb_set(v_schema,'{0,privacy_class}',to_jsonb('protected'::text),true))=v_digest then
  raise exception 'Question privacy classification is not included in the immutable instrument digest'; end if;
 
 -- The existing v_schema has no privacy metadata; successful creation above verifies legacy protected-default compatibility.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 begin
  perform public.research_create_instrument(v_vdc,v_study,'PRIV-BAD-01','1.0','Required sensitive item',
   'A required sensitive question must be rejected before approval.',
   '[{"id":"health_status","label":"What is your health status?","type":"text","required":true,"privacy_class":"sensitive","sensitivity_category":"health","sensitivity_justification":"Sensitive health data requires strict protection and review.","allow_decline":true}]'::jsonb);
  raise exception 'Required sensitive question was accepted';
 exception when sqlstate '22023' then null; end;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'PRIV-BAD-02','1.0','Sensitive without justification',
   'Sensitive questions require a clear privacy justification.',
   '[{"id":"health_status","label":"Would you like to disclose a health condition?","type":"text","required":false,"privacy_class":"sensitive","sensitivity_category":"health","allow_decline":true}]'::jsonb);
  raise exception 'Sensitive question without justification was accepted';
 exception when sqlstate '22023' then null; end;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'PRIV-BAD-05','1.0','Sensitive without category',
   'Sensitive questions require an explicit category.',
   '[{"id":"health_status","label":"Would you like to disclose a health condition?","type":"text","required":false,"privacy_class":"sensitive","sensitivity_justification":"Sensitive health data requires strict protection and review.","allow_decline":true}]'::jsonb);
  raise exception 'Sensitive question without a category was accepted';
 exception when sqlstate '22023' then null; end;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'PRIV-BAD-03','1.0','Sensitive without decline',
   'Every question must permit a respondent to decline.',
   '[{"id":"health_status","label":"Would you like to disclose a health condition?","type":"text","required":false,"privacy_class":"sensitive","sensitivity_category":"health","sensitivity_justification":"Sensitive health data requires strict protection and review.","allow_decline":false}]'::jsonb);
  raise exception 'Question without decline right was accepted';
 exception when sqlstate '22023' then null; end;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'PRIV-BAD-04','1.0','Unsafe aggregate classification',
   'Free-text responses cannot be marked aggregate-safe.',
   '[{"id":"free_text","label":"Please describe your household circumstances?","type":"text","required":false,"privacy_class":"aggregate_safe","sensitivity_justification":"This free-text response is claimed to be safe for aggregate use.","allow_decline":true}]'::jsonb);
  raise exception 'Free-text aggregate-safe classification was accepted';
 exception when sqlstate '22023' then null; end;

 v_sensitive_instrument:=public.research_create_instrument(v_vdc,v_study,'PRIV-SENSITIVE-01','1.0',
  'Synthetic sensitive question','Test optional sensitive question privacy safeguards.',v_sensitive_schema);
 perform public.research_submit_instrument(v_vdc,v_sensitive_instrument);
 v_aggregate_instrument:=public.research_create_instrument(v_vdc,v_study,'PRIV-AGGREGATE-01','1.0',
  'Synthetic aggregate-safe question','Test explicit aggregate-safe classification safeguards.',v_aggregate_schema);
 perform public.research_submit_instrument(v_vdc,v_aggregate_instrument);
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_decide_instrument(v_vdc,v_sensitive_instrument,'approve','Reviewed sensitive classification and decline safeguards.');
 perform public.research_decide_instrument(v_vdc,v_aggregate_instrument,'approve','Reviewed low-risk aggregate-safe justification.');
 select count(*) into v_count from public.research_instruments
 where id in (v_sensitive_instrument,v_aggregate_instrument) and status='approved';
 if v_count<>2 then raise exception 'Valid privacy-classified instruments failed independent approval'; end if;


 -- Approved questionnaire content and approval cannot be edited or rolled back.
 reset role;
 begin
  update public.research_instruments set question_schema='[]'::jsonb where id=v_instrument;
  raise exception 'Approved instrument content mutation succeeded';
 exception when sqlstate '55000' then null; end;
 begin
  update public.research_instruments set status='draft' where id=v_instrument;
  raise exception 'Approved instrument status rollback succeeded';
 exception when sqlstate '55000' then null; end;
 set local role authenticated;

 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_safeguards:=jsonb_build_object(
  'ethics_clearance_ref','ETHICS-CI-01',
  'consent_protocol_ref','CONSENT-CI-01',
  'approved_instrument_ref',v_instrument::text,
  'enumerator_plan_ref','ENUM-CI-01',
  'safety_plan_ref','SAFETY-CI-01');
 v_auth:=public.research_request_fieldwork(v_vdc,v_study,'REL-FW-001',
  current_date,current_date+7,v_safeguards);
 select count(*) into v_count from public.research_fieldwork_authorizations
 where id=v_auth and instrument_id=v_instrument and instrument_version='1.0' and instrument_digest=v_digest;
 if v_count<>1 then raise exception 'Fieldwork request is not relationally bound to exact approved instrument version'; end if;

 -- A partially populated binding must fail even when the composite FK would otherwise see NULL.
 reset role;
 begin
  update public.research_fieldwork_authorizations set instrument_digest=null where id=v_auth;
  raise exception 'Fieldwork binding accepted a missing digest';
 exception when check_violation then null; end;
 set local role authenticated;

 -- A human-readable code, another VDC instrument, or an unapproved instrument cannot be substituted.
 v_safeguards:=jsonb_set(v_safeguards,'{approved_instrument_ref}',to_jsonb('REL-INST-01'::text));
 begin
  perform public.research_request_fieldwork(v_vdc,v_study,'REL-FW-BAD-01',current_date,current_date+2,v_safeguards);
  raise exception 'Non-UUID instrument reference accepted';
 exception when sqlstate '22023' then null; end;
 v_safeguards:=jsonb_set(v_safeguards,'{approved_instrument_ref}',to_jsonb(v_instrument::text));
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 -- A deadline equal to or earlier than the fieldwork-end boundary must be rejected.
 begin
  perform public.research_decide_fieldwork(v_vdc,v_auth,true,'Invalid deadline test.',
   ((current_date+8)::timestamp at time zone 'UTC'));
  raise exception 'Deadline at the fieldwork-end boundary was accepted';
 exception when sqlstate '22023' then null; end;
 -- A past deadline must also be rejected without changing the pending request.
 begin
  perform public.research_decide_fieldwork(v_vdc,v_auth,true,'Past deadline test.',now()-interval '1 hour');
  raise exception 'Past upload deadline was accepted';
 exception when sqlstate '22023' then null; end;
 v_deadline:=((current_date+9)::timestamp at time zone 'UTC');
 perform public.research_decide_fieldwork(v_vdc,v_auth,true,'Independent approval after exact instrument check.',v_deadline);
 select count(*) into v_count from public.research_fieldwork_authorizations
 where id=v_auth and status='authorized' and instrument_digest=v_digest
  and offline_upload_deadline_at=v_deadline;
 if v_count<>1 then raise exception 'Authorized fieldwork did not retain the explicit UTC upload deadline'; end if;
 select count(*) into v_count from public.research_fieldwork_authorization_events
 where authorization_id=v_auth and event_type='authorized'
  and (event_data->>'offline_upload_deadline_at')::timestamptz=v_deadline;
 if v_count<>1 then raise exception 'Explicit upload deadline is missing from immutable authorization history'; end if;

 -- Omitted deadline means no post-expiry upload grace; no default grace is inferred.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_no_grace_auth:=public.research_request_fieldwork(v_vdc,v_study,'REL-FW-NOGRACE',
  current_date,current_date+1,v_safeguards);
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_decide_fieldwork(v_vdc,v_no_grace_auth,true,'Approved without offline upload grace.');
 select count(*) into v_count from public.research_fieldwork_authorizations
 where id=v_no_grace_auth and status='authorized' and offline_upload_deadline_at is null;
 if v_count<>1 then raise exception 'Missing deadline did not default to no upload grace'; end if;

 -- Assign a real synthetic approved VDC member as enumerator.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_assignment:=public.research_manage_enumerator_assignment(
  v_vdc,v_study,v_auth,v_enum,current_date,current_date+7,
  'TRAINING-CI-01','SAFEGUARD-CI-01','assign',null);
 if v_assignment is null then raise exception 'Synthetic enumerator assignment failed'; end if;

 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 v_consent:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'PSEUDO-CI-0001','CONSENT-CI-01','v1','agreed','written');
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and instrument_id=v_instrument and instrument_version='1.0'
  and instrument_digest=v_digest and consent_decision='agreed';
 if v_count<>1 then raise exception 'Consent is not bound to exact fieldwork instrument'; end if;

 perform public.research_withdraw_participant_consent(
  v_vdc,v_consent,'future_and_existing_data_review','participant');
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and withdrawn_at is not null and withdrawal_scope='future_and_existing_data_review';
 if v_count<>1 then raise exception 'Withdrawal did not preserve original consent record'; end if;

 -- Re-consent is a new history record, never an overwrite of the withdrawn record.
 v_reconsent:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'PSEUDO-CI-0001','CONSENT-CI-01','v2','agreed','accessible_format');
 select count(*) into v_count from public.research_participant_consents
 where vdc_id=v_vdc and study_id=v_study and participant_ref='PSEUDO-CI-0001';
 if v_count<>2 then raise exception 'Re-consent did not create a distinct history record'; end if;
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and withdrawn_at is not null and consent_version='v1';
 if v_count<>1 then raise exception 'Original withdrawn consent history was overwritten'; end if;

 -- A second active agreement for the same pseudonymous participant is prohibited.
 begin
  perform public.research_record_participant_consent(
   v_vdc,v_study,v_auth,'PSEUDO-CI-0001','CONSENT-CI-01','v3','agreed','written');
  raise exception 'Duplicate active agreement was accepted';
 exception when unique_violation then null; end;

 -- Consent record and event history are append-only except one-way withdrawal.
 reset role;
 begin
  update public.research_participant_consents set consent_decision='declined' where id=v_reconsent;
  raise exception 'Consent decision mutation succeeded';
 exception when sqlstate '55000' then null; end;
 begin
  delete from public.research_participant_consents where id=v_consent;
  raise exception 'Consent history deletion succeeded';
 exception when sqlstate '55000' then null; end;
 begin
  delete from public.research_participant_consent_events where consent_id=v_consent;
  raise exception 'Consent event deletion succeeded';
 exception when sqlstate '55000' then null; end;

 -- Exact composite foreign keys prevent cross-VDC/study/version/digest substitution.
 select count(*) into v_count from pg_constraint
 where conname in ('research_fieldwork_instrument_exact_fk','research_consent_instrument_exact_fk')
  and contype='f';
 if v_count<>2 then raise exception 'Exact relational instrument foreign keys are missing'; end if;
 if to_regclass('public.research_responses') is not null
  or to_regclass('public.research_respondent_responses') is not null
  or to_regprocedure('public.research_submit_response(uuid,uuid,uuid,jsonb)') is not null then
  raise exception 'Respondent-response storage or submission endpoint must not exist'; end if;
end
$test$;
rollback;
