-- DRAFT ONLY — server-side storage and controlled distribution of wrapped Research study keys.
-- No plaintext study data key is stored by PostgreSQL. Clients submit only per-device
-- AES-KW envelopes, and only a manager can create, populate, activate or revoke a version.

begin;

create table public.research_study_key_versions (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 key_version integer not null check (key_version > 0),
 status text not null default 'staging'
  check (status in ('staging','active','retired','revoked')),
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 activated_by uuid references auth.users(id) on delete restrict,
 activated_at timestamptz,
 retired_by uuid references auth.users(id) on delete restrict,
 retired_at timestamptz,
 retirement_reason text,
 revoked_by uuid references auth.users(id) on delete restrict,
 revoked_at timestamptz,
 revocation_reason text,
 unique (vdc_id,study_id,key_version),
 unique (id,vdc_id,study_id),
 foreign key (study_id,vdc_id)
  references public.research_studies(id,vdc_id) on delete restrict,
 check ((status not in ('active','retired','revoked')) or activated_at is not null),
 check ((status not in ('retired','revoked')) or
  (retired_at is not null and retired_by is not null and nullif(btrim(coalesce(retirement_reason,'')),'') is not null)),
 check ((status<>'revoked') or
  (revoked_at is not null and revoked_by is not null and nullif(btrim(coalesce(revocation_reason,'')),'') is not null))
);

create unique index research_study_key_one_active_version
 on public.research_study_key_versions(vdc_id,study_id)
 where status='active';

create table public.research_study_key_envelopes (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 key_version_id uuid not null,
 device_registration_id uuid not null,
 recipient_key_fingerprint text not null check (recipient_key_fingerprint ~ '^[a-f0-9]{64}$'),
 algorithm text not null check (algorithm='ECDH-P256-HKDF-SHA256-AES-KW-256'),
 key_algorithm text not null check (key_algorithm='AES-GCM-256'),
 ephemeral_public_key_jwk jsonb not null
  check (ephemeral_public_key_jwk->>'kty'='EC'
   and ephemeral_public_key_jwk->>'crv'='P-256'
   and coalesce(ephemeral_public_key_jwk->>'x','') ~ '^[A-Za-z0-9_-]{43}$'
   and coalesce(ephemeral_public_key_jwk->>'y','') ~ '^[A-Za-z0-9_-]{43}$'
   and not (ephemeral_public_key_jwk ? 'd')),
 hkdf_salt text not null check (hkdf_salt ~ '^[A-Za-z0-9_-]{43}$'),
 wrapped_study_key text not null check (wrapped_study_key ~ '^[A-Za-z0-9_-]{54}$'),
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 unique (key_version_id,device_registration_id),
 foreign key (key_version_id,vdc_id,study_id)
  references public.research_study_key_versions(id,vdc_id,study_id) on delete restrict,
 foreign key (device_registration_id,vdc_id)
  references public.research_device_registrations(id,vdc_id) on delete restrict
);

alter table public.research_study_key_versions enable row level security;
alter table public.research_study_key_envelopes enable row level security;
revoke all on table public.research_study_key_versions from public,anon,authenticated;
revoke all on table public.research_study_key_envelopes from public,anon,authenticated;

create policy research_study_key_versions_no_direct_client_access
 on public.research_study_key_versions for all to authenticated
 using (false) with check (false);
create policy research_study_key_envelopes_no_direct_client_access
 on public.research_study_key_envelopes for all to authenticated
 using (false) with check (false);

alter table public.research_access_events
 drop constraint research_access_events_action_check;
alter table public.research_access_events
 add constraint research_access_events_action_check check (action in (
  'view_identity','view_interview','view_sensitive_response','export','denied',
  'consent_withdrawal','retention_schedule','identity_anonymisation',
  'study_key_distribution','study_key_retrieval','study_key_rotation','study_key_revocation'
 ));

create or replace function public.research_create_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_study_status text;
 v_next_version integer;
 v_version_id uuid;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_key_version is null or p_key_version<1
  or nullif(btrim(coalesce(p_reason,'')),'') is null then
  raise exception using errcode='22023',message='INVALID_STUDY_KEY_VERSION_REQUEST';
 end if;
 select s.status into v_study_status from public.research_studies s
 where s.id=p_study_id and s.vdc_id=p_vdc_id for share;
 if not found or v_study_status in ('archived','completed') then
  raise exception using errcode='55000',message='STUDY_NOT_AVAILABLE_FOR_KEY_DISTRIBUTION';
 end if;
 select coalesce(max(k.key_version),0)+1 into v_next_version
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id;
 if p_key_version<>v_next_version then
  raise exception using errcode='22023',message='STUDY_KEY_VERSION_MUST_INCREASE_SEQUENTIALLY';
 end if;
 insert into public.research_study_key_versions(vdc_id,study_id,key_version,created_by)
 values(p_vdc_id,p_study_id,p_key_version,v_actor) returning id into v_version_id;
 insert into public.research_access_events(vdc_id,actor_user_id,action,target_table,target_record_id,purpose)
 values(p_vdc_id,v_actor,'study_key_distribution','research_study_key_versions',v_version_id,btrim(p_reason));
 return v_version_id;
end;
$function$;

create or replace function public.research_store_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_device_registration_id uuid,
 p_recipient_key_fingerprint text,p_ephemeral_public_key_jwk jsonb,
 p_hkdf_salt text,p_wrapped_study_key text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_version_id uuid;
 v_device_id uuid;
 v_envelope_id uuid;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_device_registration_id is null
  or coalesce(p_recipient_key_fingerprint,'') !~ '^[a-f0-9]{64}$'
  or p_ephemeral_public_key_jwk->>'kty'<>'EC'
  or p_ephemeral_public_key_jwk->>'crv'<>'P-256'
  or coalesce(p_ephemeral_public_key_jwk->>'x','') !~ '^[A-Za-z0-9_-]{43}$'
  or coalesce(p_ephemeral_public_key_jwk->>'y','') !~ '^[A-Za-z0-9_-]{43}$'
  or p_ephemeral_public_key_jwk ? 'd'
  or coalesce(p_hkdf_salt,'') !~ '^[A-Za-z0-9_-]{43}$'
  or coalesce(p_wrapped_study_key,'') !~ '^[A-Za-z0-9_-]{54}$' then
  raise exception using errcode='22023',message='INVALID_STUDY_KEY_ENVELOPE';
 end if;
 select k.id into v_version_id
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status='staging'
 for share;
 if not found then raise exception using errcode='55000',message='STUDY_KEY_VERSION_NOT_STAGING'; end if;
 select d.id into v_device_id
 from public.research_device_registrations d
 join public.user_accounts ua on ua.id=d.user_id
 join public.members m on m.id=ua.member_id
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.status='active' and d.public_key_fingerprint=p_recipient_key_fingerprint
  and ua.account_status='active' and m.user_id=ua.id
  and m.vdc_id=d.vdc_id and m.status='approved'
 for share of d,ua,m;
 if not found then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_RECIPIENT_DEVICE_REQUIRED';
 end if;
 insert into public.research_study_key_envelopes(
  vdc_id,study_id,key_version_id,device_registration_id,recipient_key_fingerprint,
  algorithm,key_algorithm,ephemeral_public_key_jwk,hkdf_salt,wrapped_study_key,created_by
 ) values (
  p_vdc_id,p_study_id,v_version_id,p_device_registration_id,p_recipient_key_fingerprint,
  'ECDH-P256-HKDF-SHA256-AES-KW-256','AES-GCM-256',
  p_ephemeral_public_key_jwk,p_hkdf_salt,p_wrapped_study_key,v_actor
 ) on conflict (key_version_id,device_registration_id) do nothing
 returning id into v_envelope_id;
 if v_envelope_id is null then
  select e.id into v_envelope_id
  from public.research_study_key_envelopes e
  where e.key_version_id=v_version_id
   and e.device_registration_id=p_device_registration_id
   and e.recipient_key_fingerprint=p_recipient_key_fingerprint
   and e.ephemeral_public_key_jwk=p_ephemeral_public_key_jwk
   and e.hkdf_salt=p_hkdf_salt
   and e.wrapped_study_key=p_wrapped_study_key;
  if not found then
   raise exception using errcode='23505',message='STUDY_KEY_ENVELOPE_ALREADY_EXISTS_WITH_DIFFERENT_CONTENT';
  end if;
  return v_envelope_id;
 end if;
 insert into public.research_access_events(vdc_id,actor_user_id,action,target_table,target_record_id,purpose)
 values(p_vdc_id,v_actor,'study_key_distribution','research_study_key_envelopes',v_envelope_id,
  'Wrapped study key envelope stored for an active approved device');
 return v_envelope_id;
end;
$function$;

create or replace function public.research_activate_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_version_id uuid;
 v_expected_devices integer;
 v_missing_devices integer;
 v_unregistered_assignees integer;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null then
  raise exception using errcode='22023',message='STUDY_KEY_ACTIVATION_REASON_REQUIRED';
 end if;
 select k.id into v_version_id from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id
  and k.key_version=p_key_version and k.status='staging' for update;
 if not found then raise exception using errcode='55000',message='STUDY_KEY_VERSION_NOT_STAGING'; end if;

 select count(*) into v_unregistered_assignees
 from public.research_assignments a
 join public.user_accounts ua on ua.id=a.assigned_to
 join public.members m on m.id=ua.member_id
 where a.vdc_id=p_vdc_id and a.study_id=p_study_id and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
  and ua.account_status='active' and m.user_id=ua.id
  and m.vdc_id=a.vdc_id and m.status='approved'
  and not exists (
   select 1 from public.research_device_registrations d
   where d.vdc_id=a.vdc_id and d.user_id=a.assigned_to and d.status='active'
  );
 if v_unregistered_assignees>0 then
  raise exception using errcode='55000',message='ACTIVE_ASSIGNEE_WITHOUT_APPROVED_DEVICE';
 end if;

 select count(distinct d.id) into v_expected_devices
 from public.research_assignments a
 join public.user_accounts ua on ua.id=a.assigned_to
 join public.members m on m.id=ua.member_id
 join public.research_device_registrations d
  on d.vdc_id=a.vdc_id and d.user_id=a.assigned_to and d.status='active'
 where a.vdc_id=p_vdc_id and a.study_id=p_study_id and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
  and ua.account_status='active' and m.user_id=ua.id
  and m.vdc_id=a.vdc_id and m.status='approved';
 if v_expected_devices=0 then
  raise exception using errcode='55000',message='ACTIVE_ASSIGNED_DEVICE_REQUIRED';
 end if;

 select count(*) into v_missing_devices
 from public.research_assignments a
 join public.user_accounts ua on ua.id=a.assigned_to
 join public.members m on m.id=ua.member_id
 join public.research_device_registrations d
  on d.vdc_id=a.vdc_id and d.user_id=a.assigned_to and d.status='active'
 where a.vdc_id=p_vdc_id and a.study_id=p_study_id and a.status='active'
  and (a.starts_at is null or a.starts_at<=now())
  and (a.ends_at is null or a.ends_at>=now())
  and ua.account_status='active' and m.user_id=ua.id
  and m.vdc_id=a.vdc_id and m.status='approved'
  and not exists (
   select 1 from public.research_study_key_envelopes e
   where e.key_version_id=v_version_id and e.device_registration_id=d.id
  );
 if v_missing_devices>0 then
  raise exception using errcode='55000',message='STUDY_KEY_ENVELOPE_MISSING_FOR_ASSIGNED_DEVICE';
 end if;

 update public.research_study_key_versions
 set status='retired',retired_by=v_actor,retired_at=now(),
  retirement_reason='Superseded by key version '||p_key_version::text
 where vdc_id=p_vdc_id and study_id=p_study_id and status='active';
 update public.research_study_key_versions
 set status='active',activated_by=v_actor,activated_at=now()
 where id=v_version_id;
 insert into public.research_access_events(vdc_id,actor_user_id,action,target_table,target_record_id,purpose)
 values(p_vdc_id,v_actor,'study_key_rotation','research_study_key_versions',v_version_id,btrim(p_reason));
end;
$function$;

create or replace function public.research_get_study_key_envelope(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_device_registration_id uuid
)
returns table(
 algorithm text,key_algorithm text,vdc_id uuid,study_id uuid,key_version integer,
 recipient_device_registration_id uuid,recipient_key_fingerprint text,
 ephemeral_public_key_jwk jsonb,hkdf_salt text,wrapped_study_key text
)
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_status text;
 v_device_id uuid;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select k.status into v_status from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for share;
 if not found or v_status not in ('active','retired') then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_NOT_AVAILABLE';
 end if;
 select d.id into v_device_id
 from public.research_device_registrations d
 join public.user_accounts ua on ua.id=d.user_id
 join public.members m on m.id=ua.member_id
 where d.id=p_device_registration_id and d.vdc_id=p_vdc_id
  and d.user_id=v_actor and d.status='active'
  and ua.account_status='active' and m.user_id=ua.id
  and m.vdc_id=d.vdc_id and m.status='approved'
 for share of d,ua,m;
 if not found then
  raise exception using errcode='42501',message='ACTIVE_APPROVED_OWN_DEVICE_REQUIRED';
 end if;
 if not (
  (public.has_vdc_permission('collect_research',p_vdc_id)
   and exists (
    select 1 from public.research_assignments a
    where a.vdc_id=p_vdc_id and a.study_id=p_study_id
     and a.assigned_to=v_actor and a.status='active'
     and (a.starts_at is null or a.starts_at<=now())
     and (a.ends_at is null or a.ends_at>=now())
   ))
  or public.has_vdc_permission('view_restricted_research',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='STUDY_KEY_ACCESS_NOT_AUTHORISED';
 end if;
 return query
 select e.algorithm,e.key_algorithm,e.vdc_id,e.study_id,p_key_version,
  e.device_registration_id,e.recipient_key_fingerprint,e.ephemeral_public_key_jwk,
  e.hkdf_salt,e.wrapped_study_key
 from public.research_study_key_envelopes e
 join public.research_study_key_versions k on k.id=e.key_version_id
 where e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and k.key_version=p_key_version and e.device_registration_id=p_device_registration_id;
 if not found then raise exception using errcode='P0002',message='STUDY_KEY_ENVELOPE_NOT_FOUND_FOR_DEVICE'; end if;
 insert into public.research_access_events(vdc_id,actor_user_id,action,target_table,target_record_id,purpose)
 select p_vdc_id,v_actor,'study_key_retrieval','research_study_key_envelopes',e.id,
  'Study key envelope retrieved by its registered device owner'
 from public.research_study_key_envelopes e
 join public.research_study_key_versions k on k.id=e.key_version_id
 where e.vdc_id=p_vdc_id and e.study_id=p_study_id
  and k.key_version=p_key_version and e.device_registration_id=p_device_registration_id;
end;
$function$;

create or replace function public.research_revoke_study_key_version(
 p_vdc_id uuid,p_study_id uuid,p_key_version integer,p_reason text
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_version_id uuid;
 v_status text;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='STUDY_KEY_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null then
  raise exception using errcode='22023',message='STUDY_KEY_REVOCATION_REASON_REQUIRED';
 end if;
 select k.id,k.status into v_version_id,v_status
 from public.research_study_key_versions k
 where k.vdc_id=p_vdc_id and k.study_id=p_study_id and k.key_version=p_key_version
 for update;
 if not found or v_status<>'retired' then
  raise exception using errcode='55000',message='ONLY_RETIRED_STUDY_KEY_VERSION_CAN_BE_REVOKED';
 end if;
 if exists (
  select 1 from public.research_sensitive_responses sr
  where sr.vdc_id=p_vdc_id and sr.key_version=p_key_version::text
 ) or exists (
  select 1 from public.research_respondents_private rp
  where rp.vdc_id=p_vdc_id and rp.identity_key_version=p_key_version::text
 ) then
  raise exception using errcode='55000',message='STUDY_KEY_VERSION_STILL_PROTECTS_STORED_DATA';
 end if;
 update public.research_study_key_versions
 set status='revoked',revoked_by=v_actor,revoked_at=now(),revocation_reason=btrim(p_reason)
 where id=v_version_id;
 insert into public.research_access_events(vdc_id,actor_user_id,action,target_table,target_record_id,purpose)
 values(p_vdc_id,v_actor,'study_key_revocation','research_study_key_versions',v_version_id,btrim(p_reason));
end;
$function$;

revoke all on function public.research_create_study_key_version(uuid,uuid,integer,text) from public,anon,authenticated;
revoke all on function public.research_store_study_key_envelope(uuid,uuid,integer,uuid,text,jsonb,text,text) from public,anon,authenticated;
revoke all on function public.research_activate_study_key_version(uuid,uuid,integer,text) from public,anon,authenticated;
revoke all on function public.research_get_study_key_envelope(uuid,uuid,integer,uuid) from public,anon,authenticated;
revoke all on function public.research_revoke_study_key_version(uuid,uuid,integer,text) from public,anon,authenticated;

grant execute on function public.research_create_study_key_version(uuid,uuid,integer,text) to authenticated;
grant execute on function public.research_store_study_key_envelope(uuid,uuid,integer,uuid,text,jsonb,text,text) to authenticated;
grant execute on function public.research_activate_study_key_version(uuid,uuid,integer,text) to authenticated;
grant execute on function public.research_get_study_key_envelope(uuid,uuid,integer,uuid) to authenticated;
grant execute on function public.research_revoke_study_key_version(uuid,uuid,integer,text) to authenticated;

comment on table public.research_study_key_versions is
'Server-side lifecycle metadata for versioned client-side study data keys. No plaintext study key is stored.';
comment on table public.research_study_key_envelopes is
'Per-device AES-KW wrapped study keys. Each envelope is bound to the recipient device public-key fingerprint.';
comment on function public.research_get_study_key_envelope(uuid,uuid,integer,uuid) is
'Returns only the requesting authenticated users own device envelope after active device, approved membership and study permission checks. Retired versions remain readable for historical decryption; revoked versions do not.';

commit;
