-- Committed synthetic fixture for the two-session idempotency race test.
-- Runs only in the disposable PostgreSQL CI database.
begin;

insert into public.research_studies(id,vdc_id,study_code,title,purpose,status,created_by)
values(
 '33000000-0000-4000-8000-000000000016',
 '20000000-0000-4000-8000-000000000002',
 'RESP-CONC-016','Synthetic concurrency study',
 'Synthetic-only concurrent idempotency test.','approved',
 '10000000-0000-4000-8000-000000000001'
);

insert into public.research_instruments(
 id,vdc_id,study_id,instrument_code,instrument_version,title,purpose,question_schema,
 status,created_by,approved_by,approved_at,content_digest
) values(
 '34000000-0000-4000-8000-000000000016',
 '20000000-0000-4000-8000-000000000002',
 '33000000-0000-4000-8000-000000000016',
 'RESP-CONC-016','1.0','Synthetic concurrency questionnaire',
 'Synthetic questionnaire for the idempotency race test.',
 '[{"id":"q_households","label":"Households covered","type":"integer","required":true},{"id":"q_access","label":"Reliable water access","type":"boolean","required":true}]'::jsonb,
 'approved','10000000-0000-4000-8000-000000000001',
 '12000000-0000-4000-8000-000000000012',now(),
 public.research_instrument_content_digest(
  'RESP-CONC-016','1.0','Synthetic concurrency questionnaire',
  'Synthetic questionnaire for the idempotency race test.',
  '[{"id":"q_households","label":"Households covered","type":"integer","required":true},{"id":"q_access","label":"Reliable water access","type":"boolean","required":true}]'::jsonb
 )
);

insert into public.research_fieldwork_authorizations(
 id,vdc_id,study_id,instrument_id,instrument_version,instrument_digest,
 request_no,fieldwork_start,fieldwork_end,safeguards,status,requested_by,decided_by,decided_at
) values(
 '45000000-0000-4000-8000-000000000016',
 '20000000-0000-4000-8000-000000000002',
 '33000000-0000-4000-8000-000000000016',
 '34000000-0000-4000-8000-000000000016','1.0',
 (select content_digest from public.research_instruments where id='34000000-0000-4000-8000-000000000016'),
 'RESP-CONC-FW-016',current_date-1,current_date+5,
 jsonb_build_object(
  'ethics_clearance_ref','ETHICS-RESP-CONC-016',
  'consent_protocol_ref','CONSENT-RESP-CONC-016',
  'approved_instrument_ref','34000000-0000-4000-8000-000000000016',
  'enumerator_plan_ref','ENUM-RESP-CONC-016',
  'safety_plan_ref','SAFETY-RESP-CONC-016'
 ),
 'authorized','10000000-0000-4000-8000-000000000001',
 '12000000-0000-4000-8000-000000000012',now()
);

insert into auth.users(id) values('20000000-0000-4000-8000-000000000021')
on conflict do nothing;
insert into public.members(id,user_id,status,vdc_id)
values('c0000000-0000-4000-8000-000000000021',
 '20000000-0000-4000-8000-000000000021','approved',
 '20000000-0000-4000-8000-000000000002')
on conflict do nothing;
insert into public.user_accounts(id,member_id,account_status)
values('20000000-0000-4000-8000-000000000021',
 'c0000000-0000-4000-8000-000000000021','active')
on conflict(id) do nothing;

insert into public.member_role_assignments(id,member_id,role_id,vdc_id,is_active,start_date,end_date)
values('d0000000-0000-4000-8000-000000000021',
 'c0000000-0000-4000-8000-000000000021',
 'b0000000-0000-4000-8000-000000000014',
 '20000000-0000-4000-8000-000000000002',true,current_date,null)
on conflict do nothing;

insert into public.research_enumerator_assignments(
 id,vdc_id,study_id,fieldwork_authorization_id,enumerator_user_id,assigned_by,
 assignment_start,assignment_end,training_evidence_ref,safeguarding_check_ref,status
) values(
 '46000000-0000-4000-8000-000000000016',
 '20000000-0000-4000-8000-000000000002',
 '33000000-0000-4000-8000-000000000016',
 '45000000-0000-4000-8000-000000000016',
 '20000000-0000-4000-8000-000000000021',
 '10000000-0000-4000-8000-000000000001',
 current_date-1,current_date+5,'TRAINING-RESP-CONC-016','SAFEGUARD-RESP-CONC-016','active'
);

set role authenticated;
set request.jwt.claim.sub='20000000-0000-4000-8000-000000000021';
select public.research_record_participant_consent(
 '20000000-0000-4000-8000-000000000002',
 '33000000-0000-4000-8000-000000000016',
 '45000000-0000-4000-8000-000000000016',
 'RESP-CONCURRENCY-PARTICIPANT-001',
 'CONSENT-RESP-CONC-016','1.0','agreed','written'
);
reset role;

commit;
