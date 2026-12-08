-- Test-only authenticated session/device fixtures for the disposable PostgreSQL harness.
-- Never copy this file into a hosted project or production migration.
create or replace function public.research_test_bind_active_device(p_user_id uuid,p_vdc_id uuid)
returns void language plpgsql
as $test$
declare
 v_session_id uuid := md5('research-test-session:'||p_user_id::text)::uuid;
 v_member_id uuid;
 v_device_id uuid;
 v_key text := repeat(md5('research-test-key:'||p_user_id::text||':'||p_vdc_id::text),2);
 v_jwk jsonb := jsonb_build_object('kty','EC','crv','P-256','x',repeat('A',43),'y',repeat('B',43));
begin
 insert into auth.users(id) values(p_user_id) on conflict do nothing;
 insert into auth.sessions(id,user_id) values(v_session_id,p_user_id) on conflict do nothing;

 select m.id into v_member_id
 from public.members m
 where m.user_id=p_user_id and m.vdc_id=p_vdc_id and m.status='approved'
 order by m.id limit 1;
 if v_member_id is null then
  v_member_id := md5('research-test-member:'||p_user_id::text||':'||p_vdc_id::text)::uuid;
  insert into public.members(id,full_name,status,user_id,vdc_id)
  values(v_member_id,'Synthetic Research test member','approved',p_user_id,p_vdc_id)
  on conflict(id) do nothing;
 end if;
 insert into public.user_accounts(id,member_id,account_status)
 values(p_user_id,v_member_id,'active')
 on conflict(id) do nothing;
 if not exists (
  select 1 from public.user_accounts ua join public.members m on m.id=ua.member_id
  where ua.id=p_user_id and ua.account_status='active'
   and m.user_id=p_user_id and m.vdc_id=p_vdc_id and m.status='approved'
 ) then
  return;
 end if;

 if exists (select 1 from public.research_device_session_bindings b
  where b.session_id=v_session_id and b.vdc_id=p_vdc_id) then
  return;
 end if;

 insert into public.research_device_registrations(
  vdc_id,user_id,device_label,platform,key_algorithm,public_key_jwk,public_key_fingerprint,
  proof_algorithm,proof_signing_public_key_jwk,proof_signing_fingerprint,
  assurance_level,status,proof_verified_at,approved_by,approved_at,approval_reason
 ) values (
  p_vdc_id,p_user_id,'Synthetic CI trusted device','pwa','ECDH-P256',v_jwk,v_key,
  'ECDSA-P256-SHA256',v_jwk,md5('research-test-proof:'||p_user_id::text||':'||p_vdc_id::text)||md5('proof:'||p_user_id::text||':'||p_vdc_id::text),
  'browser_non_hardware','active',now(),p_user_id,now(),'Disposable PostgreSQL test fixture'
 ) returning id into v_device_id;

 insert into public.research_device_session_bindings(vdc_id,user_id,device_registration_id,session_id)
 values(p_vdc_id,p_user_id,v_device_id,v_session_id);
end;
$test$;

insert into public.vdcs(id) values
 ('20000000-0000-4000-8000-000000000002'),
 ('21000000-0000-4000-8000-000000000021')
on conflict do nothing;

select public.research_test_bind_active_device('10000000-0000-4000-8000-000000000001','20000000-0000-4000-8000-000000000002');
select public.research_test_bind_active_device('11000000-0000-4000-8000-000000000011','20000000-0000-4000-8000-000000000002');
select public.research_test_bind_active_device('12000000-0000-4000-8000-000000000012','20000000-0000-4000-8000-000000000002');
select public.research_test_bind_active_device('13000000-0000-4000-8000-000000000013','20000000-0000-4000-8000-000000000002');
select public.research_test_bind_active_device('14000000-0000-4000-8000-000000000014','20000000-0000-4000-8000-000000000002');
select public.research_test_bind_active_device('15000000-0000-4000-8000-000000000015','20000000-0000-4000-8000-000000000002');
select public.research_test_bind_active_device('18000000-0000-4000-8000-000000000018','21000000-0000-4000-8000-000000000021');
