-- DRAFT ONLY — require an approved, active registered device for encrypted submissions.
-- The original implementation remains an internal SECURITY DEFINER helper. Authenticated
-- clients must use the device-bound entry point below; the legacy RPC is no longer callable.
begin;

revoke execute on function public.research_save_encrypted_response(uuid,integer,uuid,uuid,text,text,boolean,text,text)
 from public, anon, authenticated;

create or replace function public.research_save_encrypted_response_from_device(
 p_interview_id uuid,
 p_expected_revision integer,
 p_client_batch_id uuid,
 p_question_id uuid,
 p_ciphertext_base64 text,
 p_key_version text,
 p_device_registration_id uuid,
 p_sensitive_consent_confirmed boolean default false,
 p_consent_purpose text default null,
 p_consent_scope text default null
)
returns table(response_id uuid,new_revision integer)
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview_vdc uuid;
 v_device_id uuid;
begin
 if v_actor is null then
  raise exception using errcode='28000',message='AUTH_REQUIRED';
 end if;
 if p_device_registration_id is null then
  raise exception using errcode='22023',message='ACTIVE_RESEARCH_DEVICE_REQUIRED';
 end if;

 -- Resolve the interview tenant and bind it to the authenticated enumerator.
 select i.vdc_id into v_interview_vdc
 from public.research_interviews i
 where i.id=p_interview_id and i.enumerator_user_id=v_actor;
 if not found then
  raise exception using errcode='42501',message='INTERVIEW_NOT_ASSIGNED_TO_ACTOR';
 end if;

 -- Lock the device row for the duration of the write. A concurrent suspension or
 -- revocation must wait; all submissions beginning after that transition are denied.
 select d.id into v_device_id
 from public.research_device_registrations d
 join public.user_accounts ua on ua.id=d.user_id
 join public.members m on m.id=ua.member_id
 where d.id=p_device_registration_id
  and d.vdc_id=v_interview_vdc
  and d.user_id=v_actor
  and d.status='active'
  and ua.account_status='active'
  and m.user_id=ua.id
  and m.vdc_id=d.vdc_id
  and m.status='approved'
 for share of d;
 if not found then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_RESEARCH_DEVICE_REQUIRED';
 end if;

 -- Preserve the existing response validation, consent, assignment, revision and
 -- idempotency checks in the internal implementation.
 return query
 select * from public.research_save_encrypted_response(
  p_interview_id,p_expected_revision,p_client_batch_id,p_question_id,
  p_ciphertext_base64,p_key_version,p_sensitive_consent_confirmed,
  p_consent_purpose,p_consent_scope
 );
end;
$function$;

comment on function public.research_save_encrypted_response_from_device(uuid,integer,uuid,uuid,text,text,uuid,boolean,text,text) is
'Authenticated device-bound entry point for encrypted response submission. Requires an active device registration owned by the authenticated, active, approved VDC member. The internal legacy implementation is not directly executable by authenticated clients.';

revoke all on function public.research_save_encrypted_response_from_device(uuid,integer,uuid,uuid,text,text,uuid,boolean,text,text)
 from public, anon, authenticated;
grant execute on function public.research_save_encrypted_response_from_device(uuid,integer,uuid,uuid,text,text,uuid,boolean,text,text)
 to authenticated;

-- The older single-answer encrypted RPC is also an authenticated ciphertext-write path.
-- Close it and expose only its device-bound wrapper for the same reason.
revoke execute on function public.research_save_sensitive_response(uuid,uuid,text,text,text,text,boolean)
 from public, anon, authenticated;

create or replace function public.research_save_sensitive_response_from_device(
 p_interview_id uuid,
 p_question_id uuid,
 p_ciphertext_base64 text,
 p_key_version text,
 p_consent_purpose text,
 p_consent_scope text,
 p_consent_confirmed boolean,
 p_device_registration_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview_vdc uuid;
 v_device_id uuid;
 v_response_id uuid;
begin
 if v_actor is null then
  raise exception using errcode='28000',message='AUTH_REQUIRED';
 end if;
 if p_device_registration_id is null then
  raise exception using errcode='22023',message='ACTIVE_RESEARCH_DEVICE_REQUIRED';
 end if;

 select i.vdc_id into v_interview_vdc
 from public.research_interviews i
 where i.id=p_interview_id and i.enumerator_user_id=v_actor;
 if not found then
  raise exception using errcode='42501',message='INTERVIEW_NOT_ASSIGNED_TO_ACTOR';
 end if;

 select d.id into v_device_id
 from public.research_device_registrations d
 join public.user_accounts ua on ua.id=d.user_id
 join public.members m on m.id=ua.member_id
 where d.id=p_device_registration_id
  and d.vdc_id=v_interview_vdc
  and d.user_id=v_actor
  and d.status='active'
  and ua.account_status='active'
  and m.user_id=ua.id
  and m.vdc_id=d.vdc_id
  and m.status='approved'
 for share of d;
 if not found then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_RESEARCH_DEVICE_REQUIRED';
 end if;

 v_response_id := public.research_save_sensitive_response(
  p_interview_id,p_question_id,p_ciphertext_base64,p_key_version,
  p_consent_purpose,p_consent_scope,p_consent_confirmed
 );
 return v_response_id;
end;
$function$;

comment on function public.research_save_sensitive_response_from_device(uuid,uuid,text,text,text,text,boolean,uuid) is
'Device-bound authenticated entry point for encrypted answer submission. Requires an active device registration owned by the authenticated, active, approved VDC member.';

revoke all on function public.research_save_sensitive_response_from_device(uuid,uuid,text,text,text,text,boolean,uuid)
 from public, anon, authenticated;
grant execute on function public.research_save_sensitive_response_from_device(uuid,uuid,text,text,text,text,boolean,uuid)
 to authenticated;

commit;
