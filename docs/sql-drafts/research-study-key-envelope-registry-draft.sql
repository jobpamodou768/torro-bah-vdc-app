-- DESIGN DRAFT ONLY — NOT A DEPLOYMENT MIGRATION.
-- Server-authoritative registry for per-study, per-version encrypted key envelopes.
-- The study data key is generated on an authorised client and is never sent in
-- plaintext to this database. Only ECDH/HKDF/AES-KW envelopes are persisted.
-- Cached/offline keys cannot be remotely erased; revocation blocks future
-- envelope retrieval and sync, but cannot make a previously unlocked device
-- forget a key. Rotate keys after compromise and re-encrypt data as required.

begin;

create table public.research_study_key_versions (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 key_version integer not null check (key_version > 0),
 wrapping_algorithm text not null
  check (wrapping_algorithm='ECDH-P256-HKDF-SHA256-AES-KW-256'),
 data_key_algorithm text not null
  check (data_key_algorithm='AES-GCM-256'),
 recovery_envelope jsonb not null check (jsonb_typeof(recovery_envelope)='object'),
 status text not null default 'active'
  check (status in ('active','retired','revoked')),
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 retired_at timestamptz,
 revoked_at timestamptz,
 revoked_by uuid references auth.users(id) on delete restrict,
 revocation_reason text,
 unique (vdc_id,study_id,key_version),
 unique (id,vdc_id,study_id),
 foreign key (study_id,vdc_id)
  references public.research_studies(id,vdc_id) on delete restrict,
 check ((status<>'retired') or retired_at is not null),
 check ((status<>'revoked') or
  (revoked_at is not null and revoked_by is not null
   and nullif(btrim(coalesce(revocation_reason,'')),'') is not null))
);

create table public.research_study_key_envelopes (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 study_key_version_id uuid not null,
 device_registration_id uuid not null,
 recipient_key_fingerprint text not null
  check (recipient_key_fingerprint ~ '^[a-f0-9]{64}$'),
 envelope jsonb not null,
 created_at timestamptz not null default now(),
 unique (study_key_version_id,device_registration_id),
 foreign key (study_key_version_id,vdc_id,study_id)
  references public.research_study_key_versions(id,vdc_id,study_id) on delete restrict,
 foreign key (device_registration_id,vdc_id)
  references public.research_device_registrations(id,vdc_id) on delete restrict,
 check (jsonb_typeof(envelope)='object')
);

create table public.research_study_key_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 study_key_version_id uuid not null,
 actor_user_id uuid references auth.users(id) on delete restrict,
 event_type text not null check (event_type in
  ('key_version_registered','key_version_retired','key_version_revoked',
   'envelope_retrieved','recovery_envelope_retrieved','envelope_added')),
 details jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now(),
 foreign key (study_key_version_id,vdc_id,study_id)
  references public.research_study_key_versions(id,vdc_id,study_id) on delete restrict
);

create index research_study_key_envelopes_device_idx
 on public.research_study_key_envelopes(device_registration_id,study_key_version_id);
create index research_study_key_versions_study_idx
 on public.research_study_key_versions(vdc_id,study_id,key_version desc);
create unique index research_study_key_versions_one_active_idx
 on public.research_study_key_versions(vdc_id,study_id)
 where status='active';

alter table public.research_study_key_versions enable row level security;
alter table public.research_study_key_envelopes enable row level security;
alter table public.research_study_key_events enable row level security;
revoke all on public.research_study_key_versions from public,anon,authenticated;
revoke all on public.research_study_key_envelopes from public,anon,authenticated;
revoke all on public.research_study_key_events from public,anon,authenticated;

-- Register one immutable key version and its complete initial recipient set.
-- Called by an authenticated study manager; no raw study key is accepted.
create or replace function public.research_register_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_envelopes jsonb,
 p_recovery_envelope jsonb
)
returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key_id uuid;
 v_item jsonb;
 v_device public.research_device_registrations%rowtype;
 v_old_key record;
 v_count integer := 0;
 v_latest_version integer;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_key_version is null or p_key_version<1
  or jsonb_typeof(p_envelopes) is distinct from 'array' then
  raise exception using errcode='22023',message='STUDY_KEY_INPUT_INVALID';
 end if;
 if jsonb_array_length(p_envelopes)<1 or jsonb_array_length(p_envelopes)>100 then
  raise exception using errcode='22023',message='STUDY_KEY_INPUT_INVALID';
 end if;
 if p_recovery_envelope is null
  or jsonb_typeof(p_recovery_envelope) is distinct from 'object' then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 if (select count(*) from jsonb_object_keys(p_recovery_envelope))<>6
  or not (p_recovery_envelope ?& array[
   'algorithm','keyAlgorithm','vdcId','studyId','keyVersion','wrappedStudyKey'
  ]) then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 if jsonb_typeof(p_recovery_envelope->'algorithm') is distinct from 'string'
  or jsonb_typeof(p_recovery_envelope->'keyAlgorithm') is distinct from 'string'
  or jsonb_typeof(p_recovery_envelope->'vdcId') is distinct from 'string'
  or jsonb_typeof(p_recovery_envelope->'studyId') is distinct from 'string'
  or jsonb_typeof(p_recovery_envelope->'keyVersion') is distinct from 'number'
  or jsonb_typeof(p_recovery_envelope->'wrappedStudyKey') is distinct from 'string'
  or octet_length(p_recovery_envelope::text)>2048
  or p_recovery_envelope->>'algorithm' is distinct from 'AES-KW-256-RECOVERY-CODE-V1'
  or p_recovery_envelope->>'keyAlgorithm' is distinct from 'AES-GCM-256'
  or p_recovery_envelope->>'vdcId' is distinct from p_vdc_id::text
  or p_recovery_envelope->>'studyId' is distinct from p_study_id::text
  or (p_recovery_envelope->>'keyVersion')::integer<>p_key_version
  or length(coalesce(p_recovery_envelope->>'wrappedStudyKey',''))<40 or length(coalesce(p_recovery_envelope->>'wrappedStudyKey',''))>100 or translate(coalesce(p_recovery_envelope->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'' then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,
  recovery_envelope,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',
  p_recovery_envelope,v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;


create or replace function public.research_get_study_key_recovery_envelope(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RECOVERY_ACCESS_NOT_AUTHORISED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then
  raise exception using errcode='P0002',message='RECOVERABLE_STUDY_KEY_VERSION_NOT_FOUND';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'recovery_envelope_retrieved',
  jsonb_build_object('key_version',p_key_version)
 );
 return v_key.recovery_envelope;
end;
$function$;


-- Add a recovered key envelope for a replacement or newly approved device.
-- The caller must have recovered the existing study key locally; the database
-- never receives plaintext key bytes or the recovery code.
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
 if p_envelope->>'algorithm' is distinct from 'ECDH-P256-HKDF-SHA256-AES-KW-256'
  or p_envelope->>'keyAlgorithm' is distinct from 'AES-GCM-256'
  or p_envelope->>'vdcId' is distinct from p_vdc_id::text
  or p_envelope->>'studyId' is distinct from p_study_id::text
  or (p_envelope->>'keyVersion')::integer<>p_key_version
  or p_envelope->'ephemeralPublicKeyJwk'->>'kty' is distinct from 'EC'
  or p_envelope->'ephemeralPublicKeyJwk'->>'crv' is distinct from 'P-256'
  or coalesce(p_envelope->'ephemeralPublicKeyJwk'->>'x','') !~ '^[-A-Za-z0-9_]{43}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_add_study_key_envelope(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_add_study_key_envelope(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or coalesce(p_envelope->'ephemeralPublicKeyJwk'->>'y','') !~ '^[-A-Za-z0-9_]{43}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or p_envelope->'ephemeralPublicKeyJwk' ? 'd'
  or coalesce(p_envelope->>'hkdfSalt','') !~ '^[-A-Za-z0-9_]{43}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or coalesce(p_envelope->>'wrappedStudyKey','') !~ '^[-A-Za-z0-9_]{40,100}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or coalesce(p_envelope->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then
  raise exception using errcode='P0002',message='RECOVERABLE_STUDY_KEY_VERSION_NOT_FOUND';
 end if;
 select d.* into v_device
 from public.research_device_registrations d
 join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
 join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
 where d.id=(p_envelope->>'recipientDeviceRegistrationId')::uuid
  and d.vdc_id=p_vdc_id and d.status='active'
  and d.key_algorithm='ECDH-P256'
  and d.public_key_jwk->>'kty'='EC'
  and d.public_key_jwk->>'crv'='P-256'
  and not (d.public_key_jwk ? 'd')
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
  p_vdc_id,p_study_id,v_key.id,v_device.id,v_device.public_key_fingerprint,p_envelope
 );
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_added',
  jsonb_build_object('device_registration_id',v_device.id,'key_version',p_key_version)
 );
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,
  recovery_envelope,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',
  p_recovery_envelope,v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;


create or replace function public.research_get_study_key_recovery_envelope(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RECOVERY_ACCESS_NOT_AUTHORISED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then
  raise exception using errcode='P0002',message='RECOVERABLE_STUDY_KEY_VERSION_NOT_FOUND';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'recovery_envelope_retrieved',
  jsonb_build_object('key_version',p_key_version)
 );
 return v_key.recovery_envelope;
end;
$function$;


-- Add a recovered key envelope for a replacement or newly approved device.
-- The caller must have recovered the existing study key locally; the database
-- never receives plaintext key bytes or the recovery code.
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
 if p_envelope->>'algorithm' is distinct from 'ECDH-P256-HKDF-SHA256-AES-KW-256'
  or p_envelope->>'keyAlgorithm' is distinct from 'AES-GCM-256'
  or p_envelope->>'vdcId' is distinct from p_vdc_id::text
  or p_envelope->>'studyId' is distinct from p_study_id::text
  or (p_envelope->>'keyVersion')::integer<>p_key_version
  or p_envelope->'ephemeralPublicKeyJwk'->>'kty' is distinct from 'EC'
  or p_envelope->'ephemeralPublicKeyJwk'->>'crv' is distinct from 'P-256'
  or coalesce(p_envelope->'ephemeralPublicKeyJwk'->>'x','') !~ '^[-A-Za-z0-9_]{43}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_add_study_key_envelope(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_add_study_key_envelope(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or coalesce(p_envelope->'ephemeralPublicKeyJwk'->>'y','') !~ '^[-A-Za-z0-9_]{43}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or p_envelope->'ephemeralPublicKeyJwk' ? 'd'
  or coalesce(p_envelope->>'hkdfSalt','') !~ '^[-A-Za-z0-9_]{43}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or coalesce(p_envelope->>'wrappedStudyKey','') !~ '^[-A-Za-z0-9_]{40,100}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or coalesce(p_envelope->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then
  raise exception using errcode='P0002',message='RECOVERABLE_STUDY_KEY_VERSION_NOT_FOUND';
 end if;
 select d.* into v_device
 from public.research_device_registrations d
 join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
 join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
 where d.id=(p_envelope->>'recipientDeviceRegistrationId')::uuid
  and d.vdc_id=p_vdc_id and d.status='active'
  and d.key_algorithm='ECDH-P256'
  and d.public_key_jwk->>'kty'='EC'
  and d.public_key_jwk->>'crv'='P-256'
  and not (d.public_key_jwk ? 'd')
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
  p_vdc_id,p_study_id,v_key.id,v_device.id,v_device.public_key_fingerprint,p_envelope
 );
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_added',
  jsonb_build_object('device_registration_id',v_device.id,'key_version',p_key_version)
 );
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,
  recovery_envelope,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',
  p_recovery_envelope,v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;


create or replace function public.research_get_study_key_recovery_envelope(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RECOVERY_ACCESS_NOT_AUTHORISED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then
  raise exception using errcode='P0002',message='RECOVERABLE_STUDY_KEY_VERSION_NOT_FOUND';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'recovery_envelope_retrieved',
  jsonb_build_object('key_version',p_key_version)
 );
 return v_key.recovery_envelope;
end;
$function$;


-- Add a recovered key envelope for a replacement or newly approved device.
-- The caller must have recovered the existing study key locally; the database
-- never receives plaintext key bytes or the recovery code.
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
 if p_envelope->>'algorithm' is distinct from 'ECDH-P256-HKDF-SHA256-AES-KW-256'
  or p_envelope->>'keyAlgorithm' is distinct from 'AES-GCM-256'
  or p_envelope->>'vdcId' is distinct from p_vdc_id::text
  or p_envelope->>'studyId' is distinct from p_study_id::text
  or (p_envelope->>'keyVersion')::integer<>p_key_version
  or p_envelope->'ephemeralPublicKeyJwk'->>'kty' is distinct from 'EC'
  or p_envelope->'ephemeralPublicKeyJwk'->>'crv' is distinct from 'P-256'
  or coalesce(p_envelope->'ephemeralPublicKeyJwk'->>'x','') !~ '^[-A-Za-z0-9_]{43}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_add_study_key_envelope(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_add_study_key_envelope(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or coalesce(p_envelope->'ephemeralPublicKeyJwk'->>'y','') !~ '^[-A-Za-z0-9_]{43}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or p_envelope->'ephemeralPublicKeyJwk' ? 'd'
  or coalesce(p_envelope->>'hkdfSalt','') !~ '^[-A-Za-z0-9_]{43}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or coalesce(p_envelope->>'wrappedStudyKey','') !~ '^[-A-Za-z0-9_]{40,100}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or coalesce(p_envelope->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then
  raise exception using errcode='P0002',message='RECOVERABLE_STUDY_KEY_VERSION_NOT_FOUND';
 end if;
 select d.* into v_device
 from public.research_device_registrations d
 join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
 join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
 where d.id=(p_envelope->>'recipientDeviceRegistrationId')::uuid
  and d.vdc_id=p_vdc_id and d.status='active'
  and d.key_algorithm='ECDH-P256'
  and d.public_key_jwk->>'kty'='EC'
  and d.public_key_jwk->>'crv'='P-256'
  and not (d.public_key_jwk ? 'd')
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
  p_vdc_id,p_study_id,v_key.id,v_device.id,v_device.public_key_fingerprint,p_envelope
 );
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_added',
  jsonb_build_object('device_registration_id',v_device.id,'key_version',p_key_version)
 );
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,
  recovery_envelope,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',
  p_recovery_envelope,v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;


create or replace function public.research_get_study_key_recovery_envelope(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RECOVERY_ACCESS_NOT_AUTHORISED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then
  raise exception using errcode='P0002',message='RECOVERABLE_STUDY_KEY_VERSION_NOT_FOUND';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'recovery_envelope_retrieved',
  jsonb_build_object('key_version',p_key_version)
 );
 return v_key.recovery_envelope;
end;
$function$;


-- Add a recovered key envelope for a replacement or newly approved device.
-- The caller must have recovered the existing study key locally; the database
-- never receives plaintext key bytes or the recovery code.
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
 if p_envelope->>'algorithm' is distinct from 'ECDH-P256-HKDF-SHA256-AES-KW-256'
  or p_envelope->>'keyAlgorithm' is distinct from 'AES-GCM-256'
  or p_envelope->>'vdcId' is distinct from p_vdc_id::text
  or p_envelope->>'studyId' is distinct from p_study_id::text
  or (p_envelope->>'keyVersion')::integer<>p_key_version
  or p_envelope->'ephemeralPublicKeyJwk'->>'kty' is distinct from 'EC'
  or p_envelope->'ephemeralPublicKeyJwk'->>'crv' is distinct from 'P-256'
  or coalesce(p_envelope->'ephemeralPublicKeyJwk'->>'x','') !~ '^[-A-Za-z0-9_]{43}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_add_study_key_envelope(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_add_study_key_envelope(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or coalesce(p_envelope->'ephemeralPublicKeyJwk'->>'y','') !~ '^[-A-Za-z0-9_]{43}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or p_envelope->'ephemeralPublicKeyJwk' ? 'd'
  or coalesce(p_envelope->>'hkdfSalt','') !~ '^[-A-Za-z0-9_]{43}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or coalesce(p_envelope->>'wrappedStudyKey','') !~ '^[-A-Za-z0-9_]{40,100}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;

  or coalesce(p_envelope->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then
  raise exception using errcode='P0002',message='RECOVERABLE_STUDY_KEY_VERSION_NOT_FOUND';
 end if;
 select d.* into v_device
 from public.research_device_registrations d
 join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
 join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
 where d.id=(p_envelope->>'recipientDeviceRegistrationId')::uuid
  and d.vdc_id=p_vdc_id and d.status='active'
  and d.key_algorithm='ECDH-P256'
  and d.public_key_jwk->>'kty'='EC'
  and d.public_key_jwk->>'crv'='P-256'
  and not (d.public_key_jwk ? 'd')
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
  p_vdc_id,p_study_id,v_key.id,v_device.id,v_device.public_key_fingerprint,p_envelope
 );
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_added',
  jsonb_build_object('device_registration_id',v_device.id,'key_version',p_key_version)
 );
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb,jsonb)
 to authenticated;
revoke all on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_study_key_recovery_envelope(uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.recovery_envelope is distinct from old.recovery_envelope
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
 then
  raise exception using errcode='22023',message='STUDY_KEY_RECOVERY_ENVELOPE_INVALID';
 end if;
 perform 1 from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status in ('draft','active','paused')
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_NOT_FOUND_OR_NOT_CONFIGURABLE'; end if;
 select coalesce(max(k.key_version),0) into v_latest_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_latest_version+1 then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREMENT_BY_ONE';
 end if;
 -- Rotation retires the previous active version atomically and records
 -- each lifecycle change. Retired envelopes remain available to assigned
 -- devices for historical decryption; revoked versions are never distributed.
 for v_old_key in
  update public.research_study_key_versions
  set status='retired',retired_at=now()
  where vdc_id=p_vdc_id and study_id=p_study_id and status='active'
  returning id
 loop
  insert into public.research_study_key_events(
   vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
  ) values (
   p_vdc_id,p_study_id,v_old_key.id,v_actor,'key_version_retired',
   jsonb_build_object('replaced_by_key_version',p_key_version)
  );
 end loop;

 insert into public.research_study_key_versions(
  vdc_id,study_id,key_version,wrapping_algorithm,data_key_algorithm,created_by
 ) values (
  p_vdc_id,p_study_id,p_key_version,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',v_actor
 )
 returning id into v_key_id;

 for v_item in select value from jsonb_array_elements(p_envelopes)
 loop
  v_count:=v_count+1;
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if (select count(*) from jsonb_object_keys(v_item))<>10
   or not (v_item ?& array[
    'recipientDeviceRegistrationId','recipientKeyFingerprint','algorithm',
    'keyAlgorithm','vdcId','studyId','keyVersion','ephemeralPublicKeyJwk',
    'hkdfSalt','wrappedStudyKey'
   ]) then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELDS_INVALID';
  end if;
  if jsonb_typeof(v_item->'recipientDeviceRegistrationId') is distinct from 'string'
   or jsonb_typeof(v_item->'recipientKeyFingerprint') is distinct from 'string'
   or jsonb_typeof(v_item->'algorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'keyAlgorithm') is distinct from 'string'
   or jsonb_typeof(v_item->'vdcId') is distinct from 'string'
   or jsonb_typeof(v_item->'studyId') is distinct from 'string'
   or jsonb_typeof(v_item->'keyVersion') is distinct from 'number'
   or jsonb_typeof(v_item->'ephemeralPublicKeyJwk') is distinct from 'object'
   or jsonb_typeof(v_item->'hkdfSalt') is distinct from 'string'
   or jsonb_typeof(v_item->'wrappedStudyKey') is distinct from 'string'
   or octet_length(v_item::text)>4096 then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_FIELD_TYPE_INVALID';
  end if;
  if v_item->>'algorithm'<>'ECDH-P256-HKDF-SHA256-AES-KW-256'
   or v_item->>'keyAlgorithm'<>'AES-GCM-256'
   or v_item->>'vdcId'<>p_vdc_id::text
   or v_item->>'studyId'<>p_study_id::text
   or (v_item->>'keyVersion')::integer<>p_key_version
   or v_item->'ephemeralPublicKeyJwk'->>'kty'<>'EC'
   or v_item->'ephemeralPublicKeyJwk'->>'crv'<>'P-256'
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'x',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''))<>43 or translate(coalesce(v_item->'ephemeralPublicKeyJwk'->>'y',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or v_item->'ephemeralPublicKeyJwk' ? 'd'
   or (length(coalesce(v_item->>'hkdfSalt',''))<>43 or translate(coalesce(v_item->>'hkdfSalt',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or (length(coalesce(v_item->>'wrappedStudyKey',''))<40 or length(coalesce(v_item->>'wrappedStudyKey',''))>100 or translate(coalesce(v_item->>'wrappedStudyKey',''),'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-','')<>'')
   or coalesce(v_item->>'recipientKeyFingerprint','') !~ '^[a-f0-9]{64}$' then
   raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_INVALID';
  end if;
  select d.* into v_device
  from public.research_device_registrations d
  join public.user_accounts ua on ua.id=d.user_id and ua.account_status='active'
  join public.members m on m.user_id=ua.id and m.vdc_id=d.vdc_id and m.status='approved'
  where d.id=(v_item->>'recipientDeviceRegistrationId')::uuid
   and d.vdc_id=p_vdc_id and d.status='active'
   and d.key_algorithm='ECDH-P256'
   and d.public_key_jwk->>'kty'='EC'
   and d.public_key_jwk->>'crv'='P-256'
   and not (d.public_key_jwk ? 'd')
   and d.public_key_fingerprint=v_item->>'recipientKeyFingerprint'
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
   p_vdc_id,p_study_id,v_key_id,v_device.id,
   v_device.public_key_fingerprint,v_item
  );
 end loop;

 if v_count<>jsonb_array_length(p_envelopes) then
  raise exception using errcode='22023',message='STUDY_KEY_ENVELOPE_COUNT_MISMATCH';
 end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key_id,v_actor,'key_version_registered',
  jsonb_build_object('recipient_count',v_count,'key_version',p_key_version)
 );
 return v_key_id;
end;
$function$;

-- A collector can retrieve only the envelope addressed to their own active
-- device, for a currently active assigned study and currently active key.
create or replace function public.research_get_my_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_device_registration_id uuid,p_key_version integer
)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_envelope jsonb;
 v_device_fingerprint text;
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_RETRIEVAL_NOT_AUTHORISED';
 end if;
 select d.public_key_fingerprint into strict v_device_fingerprint
 from public.research_device_registrations d
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
 for share;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status in ('active','retired')
 for share;
 if not found then raise exception using errcode='P0002',message='ACTIVE_STUDY_KEY_NOT_FOUND'; end if;
 perform 1 from public.research_studies s
 join public.research_assignments a on a.study_id=s.id and a.vdc_id=s.vdc_id
 where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='active'
  and a.assigned_to=v_actor and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
 for share of s,a;
 if not found then raise exception using errcode='42501',message='ACTIVE_STUDY_ASSIGNMENT_REQUIRED'; end if;
 select e.envelope into v_envelope
 from public.research_study_key_envelopes e
 where e.study_key_version_id=v_key.id
  and e.device_registration_id=p_device_registration_id
  and e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and e.recipient_key_fingerprint=v_device_fingerprint
  and e.envelope->>'recipientKeyFingerprint'=v_device_fingerprint
  and e.envelope->>'recipientDeviceRegistrationId'=p_device_registration_id::text;
 if not found then raise exception using errcode='P0002',message='DEVICE_STUDY_KEY_ENVELOPE_NOT_FOUND'; end if;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'envelope_retrieved',
  jsonb_build_object('device_registration_id',p_device_registration_id)
 );
 return v_envelope;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid := auth.uid();
 v_key public.research_study_key_versions%rowtype;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_REVOCATION_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null or length(p_reason)>1000 then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.* into v_key from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_VERSION_NOT_FOUND'; end if;
 if v_key.status='revoked' then raise exception using errcode='55000',message='STUDY_KEY_VERSION_ALREADY_REVOKED'; end if;
 update public.research_study_key_versions
 set status='revoked',revoked_at=now(),revoked_by=v_actor,revocation_reason=btrim(p_reason)
 where id=v_key.id;
 insert into public.research_study_key_events(
  vdc_id,study_id,study_key_version_id,actor_user_id,event_type,details
 ) values (
  p_vdc_id,p_study_id,v_key.id,v_actor,'key_version_revoked',
  jsonb_build_object('reason',btrim(p_reason))
 );
end;
$function$;

revoke all on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 from public,anon;
grant execute on function public.research_register_study_key_version(uuid,uuid,integer,jsonb)
 to authenticated;
revoke all on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 from public,anon;
grant execute on function public.research_get_my_study_key_envelope(uuid,uuid,uuid,integer)
 to authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 from public,anon;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text)
 to authenticated;

-- Envelope and event rows are append-only. Key lifecycle changes go through
-- the audited RPC above; no client has direct table write privileges.
create or replace function public.research_reject_study_key_history_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='STUDY_KEY_HISTORY_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_study_key_envelopes_immutable on public.research_study_key_envelopes;
drop trigger if exists research_study_key_events_immutable on public.research_study_key_events;
drop trigger if exists research_study_key_versions_lifecycle_guard on public.research_study_key_versions;

create or replace function public.research_guard_study_key_version_lifecycle()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.study_id is distinct from old.study_id
  or new.key_version is distinct from old.key_version
  or new.wrapping_algorithm is distinct from old.wrapping_algorithm
  or new.data_key_algorithm is distinct from old.data_key_algorithm
  or new.created_by is distinct from old.created_by
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_METADATA_IMMUTABLE';
 end if;
 if old.status='revoked' and new.status<>'revoked' then
  raise exception using errcode='55000',message='REVOKED_STUDY_KEY_VERSION_IS_TERMINAL';
 end if;
 if old.status='retired' and new.status='active' then
  raise exception using errcode='55000',message='RETIRED_STUDY_KEY_VERSION_CANNOT_REACTIVATE';
 end if;
 if old.status='active' and new.status not in ('active','retired','revoked') then
  raise exception using errcode='55000',message='INVALID_STUDY_KEY_VERSION_TRANSITION';
 end if;
 return new;
end;
$function$;

create trigger research_study_key_versions_lifecycle_guard
 before update on public.research_study_key_versions
 for each row execute function public.research_guard_study_key_version_lifecycle();

create trigger research_study_key_envelopes_immutable
 before update or delete on public.research_study_key_envelopes
 for each row execute function public.research_reject_study_key_history_mutation();
create trigger research_study_key_events_immutable
 before update or delete on public.research_study_key_events
 for each row execute function public.research_reject_study_key_history_mutation();

revoke all on function public.research_reject_study_key_history_mutation()
 from public,anon,authenticated;
revoke all on function public.research_guard_study_key_version_lifecycle()
 from public,anon,authenticated;

commit;
