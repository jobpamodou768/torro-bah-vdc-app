-- Server-confirmed activation gate for a fully migrated offline device key.
-- The gateway must verify the successor-key signature over the canonical migration
-- manifest before calling this RPC. This migration does not expose activation to clients.
begin;

alter table public.research_device_key_versions
  add column if not exists activation_manifest_digest text,
  add column if not exists activation_item_count bigint,
  add column if not exists activation_signature_reference text,
  add column if not exists activated_at timestamptz;

alter table public.research_device_key_versions
  drop constraint if exists research_device_key_versions_activation_metadata_check;
alter table public.research_device_key_versions
  add constraint research_device_key_versions_activation_metadata_check
  check (
    (activation_manifest_digest is null and activation_item_count is null
      and activation_signature_reference is null and activated_at is null)
    or
    (activation_manifest_digest is not null
      and activation_manifest_digest ~ '^[0-9a-f]{64}$'
      and activation_item_count is not null and activation_item_count >= 0
      and activation_signature_reference is not null
      and activation_signature_reference ~ '^[0-9a-f]{64}$'
      and activated_at is not null)
  );

create or replace function public.research_activate_device_key_rotation(
  p_actor_user_id uuid,
  p_device_id uuid,
  p_expected_active_key_version integer,
  p_successor_key_version integer,
  p_manifest_digest text,
  p_migrated_item_count bigint,
  p_signature_reference text
) returns table(device_id uuid, active_key_version integer, previous_key_status text)
language plpgsql security definer set search_path=''
as $function$
declare
  v_device public.research_device_registrations%rowtype;
  v_old public.research_device_key_versions%rowtype;
  v_new public.research_device_key_versions%rowtype;
begin
  if coalesce(auth.role(),'') <> 'service_role' then
    raise exception using errcode='42501', message='DEVICE_KEY_ROTATION_GATEWAY_ONLY';
  end if;
  if p_actor_user_id is null or p_device_id is null
    or p_expected_active_key_version is null or p_expected_active_key_version < 1
    or p_successor_key_version is null or p_successor_key_version <= p_expected_active_key_version
    or p_manifest_digest is null or p_manifest_digest !~ '^[0-9a-f]{64}$'
    or p_migrated_item_count is null or p_migrated_item_count < 0
    or p_signature_reference is null or p_signature_reference !~ '^[0-9a-f]{64}$' then
    raise exception using errcode='22023', message='DEVICE_KEY_ROTATION_ACTIVATION_INPUT_INVALID';
  end if;

  select * into v_device
  from public.research_device_registrations d
  where d.id=p_device_id and d.user_id=p_actor_user_id and d.status='active'
  for update;
  if not found then
    raise exception using errcode='42501', message='ACTIVE_DEVICE_KEY_VERSION_REQUIRED';
  end if;

  -- A retry after a lost HTTP response is safe only when the exact same
  -- activation evidence is already committed for this successor version.
  if v_device.key_version=p_successor_key_version then
    select * into v_new
    from public.research_device_key_versions k
    where k.device_registration_id=v_device.id
      and k.vdc_id=v_device.vdc_id and k.user_id=v_device.user_id
      and k.key_version=p_successor_key_version and k.status='active'
      and k.activation_manifest_digest=p_manifest_digest
      and k.activation_item_count=p_migrated_item_count
      and k.activation_signature_reference=p_signature_reference
    for update;
    if found then
      return query select v_device.id,v_new.key_version,'retired'::text;
      return;
    end if;
    raise exception using errcode='55000', message='DEVICE_KEY_ROTATION_ACTIVATION_CONFLICT';
  end if;
  if v_device.key_version<>p_expected_active_key_version then
    raise exception using errcode='42501', message='ACTIVE_DEVICE_KEY_VERSION_REQUIRED';
  end if;

  select * into v_old
  from public.research_device_key_versions k
  where k.device_registration_id=v_device.id
    and k.vdc_id=v_device.vdc_id and k.user_id=v_device.user_id
    and k.key_version=p_expected_active_key_version and k.status='active'
  for update;
  if not found then
    raise exception using errcode='55000', message='ACTIVE_DEVICE_KEY_REGISTRY_MISMATCH';
  end if;

  select * into v_new
  from public.research_device_key_versions k
  where k.device_registration_id=v_device.id
    and k.vdc_id=v_device.vdc_id and k.user_id=v_device.user_id
    and k.key_version=p_successor_key_version and k.status='approved'
    and k.proof_verified_at is not null and k.approved_by is not null
    and k.approved_by <> p_actor_user_id
  for update;
  if not found then
    raise exception using errcode='55000', message='INDEPENDENTLY_APPROVED_SUCCESSOR_KEY_REQUIRED';
  end if;

  if exists (
    select 1
    from public.research_device_sync_challenges c
    where c.device_registration_id=v_device.id
      and c.key_version=p_expected_active_key_version
      and c.consumed_at is null
      and c.expires_at>now()
  ) then
    raise exception using errcode='55000', message='DEVICE_KEY_ROTATION_SYNC_CHALLENGES_PENDING';
  end if;

  update public.research_device_key_versions
  set status='retired', updated_at=now()
  where id=v_old.id and status='active';

  update public.research_device_key_versions
  set status='active',
      activation_manifest_digest=p_manifest_digest,
      activation_item_count=p_migrated_item_count,
      activation_signature_reference=p_signature_reference,
      activated_at=now(),
      updated_at=now()
  where id=v_new.id and status='approved';

  update public.research_device_registrations
  set key_version=v_new.key_version,
      public_key_jwk=v_new.agreement_public_key_jwk,
      public_key_fingerprint=v_new.agreement_fingerprint,
      proof_signing_public_key_jwk=v_new.signing_public_key_jwk,
      proof_signing_fingerprint=v_new.signing_fingerprint,
      updated_at=now()
  where id=v_device.id and user_id=p_actor_user_id
    and status='active' and key_version=p_expected_active_key_version;

  if not found then
    raise exception using errcode='40001', message='DEVICE_KEY_ROTATION_POINTER_UPDATE_FAILED';
  end if;

  insert into public.research_device_events(
    vdc_id,device_registration_id,actor_user_id,event_type,event_data
  ) values (
    v_device.vdc_id,v_device.id,p_actor_user_id,'key_rotated',
    jsonb_build_object(
      'previous_key_version',p_expected_active_key_version,
      'active_key_version',v_new.key_version,
      'manifest_digest',p_manifest_digest,
      'migrated_item_count',p_migrated_item_count,
      'signature_reference',p_signature_reference
    )
  );

  return query select v_device.id,v_new.key_version,'retired'::text;
end;
$function$;

revoke all on function public.research_activate_device_key_rotation(
  uuid,uuid,integer,integer,text,bigint,text
) from public,anon,authenticated;
grant execute on function public.research_activate_device_key_rotation(
  uuid,uuid,integer,integer,text,bigint,text
) to service_role;

comment on function public.research_activate_device_key_rotation(
  uuid,uuid,integer,integer,text,bigint,text
) is
'Gateway-only atomic key activation. Caller must verify a successor-key signature over a canonical, complete queue-migration manifest before invoking. Never call directly from an untrusted client.';

commit;

      and activation_item_count is not null and activation_item_count >= 0
      and activation_signature_reference is not null
      and activation_signature_reference ~ '^[0-9a-f]{64}
  );

create or replace function public.research_activate_device_key_rotation(
  p_actor_user_id uuid,
  p_device_id uuid,
  p_expected_active_key_version integer,
  p_successor_key_version integer,
  p_manifest_digest text,
  p_migrated_item_count bigint,
  p_signature_reference text
) returns table(device_id uuid, active_key_version integer, previous_key_status text)
language plpgsql security definer set search_path=''
as $function$
declare
  v_device public.research_device_registrations%rowtype;
  v_old public.research_device_key_versions%rowtype;
  v_new public.research_device_key_versions%rowtype;
begin
  if coalesce(auth.role(),'') <> 'service_role' then
    raise exception using errcode='42501', message='DEVICE_KEY_ROTATION_GATEWAY_ONLY';
  end if;
  if p_actor_user_id is null or p_device_id is null
    or p_expected_active_key_version is null or p_expected_active_key_version < 1
    or p_successor_key_version is null or p_successor_key_version <= p_expected_active_key_version
    or p_manifest_digest is null or p_manifest_digest !~ '^[0-9a-f]{64}$'
    or p_migrated_item_count is null or p_migrated_item_count < 0
    or p_signature_reference is null or p_signature_reference !~ '^[0-9a-f]{64}$' then
    raise exception using errcode='22023', message='DEVICE_KEY_ROTATION_ACTIVATION_INPUT_INVALID';
  end if;

  select * into v_device
  from public.research_device_registrations d
  where d.id=p_device_id and d.user_id=p_actor_user_id and d.status='active'
    and d.key_version=p_expected_active_key_version
  for update;
  if not found then
    raise exception using errcode='42501', message='ACTIVE_DEVICE_KEY_VERSION_REQUIRED';
  end if;

  select * into v_old
  from public.research_device_key_versions k
  where k.device_registration_id=v_device.id
    and k.vdc_id=v_device.vdc_id and k.user_id=v_device.user_id
    and k.key_version=p_expected_active_key_version and k.status='active'
  for update;
  if not found then
    raise exception using errcode='55000', message='ACTIVE_DEVICE_KEY_REGISTRY_MISMATCH';
  end if;

  select * into v_new
  from public.research_device_key_versions k
  where k.device_registration_id=v_device.id
    and k.vdc_id=v_device.vdc_id and k.user_id=v_device.user_id
    and k.key_version=p_successor_key_version and k.status='approved'
    and k.proof_verified_at is not null and k.approved_by is not null
    and k.approved_by <> p_actor_user_id
  for update;
  if not found then
    raise exception using errcode='55000', message='INDEPENDENTLY_APPROVED_SUCCESSOR_KEY_REQUIRED';
  end if;

  update public.research_device_key_versions
  set status='retired', updated_at=now()
  where id=v_old.id and status='active';

  update public.research_device_key_versions
  set status='active',
      activation_manifest_digest=p_manifest_digest,
      activation_item_count=p_migrated_item_count,
      activation_signature_reference=p_signature_reference,
      activated_at=now(),
      updated_at=now()
  where id=v_new.id and status='approved';

  update public.research_device_registrations
  set key_version=v_new.key_version,
      public_key_jwk=v_new.agreement_public_key_jwk,
      public_key_fingerprint=v_new.agreement_fingerprint,
      proof_signing_public_key_jwk=v_new.signing_public_key_jwk,
      proof_signing_fingerprint=v_new.signing_fingerprint,
      updated_at=now()
  where id=v_device.id and user_id=p_actor_user_id
    and status='active' and key_version=p_expected_active_key_version;

  if not found then
    raise exception using errcode='40001', message='DEVICE_KEY_ROTATION_POINTER_UPDATE_FAILED';
  end if;

  insert into public.research_device_events(
    vdc_id,device_registration_id,actor_user_id,event_type,event_data
  ) values (
    v_device.vdc_id,v_device.id,p_actor_user_id,'key_rotated',
    jsonb_build_object(
      'previous_key_version',p_expected_active_key_version,
      'active_key_version',v_new.key_version,
      'manifest_digest',p_manifest_digest,
      'migrated_item_count',p_migrated_item_count,
      'signature_reference',p_signature_reference
    )
  );

  return query select v_device.id,v_new.key_version,'retired'::text;
end;
$function$;

revoke all on function public.research_activate_device_key_rotation(
  uuid,uuid,integer,integer,text,bigint,text
) from public,anon,authenticated;
grant execute on function public.research_activate_device_key_rotation(
  uuid,uuid,integer,integer,text,bigint,text
) to service_role;

comment on function public.research_activate_device_key_rotation(
  uuid,uuid,integer,integer,text,bigint,text
) is
'Gateway-only atomic key activation. Caller must verify a successor-key signature over a canonical, complete queue-migration manifest before invoking. Never call directly from an untrusted client.';

commit;

      and activated_at is not null)
  );

create or replace function public.research_activate_device_key_rotation(
  p_actor_user_id uuid,
  p_device_id uuid,
  p_expected_active_key_version integer,
  p_successor_key_version integer,
  p_manifest_digest text,
  p_migrated_item_count bigint,
  p_signature_reference text
) returns table(device_id uuid, active_key_version integer, previous_key_status text)
language plpgsql security definer set search_path=''
as $function$
declare
  v_device public.research_device_registrations%rowtype;
  v_old public.research_device_key_versions%rowtype;
  v_new public.research_device_key_versions%rowtype;
begin
  if coalesce(auth.role(),'') <> 'service_role' then
    raise exception using errcode='42501', message='DEVICE_KEY_ROTATION_GATEWAY_ONLY';
  end if;
  if p_actor_user_id is null or p_device_id is null
    or p_expected_active_key_version is null or p_expected_active_key_version < 1
    or p_successor_key_version is null or p_successor_key_version <= p_expected_active_key_version
    or p_manifest_digest is null or p_manifest_digest !~ '^[0-9a-f]{64}$'
    or p_migrated_item_count is null or p_migrated_item_count < 0
    or p_signature_reference is null or p_signature_reference !~ '^[0-9a-f]{64}$' then
    raise exception using errcode='22023', message='DEVICE_KEY_ROTATION_ACTIVATION_INPUT_INVALID';
  end if;

  select * into v_device
  from public.research_device_registrations d
  where d.id=p_device_id and d.user_id=p_actor_user_id and d.status='active'
    and d.key_version=p_expected_active_key_version
  for update;
  if not found then
    raise exception using errcode='42501', message='ACTIVE_DEVICE_KEY_VERSION_REQUIRED';
  end if;

  select * into v_old
  from public.research_device_key_versions k
  where k.device_registration_id=v_device.id
    and k.vdc_id=v_device.vdc_id and k.user_id=v_device.user_id
    and k.key_version=p_expected_active_key_version and k.status='active'
  for update;
  if not found then
    raise exception using errcode='55000', message='ACTIVE_DEVICE_KEY_REGISTRY_MISMATCH';
  end if;

  select * into v_new
  from public.research_device_key_versions k
  where k.device_registration_id=v_device.id
    and k.vdc_id=v_device.vdc_id and k.user_id=v_device.user_id
    and k.key_version=p_successor_key_version and k.status='approved'
    and k.proof_verified_at is not null and k.approved_by is not null
    and k.approved_by <> p_actor_user_id
  for update;
  if not found then
    raise exception using errcode='55000', message='INDEPENDENTLY_APPROVED_SUCCESSOR_KEY_REQUIRED';
  end if;

  update public.research_device_key_versions
  set status='retired', updated_at=now()
  where id=v_old.id and status='active';

  update public.research_device_key_versions
  set status='active',
      activation_manifest_digest=p_manifest_digest,
      activation_item_count=p_migrated_item_count,
      activation_signature_reference=p_signature_reference,
      activated_at=now(),
      updated_at=now()
  where id=v_new.id and status='approved';

  update public.research_device_registrations
  set key_version=v_new.key_version,
      public_key_jwk=v_new.agreement_public_key_jwk,
      public_key_fingerprint=v_new.agreement_fingerprint,
      proof_signing_public_key_jwk=v_new.signing_public_key_jwk,
      proof_signing_fingerprint=v_new.signing_fingerprint,
      updated_at=now()
  where id=v_device.id and user_id=p_actor_user_id
    and status='active' and key_version=p_expected_active_key_version;

  if not found then
    raise exception using errcode='40001', message='DEVICE_KEY_ROTATION_POINTER_UPDATE_FAILED';
  end if;

  insert into public.research_device_events(
    vdc_id,device_registration_id,actor_user_id,event_type,event_data
  ) values (
    v_device.vdc_id,v_device.id,p_actor_user_id,'key_rotated',
    jsonb_build_object(
      'previous_key_version',p_expected_active_key_version,
      'active_key_version',v_new.key_version,
      'manifest_digest',p_manifest_digest,
      'migrated_item_count',p_migrated_item_count,
      'signature_reference',p_signature_reference
    )
  );

  return query select v_device.id,v_new.key_version,'retired'::text;
end;
$function$;

revoke all on function public.research_activate_device_key_rotation(
  uuid,uuid,integer,integer,text,bigint,text
) from public,anon,authenticated;
grant execute on function public.research_activate_device_key_rotation(
  uuid,uuid,integer,integer,text,bigint,text
) to service_role;

comment on function public.research_activate_device_key_rotation(
  uuid,uuid,integer,integer,text,bigint,text
) is
'Gateway-only atomic key activation. Caller must verify a successor-key signature over a canonical, complete queue-migration manifest before invoking. Never call directly from an untrusted client.';

commit;
