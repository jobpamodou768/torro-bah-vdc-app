-- Synthetic-only enumerator assignment, eligibility and consent enforcement tests.
begin;

insert into public.research_studies(id,vdc_id,study_code,title,purpose,status,created_by)
values ('30000000-0000-4000-8000-000000000041','20000000-0000-4000-8000-000000000002',
 'CONSENT-CI-01','Synthetic consent study','CI only approved study.','approved',
 '10000000-0000-4000-8000-000000000001')
on conflict(id) do nothing;

insert into public.research_fieldwork_authorizations(
 id,vdc_id,study_id,request_no,fieldwork_start,fieldwork_end,safeguards,status,requested_by,decided_by,decided_at
) values (
 '40000000-0000-4000-8000-000000000041',
 '20000000-0000-4000-8000-000000000002',
 '30000000-0000-4000-8000-000000000041',
 'CONSENT-FW-CI-01',current_date-1,current_date+1,
 jsonb_build_object('consent_protocol_ref','CONSENT-PROTOCOL-CI-01'),
 'authorized','10000000-0000-4000-8000-000000000001',
 '12000000-0000-4000-8000-000000000012',now()
) on conflict(id) do nothing;

insert into auth.users(id) values ('20000000-0000-4000-8000-000000000020')
on conflict do nothing;
insert into public.members(id,user_id,status,vdc_id)
values ('c0000000-0000-4000-8000-000000000020','20000000-0000-4000-8000-000000000020',
 'approved','20000000-0000-4000-8000-000000000002')
on conflict do nothing;
insert into public.user_accounts(id,member_id,account_status)
values ('20000000-0000-4000-8000-000000000020','c0000000-0000-4000-8000-000000000020','active')
on conflict(id) do nothing;

set local role authenticated;
do $test$
declare
 v_vdc uuid:='20000000-0000-4000-8000-000000000002';
 v_other uuid:='21000000-0000-4000-8000-000000000021';
 v_sg uuid:='10000000-0000-4000-8000-000000000001';
 v_enumerator uuid:='20000000-0000-4000-8000-000000000020';
 v_auditor uuid:='14000000-0000-4000-8000-000000000014';
 v_study uuid:='30000000-0000-4000-8000-000000000041';
 v_auth uuid:='40000000-0000-4000-8000-000000000041';
 v_assignment uuid;
 v_consent uuid;
 v_declined uuid;
 v_count integer;
begin
 -- Only the Secretary General may manage assignments.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_assignment:=public.research_manage_enumerator_assignment(
  v_vdc,v_study,v_auth,v_enumerator,current_date-1,current_date+1,
  'TRAINING-CERT-CI-01','SAFEGUARD-CHECK-CI-01','assign',null);
 select count(*) into v_count from public.research_enumerator_assignments
 where id=v_assignment and status='active' and enumerator_user_id=v_enumerator;
 if v_count<>1 then raise exception 'Enumerator assignment was not recorded'; end if;

 -- An account outside this VDC cannot be assigned to its fieldwork.
 begin
  perform public.research_manage_enumerator_assignment(
   v_vdc,v_study,v_auth,'18000000-0000-4000-8000-000000000018',
   current_date-1,current_date+1,'TRAINING-OTHER','SAFEGUARD-OTHER','assign',null);
  raise exception 'Cross-VDC account was assigned as enumerator';
 exception when insufficient_privilege then null;
 end;

 -- Assigned enumerator may record consent; participant identity remains pseudonymous.
 perform set_config('request.jwt.claim.sub',v_enumerator::text,true);
 select count(*) into v_count from public.research_fieldwork_authorizations where id=v_auth and vdc_id=v_vdc;
 if v_count<>1 then raise exception 'Assigned enumerator cannot read their own fieldwork safeguards'; end if;
 v_consent:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'PSEUDO-0001','CONSENT-PROTOCOL-CI-01','v1.0','agreed','written');
 v_declined:=public.research_record_participant_consent(
  v_vdc,v_study,v_auth,'PSEUDO-0002','CONSENT-PROTOCOL-CI-01','v1.0','declined','verbal');
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and consent_decision='agreed' and recorded_by=v_enumerator;
 if v_count<>1 then raise exception 'Affirmative consent was not recorded'; end if;
 select count(*) into v_count from public.research_participant_consents
 where id=v_declined and consent_decision='declined';
 if v_count<>1 then raise exception 'Declined consent was not retained'; end if;

 begin
  perform public.research_record_participant_consent(
   v_vdc,v_study,v_auth,'PSEUDO-0003','WRONG-PROTOCOL','v1.0','agreed','written');
  raise exception 'Mismatched consent protocol was accepted';
 exception when sqlstate '22023' then null;
 end;
 begin
  perform public.research_record_participant_consent(
   v_vdc,v_study,v_auth,'Name-Of-Participant','CONSENT-PROTOCOL-CI-01','v1.0','agreed','written');
  raise exception 'Non-pseudonymous invalid participant reference was accepted';
 exception when sqlstate '22023' then null;
 end;

 -- Withdrawal remains available to the assigned enumerator.
 perform public.research_withdraw_participant_consent(v_vdc,v_consent,'future_and_existing_data_review','participant');
 select count(*) into v_count from public.research_participant_consents
 where id=v_consent and withdrawn_at is not null
  and withdrawal_scope='future_and_existing_data_review' and withdrawal_channel='participant';
 if v_count<>1 then raise exception 'Participant withdrawal was not recorded'; end if;
 select count(*) into v_count from public.research_participant_consent_events
 where consent_id=v_consent and event_type='withdrawal_recorded';
 if v_count<>1 then raise exception 'Withdrawal audit event missing'; end if;
 begin
  perform public.research_withdraw_participant_consent(v_vdc,v_consent,'future_collection_only','participant');
  raise exception 'Duplicate withdrawal was accepted';
 exception when sqlstate '22023' then null;
 end;

 -- SG revokes the assignment; further consent recording must be denied.
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 perform public.research_manage_enumerator_assignment(
  v_vdc,v_study,v_assignment,null,null,null,null,null,'revoke','Assignment revoked for synthetic test.');
 perform set_config('request.jwt.claim.sub',v_enumerator::text,true);
 begin
  perform public.research_record_participant_consent(
   v_vdc,v_study,v_auth,'PSEUDO-0004','CONSENT-PROTOCOL-CI-01','v1.0','agreed','written');
  raise exception 'Revoked enumerator retained consent-recording access';
 exception when insufficient_privilege then null;
 end;

 -- Cross-VDC access and direct writes remain denied.
 begin
  perform public.research_record_participant_consent(
   v_other,v_study,v_auth,'PSEUDO-0005','CONSENT-PROTOCOL-CI-01','v1.0','agreed','written');
  raise exception 'Cross-VDC consent write was accepted';
 exception when insufficient_privilege then null;
 end;
 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 select count(*) into v_count from public.research_participant_consent_events where consent_id=v_consent;
 if v_count<>2 then raise exception 'Auditor cannot read consent audit history'; end if;
 select count(*) into v_count from public.research_enumerator_assignment_events where assignment_id=v_assignment;
 if v_count<>2 then raise exception 'Auditor cannot read enumerator assignment history'; end if;
 begin
  update public.research_participant_consents set consent_decision='agreed' where id=v_consent;
  raise exception 'Auditor directly changed a consent record';
 exception when insufficient_privilege then null;
 end;
 begin
  delete from public.research_participant_consent_events where consent_id=v_consent;
  raise exception 'Auditor deleted immutable consent history';
 exception when insufficient_privilege then null;
 end;
end
$test$;
rollback;
