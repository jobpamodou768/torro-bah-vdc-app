-- Runtime checks for Research session-bound device enforcement.
-- Uses only disposable CI fixture identities and synthetic records.
do $session_device_runtime$
declare
 v_user uuid := '10000000-0000-4000-8000-000000000001';
 v_vdc uuid := '20000000-0000-4000-8000-000000000002';
 v_other_vdc uuid := '21000000-0000-4000-8000-000000000021';
 v_session uuid := md5('research-test-session:'||'10000000-0000-4000-8000-000000000001')::uuid;
 v_device uuid;
begin
 select device_registration_id into v_device
 from public.research_device_session_bindings
 where user_id=v_user and vdc_id=v_vdc and session_id=v_session;
 if v_device is null then raise exception 'Synthetic active device binding fixture is missing'; end if;

 perform set_config('request.jwt.claim.sub',v_user::text,true);
 perform set_config('request.jwt.claim.role','authenticated',true);
 perform set_config('app.test_allowed_vdc',v_vdc::text,true);
 perform set_config('app.test_allowed_permissions','manage_research,collect_research',true);

 if not public.research_active_device_session(v_vdc) then
  raise exception 'Active Auth session and approved device were not accepted';
 end if;
 if public.research_active_device_session(v_other_vdc) then
  raise exception 'Device binding crossed a VDC boundary';
 end if;
 if not public.research_has_vdc_permission('manage_research',v_vdc) then
  raise exception 'Existing VDC permission was not preserved behind the device guard';
 end if;
 if public.research_has_vdc_permission('publish_research_statistics',v_vdc) then
  raise exception 'Device binding incorrectly granted an absent Research permission';
 end if;

 update public.research_device_registrations set status='suspended' where id=v_device;
 if public.research_active_device_session(v_vdc) then
  raise exception 'Suspended device retained Research access';
 end if;
 update public.research_device_registrations set status='active' where id=v_device;

 delete from auth.sessions where id=v_session;
 if public.research_active_device_session(v_vdc) then
  raise exception 'Deleted Auth session retained Research access';
 end if;
 insert into auth.sessions(id,user_id) values(v_session,v_user);
 if not public.research_active_device_session(v_vdc) then
  raise exception 'Restored synthetic Auth session did not restore valid device binding';
 end if;

 update public.research_device_registrations set status='revoked',
  revoked_by=v_user,revoked_at=now(),revocation_reason='Synthetic CI terminal revocation'
 where id=v_device;
 if public.research_active_device_session(v_vdc) then
  raise exception 'Revoked device retained Research access';
 end if;

 -- Restore the disposable fixture for the following independent CI scenarios.
 update public.research_device_registrations
 set status='active',revoked_by=null,revoked_at=null,revocation_reason=null
 where id=v_device;
 if not public.research_active_device_session(v_vdc) then
  raise exception 'Synthetic fixture was not restored after the revocation assertion';
 end if;
end
$session_device_runtime$;

select 'Research session/device binding runtime checks passed' as result;
