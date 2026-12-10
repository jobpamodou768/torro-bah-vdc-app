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
 v_consent uuid; v_reconsent uuid; v_no_grace_auth uuid; v_count integer; v_digest text; v_deadline timestamptz;
 v_schema jsonb:='[
  {"id":"water_source","label":"What is the household main water source?","type":"single_choice","required":true,"options":["piped","well","borehole"],"is_sensitive":false,"storage_classification":"aggregate_safe","allow_prefer_not_to_answer":true,"validation_rules":{}},
  {"id":"reliable_access","label":"Is water reliably available?","type":"boolean","required":true,"is_sensitive":false,"storage_classification":"aggregate_safe","allow_prefer_not_to_answer":true,"validation_rules":{}},
  {"id":"health_note","label":"Optional health-related access note","type":"text","required":false,"is_sensitive":true,"sensitivity_category":"health","sensitivity_reason":"Only when a separately approved study requires this information to plan safe service access.","storage_classification":"sensitive_encrypted","allow_prefer_not_to_answer":true,"validation_rules":{"max_length":500}}
 ]'::jsonb;
 v_safeguards jsonb; v_invalid_schema jsonb;
begin
 -- The current instrument schema must carry explicit privacy metadata before it can be approved.
 reset role;
 if not public.research_validate_question_schema(v_schema) then
  raise exception 'Valid classified question schema was rejected'; end if;
 v_invalid_schema:=jsonb_set(v_schema,'{2,required}','true'::jsonb);
 if public.research_validate_question_schema(v_invalid_schema) then
  raise exception 'Sensitive mandatory question was accepted'; end if;
 v_invalid_schema:=jsonb_set(v_schema,'{2,sensitivity_reason}','null'::jsonb);
 if public.research_validate_question_schema(v_invalid_schema) then
  raise exception 'Sensitive question without justification was accepted'; end if;
 v_invalid_schema:=jsonb_set(v_schema,'{2,allow_prefer_not_to_answer}','false'::jsonb);
 if public.research_validate_question_schema(v_invalid_schema) then
  raise exception 'Sensitive question without decline option was accepted'; end if;
 v_invalid_schema:=jsonb_set(v_schema,'{2,storage_classification}','"protected_encrypted"'::jsonb);
 if public.research_validate_question_schema(v_invalid_schema) then
  raise exception 'Sensitive question with weaker storage classification was accepted'; end if;
 v_invalid_schema:=jsonb_set(v_schema,'{0,options}','["Piped","piped"]'::jsonb);
 if public.research_validate_question_schema(v_invalid_schema) then
  raise exception 'Duplicate choice labels were accepted'; end if;
 v_invalid_schema:=jsonb_build_array(jsonb_build_object(
  'id','free_text','label','Describe the situation','type','text','required',false,
  'is_sensitive',false,'storage_classification','aggregate_safe',
  'allow_prefer_not_to_answer',true,'validation_rules','{}'::jsonb));
 if public.research_validate_question_schema(v_invalid_schema) then
  raise exception 'Free-text question was accepted as aggregate-safe'; end if;
 set local role authenticated;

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
 if v_digest is null or v_digest !~ '^[0-9a-f]{64}$' then
  raise exception 'Approved instrument content digest missing or invalid'; end if;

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
