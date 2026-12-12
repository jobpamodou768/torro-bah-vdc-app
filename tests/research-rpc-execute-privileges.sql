-- Runtime EXECUTE ACL checks for Research project, fieldwork, instrument and consent RPCs.
-- Run after the complete synthetic Research project migration sequence.
do $acl$
declare
 v_signature text;
 v_function regprocedure;
 v_public_api text[] := array[
  'public.research_list_studies(uuid)',
  'public.research_create_study(uuid,text,text,text,text,date,date)',
  'public.research_approve_study(uuid,uuid)',
  'public.research_reject_study(uuid,uuid,text)',
  'public.research_request_fieldwork(uuid,uuid,text,date,date,jsonb)',
  'public.research_decide_fieldwork(uuid,uuid,boolean,text,timestamptz)',
  'public.research_revoke_fieldwork(uuid,uuid,text)',
  'public.research_manage_enumerator_assignment(uuid,uuid,uuid,uuid,date,date,text,text,text,text)',
  'public.research_create_instrument(uuid,uuid,text,text,text,text,jsonb)',
  'public.research_submit_instrument(uuid,uuid)',
  'public.research_decide_instrument(uuid,uuid,text,text)',
  'public.research_record_participant_consent(uuid,uuid,uuid,text,text,text,text,text)',
  'public.research_withdraw_participant_consent(uuid,uuid,text,text)',
  'public.research_decide_device_registration(uuid,uuid,text,text)',
  'public.research_decide_device_key_rotation(uuid,uuid,integer,text,text)'
 ];
 v_service_only text[] := array[
  'public.research_start_device_enrolment(uuid,uuid,uuid,uuid,uuid,text,text,jsonb,text,jsonb,text,bytea,timestamptz)',
  'public.research_complete_device_enrolment_proof(uuid,uuid,bytea,text,text,text)',
  'public.research_stage_device_key_rotation(uuid,uuid,integer,jsonb,text,jsonb,text,bytea,timestamptz)',
  'public.research_complete_device_key_rotation_proof(uuid,uuid,bytea,text,text,text)',
  'public.research_activate_device_key_rotation(uuid,uuid,integer,integer,text,bigint,text)'
 ];
 v_internal text[] := array[
  'public.research_reject_event_mutation()',
  'public.research_fieldwork_event_immutable()',
  'public.research_enumerator_assignment_event_immutable()',
  'public.research_instrument_event_immutable()',
  'public.research_validate_question_schema(jsonb)',
  'public.research_instrument_content_digest(text,text,text,text,jsonb)',
  'public.research_instrument_approved_content_immutable()',
  'public.research_consent_history_guard()',
  'public.research_device_history_immutable()',
  'public.research_bind_sync_challenge_key_version()',
  'public.research_seed_approved_device_key_version()',
  'public.research_retire_device_key_versions_on_revocation()',
  'public.research_device_key_version_immutable()'
 ];
begin
 foreach v_signature in array v_public_api loop
  v_function:=to_regprocedure(v_signature);
  if v_function is null then raise exception 'Expected Research RPC is missing: %',v_signature; end if;
  if has_function_privilege('anon',v_function,'EXECUTE') then
   raise exception 'Anonymous role can execute Research RPC: %',v_signature;
  end if;
  if not has_function_privilege('authenticated',v_function,'EXECUTE') then
   raise exception 'Authenticated role cannot execute Research RPC: %',v_signature;
  end if;
 end loop;
 foreach v_signature in array v_internal loop
  v_function:=to_regprocedure(v_signature);
  if v_function is null then raise exception 'Expected Research internal function is missing: %',v_signature; end if;
  if has_function_privilege('anon',v_function,'EXECUTE')
   or has_function_privilege('authenticated',v_function,'EXECUTE') then
   raise exception 'Trigger/helper function is directly executable by an API role: %',v_signature;
  end if;
 end loop;
 foreach v_signature in array v_service_only loop
  v_function:=to_regprocedure(v_signature);
  if v_function is null then raise exception 'Expected service-only device RPC is missing: %',v_signature; end if;
  if has_function_privilege('anon',v_function,'EXECUTE')
   or has_function_privilege('authenticated',v_function,'EXECUTE') then
   raise exception 'Untrusted API role can execute service-only device RPC: %',v_signature;
  end if;
  if not has_function_privilege('service_role',v_function,'EXECUTE') then
   raise exception 'Trusted service role cannot execute device gateway RPC: %',v_signature;
  end if;
 end loop;
end
$acl$;
