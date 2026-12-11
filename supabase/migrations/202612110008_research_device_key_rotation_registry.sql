-- Server-side device key-version registry and independently approved rotation staging.
-- This migration deliberately does NOT activate successor keys: the client still has
-- one local key slot and cannot safely re-encrypt queued ciphertext yet.
begin;

-- The device table's existing unique key includes additional scope columns; add the exact
-- composite target needed by the version/challenge foreign keys.
create unique index if not exists research_device_registrations_id_vdc_user_uq
 on public.research_device_registrations(id,vdc_id,user_id);

create table if not exists public.research_device_key_versions (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 device_registration_id uuid not null,
 user_id uuid not null references auth.users(id) on delete restrict,
 key_version integer not null check(key_version>0),
 agreement_public_key_jwk jsonb not null check(jsonb_typeof(agreement_public_key_jwk)='object'),
 agreement_fingerprint text not null check(agreement_fingerprint ~ '^[0-9a-f]{64}$'),
 signing_public_key_jwk jsonb not null check(jsonb_typeof(signing_public_key_jwk)='object'),
 signing_fingerprint text not null check(signing_fingerprint ~ '^[0-9a-f]{64}$'),
 status text not null check(status in ('active','pending_proof','pending_approval','approved','retired','rejected','aborted')),
 proof_verified_at timestamptz,
 proof_verification_reference text,
 approved_by uuid references auth.users(id) on delete restrict,
 approved_at timestamptz,
 approval_reason text,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(device_registration_id,key_version),
 unique(device_registration_id,agreement_fingerprint),
 unique(device_registration_id,signing_fingerprint),
 foreign key(device_registration_id,vdc_id,user_id)
  references public.research_device_registrations(id,vdc_id,user_id) on delete restrict,
 check(
  (status='active' and proof_verified_at is not null)
  or status<>'active'
 ),
 check(
  (status in ('pending_proof','rejected') and approved_by is null and approved_at is null)
  or (status in ('pending_approval','approved','active','retired') and proof_verified_at is not null)
  or status='aborted'
 ),
 check(approved_at is null or approved_by is not null),
 check(proof_verification_reference is null or proof_verification_reference ~ '^[0-9a-f]{64}$')
);

-- Seed the existing, already approved registration key as version 1 without changing it.
insert into public.research_device_key_versions(
 vdc_id,device_registration_id,user_id,key_version,
 agreement_public_key_jwk,agreement_fingerprint,
 signing_public_key_jwk,signing_fingerprint,status,
 proof_verified_at,proof_verification_reference,approved_by,approved_at,approval_reason,
 created_at,updated_at
)
select d.vdc_id,d.id,d.user_id,d.key_version,d.public_key_jwk,d.public_key_fingerprint,
 d.proof_signing_public_key_jwk,d.proof_signing_fingerprint,'active',
 d.proof_verified_at,d.proof_verification_reference,d.approved_by,d.approved_at,d.approval_reason,
 d.created_at,d.updated_at
from public.research_device_registrations d
where d.status='active'
on conflict(device_registration_id,key_version) do nothing;

create unique index if not exists research_device_key_versions_one_active_idx
 on public.research_device_key_versions(device_registration_id) where status='active';
create unique index if not exists research_device_key_versions_one_pending_idx
 on public.research_device_key_versions(device_registration_id)
 where status in ('pending_proof','pending_approval','approved');

create table if not exists public.research_device_key_rotation_challenges (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 user_id uuid not null references auth.users(id) on delete restrict,
 device_registration_id uuid not null,
 key_version_id uuid not null references public.research_device_key_versions(id) on delete restrict,
 expected_active_key_version integer not null check(expected_active_key_version>0),
 agreement_fingerprint text not null check(agreement_fingerprint ~ '^[0-9a-f]{64}$'),
 signing_fingerprint text not null check(signing_fingerprint ~ '^[0-9a-f]{64}$'),
 nonce_sha256 bytea not null check(octet_length(nonce_sha256)=32),
 expires_at timestamptz not null,
 consumed_at timestamptz,
 created_at timestamptz not null default now(),
 foreign key(device_registration_id,vdc_id,user_id)
  references public.research_device_registrations(id,vdc_id,user_id) on delete restrict,
 check(expires_at>created_at),
 check(expires_at<=created_at+interval '5 minutes'),
 check(consumed_at is null or consumed_at>=created_at)
);
create index if not exists research_device_key_rotation_challenge_expiry_idx
 on public.research_device_key_rotation_challenges(expires_at) where consumed_at is null;

alter table public.research_device_key_versions enable row level security;
alter table public.research_device_key_rotation_challenges enable row level security;
revoke all on public.research_device_key_versions,public.research_device_key_rotation_challenges
 from public,anon,authenticated;
grant select on public.research_device_key_versions to authenticated;
grant all on public.research_device_key_versions,public.research_device_key_rotation_challenges to service_role;
drop policy if exists research_device_key_versions_read on public.research_device_key_versions;
create policy research_device_key_versions_read on public.research_device_key_versions
 for select to authenticated using(
  user_id=auth.uid()
  or public.has_vdc_permission('manage_research_devices',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);

-- Challenge issuance now requires the registration pointer and exactly one
-- server-approved active public-key record to agree.
create or replace function public.research_bind_sync_challenge_key_version()
returns trigger language plpgsql security definer set search_path=''
as $function$
declare
 v_key_version integer;
begin
 if tg_op='UPDATE' then
  if new.key_version is distinct from old.key_version then
   raise exception using errcode='55000',message='SYNC_CHALLENGE_KEY_VERSION_IMMUTABLE';
  end if;
  return new;
 end if;
 select d.key_version into v_key_version
 from public.research_device_registrations d
 join public.research_device_key_versions k
  on k.device_registration_id=d.id and k.vdc_id=d.vdc_id
   and k.user_id=d.user_id and k.key_version=d.key_version and k.status='active'
 where d.id=new.device_registration_id
  and d.vdc_id=new.vdc_id and d.user_id=new.user_id and d.status='active'
 for share of d,k;
 if not found or v_key_version is null or v_key_version<1 then
  raise exception using errcode='42501',message='ACTIVE_DEVICE_KEY_VERSION_REQUIRED';
 end if;
 if new.key_version is not null and new.key_version<>v_key_version then
  raise exception using errcode='42501',message='CLIENT_KEY_VERSION_MISMATCH';
 end if;
 new.key_version:=v_key_version;
 return new;
end;
$function$;
revoke all on function public.research_bind_sync_challenge_key_version() from public,anon,authenticated;

-- New registrations are enrolled after this migration is installed. Capture their
-- approved v1 public keys when (and only when) independent device approval activates them.
create or replace function public.research_seed_approved_device_key_version()
returns trigger language plpgsql security definer set search_path=''
as $function$
begin
 if tg_op='INSERT' then
  if new.status='active' then
   insert into public.research_device_key_versions(
   vdc_id,device_registration_id,user_id,key_version,
   agreement_public_key_jwk,agreement_fingerprint,
   signing_public_key_jwk,signing_fingerprint,status,
   proof_verified_at,proof_verification_reference,approved_by,approved_at,approval_reason,
   created_at,updated_at
  ) values(
   new.vdc_id,new.id,new.user_id,new.key_version,
   new.public_key_jwk,new.public_key_fingerprint,
   new.proof_signing_public_key_jwk,new.proof_signing_fingerprint,'active',
   new.proof_verified_at,new.proof_verification_reference,new.approved_by,new.approved_at,
   new.approval_reason,new.created_at,new.updated_at
  )
   on conflict(device_registration_id,key_version) do nothing;
  end if;
 elsif new.status='active' and old.status is distinct from 'active' then
  insert into public.research_device_key_versions(
   vdc_id,device_registration_id,user_id,key_version,
   agreement_public_key_jwk,agreement_fingerprint,
   signing_public_key_jwk,signing_fingerprint,status,
   proof_verified_at,proof_verification_reference,approved_by,approved_at,approval_reason,
   created_at,updated_at
  ) values(
   new.vdc_id,new.id,new.user_id,new.key_version,
   new.public_key_jwk,new.public_key_fingerprint,
   new.proof_signing_public_key_jwk,new.proof_signing_fingerprint,'active',
   new.proof_verified_at,new.proof_verification_reference,new.approved_by,new.approved_at,
   new.approval_reason,new.created_at,new.updated_at
  )
  on conflict(device_registration_id,key_version) do nothing;
 end if;
 return new;
end;
$function$;
revoke all on function public.research_seed_approved_device_key_version() from public,anon,authenticated;
drop trigger if exists research_seed_approved_device_key_version_insert on public.research_device_registrations;
drop trigger if exists research_seed_approved_device_key_version_update on public.research_device_registrations;
create trigger research_seed_approved_device_key_version_insert
 after insert on public.research_device_registrations
 for each row execute function public.research_seed_approved_device_key_version();
create trigger research_seed_approved_device_key_version_update
 after update of status on public.research_device_registrations
 for each row execute function public.research_seed_approved_device_key_version();

-- Device revocation retires the active public-key version and aborts any
-- staged/approved successor. Outstanding challenges then fail device-state checks.
create or replace function public.research_retire_device_key_versions_on_revocation()
returns trigger language plpgsql security definer set search_path=''
as $function$
begin
 if new.status='revoked' and old.status is distinct from 'revoked' then
  update public.research_device_key_versions
  set status=case when status='active' then 'retired' else 'aborted' end,
      updated_at=now()
  where device_registration_id=new.id
   and status in ('active','pending_proof','pending_approval','approved');
 end if;
 return new;
end;
$function$;
revoke all on function public.research_retire_device_key_versions_on_revocation() from public,anon,authenticated;
drop trigger if exists research_retire_device_key_versions_on_revocation on public.research_device_registrations;
create trigger research_retire_device_key_versions_on_revocation
 after update of status on public.research_device_registrations
 for each row execute function public.research_retire_device_key_versions_on_revocation();

-- Extend append-only event vocabulary for the rotation lifecycle.
alter table public.research_device_events drop constraint if exists research_device_events_event_type_check;
alter table public.research_device_events add constraint research_device_events_event_type_check
 check(event_type in(
  'registration_requested','proof_verified','approval_granted','approval_rejected',
  'device_revoked','key_rotated','key_rotation_staged','key_rotation_proof_verified',
  'key_rotation_approved','key_rotation_rejected','sync_challenge_issued',
  'sync_batch_accepted','sync_batch_retry','sync_batch_rejected'
 ));

create or replace function public.research_device_key_version_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if new.id is distinct from old.id
  or new.vdc_id is distinct from old.vdc_id
  or new.device_registration_id is distinct from old.device_registration_id
  or new.user_id is distinct from old.user_id
  or new.key_version is distinct from old.key_version
  or new.agreement_public_key_jwk is distinct from old.agreement_public_key_jwk
  or new.agreement_fingerprint is distinct from old.agreement_fingerprint
  or new.signing_public_key_jwk is distinct from old.signing_public_key_jwk
  or new.signing_fingerprint is distinct from old.signing_fingerprint
  or new.created_at is distinct from old.created_at then
  raise exception using errcode='55000',message='DEVICE_KEY_VERSION_MATERIAL_IMMUTABLE';
 end if;
 if old.proof_verified_at is not null and new.proof_verified_at is distinct from old.proof_verified_at then
  raise exception using errcode='55000',message='DEVICE_KEY_PROOF_METADATA_IMMUTABLE';
 end if;
 if old.proof_verification_reference is not null
  and new.proof_verification_reference is distinct from old.proof_verification_reference then
  raise exception using errcode='55000',message='DEVICE_KEY_PROOF_METADATA_IMMUTABLE';
 end if;
 if old.approved_by is not null and new.approved_by is distinct from old.approved_by then
  raise exception using errcode='55000',message='DEVICE_KEY_APPROVAL_METADATA_IMMUTABLE';
 end if;
 if old.approved_at is not null and new.approved_at is distinct from old.approved_at then
  raise exception using errcode='55000',message='DEVICE_KEY_APPROVAL_METADATA_IMMUTABLE';
 end if;
 if old.status in ('approved','active','retired','rejected','aborted')
  and new.approval_reason is distinct from old.approval_reason then
  raise exception using errcode='55000',message='DEVICE_KEY_APPROVAL_METADATA_IMMUTABLE';
 end if;
 if new.status is distinct from old.status and not (
  (old.status='pending_proof' and new.status in ('pending_approval','rejected','aborted'))
  or (old.status='pending_approval' and new.status in ('approved','rejected','aborted'))
  or (old.status='approved' and new.status in ('active','aborted'))
  or (old.status='active' and new.status='retired')
 ) then
  raise exception using errcode='55000',message='DEVICE_KEY_VERSION_TRANSITION_INVALID';
 end if;
 return new;
end;
$function$;
revoke all on function public.research_device_key_version_immutable() from public,anon,authenticated;
drop trigger if exists research_device_key_version_immutable on public.research_device_key_versions;
create trigger research_device_key_version_immutable before update on public.research_device_key_versions
 for each row execute function public.research_device_key_version_immutable();

create or replace function public.research_stage_device_key_rotation(
 p_actor_user_id uuid,p_device_id uuid,p_expected_active_key_version integer,
 p_agreement_public_jwk jsonb,p_agreement_fingerprint text,
 p_signing_public_jwk jsonb,p_signing_fingerprint text,
 p_nonce bytea,p_expires_at timestamptz
) returns table(key_version_id uuid,key_version integer,challenge_id uuid)
language plpgsql security definer set search_path=''
as $function$
declare
 v_device public.research_device_registrations%rowtype;
 v_version integer;
 v_version_id uuid;
 v_challenge_id uuid;
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_KEY_ROTATION_GATEWAY_ONLY';
 end if;
 if p_actor_user_id is null or p_device_id is null or p_expected_active_key_version is null
  or p_expected_active_key_version<1
  or p_agreement_public_jwk is null or jsonb_typeof(p_agreement_public_jwk)<>'object'
  or p_signing_public_jwk is null or jsonb_typeof(p_signing_public_jwk)<>'object'
  or p_agreement_fingerprint is null or p_agreement_fingerprint !~ '^[0-9a-f]{64}$'
  or p_signing_fingerprint is null or p_signing_fingerprint !~ '^[0-9a-f]{64}$'
  or p_agreement_fingerprint=p_signing_fingerprint
  or p_nonce is null or octet_length(p_nonce)<>32
  or p_expires_at is null or p_expires_at<=now()
  or p_expires_at>now()+interval '5 minutes' then
  raise exception using errcode='22023',message='DEVICE_KEY_ROTATION_INPUT_INVALID';
 end if;
 select * into v_device from public.research_device_registrations d
 where d.id=p_device_id and d.user_id=p_actor_user_id and d.status='active'
  and d.key_version=p_expected_active_key_version
  and exists(select 1 from public.research_device_key_versions k
   where k.device_registration_id=d.id and k.vdc_id=d.vdc_id
    and k.user_id=d.user_id and k.key_version=d.key_version and k.status='active')
 for update;
 if not found then raise exception using errcode='42501',message='ACTIVE_DEVICE_KEY_VERSION_REQUIRED'; end if;
 if exists(select 1 from public.research_device_key_versions k
  where k.device_registration_id=p_device_id
   and k.status in ('pending_proof','pending_approval','approved')) then
  raise exception using errcode='55000',message='DEVICE_KEY_ROTATION_ALREADY_PENDING';
 end if;
 if exists(select 1 from public.research_device_key_versions k
  where k.device_registration_id=p_device_id
   and (k.agreement_fingerprint=p_agreement_fingerprint or k.signing_fingerprint=p_signing_fingerprint
    or k.agreement_fingerprint=p_signing_fingerprint or k.signing_fingerprint=p_agreement_fingerprint)) then
  raise exception using errcode='55000',message='DEVICE_KEY_FINGERPRINT_ALREADY_USED';
 end if;
 select coalesce(max(k.key_version),0)+1 into v_version
 from public.research_device_key_versions k where k.device_registration_id=p_device_id;
 if v_version<=p_expected_active_key_version then
  raise exception using errcode='40001',message='DEVICE_KEY_VERSION_SEQUENCE_CONFLICT';
 end if;
 insert into public.research_device_key_versions(
  vdc_id,device_registration_id,user_id,key_version,
  agreement_public_key_jwk,agreement_fingerprint,
  signing_public_key_jwk,signing_fingerprint,status
 ) values(
  v_device.vdc_id,v_device.id,v_device.user_id,v_version,
  p_agreement_public_jwk,p_agreement_fingerprint,
  p_signing_public_jwk,p_signing_fingerprint,'pending_proof'
 ) returning id into v_version_id;
 insert into public.research_device_key_rotation_challenges(
  vdc_id,user_id,device_registration_id,key_version_id,expected_active_key_version,
  agreement_fingerprint,signing_fingerprint,nonce_sha256,expires_at
 ) values(
  v_device.vdc_id,v_device.user_id,v_device.id,v_version_id,v_device.key_version,
  p_agreement_fingerprint,p_signing_fingerprint,extensions.digest(p_nonce,'sha256'),p_expires_at
 ) returning id into v_challenge_id;
 insert into public.research_device_events(vdc_id,device_registration_id,actor_user_id,event_type,event_data)
 values(v_device.vdc_id,v_device.id,p_actor_user_id,'key_rotation_staged',
  jsonb_build_object('key_version',v_version,'key_version_id',v_version_id,'challenge_id',v_challenge_id,
   'previous_key_version',v_device.key_version,'agreement_fingerprint',p_agreement_fingerprint,
   'signing_fingerprint',p_signing_fingerprint));
 return query select v_version_id,v_version,v_challenge_id;
end;
$function$;
revoke all on function public.research_stage_device_key_rotation(uuid,uuid,integer,jsonb,text,jsonb,text,bytea,timestamptz)
 from public,anon,authenticated;
grant execute on function public.research_stage_device_key_rotation(uuid,uuid,integer,jsonb,text,jsonb,text,bytea,timestamptz)
 to service_role;

create or replace function public.research_complete_device_key_rotation_proof(
 p_actor_user_id uuid,p_challenge_id uuid,p_nonce_sha256 bytea,
 p_agreement_fingerprint text,p_signing_fingerprint text,p_verification_reference text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_challenge public.research_device_key_rotation_challenges%rowtype;
 v_device public.research_device_registrations%rowtype;
 v_key public.research_device_key_versions%rowtype;
begin
 if coalesce(auth.role(),'')<>'service_role' then
  raise exception using errcode='42501',message='DEVICE_KEY_ROTATION_PROOF_GATEWAY_ONLY';
 end if;
 if p_actor_user_id is null or p_challenge_id is null
  or p_nonce_sha256 is null or octet_length(p_nonce_sha256)<>32
  or p_agreement_fingerprint is null or p_signing_fingerprint is null
  or p_verification_reference is null
  or p_agreement_fingerprint !~ '^[0-9a-f]{64}$'
  or p_signing_fingerprint !~ '^[0-9a-f]{64}$'
  or p_verification_reference !~ '^[0-9a-f]{64}$' then
  raise exception using errcode='22023',message='DEVICE_KEY_ROTATION_PROOF_INPUT_INVALID';
 end if;
 select * into v_challenge from public.research_device_key_rotation_challenges c
 where c.id=p_challenge_id and c.user_id=p_actor_user_id
  and c.consumed_at is null and c.expires_at>now()
  and c.nonce_sha256=p_nonce_sha256
  and c.agreement_fingerprint=p_agreement_fingerprint
  and c.signing_fingerprint=p_signing_fingerprint
 for update;
 if not found then raise exception using errcode='42501',message='DEVICE_KEY_ROTATION_CHALLENGE_INVALID'; end if;
 select * into v_device from public.research_device_registrations d
 where d.id=v_challenge.device_registration_id and d.vdc_id=v_challenge.vdc_id
  and d.user_id=p_actor_user_id and d.status='active'
  and d.key_version=v_challenge.expected_active_key_version
 for update;
 if not found then raise exception using errcode='42501',message='DEVICE_ACTIVE_KEY_VERSION_CHANGED'; end if;
 select * into v_key from public.research_device_key_versions k
 where k.id=v_challenge.key_version_id and k.device_registration_id=v_device.id
  and k.user_id=p_actor_user_id and k.key_version>v_device.key_version
  and k.status='pending_proof'
  and k.agreement_fingerprint=p_agreement_fingerprint
  and k.signing_fingerprint=p_signing_fingerprint
 for update;
 if not found then raise exception using errcode='42501',message='DEVICE_KEY_ROTATION_VERSION_BINDING_INVALID'; end if;
 update public.research_device_key_versions set status='pending_approval',
  proof_verified_at=now(),proof_verification_reference=p_verification_reference,updated_at=now()
 where id=v_key.id and status='pending_proof';
 update public.research_device_key_rotation_challenges set consumed_at=now()
 where id=v_challenge.id and consumed_at is null;
 insert into public.research_device_events(vdc_id,device_registration_id,actor_user_id,event_type,event_data)
 values(v_device.vdc_id,v_device.id,p_actor_user_id,'key_rotation_proof_verified',
  jsonb_build_object('key_version',v_key.key_version,'key_version_id',v_key.id,
   'challenge_id',v_challenge.id,'verification_reference',p_verification_reference));
 return v_key.id;
end;
$function$;
revoke all on function public.research_complete_device_key_rotation_proof(uuid,uuid,bytea,text,text,text)
 from public,anon,authenticated;
grant execute on function public.research_complete_device_key_rotation_proof(uuid,uuid,bytea,text,text,text)
 to service_role;

create or replace function public.research_decide_device_key_rotation(
 p_vdc_id uuid,p_device_id uuid,p_key_version integer,p_decision text,p_reason text default null
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_key public.research_device_key_versions%rowtype;
 v_device public.research_device_registrations%rowtype;
 v_event text;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_devices',p_vdc_id) then
  raise exception using errcode='42501',message='DEVICE_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_decision is null or p_decision not in ('approve','reject')
  or p_key_version is null or p_key_version<2
  or (p_decision='reject' and length(btrim(coalesce(p_reason,''))) not between 5 and 1000)
  or (p_decision='approve' and length(coalesce(p_reason,''))>1000) then
  raise exception using errcode='22023',message='DEVICE_KEY_ROTATION_DECISION_INVALID';
 end if;
 select * into v_device from public.research_device_registrations d
 where d.id=p_device_id and d.vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='22023',message='DEVICE_REGISTRATION_NOT_FOUND'; end if;
 if v_device.user_id=v_actor then raise exception using errcode='42501',message='DEVICE_SELF_APPROVAL_NOT_ALLOWED'; end if;
 select * into v_key from public.research_device_key_versions k
 where k.device_registration_id=p_device_id and k.vdc_id=p_vdc_id
  and k.key_version=p_key_version for update;
 if not found then raise exception using errcode='22023',message='DEVICE_KEY_VERSION_NOT_FOUND'; end if;
 if p_decision='approve' then
  if v_key.status<>'pending_approval' or v_key.proof_verified_at is null
   or v_device.status<>'active' or p_key_version<=v_device.key_version then
   raise exception using errcode='55000',message='VERIFIED_SUCCESSOR_KEY_PROOF_REQUIRED';
  end if;
  update public.research_device_key_versions set status='approved',
   approved_by=v_actor,approved_at=now(),approval_reason=nullif(btrim(p_reason),''),
   updated_at=now() where id=v_key.id;
  v_event:='key_rotation_approved';
 else
  if v_key.status not in ('pending_proof','pending_approval') then
   raise exception using errcode='55000',message='DEVICE_KEY_VERSION_NOT_PENDING_DECISION';
  end if;
  update public.research_device_key_versions set status='rejected',
   approval_reason=btrim(p_reason),updated_at=now() where id=v_key.id;
  v_event:='key_rotation_rejected';
 end if;
 insert into public.research_device_events(vdc_id,device_registration_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_device_id,v_actor,v_event,
  jsonb_build_object('key_version',p_key_version,'key_version_id',v_key.id,
   'decision',p_decision,'reason',nullif(btrim(coalesce(p_reason,'')),'')));
 return v_key.id;
end;
$function$;
revoke all on function public.research_decide_device_key_rotation(uuid,uuid,integer,text,text)
 from public,anon,authenticated;
grant execute on function public.research_decide_device_key_rotation(uuid,uuid,integer,text,text)
 to authenticated;

comment on table public.research_device_key_versions is
 'Server-side public-key registry and approval lifecycle. Private keys never leave the originating device; approval does not activate a successor until client queue migration and activation safeguards are implemented.';
comment on table public.research_device_key_rotation_challenges is
 'Short-lived, single-use server challenges binding successor key fingerprints to the current active device key version.';

commit;
