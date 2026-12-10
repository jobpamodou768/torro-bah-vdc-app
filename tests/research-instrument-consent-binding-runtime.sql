-- Relational instrument binding and consent-history safeguards.
-- Synthetic fixtures only; runs after migrations 001-013 in disposable PostgreSQL.
begin;

insert into public.research_studies(id,vdc_id,study_code,title,purpose,status,created_by)
values (
 '33000000-0000-4000-8000-000000000014',
 '20000000-0000-4000-8000-000000000002',
 'BIND-CI-014','Instrument binding synthetic study',
 'Synthetic study to verify fieldwork instrument and consent-history relationships.',
 'approved','10000000-0000-4000-8000-000000000001'
) on conflict(id) do nothing;

insert into public.research_instruments(
 id,vdc_id,study_id,instrument_code,instrument_version,title,purpose,question_schema,
 status,created_by,approved_by,approved_at,content_digest
) values (
 '34000000-0000-4000-8000-000000000014',
 '20000000-0000-4000-8000-000000000002',
 '33000000-0000-4000-8000-000000000014',
 'BIND-CI-014','1.0','Synthetic approved instrument',
 'Synthetic instrument used only for relational binding tests.',
 '[{"id":"q_access","label":"Is water access reliable?","type":"boolean","required":true,"is_sensitive":false,"storage_classification":"aggregate_safe","allow_prefer_not_to_answer":true,"validation_rules":{}}]'::jsonb,
 'approved',
 '10000000-0000-4000-8000-000000000001',
 '12000000-0000-4000-8000-000000000012',
 now(),
 public.research_instrument_content_digest(
  'BIND-CI-014','1.0','Synthetic approved instrument',
  'Synthetic instrument used only for relational binding tests.',
  '[{"id":"q_access","label":"Is water access reliable?","type":"boolean","required":true,"is_sensitive":false,"storage_classification":"aggregate_safe","allow_prefer_not_to_answer":true,"validation_rules":{}}]'::jsonb
 )
) on conflict(id) do nothing;

insert into public.research_instruments(
 id,vdc_id,study_id,instrument_code,instrument_version,title,purpose,question_schema,
 status,created_by,content_digest
) values (
 '34000000-0000-4000-8000-000000000015',
 '20000000-0000-4000-8000-000000000002',
 '33000000-0000-4000-8000-000000000014',
 'BIND-DRAFT-15','1.0','Synthetic unapproved instrument',
 'This instrument remains a draft and cannot authorize fieldwork.',
 '[{"id":"q_draft","label":"Draft question only","type":"text","required":true,"is_sensitive":false,"storage_classification":"protected_encrypted","allow_prefer_not_to_answer":true,"validation_rules":{}}]'::jsonb,
 'draft',
 '10000000-0000-4000-8000-000000000001',
 public.research_instrument_content_digest(
  'BIND-DRAFT-15','1.0','Synthetic unapproved instrument',
  'This instrument remains a draft and cannot authorize fieldwork.',
  '[{"id":"q_draft","label":"Draft question only","type":"text","required":true,"is_sensitive":false,"storage_classification":"protected_encrypted","allow_prefer_not_to_answer":true,"validation_rules":{}}]'::jsonb
 )
) on conflict(id) do nothing;

-- The database itself must reject post-approval content mutation, even for a privileged SQL caller.
do $immutable$
begin
 begin
  update public.research_instruments set question_schema='[{"id":"q_changed","label":"Changed question","type":"text","required":true,"is_sensitive":false,"storage_classification":"protected_encrypted","allow_prefer_not_to_answer":true,"validation_rules":{}}]'::jsonb
  where id='34000000-0000-4000-8000-000000000014';
  raise exception 'Approved instrument schema mutation was allowed';
 exception when sqlstate '55000' then null;
 end;
end
$immutable$;

set local role authenticated;
do $test$
declare
 v_vdc uuid:='20000000-0000-4000-8000-000000000002';
 v_sg uuid:='10000000-0000-4000-8000-000000000001';
 v_chair uuid:='12000000-0000-4000-8000-000000000012';
 v_study uuid:='33000000-0000-4000-8000-000000000014';
 v_instrument uuid:='34000000-0000-4000-8000-000000000014';
 v_draft uuid:='34000000-0000-4000-8000-000000000015';
 v_auth uuid;
 v_consent1 uuid;
 v_consent2 uuid;
 v_count integer;
 v_safeguards jsonb;
begin
 v_safeguards:=jsonb_build_object(
  'ethics_clearance_ref','ETHICS-BIND-CI',
  'consent_protocol_ref','CONSENT-BIND-CI',
  'approved_instrument_ref',v_instrument::text,
  'enumerator_plan_ref','ENUMERATOR-BIND-CI',
  'safety_plan_ref','SAFETY-BIND-CI'
 );
 perform set_config('request.jwt.claim.sub',v_sg::text,true);

 -- Valid approved instrument is relationally captured with a server digest.
 v_auth:=public.research_request_fieldwork(
  v_vdc,v_study,'BIND-FW-014',current_date,current_date+5,v_safeguards
 );
 select count(*) into v_count from public.research_fieldwork_authorizations
 where id=v_auth and instrument_id=v_instrument
  and instrument_version='1.0'
  and instrument_digest=(select content_digest from public.research_instruments where id=v_instrument);
 if v_count<>1 then raise exception 'Fieldwork authorization did not persist exact instrument binding'; end if;

 -- Unknown and unapproved instrument references are rejected.
 begin
  perform public.research_request_fieldwork(v_vdc,v_study,'BIND-BAD-UUID',
   current_date,current_date+1,jsonb_set(v_safeguards,'{approved_instrument_ref}','"34000000-0000-4000-8000-000000000099"'::jsonb));
  raise exception 'Unknown instrument UUID was accepted';
 exception when sqlstate '22023' then null;
 end;
 begin
  perform public.research_request_fieldwork(v_vdc,v_study,'BIND-DRAFT-REJECT',
   current_date,current_date+1,jsonb_set(v_safeguards,'{approved_instrument_ref}',to_jsonb(v_draft::text)));
  raise exception 'Unapproved instrument was accepted';
 exception when sqlstate '22023' then null;
 end;
 begin
  perform public.research_request_fieldwork(v_vdc,v_study,'BIND-MALFORMED',
   current_date,current_date+1,jsonb_set(v_safeguards,'{approved_instrument_ref}','"NOT-A-UUID"'::jsonb));
  raise exception 'Malformed instrument reference was accepted';
 exception when sqlstate '22023' then null;
 end;

 -- Chairperson must independently authorize the request while its exact instrument remains approved.
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_decide_fieldwork(v_vdc,v_auth,true,'Independent fieldwork approval for synthetic CI test.');
 select count(*) into v_count from public.research_fieldwork_authorizations
 where id=v_auth and status='authorized' and instrument_id=v_instrument;
 if v_count<>1 then raise exception 'Fieldwork approval lost its instrument binding'; end if;

 -- Consent is tied to the exact approved instrument/version/digest from the authorization.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_consent1:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'BIND-PARTICIPANT-001','CONSENT-BIND-CI','1.0','agreed','written'
 );
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent1 and instrument_id=v_instrument
  and instrument_version='1.0'
  and instrument_digest=(select instrument_digest from public.research_fieldwork_authorizations where id=v_auth);
 if v_count<>1 then raise exception 'Consent does not reference the authorization instrument snapshot'; end if;

 -- A second active agreement cannot be inserted for the same pseudonymous participant.
 begin
  perform public.research_record_participant_consent(
   v_vdc,v_study,v_auth,'BIND-PARTICIPANT-001','CONSENT-BIND-CI','1.0','agreed','written'
  );
  raise exception 'Duplicate active consent was accepted';
 exception when unique_violation then null;
 end;

 -- Withdrawal is one-way; a subsequent re-consent is a new history row, never an overwrite.
 perform public.research_withdraw_participant_consent(
  v_vdc,v_consent1,'future_and_existing_data_review','participant'
 );
 v_consent2:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'BIND-PARTICIPANT-001','CONSENT-BIND-CI','2.0','agreed','accessible_format'
 );
 select count(*) into v_count from public.research_participant_consents
 where participant_ref='BIND-PARTICIPANT-001' and vdc_id=v_vdc and study_id=v_study;
 if v_count<>2 then raise exception 'Re-consent did not preserve the earlier consent row'; end if;
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent1 and withdrawn_at is not null and consent_version='1.0';
 if v_count<>1 then raise exception 'Earlier withdrawn consent history was changed'; end if;
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent2 and withdrawn_at is null and consent_version='2.0';
 if v_count<>1 then raise exception 'New re-consent was not recorded as a separate active event'; end if;

 -- Direct SQL cannot fabricate a withdrawal for invalid scope/channel or a declined decision.
 begin
  update public.research_participant_consents
  set withdrawn_at=now(),withdrawal_scope='invented_scope',withdrawal_channel='participant',updated_at=now()
  where id=v_consent2;
  raise exception 'Invalid withdrawal metadata was accepted';
 exception when sqlstate '55000' or insufficient_privilege then null;
 end;

 -- A consent binding with a missing digest must be rejected on insert.
 reset role;
 begin
  insert into public.research_participant_consents(
   vdc_id,study_id,fieldwork_authorization_id,instrument_id,instrument_version,instrument_digest,
   participant_ref,consent_protocol_ref,consent_version,consent_decision,consent_method,recorded_by
  ) select v_vdc,v_study,v_auth,v_instrument,'1.0',null,
   'BIND-PARTICIPANT-NULL-DIGEST','CONSENT-BIND-CI','1.0','declined','written',v_sg;
  raise exception 'Consent binding accepted a missing digest';
 exception when check_violation then null; end;
 set local role authenticated;

 -- A consent row cannot be edited or deleted to rewrite its historical decision.
 begin
  update public.research_participant_consents set consent_version='tampered' where id=v_consent1;
  raise exception 'Historical consent row was mutable';
 exception when sqlstate '55000' or insufficient_privilege then null;
 end;
 begin
  delete from public.research_participant_consents where id=v_consent1;
  raise exception 'Historical consent row was deletable';
 exception when sqlstate '55000' or insufficient_privilege then null;
 end;
 begin
  update public.research_participant_consent_events set event_data='{"tampered":true}'::jsonb where consent_id=v_consent1;
  raise exception 'Consent event history was mutable';
 exception when sqlstate '55000' or insufficient_privilege then null;
 end;
 reset role;

 -- There must still be no respondent-response table or submission RPC.
 if to_regclass('public.research_responses') is not null
  or to_regclass('public.research_response_answers') is not null
  or to_regprocedure('public.research_submit_response(uuid,uuid,uuid,jsonb)') is not null then
  raise exception 'Respondent response storage or submission path was created prematurely';
 end if;
end
$test$;
rollback;
