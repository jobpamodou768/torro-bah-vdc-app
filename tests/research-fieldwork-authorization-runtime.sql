-- Fieldwork authorization gate acceptance tests. Synthetic data only; disposable CI database.
begin;

insert into public.permissions(permission_code,permission_name,description)
values
 ('request_research_fieldwork','Request Research Fieldwork','CI test'),
 ('authorize_research_fieldwork','Authorize Research Fieldwork','CI test')
on conflict(permission_code) do nothing;

insert into public.role_permissions(role_id,permission_id)
select 'b0000000-0000-4000-8000-000000000011'::uuid,p.id
from public.permissions p where p.permission_code='request_research_fieldwork'
on conflict do nothing;
insert into public.role_permissions(role_id,permission_id)
select 'b0000000-0000-4000-8000-000000000012'::uuid,p.id
from public.permissions p where p.permission_code='authorize_research_fieldwork'
on conflict do nothing;

insert into public.research_studies(id,vdc_id,study_code,title,purpose,status,created_by)
values
 ('30000000-0000-4000-8000-000000000031','20000000-0000-4000-8000-000000000002',
  'FW-APPROVED-01','Approved synthetic study','Synthetic approved project for CI fieldwork gate.','approved',
  '10000000-0000-4000-8000-000000000001'),
 ('30000000-0000-4000-8000-000000000032','21000000-0000-4000-8000-000000000021',
  'FW-OTHER-01','Other VDC synthetic study','Synthetic second VDC project.','approved',
  '18000000-0000-4000-8000-000000000018')
on conflict(id) do nothing;

set local role authenticated;
do $test$
declare
 v_vdc uuid:='20000000-0000-4000-8000-000000000002';
 v_other uuid:='21000000-0000-4000-8000-000000000021';
 v_sg uuid:='10000000-0000-4000-8000-000000000001';
 v_chair uuid:='12000000-0000-4000-8000-000000000012';
 v_auditor uuid:='14000000-0000-4000-8000-000000000014';
 v_dual_role uuid:='1a000000-0000-4000-8000-000000000020';
 v_self_request uuid;
 v_request uuid;
 v_count integer;
 v_safeguards jsonb:=jsonb_build_object(
  'ethics_clearance_ref','ETHICS-CI-001',
  'consent_protocol_ref','CONSENT-CI-001',
  'approved_instrument_ref','INSTRUMENT-CI-001',
  'enumerator_plan_ref','ENUMERATORS-CI-001',
  'safety_plan_ref','SAFETY-CI-001');
begin
 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 v_request:=public.research_request_fieldwork(v_vdc,
  '30000000-0000-4000-8000-000000000031','FW-REQ-001',
  current_date,current_date+7,v_safeguards);
 if v_request is null then raise exception 'Fieldwork request returned no identifier'; end if;
 select count(*) into v_count from public.research_fieldwork_authorizations
 where id=v_request and status='pending_review' and requested_by=v_sg;
 if v_count<>1 then raise exception 'Fieldwork request was not retained as pending'; end if;

 -- A synthetic account holding both roles must still be barred from deciding its own request.
 perform set_config('request.jwt.claim.sub',v_dual_role::text,true);
 v_self_request:=public.research_request_fieldwork(v_vdc,
  '30000000-0000-4000-8000-000000000031','FW-SELF-001',
  current_date,current_date+2,v_safeguards);
 begin
  perform public.research_decide_fieldwork(v_vdc,v_self_request,true,'Self authorization attempt');
  raise exception 'Requester approved their own fieldwork';
 exception when insufficient_privilege then null;
 end;

 perform set_config('request.jwt.claim.sub',v_chair::text,true);
 perform public.research_decide_fieldwork(v_vdc,v_request,true,'Independent Chairperson authorization for synthetic test.');
 select count(*) into v_count from public.research_fieldwork_authorizations
 where id=v_request and status='authorized' and decided_by=v_chair;
 if v_count<>1 then raise exception 'Independent fieldwork authorization not retained'; end if;
 select count(*) into v_count from public.research_fieldwork_authorization_events
 where authorization_id=v_request and event_type='authorized' and actor_user_id=v_chair;
 if v_count<>1 then raise exception 'Fieldwork authorization audit event missing'; end if;
 perform public.research_revoke_fieldwork(v_vdc,v_request,'Safety conditions changed; authorization withdrawn.');
 select count(*) into v_count from public.research_fieldwork_authorizations
 where id=v_request and status='revoked'
  and revocation_reason='Safety conditions changed; authorization withdrawn.';
 if v_count<>1 then raise exception 'Fieldwork revocation was not retained'; end if;
 select count(*) into v_count from public.research_fieldwork_authorization_events
 where authorization_id=v_request and event_type='revoked' and actor_user_id=v_chair;
 if v_count<>1 then raise exception 'Fieldwork revocation audit event missing'; end if;

 perform set_config('request.jwt.claim.sub',v_sg::text,true);
 begin
  perform public.research_request_fieldwork(v_vdc,
   '30000000-0000-4000-8000-000000000031','FW-BAD-001',
   current_date,current_date+1,'{}'::jsonb);
  raise exception 'Incomplete fieldwork safeguards were accepted';
 exception when sqlstate '22023' then null;
 end;
 begin
  perform public.research_request_fieldwork(v_vdc,
   '30000000-0000-4000-8000-000000000032','FW-CROSS-001',
   current_date,current_date+1,v_safeguards);
  raise exception 'Cross-VDC fieldwork request was accepted';
 exception when insufficient_privilege or sqlstate '22023' then null;
 end;

 perform set_config('request.jwt.claim.sub',v_auditor::text,true);
 select count(*) into v_count from public.research_fieldwork_authorizations where id=v_request;
 if v_count<>1 then raise exception 'Auditor cannot read fieldwork authorization'; end if;
 begin
  update public.research_fieldwork_authorizations set status='revoked' where id=v_request;
  raise exception 'Auditor directly changed authorization status';
 exception when insufficient_privilege then null;
 end;
 begin
  delete from public.research_fieldwork_authorization_events where authorization_id=v_request;
  raise exception 'Auditor deleted immutable fieldwork history';
 exception when insufficient_privilege then null;
 end;
end
$test$;
rollback;
