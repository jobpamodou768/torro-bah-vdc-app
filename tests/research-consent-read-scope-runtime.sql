-- Verify enumerator consent visibility is limited to their own records
-- and to current assignments and currently authorized fieldwork.
begin;

insert into public.permissions(permission_code,permission_name,description)
values ('manage_research_consent','Manage Research Consent','Synthetic CI permission')
on conflict(permission_code) do nothing;
insert into public.roles(id,role_code,is_active)
values ('b0000000-0000-4000-8000-000000000014','research_enumerator',true)
on conflict(id) do nothing;
insert into public.role_permissions(role_id,permission_id)
select 'b0000000-0000-4000-8000-000000000014'::uuid,p.id
from public.permissions p where p.permission_code='manage_research_consent'
on conflict do nothing;

insert into auth.users(id) values
 ('20000000-0000-4000-8000-000000000050'),
 ('20000000-0000-4000-8000-000000000051')
on conflict do nothing;
insert into public.members(id,user_id,status,vdc_id) values
 ('c0000000-0000-4000-8000-000000000050','20000000-0000-4000-8000-000000000050','approved','20000000-0000-4000-8000-000000000002'),
 ('c0000000-0000-4000-8000-000000000051','20000000-0000-4000-8000-000000000051','approved','20000000-0000-4000-8000-000000000002')
on conflict(id) do nothing;
insert into public.user_accounts(id,member_id,account_status) values
 ('20000000-0000-4000-8000-000000000050','c0000000-0000-4000-8000-000000000050','active'),
 ('20000000-0000-4000-8000-000000000051','c0000000-0000-4000-8000-000000000051','active')
on conflict(id) do nothing;
insert into public.member_role_assignments(id,member_id,role_id,vdc_id,is_active,start_date,end_date) values
 ('d0000000-0000-4000-8000-000000000050','c0000000-0000-4000-8000-000000000050','b0000000-0000-4000-8000-000000000014','20000000-0000-4000-8000-000000000002',true,current_date,null),
 ('d0000000-0000-4000-8000-000000000051','c0000000-0000-4000-8000-000000000051','b0000000-0000-4000-8000-000000000014','20000000-0000-4000-8000-000000000002',true,current_date,null)
on conflict(id) do nothing;

insert into public.research_studies(id,vdc_id,study_code,title,purpose,status,created_by)
values ('30000000-0000-4000-8000-000000000050','20000000-0000-4000-8000-000000000002',
 'CONSENT-SCOPE-CI','Synthetic consent scope study','Synthetic CI only.','approved',
 '10000000-0000-4000-8000-000000000001')
on conflict(id) do nothing;
insert into public.research_instruments(
 id,vdc_id,study_id,instrument_code,instrument_version,title,purpose,question_schema,
 status,created_by,approved_by,approved_at,content_digest
) values (
 '60000000-0000-4000-8000-000000000050','20000000-0000-4000-8000-000000000002',
 '30000000-0000-4000-8000-000000000050','CONSENT_SCOPE_050','v1',
 'Synthetic consent instrument','Synthetic-only instrument for RLS acceptance tests.',
 jsonb_build_array(jsonb_build_object('id','Q1','type','text','prompt','Synthetic question')),
 'approved','10000000-0000-4000-8000-000000000001',
 '12000000-0000-4000-8000-000000000012',now(),
 public.research_instrument_content_digest(
  'CONSENT_SCOPE_050','v1','Synthetic consent instrument',
  'Synthetic-only instrument for RLS acceptance tests.',
  jsonb_build_array(jsonb_build_object('id','Q1','type','text','prompt','Synthetic question')))
) on conflict(id) do nothing;

insert into public.research_fieldwork_authorizations(
 id,vdc_id,study_id,request_no,fieldwork_start,fieldwork_end,safeguards,status,
 requested_by,decided_by,decided_at,instrument_id,instrument_version,instrument_digest
) values
 ('40000000-0000-4000-8000-000000000050','20000000-0000-4000-8000-000000000002',
  '30000000-0000-4000-8000-000000000050','CONSENT-SCOPE-CURRENT',current_date-1,current_date+1,
  jsonb_build_object('consent_protocol_ref','CONSENT-SCOPE-PROTOCOL'),'authorized',
  '10000000-0000-4000-8000-000000000001','12000000-0000-4000-8000-000000000012',now(),
  '60000000-0000-4000-8000-000000000050','v1',
  public.research_instrument_content_digest('CONSENT_SCOPE_050','v1','Synthetic consent instrument','Synthetic-only instrument for RLS acceptance tests.',jsonb_build_array(jsonb_build_object('id','Q1','type','text','prompt','Synthetic question')))),
 ('40000000-0000-4000-8000-000000000051','20000000-0000-4000-8000-000000000002',
  '30000000-0000-4000-8000-000000000050','CONSENT-SCOPE-OLD',current_date-10,current_date-5,
  jsonb_build_object('consent_protocol_ref','CONSENT-SCOPE-PROTOCOL'),'revoked',
  '10000000-0000-4000-8000-000000000001','12000000-0000-4000-8000-000000000012',now(),
  '60000000-0000-4000-8000-000000000050','v1',
  public.research_instrument_content_digest('CONSENT_SCOPE_050','v1','Synthetic consent instrument','Synthetic-only instrument for RLS acceptance tests.',jsonb_build_array(jsonb_build_object('id','Q1','type','text','prompt','Synthetic question'))))
on conflict(id) do nothing;
insert into public.research_enumerator_assignments(
 id,vdc_id,study_id,fieldwork_authorization_id,enumerator_user_id,assigned_by,
 assignment_start,assignment_end,training_evidence_ref,safeguarding_check_ref,status
) values
 ('e0000000-0000-4000-8000-000000000050','20000000-0000-4000-8000-000000000002',
  '30000000-0000-4000-8000-000000000050','40000000-0000-4000-8000-000000000050',
  '20000000-0000-4000-8000-000000000050','10000000-0000-4000-8000-000000000001',
  current_date-1,current_date+1,'TRAINING-SCOPE-050','SAFEGUARD-SCOPE-050','active'),
 ('e0000000-0000-4000-8000-000000000051','20000000-0000-4000-8000-000000000002',
  '30000000-0000-4000-8000-000000000050','40000000-0000-4000-8000-000000000050',
  '20000000-0000-4000-8000-000000000051','10000000-0000-4000-8000-000000000001',
  current_date-1,current_date+1,'TRAINING-SCOPE-051','SAFEGUARD-SCOPE-051','active'),
 ('e0000000-0000-4000-8000-000000000052','20000000-0000-4000-8000-000000000002',
  '30000000-0000-4000-8000-000000000050','40000000-0000-4000-8000-000000000051',
  '20000000-0000-4000-8000-000000000050','10000000-0000-4000-8000-000000000001',
  current_date-10,current_date-5,'TRAINING-SCOPE-OLD','SAFEGUARD-SCOPE-OLD','active')
on conflict(id) do nothing;

-- Seed a historical consent record for the expired/revoked assignment.
insert into public.research_participant_consents(
 id,vdc_id,study_id,fieldwork_authorization_id,instrument_id,instrument_version,instrument_digest,
 participant_ref,consent_protocol_ref,consent_version,consent_decision,consent_method,recorded_by
) values (
 '50000000-0000-4000-8000-000000000052','20000000-0000-4000-8000-000000000002',
 '30000000-0000-4000-8000-000000000050','40000000-0000-4000-8000-000000000051',
 '60000000-0000-4000-8000-000000000050','v1',
 public.research_instrument_content_digest('CONSENT_SCOPE_050','v1','Synthetic consent instrument','Synthetic-only instrument for RLS acceptance tests.',jsonb_build_array(jsonb_build_object('id','Q1','type','text','prompt','Synthetic question'))),
 'PSEUDO-OLD-050','CONSENT-SCOPE-PROTOCOL','v1','agreed','written',
 '20000000-0000-4000-8000-000000000050'
) on conflict(id) do nothing;
insert into public.research_participant_consent_events(vdc_id,consent_id,actor_user_id,event_type,event_data)
values ('20000000-0000-4000-8000-000000000002','50000000-0000-4000-8000-000000000052',
 '20000000-0000-4000-8000-000000000050','consent_agreed','{}'::jsonb)
on conflict do nothing;

set local role authenticated;
do $test$
declare
 v_vdc uuid:='20000000-0000-4000-8000-000000000002';
 v_study uuid:='30000000-0000-4000-8000-000000000050';
 v_auth uuid:='40000000-0000-4000-8000-000000000050';
 v_consent uuid;
 v_second_consent uuid;
 v_count integer;
begin
 -- Enumerator A records two consent decisions under a current assignment.
 perform set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000050',true);
 v_consent:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'PSEUDO-CURRENT-050','CONSENT-SCOPE-PROTOCOL','v1','agreed','written');
 v_second_consent:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'PSEUDO-CURRENT-051','CONSENT-SCOPE-PROTOCOL','v1','agreed','written');
 select count(*) into v_count from public.research_participant_consents
 where id in (v_consent,v_second_consent);
 if v_count<>2 then raise exception 'Enumerator cannot read their own current consent records'; end if;
 select count(*) into v_count from public.research_participant_consents
 where id='50000000-0000-4000-8000-000000000052';
 if v_count<>0 then raise exception 'Enumerator can read consent tied to expired/revoked fieldwork'; end if;
 select count(*) into v_count from public.research_fieldwork_authorizations
 where id='40000000-0000-4000-8000-000000000051';
 if v_count<>0 then raise exception 'Enumerator can read expired/revoked fieldwork authorization'; end if;

 -- Enumerator B shares the fieldwork request but must not see A's participant register.
 perform set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000051',true);
 select count(*) into v_count from public.research_participant_consents
 where id in (v_consent,v_second_consent);
 if v_count<>0 then raise exception 'Enumerator can read another enumerator consent records'; end if;
 select count(*) into v_count from public.research_participant_consent_events
 where consent_id in (v_consent,v_second_consent);
 if v_count<>0 then raise exception 'Enumerator can read another enumerator consent events'; end if;
 begin
  perform public.research_withdraw_participant_consent(v_vdc,v_consent,'future_collection_only','participant');
  raise exception 'Enumerator withdrew another enumerator consent record';
 exception when insufficient_privilege then null;
 end;

 -- Enumerator A can withdraw their own consent and see its own audit history.
 perform set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000050',true);
 perform public.research_withdraw_participant_consent(v_vdc,v_consent,'future_collection_only','participant');
 select count(*) into v_count from public.research_participant_consent_events
 where consent_id=v_consent;
 if v_count<>2 then raise exception 'Enumerator cannot read own consent lifecycle events'; end if;

 -- Auditor retains VDC-wide audit visibility.
 perform set_config('request.jwt.claim.sub','14000000-0000-4000-8000-000000000014',true);
 select count(*) into v_count from public.research_participant_consents
 where id in (v_consent,v_second_consent,'50000000-0000-4000-8000-000000000052');
 if v_count<>3 then raise exception 'Auditor lost VDC-wide consent register visibility'; end if;
end
$test$;

-- Revoke fieldwork as the database owner, then prove the enumerator loses
-- consent and authorization reads and cannot withdraw the remaining consent.
reset role;
update public.research_fieldwork_authorizations set status='revoked'
where id='40000000-0000-4000-8000-000000000050';
set local role authenticated;
do $test$
declare v_count integer;
begin
 perform set_config('request.jwt.claim.sub','20000000-0000-4000-8000-000000000050',true);
 select count(*) into v_count from public.research_participant_consents
 where id='50000000-0000-4000-8000-000000000050';
 if v_count<>0 then raise exception 'Enumerator can read consent after fieldwork revocation'; end if;
 select count(*) into v_count from public.research_fieldwork_authorizations
 where id='40000000-0000-4000-8000-000000000050';
 if v_count<>0 then raise exception 'Enumerator can read authorization after revocation'; end if;
 begin
  perform public.research_withdraw_participant_consent(
   '20000000-0000-4000-8000-000000000002',
   '50000000-0000-4000-8000-000000000051',
   'future_collection_only','participant');
  raise exception 'Enumerator withdrew consent after fieldwork revocation';
 exception when insufficient_privilege then null;
 end;
end
$test$;

rollback;
