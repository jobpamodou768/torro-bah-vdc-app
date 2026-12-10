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
 v_consent uuid; v_reconsent uuid; v_manager_consent uuid; v_no_grace_auth uuid; v_count integer; v_digest text; v_deadline timestamptz; v_question jsonb; v_denied boolean; v_function_def text; v_withdrawal_def text;
 v_schema jsonb:='[
  {"id":"water_source","label":"What is the household main water source?","type":"single_choice","required":true,"options":["piped","well","borehole"]},
  {"id":"reliable_access","label":"Is water reliably available?","type":"boolean","required":true},
  {"id":"income_band","label":"Which synthetic income band applies?","type":"single_choice","required":false,"allow_decline":true,"storage_class":"protected_encrypted","sensitivity_category":"financial","sensitivity_justification":"Income bands can reveal household financial circumstances.","risk_level":"high","options":["low","medium","high"]},
  {"id":"water_reliability_aggregate","label":"Is water service reliable overall?","type":"boolean","required":true,"allow_decline":true,"storage_class":"aggregate_only","sensitivity_category":"none","risk_level":"low","aggregation_justification":"Low-risk binary service indicator used only in grouped totals."}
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
 select question_schema->0 into v_question from public.research_instruments where id=v_instrument;
 if v_question->>'storage_class' is distinct from 'protected_encrypted'
  or v_question->>'sensitivity_category' is distinct from 'none'
  or v_question->>'allow_decline' is distinct from 'true'
  or v_question->>'risk_level' is distinct from 'moderate' then
  raise exception 'Unclassified questions were not safely normalised to protected encrypted storage'; end if;
 select count(*) into v_count from public.research_instruments
 where id=v_instrument and question_schema->2->>'sensitivity_category'='financial'
  and question_schema->3->>'storage_class'='aggregate_only';
 if v_count<>1 then raise exception 'Valid sensitive or aggregate-only classifications were not retained'; end if;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'REL-BAD-UNKNOWN-FIELD','1.0','Unknown schema field',
   'Unrecognised fields cannot smuggle unreviewed values into an instrument.',
   '[{"id":"safe_question","label":"What is the service status?","type":"boolean","required":false,"hidden_value":"unreviewed"}]'::jsonb);
  raise exception 'Unrecognised question schema field was accepted';
 exception when sqlstate '22023' then null;
 end;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'REL-BAD-AGG-TEXT','1.0','Bad aggregate text question',
   'Text answers must never be stored as aggregate-only.',
   '[{"id":"free_text","label":"What happened?","type":"text","required":false,"allow_decline":true,"storage_class":"aggregate_only","risk_level":"low","aggregation_justification":"This text should not qualify."}]'::jsonb);
  raise exception 'Aggregate-only free-text question was accepted';
 exception when sqlstate '22023' then null;
 end;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'REL-BAD-SENSITIVE-REQ','1.0','Required sensitive question',
   'Sensitive questions cannot be mandatory.',
   '[{"id":"health_flag","label":"Synthetic health status?","type":"boolean","required":true,"allow_decline":true,"storage_class":"protected_encrypted","sensitivity_category":"health","sensitivity_justification":"Health information is sensitive."}]'::jsonb);
  raise exception 'Required sensitive question was accepted';
 exception when sqlstate '22023' then null;
 end;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'REL-BAD-SENSITIVE-NO-REASON','1.0','Sensitive without rationale',
   'Sensitive questions require a documented justification.',
   '[{"id":"health_flag","label":"Synthetic health status?","type":"boolean","required":false,"allow_decline":true,"storage_class":"protected_encrypted","sensitivity_category":"health"}]'::jsonb);
  raise exception 'Sensitive question without a justification was accepted';
 exception when sqlstate '22023' then null;
 end;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'REL-BAD-SENSITIVE-NODECLINE','1.0','Sensitive cannot be declined',
   'Sensitive questions must always permit a participant to decline.',
   '[{"id":"health_flag","label":"Synthetic health status?","type":"boolean","required":false,"allow_decline":false,"storage_class":"protected_encrypted","sensitivity_category":"health","sensitivity_justification":"Health information is sensitive."}]'::jsonb);
  raise exception 'Sensitive question that disallows decline was accepted';
 exception when sqlstate '22023' then null;
 end;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'REL-BAD-SENSITIVE-AGG','1.0','Sensitive aggregate question',
   'Sensitive answers cannot be aggregate-only.',
   '[{"id":"health_flag","label":"Synthetic health status?","type":"boolean","required":false,"allow_decline":true,"storage_class":"aggregate_only","sensitivity_category":"health","sensitivity_justification":"Health information is sensitive.","risk_level":"low","aggregation_justification":"This cannot override sensitivity."}]'::jsonb);
  raise exception 'Sensitive aggregate-only question was accepted';
 exception when sqlstate '22023' then null;
 end;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'REL-BAD-AGG-RISK','1.0','High risk aggregate question',
   'Aggregate-only must be explicitly low risk.',
   '[{"id":"choice","label":"Select a synthetic category","type":"single_choice","required":false,"allow_decline":true,"storage_class":"aggregate_only","sensitivity_category":"none","risk_level":"high","aggregation_justification":"This is not low risk.","options":["a","b"]}]'::jsonb);
  raise exception 'High-risk aggregate-only question was accepted';
 exception when sqlstate '22023' then null;
 end;
 perform public.research_submit_instrument(v_vdc,v_instrument);
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_decide_instrument(v_vdc,v_instrument,'approve','Reviewed for synthetic CI.');
 select content_digest into v_digest from public.research_instruments where id=v_instrument;
 if v_digest is null or v_digest !~ '^[0-9a-f]{64}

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
 begin
  perform public.research_record_participant_consent(
   v_vdc,v_study,v_auth,'PSEUDO-CI-NULL-DECISION','CONSENT-CI-01','v1',null,'written');
  raise exception 'NULL consent decision was accepted';
 exception when sqlstate '22023' then null; end;
 begin
  perform public.research_record_participant_consent(
   v_vdc,v_study,v_auth,'PSEUDO-CI-NULL-METHOD','CONSENT-CI-01','v1','agreed',null);
  raise exception 'NULL consent method was accepted';
 exception when sqlstate '22023' then null; end;
 -- Consent capture must hold a shared lock on the exact assignment row.
 v_function_def:=pg_get_functiondef('public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text)'::regprocedure);
 if position('from public.research_enumerator_assignments a' in v_function_def)=0
  or position('for share' in v_function_def)=0 then
  raise exception 'Consent capture does not lock the enumerator assignment row'; end if;

 v_withdrawal_def:=pg_get_functiondef('public.research_withdraw_participant_consent(uuid,uuid,text,text)'::regprocedure);
 if position('from public.research_enumerator_assignments' in v_withdrawal_def)=0
  or position('from public.research_fieldwork_authorizations' in v_withdrawal_def)=0
  or position('for share' in v_withdrawal_def)=0
  or position('from public.research_enumerator_assignments' in v_withdrawal_def)>
     position('from public.research_fieldwork_authorizations' in v_withdrawal_def) then
  raise exception 'Consent withdrawal row-lock order is not assignment then authorization'; end if;

 -- An assignment that has not started cannot record consent.
 reset role;
 update public.research_enumerator_assignments set assignment_start=current_date+1 where id=v_assignment;
 set local role authenticated;
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 v_denied:=false;
 begin
  perform public.research_record_participant_consent(
   v_vdc,v_study,v_auth,'PSEUDO-CI-NOT-YET-ACTIVE','CONSENT-CI-01','v1','agreed','written');
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Not-yet-active assignment recorded consent'; end if;
 select count(*) into v_count from public.research_participant_consents
 where vdc_id=v_vdc and study_id=v_study and participant_ref='PSEUDO-CI-NOT-YET-ACTIVE';
 if v_count<>0 then raise exception 'Denied consent attempt persisted a record'; end if;
 reset role;
 update public.research_enumerator_assignments set assignment_start=current_date where id=v_assignment;
 set local role authenticated;
 perform set_config('request.jwt.claim.sub',v_enum::text,true);

 v_consent:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'PSEUDO-CI-0001','CONSENT-CI-01','v1','agreed','written');
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and instrument_id=v_instrument and instrument_version='1.0'
  and instrument_digest=v_digest and consent_decision='agreed';
 if v_count<>1 then raise exception 'Consent is not bound to exact fieldwork instrument'; end if;

 -- A VDC-scoped enumerator cannot capture or withdraw consent across VDC boundaries.
 v_denied:=false;
 begin
  perform public.research_record_participant_consent(
   v_other,v_study,v_auth,'PSEUDO-CI-CROSS-VDC','CONSENT-CI-01','v1','agreed','written');
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Cross-VDC consent capture was accepted'; end if;
 select count(*) into v_count from public.research_participant_consents
 where participant_ref='PSEUDO-CI-CROSS-VDC';
 if v_count<>0 then raise exception 'Cross-VDC consent attempt persisted a record'; end if;
 v_denied:=false;
 begin
  perform public.research_withdraw_participant_consent(
   v_other,v_consent,'future_collection_only','participant');
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Cross-VDC consent withdrawal was accepted'; end if;
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and withdrawn_at is null;
 if v_count<>1 then raise exception 'Cross-VDC withdrawal attempt changed the original consent'; end if;

 -- An enumerator cannot withdraw consent before their assignment start date.
 reset role;
 update public.research_enumerator_assignments
 set assignment_start=current_date+1 where id=v_assignment;
 set local role authenticated;
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 if public.has_vdc_permission('manage_research_enumerator_assignments',v_vdc) then
  raise exception 'Synthetic enumerator fixture unexpectedly has assignment-management permission';
 end if;
 v_denied:=false;
 begin
  perform public.research_withdraw_participant_consent(
   v_vdc,v_consent,'future_collection_only','participant');
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Not-yet-active enumerator assignment could withdraw consent'; end if;
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and withdrawn_at is null;
 if v_count<>1 then raise exception 'Not-yet-active assignment attempt changed consent history'; end if;
 reset role;
 update public.research_enumerator_assignments
 set assignment_start=current_date where id=v_assignment;
 set local role authenticated;

 -- Create a second synthetic consent so the VDC manager can demonstrate
 -- that participant withdrawal rights remain available after fieldwork closes.
 v_manager_consent:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'PSEUDO-CI-MANAGER-WITHDRAW','CONSENT-CI-01','v1','agreed','written');

 -- Revoke through the actual governance RPC, not a direct table update.
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_revoke_fieldwork(v_vdc,v_auth,'Synthetic CI fieldwork closure.');
 select count(*) into v_count from public.research_fieldwork_authorizations
 where id=v_auth and status='revoked' and revocation_reason='Synthetic CI fieldwork closure.';
 if v_count<>1 then raise exception 'Fieldwork revocation RPC did not revoke the authorization'; end if;
 select count(*) into v_count from public.research_fieldwork_authorization_events
 where authorization_id=v_auth and event_type='revoked';
 if v_count<>1 then raise exception 'Fieldwork revocation event was not recorded'; end if;

 -- Revoked authorization must block new consent capture and enumerator withdrawal.
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 v_denied:=false;
 begin
  perform public.research_record_participant_consent(
   v_vdc,v_study,v_auth,'PSEUDO-CI-REVOKED-AUTH','CONSENT-CI-01','v1','agreed','written');
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Revoked authorization accepted new consent capture'; end if;
 select count(*) into v_count from public.research_participant_consents
 where vdc_id=v_vdc and study_id=v_study and participant_ref='PSEUDO-CI-REVOKED-AUTH';
 if v_count<>0 then raise exception 'Revoked authorization attempt persisted a consent record'; end if;
 v_denied:=false;
 begin
  perform public.research_withdraw_participant_consent(
   v_vdc,v_consent,'future_collection_only','participant');
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Revoked fieldwork authorization allowed enumerator withdrawal'; end if;
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and withdrawn_at is null;
 if v_count<>1 then raise exception 'Revoked authorization attempt changed enumerator consent history'; end if;

 -- A designated VDC manager can still record participant withdrawal after
 -- fieldwork closure, preserving the participant's continuing rights.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 if not public.has_vdc_permission('manage_research_enumerator_assignments',v_vdc) then
  raise exception 'Synthetic Secretary General lacks the VDC withdrawal-management permission';
 end if;
 perform public.research_withdraw_participant_consent(
  v_vdc,v_manager_consent,'future_and_existing_data_review','participant');
 select count(*) into v_count from public.research_participant_consents
 where id=v_manager_consent and withdrawn_at is not null
  and withdrawal_scope='future_and_existing_data_review';
 if v_count<>1 then raise exception 'VDC manager could not preserve withdrawal rights after fieldwork closure'; end if;

 reset role;
 update public.research_fieldwork_authorizations set status='authorized' where id=v_auth;
 set local role authenticated;

 begin
  perform public.research_withdraw_participant_consent(v_vdc,v_consent,null,'participant');
  raise exception 'NULL withdrawal scope was accepted';
 exception when sqlstate '22023' then null; end;
 begin
  perform public.research_withdraw_participant_consent(v_vdc,v_consent,'future_collection_only',null);
  raise exception 'NULL withdrawal channel was accepted';
 exception when sqlstate '22023' then null; end;
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and withdrawn_at is null;
 if v_count<>1 then raise exception 'Invalid withdrawal attempt changed consent history'; end if;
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

 -- Instrument approval must be independent, explicit and reasoned on rejection.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_review_instrument:=public.research_create_instrument(v_vdc,v_study,'REL-INST-REVIEW-01','1.0',
  'Synthetic instrument approval negative tests','Test independent approval and rejection validation.',v_schema);
 perform public.research_submit_instrument(v_vdc,v_review_instrument);
 v_denied:=false;
 begin
  perform public.research_decide_instrument(v_vdc,v_review_instrument,'approve','Self approval must fail.');
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Instrument creator was able to approve their own instrument'; end if;
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 v_denied:=false;
 begin
  perform public.research_decide_instrument(v_vdc,v_review_instrument,'reject',null);
 exception when sqlstate '22023' then v_denied:=true;
 end;
 if not v_denied then raise exception 'Instrument rejection without a written reason was accepted'; end if;
 select count(*) into v_count from public.research_instruments
 where id=v_review_instrument and status='submitted';
 if v_count<>1 then raise exception 'Invalid rejection attempt changed instrument status'; end if;
 v_denied:=false;
 begin
  perform public.research_decide_instrument(v_vdc,v_review_instrument,null,'Missing decision');
 exception when sqlstate '22023' then v_denied:=true;
 end;
 if not v_denied then raise exception 'NULL instrument decision was accepted'; end if;
 select count(*) into v_count from public.research_instruments
 where id=v_review_instrument and status='submitted';
 if v_count<>1 then raise exception 'NULL decision changed instrument status'; end if;
 perform public.research_decide_instrument(v_vdc,v_review_instrument,'reject','Please revise the consent wording and safeguards.');
 select count(*) into v_count from public.research_instruments
 where id=v_review_instrument and status='rejected' and approval_note='Please revise the consent wording and safeguards.';
 if v_count<>1 then raise exception 'Valid instrument rejection was not recorded with its reason'; end if;
 select count(*) into v_count from public.research_instrument_events
 where instrument_id=v_review_instrument and event_type='instrument_rejected';
 if v_count<>1 then raise exception 'Instrument rejection event was not recorded'; end if;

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
 begin
  perform public.research_record_participant_consent(
   v_vdc,v_study,v_auth,'PSEUDO-CI-NULL-DECISION','CONSENT-CI-01','v1',null,'written');
  raise exception 'NULL consent decision was accepted';
 exception when sqlstate '22023' then null; end;
 begin
  perform public.research_record_participant_consent(
   v_vdc,v_study,v_auth,'PSEUDO-CI-NULL-METHOD','CONSENT-CI-01','v1','agreed',null);
  raise exception 'NULL consent method was accepted';
 exception when sqlstate '22023' then null; end;
 -- Consent capture must hold a shared lock on the exact assignment row.
 v_function_def:=pg_get_functiondef('public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text)'::regprocedure);
 if position('from public.research_enumerator_assignments a' in v_function_def)=0
  or position('for share' in v_function_def)=0 then
  raise exception 'Consent capture does not lock the enumerator assignment row'; end if;

 -- An assignment that has not started cannot record consent.
 reset role;
 update public.research_enumerator_assignments set assignment_start=current_date+1 where id=v_assignment;
 set local role authenticated;
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 v_denied:=false;
 begin
  perform public.research_record_participant_consent(
   v_vdc,v_study,v_auth,'PSEUDO-CI-NOT-YET-ACTIVE','CONSENT-CI-01','v1','agreed','written');
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Not-yet-active assignment recorded consent'; end if;
 select count(*) into v_count from public.research_participant_consents
 where vdc_id=v_vdc and study_id=v_study and participant_ref='PSEUDO-CI-NOT-YET-ACTIVE';
 if v_count<>0 then raise exception 'Denied consent attempt persisted a record'; end if;
 reset role;
 update public.research_enumerator_assignments set assignment_start=current_date where id=v_assignment;
 set local role authenticated;
 perform set_config('request.jwt.claim.sub',v_enum::text,true);

 v_consent:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'PSEUDO-CI-0001','CONSENT-CI-01','v1','agreed','written');
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and instrument_id=v_instrument and instrument_version='1.0'
  and instrument_digest=v_digest and consent_decision='agreed';
 if v_count<>1 then raise exception 'Consent is not bound to exact fieldwork instrument'; end if;

 -- An enumerator cannot withdraw consent before their assignment start date.
 reset role;
 update public.research_enumerator_assignments
 set assignment_start=current_date+1 where id=v_assignment;
 set local role authenticated;
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 if public.has_vdc_permission('manage_research_enumerator_assignments',v_vdc) then
  raise exception 'Synthetic enumerator fixture unexpectedly has assignment-management permission';
 end if;
 v_denied:=false;
 begin
  perform public.research_withdraw_participant_consent(
   v_vdc,v_consent,'future_collection_only','participant');
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Not-yet-active enumerator assignment could withdraw consent'; end if;
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and withdrawn_at is null;
 if v_count<>1 then raise exception 'Not-yet-active assignment attempt changed consent history'; end if;
 reset role;
 update public.research_enumerator_assignments
 set assignment_start=current_date where id=v_assignment;
 set local role authenticated;

 -- Create a second synthetic consent so the VDC manager can demonstrate
 -- that participant withdrawal rights remain available after fieldwork closes.
 v_manager_consent:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'PSEUDO-CI-MANAGER-WITHDRAW','CONSENT-CI-01','v1','agreed','written');

 -- Revoke through the actual governance RPC, not a direct table update.
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_revoke_fieldwork(v_vdc,v_auth,'Synthetic CI fieldwork closure.');
 select count(*) into v_count from public.research_fieldwork_authorizations
 where id=v_auth and status='revoked' and revocation_reason='Synthetic CI fieldwork closure.';
 if v_count<>1 then raise exception 'Fieldwork revocation RPC did not revoke the authorization'; end if;
 select count(*) into v_count from public.research_fieldwork_authorization_events
 where authorization_id=v_auth and event_type='revoked';
 if v_count<>1 then raise exception 'Fieldwork revocation event was not recorded'; end if;

 -- Revoked authorization must block new consent capture and enumerator withdrawal.
 perform set_config('request.jwt.claim.sub',v_enum::text,true);
 v_denied:=false;
 begin
  perform public.research_record_participant_consent(
   v_vdc,v_study,v_auth,'PSEUDO-CI-REVOKED-AUTH','CONSENT-CI-01','v1','agreed','written');
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Revoked authorization accepted new consent capture'; end if;
 select count(*) into v_count from public.research_participant_consents
 where vdc_id=v_vdc and study_id=v_study and participant_ref='PSEUDO-CI-REVOKED-AUTH';
 if v_count<>0 then raise exception 'Revoked authorization attempt persisted a consent record'; end if;
 v_denied:=false;
 begin
  perform public.research_withdraw_participant_consent(
   v_vdc,v_consent,'future_collection_only','participant');
 exception when insufficient_privilege then v_denied:=true;
 end;
 if not v_denied then raise exception 'Revoked fieldwork authorization allowed enumerator withdrawal'; end if;
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and withdrawn_at is null;
 if v_count<>1 then raise exception 'Revoked authorization attempt changed enumerator consent history'; end if;

 -- A designated VDC manager can still record participant withdrawal after
 -- fieldwork closure, preserving the participant's continuing rights.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 if not public.has_vdc_permission('manage_research_enumerator_assignments',v_vdc) then
  raise exception 'Synthetic Secretary General lacks the VDC withdrawal-management permission';
 end if;
 perform public.research_withdraw_participant_consent(
  v_vdc,v_manager_consent,'future_and_existing_data_review','participant');
 select count(*) into v_count from public.research_participant_consents
 where id=v_manager_consent and withdrawn_at is not null
  and withdrawal_scope='future_and_existing_data_review';
 if v_count<>1 then raise exception 'VDC manager could not preserve withdrawal rights after fieldwork closure'; end if;

 reset role;
 update public.research_fieldwork_authorizations set status='authorized' where id=v_auth;
 set local role authenticated;

 begin
  perform public.research_withdraw_participant_consent(v_vdc,v_consent,null,'participant');
  raise exception 'NULL withdrawal scope was accepted';
 exception when sqlstate '22023' then null; end;
 begin
  perform public.research_withdraw_participant_consent(v_vdc,v_consent,'future_collection_only',null);
  raise exception 'NULL withdrawal channel was accepted';
 exception when sqlstate '22023' then null; end;
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and withdrawn_at is null;
 if v_count<>1 then raise exception 'Invalid withdrawal attempt changed consent history'; end if;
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
