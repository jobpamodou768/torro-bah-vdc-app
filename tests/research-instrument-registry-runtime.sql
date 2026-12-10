-- Runtime tests for questionnaire versioning and independent instrument approval.
-- Synthetic fixture only; disposable PostgreSQL CI database.
begin;
 insert into public.role_permissions(role_id,permission_id)
 select 'b0000000-0000-4000-8000-000000000011'::uuid,id from public.permissions
 where permission_code='approve_research_instruments' on conflict do nothing;
set local role authenticated;
do $test$
declare
 v_vdc uuid:='20000000-0000-4000-8000-000000000002';
 v_other uuid:='21000000-0000-4000-8000-000000000021';
 v_sg uuid:='10000000-0000-4000-8000-000000000001';
 v_chair uuid:='12000000-0000-4000-8000-000000000012';
 v_auditor uuid:='14000000-0000-4000-8000-000000000014';
 v_study uuid; v_instrument uuid; v_count integer; v_invalid_schema jsonb;
 v_schema jsonb:='[
  {"id":"water_source","label":"What is the household\u0027s main water source?","type":"single_choice","required":true,"options":["piped","well","borehole"],"is_sensitive":false,"storage_classification":"aggregate_safe","allow_prefer_not_to_answer":true,"validation_rules":{}},
  {"id":"daily_cost","label":"What is the typical daily water cost?","type":"decimal","required":false,"is_sensitive":false,"storage_classification":"protected_encrypted","allow_prefer_not_to_answer":true,"validation_rules":{"min":0,"max":100000}},
  {"id":"reliable_access","label":"Is water reliably available?","type":"boolean","required":true,"is_sensitive":false,"storage_classification":"aggregate_safe","allow_prefer_not_to_answer":true,"validation_rules":{}}
 ]'::jsonb;
begin
 -- Validate the schema privacy rules directly as the disposable database owner.
 reset role;
 if not public.research_validate_question_schema(v_schema) then
  raise exception 'Valid question privacy schema was rejected'; end if;
 v_invalid_schema:=jsonb_set(v_schema,'{0,storage_classification}','"sensitive_encrypted"'::jsonb);
 if public.research_validate_question_schema(v_invalid_schema) then
  raise exception 'Non-sensitive question accepted sensitive-only classification'; end if;
 v_invalid_schema:=jsonb_set(v_schema,'{0,storage_classification}','"aggregate_safe"'::jsonb);
 v_invalid_schema:=jsonb_set(v_invalid_schema,'{0,type}','"text"'::jsonb);
 if public.research_validate_question_schema(v_invalid_schema) then
  raise exception 'Free-text question accepted aggregate-safe classification'; end if;
 v_invalid_schema:=jsonb_set(v_schema,'{0,options}','["Piped","piped"]'::jsonb);
 if public.research_validate_question_schema(v_invalid_schema) then
  raise exception 'Duplicate case-insensitive option labels were accepted'; end if;
 v_invalid_schema:=jsonb_set(v_schema,'{1,validation_rules}','{"min":10,"max":1}'::jsonb);
 if public.research_validate_question_schema(v_invalid_schema) then
  raise exception 'Inverted numeric validation bounds were accepted'; end if;
 set local role authenticated;
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_study:=public.research_create_study(v_vdc,'TB-INSTRUMENT-CI','Synthetic instrument approval study',
  'Synthetic study used to test the approved questionnaire registry and role separation.',null,null,null);

 -- Even a privileged direct SQL insert cannot bypass question privacy classification.
 reset role;
 begin
  insert into public.research_instruments(
   vdc_id,study_id,instrument_code,instrument_version,title,purpose,question_schema,status,created_by
  ) values (
   v_vdc,v_study,'TB-DIRECT-01','1.0','Invalid direct instrument',
   'Direct inserts must not bypass question-level privacy classification.',
   '[{"id":"q_old","label":"Legacy unclassified question","type":"text","required":true}]'::jsonb,
   'draft',v_sg
  );
  raise exception 'Direct instrument insert bypassed question privacy validation';
 exception when sqlstate '22023' then null;
 end;
 set local role authenticated;
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_approve_study(v_vdc,v_study);
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_instrument:=public.research_create_instrument(v_vdc,v_study,'TB-WATER-01','1.0',
  'Synthetic water access questionnaire','Collect non-identifying household water access indicators for testing.',v_schema);
 if v_instrument is null then raise exception 'Instrument creation returned no ID'; end if;
 select count(*) into v_count from public.research_instruments
 where id=v_instrument and vdc_id=v_vdc and status='draft' and created_by=v_sg;
 if v_count<>1 then raise exception 'Instrument draft was not saved correctly'; end if;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'TB-BAD-01','1.0','Invalid question type',
   'This invalid instrument must be rejected by schema validation.', '[{"id":"person_name","label":"What is the person name?","type":"person_name","required":true}]'::jsonb);
  raise exception 'Unsupported identifying question type was accepted';
 exception when sqlstate '22023' then null;
 end;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'TB-BAD-02','1.0','Invalid choice schema',
   'A choice question must provide at least two options.', '[{"id":"choice","label":"Choose one option","type":"single_choice","required":true,"options":["one"]}]'::jsonb);
  raise exception 'Choice question with only one option was accepted';
 exception when sqlstate '22023' then null;
 end;

 begin
  perform public.research_create_instrument(v_vdc,v_study,'TB-BAD-03','1.0','Missing question wording',
   'A question without readable wording must not be accepted.', '[{"id":"missing_label","type":"text","required":true}]'::jsonb);
  raise exception 'Question without readable wording was accepted';
 exception when sqlstate '22023' then null;
 end;
 perform public.research_submit_instrument(v_vdc,v_instrument);
 select count(*) into v_count from public.research_instruments where id=v_instrument and status='submitted';
 if v_count<>1 then raise exception 'Instrument submission did not persist'; end if;
 begin
  perform public.research_decide_instrument(v_vdc,v_instrument,'approve',null);
  raise exception 'Creator approved their own instrument';
 exception when insufficient_privilege then null;
 end;
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_decide_instrument(v_vdc,v_instrument,'approve','Reviewed against approved study protocol.');
 select count(*) into v_count from public.research_instruments
 where id=v_instrument and status='approved' and approved_by=v_chair and approved_at is not null;
 if v_count<>1 then raise exception 'Independent instrument approval was not retained'; end if;
 select count(*) into v_count from public.research_instrument_events
 where instrument_id=v_instrument and event_type in ('instrument_created','instrument_submitted','instrument_approved');
 if v_count<>3 then raise exception 'Instrument lifecycle events are incomplete'; end if;
 begin
  update public.research_instrument_events set event_data='{"tampered":true}'::jsonb where instrument_id=v_instrument;
  raise exception 'Instrument audit events were mutable';
 exception when sqlstate '55000' or insufficient_privilege then null;
 end;
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_instrument:=public.research_create_instrument(v_vdc,v_study,'TB-WATER-02','1.0',
  'Synthetic water access follow-up','Second synthetic instrument used to verify written rejection controls.',v_schema);
 perform public.research_submit_instrument(v_vdc,v_instrument);
 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 begin
  perform public.research_decide_instrument(v_vdc,v_instrument,'reject','no');
  raise exception 'Rejection without a sufficient written reason was accepted';
 exception when sqlstate '22023' then null;
 end;
 perform public.research_decide_instrument(v_vdc,v_instrument,'reject','Question wording needs further privacy review.');
 select count(*) into v_count from public.research_instruments
 where id=v_instrument and status='rejected' and approval_note='Question wording needs further privacy review.';
 if v_count<>1 then raise exception 'Written instrument rejection reason was not retained'; end if;
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 select count(*) into v_count from public.research_instruments where id=v_instrument;
 if v_count<>1 then raise exception 'Auditor cannot read instrument register'; end if;
 begin
  perform public.research_create_instrument(v_vdc,v_study,'TB-AUDIT-01','1.0','Auditor denied',
   'Auditor must remain read-only for questionnaire configuration.',v_schema);
  raise exception 'Auditor created an instrument';
 exception when insufficient_privilege then null;
 end;
 begin
  perform public.research_create_instrument(v_other,v_study,'TB-CROSS-01','1.0','Cross VDC denied',
   'Cross VDC instrument creation must be blocked.',v_schema);
  raise exception 'Cross-VDC instrument creation was allowed';
 exception when insufficient_privilege or foreign_key_violation then null;
 end;
 -- Instrument registry does not expose any respondent submission function.
 if to_regprocedure('public.research_submit_response(uuid,uuid,uuid,jsonb)') is not null then
  raise exception 'Respondent response submission must remain disabled at this stage';
 end if;
end
$test$;
rollback;
