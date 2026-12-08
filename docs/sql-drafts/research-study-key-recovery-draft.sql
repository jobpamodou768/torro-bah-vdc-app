-- DESIGN DRAFT ONLY — NOT A DEPLOYMENT MIGRATION.
-- Offline recovery-code escrow and replacement-device envelope registration.
-- The recovery code is generated client-side, shown once, and NEVER stored here.
-- This database stores only an AES-KW-wrapped study key. A lost recovery code
-- cannot be reconstructed by the server. Recovery requires the code plus an
-- authorised manager and a newly approved device.
begin;

create table public.research_study_key_recovery_envelopes (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 study_key_version_id uuid not null,
 recovery_envelope jsonb not null,
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 unique (study_key_version_id),
 foreign key (study_key_version_id,vdc_id,study_id)
  references public.research_study_key_versions(id,vdc_id,study_id) on delete restrict,
 check (jsonb_typeof(recovery_envelope)='object')
);

alter table public.research_study_key_recovery_envelopes enable row level security;
revoke all on public.research_study_key_recovery_envelopes from public,anon,authenticated;

alter table public.research_study_key_events
 drop constraint if exists research_study_key_events_event_type_check;
alter table public.research_study_key_events
 add constraint research_study_key_events_event_type_check
 check (event_type in (
  'key_version_registered','key_version_retired','key_version_revoked',
  'envelope_retrieved','recovery_envelope_registered',
  'recovery_envelope_retrieved','envelope_added'
 ));

create or replace function public.research_register_study_key_recovery_envelope(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_recovery_envelope jsonb
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RECOVERY_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if jsonb_typeof(p_recovery_envelope) is distinct from 'object' then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_FIELDS_INVALID';
 end if;
 if (select count(*) from jsonb_object_keys(p_recovery_envelope))<>6
  or not (p_recovery_envelope ?& array[
   'algorithm','keyAlgorithm','vdcId','studyId','keyVersion','wrappedStudyKey'
  ]) then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_FIELDS_INVALID';
 end if;
 if jsonb_typeof(p_recovery_envelope->'algorithm') is distinct from 'string'
  or jsonb_typeof(p_recovery_envelope->'keyAlgorithm') is distinct from 'string'
  or jsonb_typeof(p_recovery_envelope->'vdcId') is distinct from 'string'
  or jsonb_typeof(p_recovery_envelope->'studyId') is distinct from 'string'
  or jsonb_typeof(p_recovery_envelope->'keyVersion') is distinct from 'number'
  or jsonb_typeof(p_recovery_envelope->'wrappedStudyKey') is distinct from 'string'
  or octet_length(p_recovery_envelope::text)>2048 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_FIELD_TYPE_INVALID';
 end if;
 if p_recovery_envelope->>'algorithm'<>'AES-KW-256-RECOVERY-CODE-V1'
  or p_recovery_envelope->>'keyAlgorithm'<>'AES-GCM-256'
  or p_recovery_envelope->>'vdcId'<>p_vdc_id::text
  or p_recovery_envelope->>'studyId'<>p_study_id::text
  or (p_recovery_envelope->>'keyVersion')::integer<>p_key_version
  or coalesce(p_recovery_envelope->>'wrappedStudyKey','') !~ '^[A-Za-z0-9_-]{40,100}$' then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status='active'
 for update;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_VERSION_REQUIRED'; end if;
 insert into public.research_study_key_recovery_envelopes(
  vdc_id,study_id,study_key_version_id,recovery_envelope,created_by
 ) values (p_vdc_id,p_study_id,v_key.id,p_recovery_envelope,v_actor);
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'recovery_envelope_registered',
  jsonb_build_object('key_version',p_key_version)
 );
end;
$function$;

-- Recovery envelope retrieval is restricted to Research managers. The code
-- itself is not stored; a manager must also possess the offline recovery code.
create or replace function public.research_get_study_key_recovery_envelope(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
 v_envelope jsonb;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RECOVERY_ACCESS_NOT_AUTHORISED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='RECOVERABLE_STUDY_KEY_VERSION_NOT_FOUND'; end if;
 select e.recovery_envelope into v_envelope
 from public.research_study_key_recovery_envelopes e
 where e.study_key_version_id=v_key.id;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_RECOVERY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'recovery_envelope_retrieved',
  jsonb_build_object('key_version',p_key_version)
 );
 return v_envelope;
end;
$function$;

-- Add a replacement device's envelope for an existing non-revoked key version.
-- The client must first recover the key locally with the one-time recovery code.
create or replace function public.research_add_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_envelope jsonb
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
 v_device public.research_device_registrations%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RECIPIENT_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if jsonb_typeof(p_envelope) is distinct from 'object' then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
 end if;
 if (select count(*) from jsonb_object_keys(p_envelope))<>10
  or not (p_envelope ?& array[
   'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
   'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
   'hkdfSalt','wrappedStudyKey'
  ]) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
 end if;
 if jsonb_typeof(p_envelope->'recipientDeviceRegistrationId') is distinct from 'string'
  or jsonb_typeof(p_envelope->'recipientKeyFingerprint') is distinct from 'string'
  or jsonb_typeof(p_envelope->'algorithm') is distinct from 'string'
  or jsonb_typeof(p_envelope->'keyAlgorithm') is distinct from 'string'
  or jsonb_typeof(p_envelope->'vdcId') is distinct from 'string'
  or jsonb_typeof(p_envelope->'studyId') is distinct from 'string'
  or jsonb_typeof(p_envelope->'keyVersion') is distinct from 'number'
  or jsonb_typeof(p_envelope->'ephemeralPublicKeyJwk') is distinct from 'object'
  or jsonb_typeof(p_envelope->'hkdfSalt') is distinct from 'string'
  or jsonb_typeof(p_envelope->'wrappedStudyKey') is distinct from 'string'
  or octet_length(p_envelope::text)>4096 then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
 end if;
 if p_envelope->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
  or p_envelope->>'keyAlgorithm'<>'AES-GCM-256'
  or p_envelope->>'vdcId'<>p_vdc_id::text
  or p_envelope->>'studyId'<>p_study_id::text
  or (p_envelope->>'keyVersion')::integer<>p_key_version
  or p_envelope->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
  or p_envelope->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
  or coalesce(p_envelope->'ephemeralPublicKeyJwk'->>'x','') !~ '^[A-Za-z0-9_-]{43}$'
  or coalesce(p_envelope->'ephemeralPublicKeyJwk'->>'y','') !~ '^[A-Za-z0-9_-]{43}$'
  or p_envelope->'ephemeralPublicKeyJwk' ? 'd'
  or coalesce(p_envelope->>'hkdfSalt','') !~ '^[A-Za-z0-9_-]{43}$'
  or coalesce(p_envelope->>'wrappedStudyKey','') !~ '^[A-Za-z0-9_-]{40,100}$'
  or coalesce(p_envelope->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='RECOVERABLE_STUDY_KEY_VERSION_NOT_FOUND'; end if;
 select d.* into v_device
 from public.research_device_registrations d
 join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
 join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
 where d.id=(p_envelope->>'recipientDeviceRegistrationId')::uuid
  and d.vdc_id=p_vdc_id and d.status='active'
  and d.public_key_fingerprint=p_envelope->>'recipientKeyFingerprint'
  and exists (
   select 1 from public.research_assignments a
   where a.vdc_id=p_vdc_id and a.study_id=p_study_id
    and a.assigned_to=d.user_id and a.status='active'
    and (a.starts_at is null or a.starts_at<=now())
    and (a.ends_at is null or a.ends_at>=now())
  )
 for share of d,ua,m;
 if not found then
  raise exception using errcode='42501',message='STUDY_KEY_RECIPIENT_DEVICE_NOT_ACTIVE_OR_ASSIGNED';
 end if;
 insert into public.research_study_key_envelopes(
  vdc_id,study_id,study_key_version_id,device_registration_id,
  recipient_key_fingerprint,envelope
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_device.id,
  v_device.public_key_fingerprint,p_envelope
 );
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_added',
  jsonb_build_object('device_registration_id',v_device.id,'key_version',p_key_version)
 );
end;
$function$;

create trigger research_study_key_recovery_envelopes_immutable
 before update or delete on public.research_study_key_recovery_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_register_study_key_recovery_envelope(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_recovery_envelope(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_add_study_key_envelope(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_add_study_key_envelope(uuid,uuid,integer,jsonb)
 to authenticated;

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;

commit;
