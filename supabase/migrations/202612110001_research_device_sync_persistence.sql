-- Research device registration and offline-sync persistence foundation.
-- This migration intentionally creates no respondent-response table, collection
-- endpoint, or client-writable RPC. Device proof verification and sync acceptance
-- must be performed by the separately reviewed Edge gateway before records are
-- activated or accepted. Synthetic test fixtures only.
begin;

-- Bind a device to the exact VDC, study, authorisation, assignment and user.
-- The additional unique key permits a composite FK that prevents a device from
-- being rebound to another enumerator's assignment by changing client IDs.
create unique index if not exists research_enumerator_assignment_device_binding_uq
 on public.research_enumerator_assignments
 (id,vdc_id,study_id,fieldwork_authorization_id,enumerator_user_id);
create unique index if not exists research_enumerator_assignment_user_binding_uq
 on public.research_enumerator_assignments(id,vdc_id,study_id,enumerator_user_id);

create table if not exists public.research_device_registrations (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 user_id uuid not null references auth.users(id) on delete restrict,
 study_id uuid not null,
 fieldwork_authorization_id uuid not null,
 assignment_id uuid not null,
 device_label text not null,
 platform text not null check(platform in ('pwa','android','ios','desktop','other')),
 key_algorithm text not null check(key_algorithm='ECDH-P256'),
 public_key_jwk jsonb not null check(jsonb_typeof(public_key_jwk)='object'),
 public_key_fingerprint text not null check(public_key_fingerprint ~ '^[0-9a-f]{64}$'),
 proof_algorithm text not null check(proof_algorithm='ECDSA-P256-SHA256'),
 proof_signing_public_key_jwk jsonb not null check(jsonb_typeof(proof_signing_public_key_jwk)='object'),
 proof_signing_fingerprint text not null check(proof_signing_fingerprint ~ '^[0-9a-f]{64}$'),
 key_version integer not null default 1 check(key_version>0),
 assurance_level text not null check(assurance_level in ('browser_non_hardware','platform_attested')),
 status text not null default 'pending_proof'
  check(status in ('pending_proof','pending_approval','active','rejected','revoked')),
 proof_verified_at timestamptz,
 proof_verification_reference text,
 approved_by uuid references auth.users(id) on delete restrict,
 approved_at timestamptz,
 approval_reason text,
 revoked_by uuid references auth.users(id) on delete restrict,
 revoked_at timestamptz,
 revocation_reason text,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(id,vdc_id),
 unique(id,vdc_id,user_id,study_id,assignment_id),
 unique(id,vdc_id,user_id,study_id,fieldwork_authorization_id,assignment_id,key_version),
 unique(vdc_id,user_id,study_id,assignment_id,public_key_fingerprint),
 foreign key(study_id,vdc_id)
  references public.research_studies(id,vdc_id) on delete restrict,
 foreign key(fieldwork_authorization_id,vdc_id)
  references public.research_fieldwork_authorizations(id,vdc_id) on delete restrict,
 foreign key(assignment_id,vdc_id,study_id,fieldwork_authorization_id,user_id)
  references public.research_enumerator_assignments
  (id,vdc_id,study_id,fieldwork_authorization_id,enumerator_user_id) on delete restrict,
 check(length(btrim(device_label)) between 2 and 100),
 check(
  (status='pending_proof' and proof_verified_at is null and approved_at is null and approved_by is null and revoked_at is null)
  or (status='pending_approval' and proof_verified_at is not null and approved_at is null and approved_by is null and revoked_at is null)
  or (status='active' and proof_verified_at is not null and approved_at is not null and approved_by is not null and revoked_at is null)
  or (status='rejected' and revoked_at is null)
  or (status='revoked' and revoked_at is not null and revoked_by is not null)
 )
);

create index if not exists research_device_registrations_user_scope_idx
 on public.research_device_registrations(vdc_id,user_id,status);
create index if not exists research_device_registrations_assignment_scope_idx
 on public.research_device_registrations(vdc_id,assignment_id,status);

create table if not exists public.research_device_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 device_registration_id uuid not null,
 actor_user_id uuid references auth.users(id) on delete restrict,
 event_type text not null check(event_type in
  ('registration_requested','proof_verified','approval_granted','approval_rejected',
   'device_revoked','key_rotated','sync_challenge_issued','sync_batch_accepted',
   'sync_batch_retry','sync_batch_rejected')),
 event_data jsonb not null default '{}'::jsonb check(jsonb_typeof(event_data)='object'),
 occurred_at timestamptz not null default now(),
 foreign key(device_registration_id,vdc_id)
  references public.research_device_registrations(id,vdc_id) on delete restrict
);
create index if not exists research_device_events_scope_time_idx
 on public.research_device_events(vdc_id,device_registration_id,occurred_at desc);

create table if not exists public.research_device_enrolment_challenges (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 user_id uuid not null references auth.users(id) on delete restrict,
 study_id uuid not null,
 assignment_id uuid not null,
 device_registration_id uuid,
 signing_fingerprint text not null check(signing_fingerprint ~ '^[0-9a-f]{64}$'),
 agreement_fingerprint text not null check(agreement_fingerprint ~ '^[0-9a-f]{64}$'),
 nonce_sha256 bytea not null check(octet_length(nonce_sha256)=32),
 expires_at timestamptz not null,
 consumed_at timestamptz,
 created_at timestamptz not null default now(),
 foreign key(assignment_id,vdc_id,study_id,user_id)
  references public.research_enumerator_assignments(id,vdc_id,study_id,enumerator_user_id) on delete restrict,
 foreign key(device_registration_id,vdc_id,user_id,study_id,assignment_id)
  references public.research_device_registrations(id,vdc_id,user_id,study_id,assignment_id) on delete restrict,
 check(expires_at>created_at),
 check(consumed_at is null or consumed_at>=created_at)
);
create index if not exists research_device_enrolment_challenges_expiry_idx
 on public.research_device_enrolment_challenges(expires_at)
 where consumed_at is null;

create table if not exists public.research_device_sync_challenges (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 user_id uuid not null references auth.users(id) on delete restrict,
 device_registration_id uuid not null,
 assignment_id uuid not null,
 study_id uuid not null,
 interview_id uuid not null,
 expected_revision integer not null check(expected_revision>0),
 batch_id uuid not null,
 nonce_sha256 bytea not null check(octet_length(nonce_sha256)=32),
 payload_sha256 bytea not null check(octet_length(payload_sha256)=32),
 expires_at timestamptz not null,
 consumed_at timestamptz,
 created_at timestamptz not null default now(),
 foreign key(device_registration_id,vdc_id,user_id,study_id,assignment_id)
  references public.research_device_registrations
  (id,vdc_id,user_id,study_id,assignment_id) on delete restrict,
 foreign key(assignment_id,vdc_id)
  references public.research_enumerator_assignments(id,vdc_id) on delete restrict,
 check(expires_at>created_at),
 check(consumed_at is null or consumed_at>=created_at)
);
create index if not exists research_device_sync_challenges_expiry_idx
 on public.research_device_sync_challenges(expires_at)
 where consumed_at is null;
create index if not exists research_device_sync_challenges_interview_idx
 on public.research_device_sync_challenges(vdc_id,interview_id,created_at desc);

create table if not exists public.research_device_sync_batches (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 device_registration_id uuid not null,
 user_id uuid not null references auth.users(id) on delete restrict,
 assignment_id uuid not null,
 study_id uuid not null,
 interview_id uuid not null,
 batch_id uuid not null,
 payload_sha256 bytea not null check(octet_length(payload_sha256)=32),
 saved_count integer not null check(saved_count>=0),
 new_revision integer not null check(new_revision>0),
 receipt_data jsonb not null check(jsonb_typeof(receipt_data)='object'),
 accepted_at timestamptz not null default now(),
 unique(device_registration_id,batch_id),
 unique(id,vdc_id),
 foreign key(device_registration_id,vdc_id,user_id,study_id,assignment_id)
  references public.research_device_registrations
  (id,vdc_id,user_id,study_id,assignment_id) on delete restrict,
 foreign key(assignment_id,vdc_id)
  references public.research_enumerator_assignments(id,vdc_id) on delete restrict
);
create index if not exists research_device_sync_batches_scope_idx
 on public.research_device_sync_batches(vdc_id,study_id,accepted_at desc);

-- Append-only device history and receipts: no direct authenticated mutation.
create or replace function public.research_device_history_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_DEVICE_HISTORY_IS_APPEND_ONLY';
end;
$function$;
revoke all on function public.research_device_history_immutable() from public,anon,authenticated;
drop trigger if exists research_device_events_immutable on public.research_device_events;
create trigger research_device_events_immutable
 before update or delete on public.research_device_events
 for each row execute function public.research_device_history_immutable();
drop trigger if exists research_device_sync_batches_immutable on public.research_device_sync_batches;
create trigger research_device_sync_batches_immutable
 before update or delete on public.research_device_sync_batches
 for each row execute function public.research_device_history_immutable();

alter table public.research_device_registrations enable row level security;
alter table public.research_device_events enable row level security;
alter table public.research_device_enrolment_challenges enable row level security;
alter table public.research_device_sync_challenges enable row level security;
alter table public.research_device_sync_batches enable row level security;

drop policy if exists research_device_registrations_read on public.research_device_registrations;
create policy research_device_registrations_read on public.research_device_registrations
 for select to authenticated using (
  user_id=auth.uid()
  or public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
drop policy if exists research_device_events_read on public.research_device_events;
create policy research_device_events_read on public.research_device_events
 for select to authenticated using (
  exists(select 1 from public.research_device_registrations d
   where d.id=research_device_events.device_registration_id
    and d.vdc_id=research_device_events.vdc_id and d.user_id=auth.uid())
  or public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
drop policy if exists research_device_sync_batches_read on public.research_device_sync_batches;
create policy research_device_sync_batches_read on public.research_device_sync_batches
 for select to authenticated using (
  user_id=auth.uid()
  or public.has_vdc_permission('manage_research_enumerator_assignments',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );

-- No client can mint devices, challenges, receipts, or audit events directly.
revoke all on public.research_device_registrations,
 public.research_device_events,public.research_device_enrolment_challenges,
 public.research_device_sync_challenges,public.research_device_sync_batches
 from public,anon,authenticated;
grant select on public.research_device_registrations,
 public.research_device_events,public.research_device_sync_batches to authenticated;
grant all on public.research_device_registrations,
 public.research_device_events,public.research_device_enrolment_challenges,
 public.research_device_sync_challenges,public.research_device_sync_batches to service_role;

commit;
