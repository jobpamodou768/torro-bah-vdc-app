-- Minimal local-only PostgREST fixture for the gateway HTTP integration test.
-- This is intentionally not a production schema or a substitute for full VDC RLS tests.

 
create table public.research_device_registrations (
  id uuid primary key,
  user_id uuid not null,
  status text not null,
  key_version integer not null
);
create table public.research_device_key_versions (
  device_registration_id uuid not null,
  user_id uuid not null,
  key_version integer not null,
  status text not null,
  primary key (device_registration_id, key_version)
);
alter table public.research_device_registrations enable row level security;
alter table public.research_device_key_versions enable row level security;
grant usage on schema public to service_role;
grant select, insert, update on public.research_device_registrations to service_role;
grant select, insert, update on public.research_device_key_versions to service_role;

-- Minimal copy of the real VDC permission-engine contract for Auth/PostgREST
-- integration. Synthetic rows are inserted by the Deno test through service_role.
create table public.vdcs (id uuid primary key);
create table public.permissions (id uuid primary key, permission_code text not null unique);
create table public.user_accounts (id uuid primary key, member_id uuid, account_status text not null);
create table public.members (id uuid primary key, user_id uuid not null, status text not null, vdc_id uuid not null);
create table public.roles (id uuid primary key, role_code text not null, is_active boolean not null default true);
create table public.member_role_assignments (
  id uuid primary key, member_id uuid not null, role_id uuid not null, vdc_id uuid not null,
  is_active boolean not null default true, start_date date not null default current_date, end_date date
);
create table public.role_permissions (
  role_id uuid not null, permission_id uuid not null, primary key(role_id,permission_id)
);
alter table public.vdcs enable row level security;
alter table public.permissions enable row level security;
alter table public.user_accounts enable row level security;
alter table public.members enable row level security;
alter table public.roles enable row level security;
alter table public.member_role_assignments enable row level security;
alter table public.role_permissions enable row level security;
grant select, insert, update, delete on public.vdcs, public.permissions, public.user_accounts,
  public.members, public.roles, public.member_role_assignments, public.role_permissions to service_role;

create or replace function public.has_vdc_permission(p_permission_code text,p_vdc_id uuid)
returns boolean
language sql stable security definer
set search_path to ''
as $function$
  select exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id=ua.member_id
    join public.member_role_assignments a on a.member_id=m.id
    join public.roles r on r.id=a.role_id
    join public.role_permissions rp on rp.role_id=r.id
    join public.permissions p on p.id=rp.permission_id
    where ua.id=(select auth.uid())
      and ua.account_status='active'
      and m.user_id=ua.id
      and m.status='approved'
      and m.vdc_id=p_vdc_id
      and a.vdc_id=p_vdc_id
      and a.is_active=true
      and a.start_date<=current_date
      and (a.end_date is null or a.end_date>=current_date)
      and r.is_active=true
      and p.permission_code=p_permission_code
  );
$function$;
grant usage on schema public to authenticated;
revoke all on function public.has_vdc_permission(text,uuid) from public,anon;
grant execute on function public.has_vdc_permission(text,uuid) to authenticated;

notify pgrst, 'reload schema';


-- Local-only sync-challenge contract fixture. This exercises the gateway's real
-- Auth/PostgREST HTTP path without pretending this minimal schema is production.
alter table public.research_device_registrations
  add column vdc_id uuid,
  add column proof_signing_public_key_jwk jsonb,
  add column proof_signing_fingerprint text;

create table public.research_sync_eligibility (
  device_registration_id uuid primary key,
  vdc_id uuid not null,
  user_id uuid not null,
  study_id uuid not null,
  assignment_id uuid not null,
  interview_id uuid not null,
  fieldwork_status text not null,
  consent_status text not null,
  expected_revision integer not null
);
create table public.research_device_sync_challenges (
  id uuid primary key,
  vdc_id uuid not null,
  user_id uuid not null,
  device_registration_id uuid not null,
  assignment_id uuid not null,
  study_id uuid not null,
  interview_id uuid not null,
  expected_revision integer not null,
  batch_id uuid not null,
  key_version integer not null,
  nonce_sha256 bytea not null,
  payload_sha256 bytea not null,
  created_at timestamptz not null,
  expires_at timestamptz not null,
  consumed_at timestamptz
);
alter table public.research_sync_eligibility enable row level security;
alter table public.research_device_sync_challenges enable row level security;
grant select, insert, update, delete on public.research_sync_eligibility,
  public.research_device_sync_challenges to service_role;

create or replace function public.research_issue_device_sync_challenge(
  p_actor_user_id uuid, p_vdc_id uuid, p_device_id uuid, p_interview_id uuid,
  p_expected_revision integer, p_batch_id uuid, p_payload_sha256 bytea,
  p_nonce bytea, p_expires_at timestamptz
) returns table(challenge_id uuid)
language plpgsql security definer set search_path=''
as $function$
declare
  d public.research_device_registrations%rowtype;
  e public.research_sync_eligibility%rowtype;
  v_id uuid := gen_random_uuid();
begin
  if coalesce(auth.role(),'') <> 'service_role' then
    raise exception using errcode='42501', message='GATEWAY_ONLY';
  end if;
  select * into d from public.research_device_registrations
   where id=p_device_id and user_id=p_actor_user_id and vdc_id=p_vdc_id
     and status='active' for update;
  if not found then
    raise exception using errcode='42501', message='ACTIVE_APPROVED_DEVICE_REQUIRED';
  end if;
  select * into e from public.research_sync_eligibility
   where device_registration_id=p_device_id and user_id=p_actor_user_id
     and vdc_id=p_vdc_id and interview_id=p_interview_id;
  if not found or e.fieldwork_status <> 'authorized'
     or e.consent_status <> 'agreed' then
    raise exception using errcode='42501', message='ACTIVE_FIELDWORK_CONSENT_AND_INSTRUMENT_REQUIRED';
  end if;
  if e.expected_revision <> p_expected_revision then
    raise exception using errcode='40001', message='INTERVIEW_REVISION_OR_SCOPE_CONFLICT';
  end if;
  insert into public.research_device_sync_challenges(
    id,vdc_id,user_id,device_registration_id,assignment_id,study_id,interview_id,
    expected_revision,batch_id,key_version,nonce_sha256,payload_sha256,created_at,expires_at
  ) values (
    v_id,p_vdc_id,p_actor_user_id,p_device_id,e.assignment_id,e.study_id,p_interview_id,
    p_expected_revision,p_batch_id,d.key_version,p_nonce,p_payload_sha256,now(),p_expires_at
  );
  return query select v_id;
end;
$function$;
revoke all on function public.research_issue_device_sync_challenge(
  uuid,uuid,uuid,uuid,integer,uuid,bytea,bytea,timestamptz
) from public,anon,authenticated;
grant execute on function public.research_issue_device_sync_challenge(
  uuid,uuid,uuid,uuid,integer,uuid,bytea,bytea,timestamptz
) to service_role;
notify pgrst, 'reload schema';
