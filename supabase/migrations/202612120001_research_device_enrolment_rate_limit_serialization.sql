-- Serialize enrolment-start attempts per user and VDC before enforcing
-- the rolling challenge limit. Without this transaction lock, concurrent
-- requests can all observe the same count and exceed the configured limit.
begin;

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
 v_existing public.research_device_registrations%rowtype;
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_ENROLMENT_GATEWAY_ONLY';
 end if;
 if p_actor_user_id is null or p_vdc_id is null or p_study_id is null
  or p_authorization_id is null or p_assignment_id is null
  or p_nonce is null or octet_length(p_nonce)<>32
  or p_agreement_public_jwk is null or jsonb_typeof(p_agreement_public_jwk)<>'object'
  or p_signing_public_jwk is null or jsonb_typeof(p_signing_public_jwk)<>'object'
  or p_agreement_fingerprint is null or p_agreement_fingerprint !~ '^[0-9a-f]{64}$'
  or p_signing_fingerprint is null or p_signing_fingerprint !~ '^[0-9a-f]{64}$'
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
  join public.research_studies s on s.id=a.study_id and s.vdc_id=a.vdc_id
  join public.research_instruments i
   on i.id=f.instrument_id and i.vdc_id=f.vdc_id and i.study_id=f.study_id
    and i.instrument_version=f.instrument_version and i.content_digest=f.instrument_digest
  join public.user_accounts ua on ua.id=a.enumerator_user_id
  join public.members m on m.id=ua.member_id and m.user_id=ua.id
  where a.id=p_assignment_id and a.vdc_id=p_vdc_id and a.study_id=p_study_id
   and a.fieldwork_authorization_id=p_authorization_id
   and a.enumerator_user_id=p_actor_user_id and a.status='active'
   and current_date between a.assignment_start and a.assignment_end
   and f.status='authorized' and current_date between f.fieldwork_start and f.fieldwork_end
   and s.status in ('approved','active')
   and i.status='approved' and i.approved_by is not null and i.approved_by<>i.created_by
   and i.content_digest=public.research_instrument_content_digest(
    i.instrument_code,i.instrument_version,i.title,i.purpose,i.question_schema)
   and ua.account_status='active' and m.status='approved' and m.vdc_id=p_vdc_id
 ) then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_FIELDWORK_ASSIGNMENT_REQUIRED';
 end if;

 -- A transaction-scoped lock makes the count-and-insert limit atomic for
 -- this user/VDC pair. Hash collisions only serialize unrelated pairs; they
 -- cannot weaken the limit. The lock is released automatically at transaction end.
 perform pg_advisory_xact_lock(
  hashtextextended(p_actor_user_id::text || ':' || p_vdc_id::text, 0)
 );

 if (select count(*) from public.research_device_enrolment_challenges c
  where c.user_id=p_actor_user_id and c.vdc_id=p_vdc_id
   and c.created_at>now()-interval '1 hour')>=5 then
  raise exception using errcode='54000',message='DEVICE_ENROLMENT_RATE_LIMITED';
 end if;

 select d.* into v_existing
 from public.research_device_registrations d
 where d.vdc_id=p_vdc_id and d.user_id=p_actor_user_id
  and d.study_id=p_study_id and d.assignment_id=p_assignment_id
  and d.public_key_fingerprint=p_agreement_fingerprint
  and d.proof_signing_fingerprint=p_signing_fingerprint
 for update;

 if found then
  if v_existing.status<>'pending_proof' then
   raise exception using errcode='55000',message='DEVICE_KEY_ALREADY_REGISTERED';
  end if;
  v_device_id:=v_existing.id;
  update public.research_device_registrations
  set device_label=btrim(p_device_label),platform=p_platform,updated_at=now()
  where id=v_device_id;
 else
  if exists(
   select 1 from public.research_device_registrations d
   where d.vdc_id=p_vdc_id and d.user_id=p_actor_user_id
    and d.study_id=p_study_id and d.assignment_id=p_assignment_id
    and (d.public_key_fingerprint=p_agreement_fingerprint
      or d.proof_signing_fingerprint=p_signing_fingerprint)
  ) then
   raise exception using errcode='55000',message='DEVICE_KEY_ALREADY_REGISTERED';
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
 end if;

 if exists(
  select 1 from public.research_device_enrolment_challenges c
  where c.device_registration_id=v_device_id and c.consumed_at is null
   and c.expires_at>now()
 ) then
  raise exception using errcode='55000',message='DEVICE_ENROLMENT_CHALLENGE_ALREADY_ACTIVE';
 end if;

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

commit;
