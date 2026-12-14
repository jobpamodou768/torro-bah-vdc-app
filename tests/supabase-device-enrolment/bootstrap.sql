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
    p_expected_revision,p_batch_id,d.key_version,extensions.digest(p_nonce,'sha256'),p_payload_sha256,now(),p_expires_at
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

-- Minimal local acceptance/receipt persistence contract. This fixture is only
-- for exercising the real gateway's authenticated HTTP and crypto boundary.
create table public.research_device_sync_batches (
  id uuid primary key default gen_random_uuid(),
  device_registration_id uuid not null,
  user_id uuid not null,
  batch_id uuid not null,
  payload_sha256 bytea not null,
  saved_count integer not null,
  new_revision integer not null,
  receipt_data jsonb not null,
  unique(device_registration_id,batch_id)
);
alter table public.research_device_sync_batches enable row level security;
grant select, insert, update, delete on public.research_device_sync_batches to service_role;

create or replace function public.research_accept_device_sync_batch(
  p_actor_user_id uuid, p_challenge_id uuid, p_nonce_sha256 bytea,
  p_payload_sha256 bytea, p_answers jsonb
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
  c public.research_device_sync_challenges%rowtype;
  d public.research_device_registrations%rowtype;
  prior public.research_device_sync_batches%rowtype;
  receipt jsonb;
  saved integer;
begin
  if coalesce(auth.role(),'') <> 'service_role' then
    raise exception using errcode='42501', message='GATEWAY_ONLY';
  end if;
  if jsonb_typeof(p_answers) <> 'array' or jsonb_array_length(p_answers) not between 1 and 100
    or octet_length(p_nonce_sha256) <> 32 or octet_length(p_payload_sha256) <> 32 then
    raise exception using errcode='22023', message='SYNC_BATCH_INPUT_INVALID';
  end if;
  select * into c from public.research_device_sync_challenges
    where id=p_challenge_id and user_id=p_actor_user_id for update;
  if not found then raise exception using errcode='42501', message='SYNC_CHALLENGE_INVALID'; end if;
  select * into prior from public.research_device_sync_batches
    where device_registration_id=c.device_registration_id and batch_id=c.batch_id;
  if found then
    if prior.payload_sha256=p_payload_sha256 and prior.payload_sha256=c.payload_sha256 then
      return prior.receipt_data || jsonb_build_object('idempotent_retry',true);
    end if;
    raise exception using errcode='23505', message='SYNC_BATCH_ID_PAYLOAD_CONFLICT';
  end if;
  if c.consumed_at is not null or c.expires_at <= now()
    or c.nonce_sha256 <> p_nonce_sha256 or c.payload_sha256 <> p_payload_sha256 then
    raise exception using errcode='42501', message='SYNC_CHALLENGE_INVALID_OR_PAYLOAD_MISMATCH';
  end if;
  select * into d from public.research_device_registrations
    where id=c.device_registration_id and user_id=p_actor_user_id
      and vdc_id=c.vdc_id and status='active' and key_version=c.key_version for update;
  if not found then raise exception using errcode='42501', message='ACTIVE_APPROVED_DEVICE_REQUIRED'; end if;
  if not exists(select 1 from public.research_sync_eligibility e
    where e.device_registration_id=d.id and e.user_id=p_actor_user_id
      and e.vdc_id=c.vdc_id and e.interview_id=c.interview_id
      and e.fieldwork_status='authorized' and e.consent_status='agreed'
      and e.expected_revision=c.expected_revision) then
    raise exception using errcode='42501', message='ACTIVE_AGREED_PARTICIPANT_CONSENT_REQUIRED';
  end if;
  if exists(select 1 from jsonb_array_elements(p_answers) a
    where jsonb_typeof(a) <> 'object' or a->>'question_id' <> 'synthetic-question'
      or a->>'answer_status' <> 'answered'
      or jsonb_typeof(a->'answer_value') <> 'string') then
    raise exception using errcode='22023', message='RESPONSE_ANSWER_SHAPE_INVALID';
  end if;
  if (select count(*) from jsonb_array_elements(p_answers)) <>
     (select count(distinct a->>'question_id') from jsonb_array_elements(p_answers) a) then
    raise exception using errcode='22023', message='DUPLICATE_RESPONSE_QUESTION';
  end if;
  saved := jsonb_array_length(p_answers);
  receipt := jsonb_build_object(
    'receipt_version',1,'challenge_id',c.id,'batch_id',c.batch_id,
    'interview_id',c.interview_id,'device_id',d.id,'saved_count',saved,
    'previous_revision',c.expected_revision,'new_revision',c.expected_revision+1,
    'payload_sha256',encode(c.payload_sha256,'hex'),
    'accepted_at',now(),'status','accepted'
  );
  insert into public.research_device_sync_batches(
    device_registration_id,user_id,batch_id,payload_sha256,saved_count,new_revision,receipt_data
  ) values(d.id,p_actor_user_id,c.batch_id,c.payload_sha256,saved,c.expected_revision+1,receipt);
  update public.research_device_sync_challenges set consumed_at=now() where id=c.id;
  update public.research_sync_eligibility set expected_revision=c.expected_revision+1
    where device_registration_id=d.id;
  return receipt;
end;
$function$;
revoke all on function public.research_accept_device_sync_batch(uuid,uuid,bytea,bytea,jsonb)
  from public,anon,authenticated;
grant execute on function public.research_accept_device_sync_batch(uuid,uuid,bytea,bytea,jsonb)
  to service_role;
notify pgrst, 'reload schema';

-- Minimal local enrolment HTTP contract. The actual gateway still performs
-- Auth, permission, key validation, nonce checks and P-256 proof verification.
alter table public.research_device_registrations
  add column study_id uuid,
  add column fieldwork_authorization_id uuid,
  add column assignment_id uuid,
  add column device_label text,
  add column platform text,
  add column key_algorithm text,
  add column public_key_jwk jsonb,
  add column public_key_fingerprint text,
  add column proof_algorithm text,
  add column assurance_level text,
  add column proof_verified_at timestamptz,
  add column proof_verification_reference text;

create table public.research_studies (
  id uuid primary key, vdc_id uuid not null, status text not null
);
create table public.research_fieldwork_authorizations (
  id uuid primary key, vdc_id uuid not null, study_id uuid not null,
  fieldwork_start date not null, fieldwork_end date not null, status text not null,
  instrument_id uuid not null, instrument_version integer not null, instrument_digest text not null
);
create table public.research_instruments (
  id uuid primary key, vdc_id uuid not null, study_id uuid not null,
  instrument_version integer not null, content_digest text not null, status text not null,
  approved_by uuid not null, created_by uuid not null
);
create table public.research_enumerator_assignments (
  id uuid primary key, vdc_id uuid not null, study_id uuid not null,
  fieldwork_authorization_id uuid not null, enumerator_user_id uuid not null,
  assignment_start date not null, assignment_end date not null, status text not null
);
create table public.research_device_enrolment_challenges (
  id uuid primary key default gen_random_uuid(), vdc_id uuid not null, user_id uuid not null,
  study_id uuid not null, assignment_id uuid not null, device_registration_id uuid,
  signing_fingerprint text not null, agreement_fingerprint text not null,
  nonce_sha256 bytea not null, created_at timestamptz not null default now(),
  expires_at timestamptz not null, consumed_at timestamptz
);
create table public.research_device_events (
  id uuid primary key default gen_random_uuid(), vdc_id uuid not null,
  device_registration_id uuid not null, actor_user_id uuid,
  event_type text not null, event_data jsonb not null default '{}'::jsonb,
  occurred_at timestamptz not null default now()
);
alter table public.research_studies enable row level security;
alter table public.research_fieldwork_authorizations enable row level security;
alter table public.research_instruments enable row level security;
alter table public.research_enumerator_assignments enable row level security;
alter table public.research_device_enrolment_challenges enable row level security;
alter table public.research_device_events enable row level security;
grant select, insert, update, delete on public.research_studies,
  public.research_fieldwork_authorizations, public.research_instruments,
  public.research_enumerator_assignments, public.research_device_enrolment_challenges,
  public.research_device_events to service_role;

create or replace function public.research_start_device_enrolment(
 p_actor_user_id uuid,p_vdc_id uuid,p_study_id uuid,p_authorization_id uuid,
 p_assignment_id uuid,p_device_label text,p_platform text,
 p_agreement_public_jwk jsonb,p_agreement_fingerprint text,
 p_signing_public_jwk jsonb,p_signing_fingerprint text,
 p_nonce bytea,p_expires_at timestamptz
) returns table(device_id uuid,challenge_id uuid)
language plpgsql security definer set search_path=''
as $function$
declare
 d_id uuid;
 c_id uuid;
 v_existing public.research_device_registrations%rowtype;
begin
 if coalesce(auth.role(),'') <> 'service_role' then
  raise exception using errcode='42501', message='GATEWAY_ONLY';
 end if;
 if not exists(
  select 1 from public.research_enumerator_assignments a
  join public.research_fieldwork_authorizations f
    on f.id=a.fieldwork_authorization_id and f.vdc_id=a.vdc_id and f.study_id=a.study_id
  join public.research_studies s on s.id=a.study_id and s.vdc_id=a.vdc_id
  join public.research_instruments i
    on i.id=f.instrument_id and i.vdc_id=f.vdc_id and i.study_id=f.study_id
  join public.user_accounts ua on ua.id=a.enumerator_user_id and ua.account_status='active'
  join public.members m on m.id=ua.member_id and m.user_id=ua.id
  where a.id=p_assignment_id and a.vdc_id=p_vdc_id and a.study_id=p_study_id
    and a.fieldwork_authorization_id=p_authorization_id and a.enumerator_user_id=p_actor_user_id
    and a.status='active' and current_date between a.assignment_start and a.assignment_end
    and f.status='authorized' and current_date between f.fieldwork_start and f.fieldwork_end
    and s.status in ('approved','active') and i.status='approved'
    and i.approved_by<>i.created_by and i.content_digest=f.instrument_digest
    and m.status='approved' and m.vdc_id=p_vdc_id
 ) then raise exception using errcode='42501', message='ACTIVE_APPROVED_FIELDWORK_ASSIGNMENT_REQUIRED'; end if;

 -- Mirror the production transaction lock and rolling per-user/VDC limit.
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
  d_id:=v_existing.id;
  update public.research_device_registrations
   set device_label=btrim(p_device_label),platform=p_platform
   where id=d_id;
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
  d_id:=gen_random_uuid();
  insert into public.research_device_registrations(
   id,user_id,status,key_version,vdc_id,study_id,fieldwork_authorization_id,assignment_id,
   device_label,platform,key_algorithm,public_key_jwk,public_key_fingerprint,
   proof_algorithm,proof_signing_public_key_jwk,proof_signing_fingerprint,assurance_level
  ) values(
   d_id,p_actor_user_id,'pending_proof',1,p_vdc_id,p_study_id,p_authorization_id,p_assignment_id,
   btrim(p_device_label),p_platform,'ECDH-P256',p_agreement_public_jwk,p_agreement_fingerprint,
   'ECDSA-P256-SHA256',p_signing_public_jwk,p_signing_fingerprint,'browser_non_hardware'
  );
 end if;

 if exists(
  select 1 from public.research_device_enrolment_challenges c
  where c.device_registration_id=d_id and c.consumed_at is null and c.expires_at>now()
 ) then
  raise exception using errcode='55000',message='DEVICE_ENROLMENT_CHALLENGE_ALREADY_ACTIVE';
 end if;

 c_id:=gen_random_uuid();
 insert into public.research_device_enrolment_challenges(
  id,vdc_id,user_id,study_id,assignment_id,device_registration_id,
  signing_fingerprint,agreement_fingerprint,nonce_sha256,expires_at
 ) values(
  c_id,p_vdc_id,p_actor_user_id,p_study_id,p_assignment_id,d_id,
  p_signing_fingerprint,p_agreement_fingerprint,extensions.digest(p_nonce,'sha256'),p_expires_at
 );
 insert into public.research_device_events(vdc_id,device_registration_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,d_id,p_actor_user_id,'registration_requested',jsonb_build_object('challenge_id',c_id));
 return query select d_id,c_id;
end;
$function$;
revoke all on function public.research_start_device_enrolment(
 uuid,uuid,uuid,uuid,uuid,text,text,jsonb,text,jsonb,text,bytea,timestamptz
) from public,anon,authenticated;
grant execute on function public.research_start_device_enrolment(
 uuid,uuid,uuid,uuid,uuid,text,text,jsonb,text,jsonb,text,bytea,timestamptz
) to service_role;

create or replace function public.research_complete_device_enrolment_proof(
 p_challenge_id uuid,p_actor_user_id uuid,p_nonce_sha256 bytea,
 p_signing_fingerprint text,p_agreement_fingerprint text,p_verification_reference text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare c public.research_device_enrolment_challenges%rowtype;
begin
 if coalesce(auth.role(),'') <> 'service_role' then
  raise exception using errcode='42501', message='GATEWAY_ONLY';
 end if;
 select * into c from public.research_device_enrolment_challenges
  where id=p_challenge_id and user_id=p_actor_user_id and consumed_at is null
    and expires_at>now() and nonce_sha256=p_nonce_sha256
    and signing_fingerprint=p_signing_fingerprint and agreement_fingerprint=p_agreement_fingerprint
  for update;
 if not found then raise exception using errcode='42501', message='DEVICE_ENROLMENT_CHALLENGE_INVALID'; end if;
 update public.research_device_registrations
  set status='pending_approval',proof_verified_at=now(),
    proof_verification_reference=p_verification_reference
  where id=c.device_registration_id and user_id=p_actor_user_id
    and status='pending_proof' and proof_signing_fingerprint=p_signing_fingerprint
    and public_key_fingerprint=p_agreement_fingerprint;
 if not found then raise exception using errcode='42501', message='DEVICE_ENROLMENT_DEVICE_BINDING_INVALID'; end if;
 update public.research_device_enrolment_challenges set consumed_at=now() where id=c.id;
 insert into public.research_device_events(vdc_id,device_registration_id,actor_user_id,event_type,event_data)
 values(c.vdc_id,c.device_registration_id,p_actor_user_id,'proof_verified',
   jsonb_build_object('challenge_id',c.id,'verification_reference',p_verification_reference));
 return c.device_registration_id;
end;
$function$;
revoke all on function public.research_complete_device_enrolment_proof(uuid,uuid,bytea,text,text,text)
 from public,anon,authenticated;
grant execute on function public.research_complete_device_enrolment_proof(uuid,uuid,bytea,text,text,text)
 to service_role;
notify pgrst, 'reload schema';

-- Device-manager decision boundary used by the local authenticated HTTP test.
alter table public.research_device_registrations
  add column approved_by uuid,
  add column approved_at timestamptz,
  add column approval_reason text,
  add column revoked_by uuid,
  add column revoked_at timestamptz,
  add column revocation_reason text;

create or replace function public.research_decide_device_registration(
 p_vdc_id uuid,p_device_id uuid,p_decision text,p_reason text default null
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 actor_id uuid := auth.uid();
 d public.research_device_registrations%rowtype;
begin
 if actor_id is null or not public.has_vdc_permission('manage_research_devices',p_vdc_id) then
  raise exception using errcode='42501',message='DEVICE_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_decision not in ('approve','reject','revoke') then
  raise exception using errcode='22023',message='DEVICE_DECISION_INVALID';
 end if;
 if p_decision in ('reject','revoke') and length(btrim(coalesce(p_reason,''))) not between 5 and 1000 then
  raise exception using errcode='22023',message='DEVICE_DECISION_REASON_REQUIRED';
 end if;
 select * into d from public.research_device_registrations
  where id=p_device_id and vdc_id=p_vdc_id for update;
 if not found then raise exception using errcode='22023',message='DEVICE_REGISTRATION_NOT_FOUND'; end if;
 if d.user_id=actor_id then
  raise exception using errcode='42501',message='DEVICE_SELF_APPROVAL_NOT_ALLOWED';
 end if;
 if p_decision='approve' then
  if d.status<>'pending_approval' or d.proof_verified_at is null then
   raise exception using errcode='55000',message='VERIFIED_DEVICE_PROOF_REQUIRED_BEFORE_APPROVAL';
  end if;
  update public.research_device_registrations
   set status='active',approved_by=actor_id,approved_at=now(),
     approval_reason=nullif(btrim(p_reason),'')
   where id=d.id;
  insert into public.research_device_events(vdc_id,device_registration_id,actor_user_id,event_type,event_data)
   values(p_vdc_id,d.id,actor_id,'approval_granted',jsonb_build_object('decision','approve'));
 elsif p_decision='reject' then
  if d.status not in ('pending_proof','pending_approval') then
   raise exception using errcode='55000',message='DEVICE_NOT_PENDING_DECISION';
  end if;
  update public.research_device_registrations
   set status='rejected',approval_reason=btrim(p_reason)
   where id=d.id;
  insert into public.research_device_events(vdc_id,device_registration_id,actor_user_id,event_type,event_data)
   values(p_vdc_id,d.id,actor_id,'approval_rejected',jsonb_build_object('decision','reject','reason',btrim(p_reason)));
 elsif p_decision='revoke' then
  if d.status<>'active' then raise exception using errcode='55000',message='ACTIVE_DEVICE_REQUIRED_FOR_REVOCATION'; end if;
  update public.research_device_registrations
   set status='revoked',revoked_by=actor_id,revoked_at=now(),revocation_reason=btrim(p_reason)
   where id=d.id;
  insert into public.research_device_events(vdc_id,device_registration_id,actor_user_id,event_type,event_data)
   values(p_vdc_id,d.id,actor_id,'device_revoked',jsonb_build_object('reason',btrim(p_reason)));
 else
  raise exception using errcode='22023',message='UNSUPPORTED_FIXTURE_DECISION';
 end if;
 return d.id;
end;
$function$;
revoke all on function public.research_decide_device_registration(uuid,uuid,text,text)
 from public,anon;
grant execute on function public.research_decide_device_registration(uuid,uuid,text,text)
 to authenticated;
notify pgrst, 'reload schema';
