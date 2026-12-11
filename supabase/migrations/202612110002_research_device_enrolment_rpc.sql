-- Device enrolment proof completion and independent approval/revocation RPCs.
-- The Edge gateway must verify the ECDSA proof before invoking the service-only
-- completion RPC. The database independently rechecks all stored bindings.
begin;

create or replace function public.research_complete_device_enrolment_proof(
 p_challenge_id uuid,
 p_actor_user_id uuid,
 p_nonce_sha256 bytea,
 p_signing_fingerprint text,
 p_agreement_fingerprint text,
 p_verification_reference text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_challenge public.research_device_enrolment_challenges%rowtype;
 v_device public.research_device_registrations%rowtype;
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_PROOF_GATEWAY_ONLY';
 end if;
 if p_actor_user_id is null or p_nonce_sha256 is null
  or octet_length(p_nonce_sha256)<>32
  or p_signing_fingerprint is null or p_agreement_fingerprint is null
  or p_verification_reference is null
  or p_signing_fingerprint !~ '^[0-9a-f]{64}$'
  or p_agreement_fingerprint !~ '^[0-9a-f]{64}$'
  or p_verification_reference !~ '^[0-9a-f]{64}$' then
  raise exception using errcode='22023',message='DEVICE_PROOF_INPUT_INVALID';
 end if;

 select * into v_challenge
 from public.research_device_enrolment_challenges c
 where c.id=p_challenge_id and c.user_id=p_actor_user_id
  and c.consumed_at is null and c.expires_at>now()
  and c.expires_at<=c.created_at+interval '5 minutes'
  and c.nonce_sha256=p_nonce_sha256
  and c.signing_fingerprint=p_signing_fingerprint
  and c.agreement_fingerprint=p_agreement_fingerprint
 for update;
 if not found or v_challenge.device_registration_id is null then
  raise exception using errcode='42501',message='DEVICE_ENROLMENT_CHALLENGE_INVALID';
 end if;

 select * into v_device
 from public.research_device_registrations d
 where d.id=v_challenge.device_registration_id
  and d.vdc_id=v_challenge.vdc_id and d.user_id=v_challenge.user_id
  and d.study_id=v_challenge.study_id and d.assignment_id=v_challenge.assignment_id
  and d.status='pending_proof'
  and d.proof_signing_fingerprint=p_signing_fingerprint
  and d.public_key_fingerprint=p_agreement_fingerprint
 for update;
 if not found then
  raise exception using errcode='42501',message='DEVICE_ENROLMENT_DEVICE_BINDING_INVALID';
 end if;

 if not exists(
  select 1 from public.research_enumerator_assignments a
  join public.research_fieldwork_authorizations f
   on f.id=a.fieldwork_authorization_id and f.vdc_id=a.vdc_id and f.study_id=a.study_id
  join public.user_accounts ua on ua.id=a.enumerator_user_id
  join public.members m on m.id=ua.member_id and m.user_id=ua.id
  where a.id=v_challenge.assignment_id and a.vdc_id=v_challenge.vdc_id
   and a.study_id=v_challenge.study_id and a.enumerator_user_id=p_actor_user_id
   and a.status='active' and current_date between a.assignment_start and a.assignment_end
   and f.id=v_device.fieldwork_authorization_id and f.status='authorized'
   and current_date between f.fieldwork_start and f.fieldwork_end
   and ua.account_status='active' and m.status='approved' and m.vdc_id=v_challenge.vdc_id
 ) then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_FIELDWORK_ASSIGNMENT_REQUIRED';
 end if;

 update public.research_device_registrations
 set status='pending_approval',proof_verified_at=now(),
  proof_verification_reference=p_verification_reference,updated_at=now()
 where id=v_device.id and status='pending_proof';

 update public.research_device_enrolment_challenges
 set consumed_at=now()
 where id=v_challenge.id and consumed_at is null;

 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,event_data
 ) values(
  v_device.vdc_id,v_device.id,p_actor_user_id,'proof_verified',
  jsonb_build_object('challenge_id',v_challenge.id,
   'signing_fingerprint',p_signing_fingerprint,
   'agreement_fingerprint',p_agreement_fingerprint,
   'verification_reference',p_verification_reference)
 );
 return v_device.id;
end;
$function$;
revoke all on function public.research_complete_device_enrolment_proof(uuid,uuid,bytea,text,text,text)
 from public,anon,authenticated;
grant execute on function public.research_complete_device_enrolment_proof(uuid,uuid,bytea,text,text,text)
 to service_role;

create or replace function public.research_start_device_enrolment(
 p_actor_user_id uuid,p_vdc_id uuid,p_study_id uuid,
 p_authorization_id uuid,p_assignment_id uuid,
 p_device_label text,p_platform text,
 p_agreement_public_jwk jsonb,p_agreement_fingerprint text,
 p_signing_public_jwk jsonb,p_signing_fingerprint text,
 p_nonce bytea,p_expires_at timestamptz
) returns table(device_id uuid,challenge_id uuid)
language plpgsql security definer set search_path=''
as $function$
declare
 v_device_id uuid;
 v_challenge_id uuid;
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_ENROLMENT_GATEWAY_ONLY';
 end if;
 if p_actor_user_id is null or p_vdc_id is null or p_study_id is null
  or p_authorization_id is null or p_assignment_id is null
  or p_nonce is null or octet_length(p_nonce)<>32
  or p_agreement_public_jwk is null or jsonb_typeof(p_agreement_public_jwk)<>'object'
  or p_signing_public_jwk is null or jsonb_typeof(p_signing_public_jwk)<>'object'
  or p_agreement_fingerprint is null or p_agreement_fingerprint !~ '^[0-9a-f]{64}
 p_vdc_id uuid,p_device_id uuid,p_decision text,p_reason text default null
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_device public.research_device_registrations%rowtype;
 v_event text;
begin
 if v_actor is null or not public.has_vdc_permission(
  'manage_research_enumerator_assignments',p_vdc_id
 ) then
  raise exception using errcode='42501',message='DEVICE_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_decision is null or p_decision not in ('approve','reject','revoke') then
  raise exception using errcode='22023',message='DEVICE_DECISION_INVALID';
 end if;
 if (p_decision in ('reject','revoke')
  and length(btrim(coalesce(p_reason,''))) not between 5 and 1000)
  or (p_decision='approve' and length(coalesce(p_reason,''))>1000) then
  raise exception using errcode='22023',message='DEVICE_DECISION_REASON_REQUIRED';
 end if;

 select * into v_device
 from public.research_device_registrations d
 where d.id=p_device_id and d.vdc_id=p_vdc_id
 for update;
 if not found then
  raise exception using errcode='22023',message='DEVICE_REGISTRATION_NOT_FOUND';
 end if;
 if v_device.user_id=v_actor then
  raise exception using errcode='42501',message='DEVICE_SELF_APPROVAL_NOT_ALLOWED';
 end if;

 if p_decision='approve' then
  if v_device.status<>'pending_approval' or v_device.proof_verified_at is null then
   raise exception using errcode='55000',message='VERIFIED_DEVICE_PROOF_REQUIRED_BEFORE_APPROVAL';
  end if;
  if not exists(
   select 1 from public.research_enumerator_assignments a
   join public.research_fieldwork_authorizations f
    on f.id=a.fieldwork_authorization_id and f.vdc_id=a.vdc_id and f.study_id=a.study_id
   where a.id=v_device.assignment_id and a.vdc_id=p_vdc_id
    and a.enumerator_user_id=v_device.user_id and a.study_id=v_device.study_id
    and a.status='active' and current_date between a.assignment_start and a.assignment_end
    and f.id=v_device.fieldwork_authorization_id and f.status='authorized'
    and current_date between f.fieldwork_start and f.fieldwork_end
  ) then
   raise exception using errcode='42501',message='ACTIVE_FIELDWORK_ASSIGNMENT_REQUIRED_FOR_DEVICE_APPROVAL';
  end if;
  update public.research_device_registrations
  set status='active',approved_by=v_actor,approved_at=now(),
   approval_reason=nullif(btrim(p_reason),''),updated_at=now()
  where id=p_device_id and vdc_id=p_vdc_id;
  v_event:='approval_granted';
 elsif p_decision='reject' then
  if v_device.status not in ('pending_proof','pending_approval') then
   raise exception using errcode='55000',message='DEVICE_NOT_PENDING_DECISION';
  end if;
  update public.research_device_registrations
  set status='rejected',approval_reason=btrim(p_reason),updated_at=now()
  where id=p_device_id and vdc_id=p_vdc_id;
  v_event:='approval_rejected';
 else
  if v_device.status<>'active' then
   raise exception using errcode='55000',message='ONLY_ACTIVE_DEVICE_CAN_BE_REVOKED';
  end if;
  update public.research_device_registrations
  set status='revoked',revoked_by=v_actor,revoked_at=now(),
   revocation_reason=btrim(p_reason),updated_at=now()
  where id=p_device_id and vdc_id=p_vdc_id;
  v_event:='device_revoked';
 end if;

 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,event_data
 ) values(
  p_vdc_id,p_device_id,v_actor,v_event,
  jsonb_build_object('decision',p_decision,'reason',nullif(btrim(coalesce(p_reason,'')),''))
 );
 return p_device_id;
end;
$function$;
revoke all on function public.research_decide_device_registration(uuid,uuid,text,text)
 from public,anon,authenticated;
grant execute on function public.research_decide_device_registration(uuid,uuid,text,text)
 to authenticated;

commit;

  or p_signing_fingerprint is null or p_signing_fingerprint !~ '^[0-9a-f]{64}
 p_vdc_id uuid,p_device_id uuid,p_decision text,p_reason text default null
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_device public.research_device_registrations%rowtype;
 v_event text;
begin
 if v_actor is null or not public.has_vdc_permission(
  'manage_research_enumerator_assignments',p_vdc_id
 ) then
  raise exception using errcode='42501',message='DEVICE_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_decision is null or p_decision not in ('approve','reject','revoke') then
  raise exception using errcode='22023',message='DEVICE_DECISION_INVALID';
 end if;
 if (p_decision in ('reject','revoke')
  and length(btrim(coalesce(p_reason,''))) not between 5 and 1000)
  or (p_decision='approve' and length(coalesce(p_reason,''))>1000) then
  raise exception using errcode='22023',message='DEVICE_DECISION_REASON_REQUIRED';
 end if;

 select * into v_device
 from public.research_device_registrations d
 where d.id=p_device_id and d.vdc_id=p_vdc_id
 for update;
 if not found then
  raise exception using errcode='22023',message='DEVICE_REGISTRATION_NOT_FOUND';
 end if;
 if v_device.user_id=v_actor then
  raise exception using errcode='42501',message='DEVICE_SELF_APPROVAL_NOT_ALLOWED';
 end if;

 if p_decision='approve' then
  if v_device.status<>'pending_approval' or v_device.proof_verified_at is null then
   raise exception using errcode='55000',message='VERIFIED_DEVICE_PROOF_REQUIRED_BEFORE_APPROVAL';
  end if;
  if not exists(
   select 1 from public.research_enumerator_assignments a
   join public.research_fieldwork_authorizations f
    on f.id=a.fieldwork_authorization_id and f.vdc_id=a.vdc_id and f.study_id=a.study_id
   where a.id=v_device.assignment_id and a.vdc_id=p_vdc_id
    and a.enumerator_user_id=v_device.user_id and a.study_id=v_device.study_id
    and a.status='active' and current_date between a.assignment_start and a.assignment_end
    and f.id=v_device.fieldwork_authorization_id and f.status='authorized'
    and current_date between f.fieldwork_start and f.fieldwork_end
  ) then
   raise exception using errcode='42501',message='ACTIVE_FIELDWORK_ASSIGNMENT_REQUIRED_FOR_DEVICE_APPROVAL';
  end if;
  update public.research_device_registrations
  set status='active',approved_by=v_actor,approved_at=now(),
   approval_reason=nullif(btrim(p_reason),''),updated_at=now()
  where id=p_device_id and vdc_id=p_vdc_id;
  v_event:='approval_granted';
 elsif p_decision='reject' then
  if v_device.status not in ('pending_proof','pending_approval') then
   raise exception using errcode='55000',message='DEVICE_NOT_PENDING_DECISION';
  end if;
  update public.research_device_registrations
  set status='rejected',approval_reason=btrim(p_reason),updated_at=now()
  where id=p_device_id and vdc_id=p_vdc_id;
  v_event:='approval_rejected';
 else
  if v_device.status<>'active' then
   raise exception using errcode='55000',message='ONLY_ACTIVE_DEVICE_CAN_BE_REVOKED';
  end if;
  update public.research_device_registrations
  set status='revoked',revoked_by=v_actor,revoked_at=now(),
   revocation_reason=btrim(p_reason),updated_at=now()
  where id=p_device_id and vdc_id=p_vdc_id;
  v_event:='device_revoked';
 end if;

 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,event_data
 ) values(
  p_vdc_id,p_device_id,v_actor,v_event,
  jsonb_build_object('decision',p_decision,'reason',nullif(btrim(coalesce(p_reason,'')),''))
 );
 return p_device_id;
end;
$function$;
revoke all on function public.research_decide_device_registration(uuid,uuid,text,text)
 from public,anon,authenticated;
grant execute on function public.research_decide_device_registration(uuid,uuid,text,text)
 to authenticated;

commit;

  or p_device_label is null or length(btrim(p_device_label)) not between 2 and 100
  or p_platform is null or p_platform not in ('pwa','android','ios','desktop','other')
  or p_expires_at is null or p_expires_at<=now()
  or p_expires_at>now()+interval '5 minutes' then
  raise exception using errcode='22023',message='DEVICE_ENROLMENT_INPUT_INVALID';
 end if;

 if not exists(
  select 1 from public.research_enumerator_assignments a
  join public.research_fieldwork_authorizations f
   on f.id=a.fieldwork_authorization_id and f.vdc_id=a.vdc_id and f.study_id=a.study_id
  join public.user_accounts ua on ua.id=a.enumerator_user_id
  join public.members m on m.id=ua.member_id and m.user_id=ua.id
  where a.id=p_assignment_id and a.vdc_id=p_vdc_id and a.study_id=p_study_id
   and a.fieldwork_authorization_id=p_authorization_id
   and a.enumerator_user_id=p_actor_user_id and a.status='active'
   and current_date between a.assignment_start and a.assignment_end
   and f.status='authorized' and current_date between f.fieldwork_start and f.fieldwork_end
   and ua.account_status='active' and m.status='approved' and m.vdc_id=p_vdc_id
 ) then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_FIELDWORK_ASSIGNMENT_REQUIRED';
 end if;

 insert into public.research_device_registrations(
  vdc_id,user_id,study_id,fieldwork_authorization_id,assignment_id,
  device_label,platform,key_algorithm,public_key_jwk,public_key_fingerprint,
  proof_algorithm,proof_signing_public_key_jwk,proof_signing_fingerprint,
  key_version,assurance_level,status
 ) values(
  p_vdc_id,p_actor_user_id,p_study_id,p_authorization_id,p_assignment_id,
  btrim(p_device_label),p_platform,'ECDH-P256',p_agreement_public_jwk,p_agreement_fingerprint,
  'ECDSA-P256-SHA256',p_signing_public_jwk,p_signing_fingerprint,
  1,'browser_non_hardware','pending_proof'
 ) returning id into v_device_id;

 insert into public.research_device_enrolment_challenges(
  vdc_id,user_id,study_id,assignment_id,device_registration_id,
  signing_fingerprint,agreement_fingerprint,nonce_sha256,expires_at
 ) values(
  p_vdc_id,p_actor_user_id,p_study_id,p_assignment_id,v_device_id,
  p_signing_fingerprint,p_agreement_fingerprint,extensions.digest(p_nonce,'sha256'),p_expires_at
 ) returning id into v_challenge_id;

 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,event_data
 ) values(
  p_vdc_id,v_device_id,p_actor_user_id,'registration_requested',
  jsonb_build_object('challenge_id',v_challenge_id,
   'signing_fingerprint',p_signing_fingerprint,
   'agreement_fingerprint',p_agreement_fingerprint)
 );

 return query select v_device_id,v_challenge_id;
end;
$function$;
revoke all on function public.research_start_device_enrolment(uuid,uuid,uuid,uuid,uuid,text,text,jsonb,text,jsonb,text,bytea,timestamptz)
 from public,anon,authenticated;
grant execute on function public.research_start_device_enrolment(uuid,uuid,uuid,uuid,uuid,text,text,jsonb,text,jsonb,text,bytea,timestamptz)
 to service_role;

create or replace function public.research_decide_device_registration(
 p_vdc_id uuid,p_device_id uuid,p_decision text,p_reason text default null
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_device public.research_device_registrations%rowtype;
 v_event text;
begin
 if v_actor is null or not public.has_vdc_permission(
  'manage_research_enumerator_assignments',p_vdc_id
 ) then
  raise exception using errcode='42501',message='DEVICE_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_decision is null or p_decision not in ('approve','reject','revoke') then
  raise exception using errcode='22023',message='DEVICE_DECISION_INVALID';
 end if;
 if (p_decision in ('reject','revoke')
  and length(btrim(coalesce(p_reason,''))) not between 5 and 1000)
  or (p_decision='approve' and length(coalesce(p_reason,''))>1000) then
  raise exception using errcode='22023',message='DEVICE_DECISION_REASON_REQUIRED';
 end if;

 select * into v_device
 from public.research_device_registrations d
 where d.id=p_device_id and d.vdc_id=p_vdc_id
 for update;
 if not found then
  raise exception using errcode='22023',message='DEVICE_REGISTRATION_NOT_FOUND';
 end if;
 if v_device.user_id=v_actor then
  raise exception using errcode='42501',message='DEVICE_SELF_APPROVAL_NOT_ALLOWED';
 end if;

 if p_decision='approve' then
  if v_device.status<>'pending_approval' or v_device.proof_verified_at is null then
   raise exception using errcode='55000',message='VERIFIED_DEVICE_PROOF_REQUIRED_BEFORE_APPROVAL';
  end if;
  if not exists(
   select 1 from public.research_enumerator_assignments a
   join public.research_fieldwork_authorizations f
    on f.id=a.fieldwork_authorization_id and f.vdc_id=a.vdc_id and f.study_id=a.study_id
   where a.id=v_device.assignment_id and a.vdc_id=p_vdc_id
    and a.enumerator_user_id=v_device.user_id and a.study_id=v_device.study_id
    and a.status='active' and current_date between a.assignment_start and a.assignment_end
    and f.id=v_device.fieldwork_authorization_id and f.status='authorized'
    and current_date between f.fieldwork_start and f.fieldwork_end
  ) then
   raise exception using errcode='42501',message='ACTIVE_FIELDWORK_ASSIGNMENT_REQUIRED_FOR_DEVICE_APPROVAL';
  end if;
  update public.research_device_registrations
  set status='active',approved_by=v_actor,approved_at=now(),
   approval_reason=nullif(btrim(p_reason),''),updated_at=now()
  where id=p_device_id and vdc_id=p_vdc_id;
  v_event:='approval_granted';
 elsif p_decision='reject' then
  if v_device.status not in ('pending_proof','pending_approval') then
   raise exception using errcode='55000',message='DEVICE_NOT_PENDING_DECISION';
  end if;
  update public.research_device_registrations
  set status='rejected',approval_reason=btrim(p_reason),updated_at=now()
  where id=p_device_id and vdc_id=p_vdc_id;
  v_event:='approval_rejected';
 else
  if v_device.status<>'active' then
   raise exception using errcode='55000',message='ONLY_ACTIVE_DEVICE_CAN_BE_REVOKED';
  end if;
  update public.research_device_registrations
  set status='revoked',revoked_by=v_actor,revoked_at=now(),
   revocation_reason=btrim(p_reason),updated_at=now()
  where id=p_device_id and vdc_id=p_vdc_id;
  v_event:='device_revoked';
 end if;

 insert into public.research_device_events(
  vdc_id,device_registration_id,actor_user_id,event_type,event_data
 ) values(
  p_vdc_id,p_device_id,v_actor,v_event,
  jsonb_build_object('decision',p_decision,'reason',nullif(btrim(coalesce(p_reason,'')),''))
 );
 return p_device_id;
end;
$function$;
revoke all on function public.research_decide_device_registration(uuid,uuid,text,text)
 from public,anon,authenticated;
grant execute on function public.research_decide_device_registration(uuid,uuid,text,text)
 to authenticated;

commit;
