-- DESIGN DRAFT ONLY — NOT A DEPLOYMENT MIGRATION.
-- Research, Statistics & Community Intelligence
-- Targeted to the existing public.vdcs and public.has_vdc_permission(text, uuid)
-- conventions. Review and test against an isolated Supabase branch before use.
--
-- This file intentionally lives under docs/sql-drafts, not supabase/migrations.
-- It creates no objects until a separately reviewed migration is prepared.
--
-- Security principles:
-- * Every tenant-owned row carries vdc_id and composite FKs prevent cross-VDC links.
-- * No role_permissions rows are inserted here: role mapping requires approval.
-- * Respondent identity is isolated and not directly readable by enumerators.
-- * No DELETE grants; history is retained.
-- * RLS and explicit Data API grants are separate controls.

begin;

-- Permission catalogue only. These do not grant permissions to any role.
insert into public.permissions (permission_code, permission_name, description)
values
 ('manage_research','Manage Research','Configure studies, questionnaires, versions and assignments.'),
 ('collect_research','Collect Research','Conduct and submit assigned community interviews.'),
 ('review_research','Review Research','Quality-review submissions and return them for correction.'),
 ('verify_research','Verify Research','Independently verify evidence and data quality.'),
 ('approve_research_findings','Approve Research Findings','Approve findings for official VDC use.'),
 ('publish_research_statistics','Publish Research Statistics','Publish approved disclosure-safe aggregate statistics.'),
 ('view_research_aggregates','View Research Aggregates','View approved aggregate statistics.'),
 ('view_restricted_research','View Restricted Research','Access restricted respondent identity and respondent-level records.'),
 ('audit_research_history','Audit Research History','Inspect research lifecycle and restricted-data access history.'),
 ('manage_research_devices','Manage Research Devices','Approve, suspend and revoke research device registrations.')
on conflict (permission_code) do nothing;

create table public.research_studies (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 study_code text not null,
 title text not null,
 purpose text not null,
 methodology text,
 start_date date,
 end_date date,
 status text not null default 'draft'
  check (status in ('draft','active','paused','completed','archived')),
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique (vdc_id, study_code),
 unique (id, vdc_id),
 check (end_date is null or start_date is null or end_date >= start_date)
);

create table public.research_questionnaires (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 questionnaire_code text not null,
 title text not null,
 category text not null,
 description text,
 is_active boolean not null default true,
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 unique (vdc_id, questionnaire_code),
 unique (id, vdc_id)
);

create table public.research_questionnaire_versions (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 questionnaire_id uuid not null,
 version_number integer not null check (version_number > 0),
 status text not null default 'draft'
  check (status in ('draft','field_test','published','retired')),
 consent_text text not null,
 instrument_notes text,
 immutable_at timestamptz,
 published_by uuid references auth.users(id) on delete restrict,
 published_at timestamptz,
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 unique (questionnaire_id, version_number),
 unique (id, vdc_id),
 unique (id, vdc_id, questionnaire_id),
 foreign key (questionnaire_id, vdc_id)
  references public.research_questionnaires(id, vdc_id) on delete restrict,
 check ((status <> 'published') or (published_at is not null and immutable_at is not null))
);

create table public.research_study_instruments (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 questionnaire_id uuid not null,
 questionnaire_version_id uuid not null,
 is_required boolean not null default true,
 created_at timestamptz not null default now(),
 unique (study_id, questionnaire_version_id),
 unique (id, vdc_id),
 foreign key (study_id, vdc_id)
  references public.research_studies(id, vdc_id) on delete restrict,
 foreign key (questionnaire_id, vdc_id)
  references public.research_questionnaires(id, vdc_id) on delete restrict,
 foreign key (questionnaire_version_id, vdc_id, questionnaire_id)
  references public.research_questionnaire_versions(id, vdc_id, questionnaire_id) on delete restrict
);

create table public.research_questions (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 questionnaire_version_id uuid not null,
 question_code text not null,
 question_text text not null,
 help_text text,
 section_code text,
 display_order integer not null default 0,
 response_type text not null check (response_type in
  ('short_text','long_text','integer','decimal','date','boolean','single_choice','multiple_choice','location','none')),
 is_required boolean not null default false,
 is_sensitive boolean not null default false,
 sensitivity_reason text,
 allow_prefer_not_to_answer boolean not null default true,
 validation_rules jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now(),
 unique (questionnaire_version_id, question_code),
 unique (id, vdc_id, questionnaire_version_id),
 foreign key (questionnaire_version_id, vdc_id)
  references public.research_questionnaire_versions(id, vdc_id) on delete restrict,
 check (not is_sensitive or nullif(btrim(coalesce(sensitivity_reason,'')),'') is not null),
 check (not is_sensitive or not is_required)
);

create table public.research_question_options (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 questionnaire_version_id uuid not null,
 question_id uuid not null,
 option_code text not null,
 option_label text not null,
 display_order integer not null default 0,
 is_active boolean not null default true,
 unique (question_id, option_code),
 unique (id, vdc_id, questionnaire_version_id),
 foreign key (question_id, vdc_id, questionnaire_version_id)
  references public.research_questions(id, vdc_id, questionnaire_version_id) on delete restrict
);

create table public.research_question_rules (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 questionnaire_version_id uuid not null,
 source_question_id uuid not null,
 target_question_id uuid not null,
 rule_type text not null check (rule_type in ('show','hide','require','follow_up','skip_to')),
 operator text not null check (operator in ('equals','not_equals','contains','not_contains','greater_than','less_than','answered','not_answered')),
 comparison_value jsonb,
 created_at timestamptz not null default now(),
 foreign key (source_question_id, vdc_id, questionnaire_version_id)
  references public.research_questions(id, vdc_id, questionnaire_version_id) on delete restrict,
 foreign key (target_question_id, vdc_id, questionnaire_version_id)
  references public.research_questions(id, vdc_id, questionnaire_version_id) on delete restrict,
 check (source_question_id <> target_question_id)
);

create table public.research_assignments (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 assigned_to uuid not null references auth.users(id) on delete restrict,
 assigned_by uuid not null references auth.users(id) on delete restrict,
 assignment_scope jsonb not null default '{}'::jsonb,
 starts_at timestamptz,
 ends_at timestamptz,
 status text not null default 'active' check (status in ('active','paused','completed','revoked')),
 created_at timestamptz not null default now(),
 unique (id, vdc_id),
 foreign key (study_id, vdc_id)
  references public.research_studies(id, vdc_id) on delete restrict,
 check (ends_at is null or starts_at is null or ends_at >= starts_at)
);

-- Identity/contact data is deliberately isolated from answer rows.
-- Direct authenticated table grants are intentionally NOT provided for this table.
create table public.research_respondents_private (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 client_identity_id uuid not null,
 respondent_key uuid not null default gen_random_uuid(),
 respondent_type text not null check (respondent_type in
  ('household','individual','institution','business','community_group')),
 identity_ciphertext bytea,
 identity_encryption_algorithm text check (identity_encryption_algorithm is null or identity_encryption_algorithm='AES-256-GCM'),
 identity_key_version text,
 consent_recorded boolean not null default false,
 consent_recorded_at timestamptz,
 consent_method text,
 consent_purpose text,
 consent_scope text,
 consent_questionnaire_version_id uuid,
 consent_text_snapshot text,
 consent_withdrawn_at timestamptz,
 consent_withdrawal_reason text,
 consent_withdrawn_by uuid references auth.users(id) on delete restrict,
 retention_review_at date,
 anonymised_at timestamptz,
 anonymisation_reason text,
 anonymised_by uuid references auth.users(id) on delete restrict,
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 unique (id, vdc_id),
 unique (id, vdc_id, study_id),
 unique (respondent_key, vdc_id, study_id),
 unique (id, respondent_key, vdc_id, study_id),
 unique (vdc_id, study_id, created_by, client_identity_id),
 foreign key (study_id, vdc_id)
  references public.research_studies(id, vdc_id) on delete restrict,
 foreign key (consent_questionnaire_version_id, vdc_id)
  references public.research_questionnaire_versions(id, vdc_id) on delete restrict,
 check (not consent_recorded or (consent_recorded_at is not null
  and nullif(btrim(coalesce(consent_method,'')),'') is not null
  and nullif(btrim(coalesce(consent_purpose,'')),'') is not null
  and nullif(btrim(coalesce(consent_scope,'')),'') is not null
  and consent_questionnaire_version_id is not null
  and nullif(btrim(coalesce(consent_text_snapshot,'')),'') is not null)),
 check ((consent_questionnaire_version_id is null)=(consent_text_snapshot is null)),
 check ((consent_withdrawn_at is null and consent_withdrawal_reason is null and consent_withdrawn_by is null)
  or (consent_withdrawn_at is not null and nullif(btrim(coalesce(consent_withdrawal_reason,'')),'') is not null
   and consent_withdrawn_by is not null and consent_recorded=false)),
 check ((anonymised_at is null and anonymisation_reason is null and anonymised_by is null)
  or (anonymised_at is not null and nullif(btrim(coalesce(anonymisation_reason,'')),'') is not null
   and anonymised_by is not null and consent_recorded=false and identity_ciphertext is null)),
 check ((identity_ciphertext is null and identity_encryption_algorithm is null and identity_key_version is null)
  or (identity_ciphertext is not null and identity_encryption_algorithm='AES-256-GCM'
   and nullif(btrim(coalesce(identity_key_version,'')),'') is not null
   and octet_length(identity_ciphertext)>=32))
);

create table public.research_interviews (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 questionnaire_version_id uuid not null,
 assignment_id uuid,
 respondent_private_id uuid,
 respondent_key uuid,
 respondent_type text not null check (respondent_type in
  ('household','individual','institution','business','community_group')),
 respondent_roles text[] not null default '{}',
 consent_given boolean not null default false,
 consent_at timestamptz,
 consent_method text,
 status text not null default 'draft' check (status in
  ('draft','submitted','under_review','returned','verified','approved','published','withdrawn')),
 enumerator_user_id uuid not null references auth.users(id) on delete restrict,
 started_at timestamptz not null default now(),
 submitted_at timestamptz,
 last_synced_at timestamptz,
 client_submission_id uuid not null,
 revision_number integer not null default 1 check (revision_number > 0),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique (id, vdc_id),
 unique (client_submission_id, vdc_id),
 foreign key (study_id, vdc_id)
  references public.research_studies(id, vdc_id) on delete restrict,
 foreign key (questionnaire_version_id, vdc_id)
  references public.research_questionnaire_versions(id, vdc_id) on delete restrict,
 foreign key (assignment_id, vdc_id)
  references public.research_assignments(id, vdc_id) on delete restrict,
 foreign key (respondent_private_id, respondent_key, vdc_id, study_id)
  references public.research_respondents_private(id, respondent_key, vdc_id, study_id) on delete restrict,
 check ((respondent_private_id is null)=(respondent_key is null)),
 check (not consent_given or consent_at is not null)
);

create table public.research_responses (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 interview_id uuid not null,
 questionnaire_version_id uuid not null,
 question_id uuid not null,
 answer_value jsonb,
 answer_status text not null default 'answered'
  check (answer_status in ('answered','not_applicable','dont_know','prefer_not_to_answer','skipped')),
 answered_by uuid not null references auth.users(id) on delete restrict,
 answered_at timestamptz not null default now(),
 unique (interview_id, question_id),
 foreign key (interview_id, vdc_id)
  references public.research_interviews(id, vdc_id) on delete restrict,
 foreign key (question_id, vdc_id, questionnaire_version_id)
  references public.research_questions(id, vdc_id, questionnaire_version_id) on delete restrict,
 check ((answer_status <> 'answered') or answer_value is not null)
);

-- Sensitive answers are stored only as client-side encrypted ciphertext.
-- The encryption key must be managed outside this database; plaintext is never stored here.
-- Ciphertext-only storage for both protected and sensitive classifications.
-- The legacy table name is retained for compatibility with the existing RPC drafts.
-- Ordinary protected answers rely on the interview's consent snapshot; only
-- sensitive-encrypted questions require additional purpose-specific consent.
create table public.research_sensitive_responses (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 interview_id uuid not null,
 questionnaire_version_id uuid not null,
 question_id uuid not null,
 ciphertext bytea not null,
 encryption_algorithm text not null check (encryption_algorithm in ('AES-256-GCM')),
 key_version text not null,
 consent_purpose text,
 consent_scope text,
 consent_confirmed boolean not null default false,
 consent_confirmed_at timestamptz,
 captured_by uuid not null references auth.users(id) on delete restrict,
 captured_at timestamptz not null default now(),
 unique (interview_id, question_id),
 foreign key (interview_id, vdc_id)
  references public.research_interviews(id, vdc_id) on delete restrict,
 foreign key (question_id, vdc_id, questionnaire_version_id)
  references public.research_questions(id, vdc_id, questionnaire_version_id) on delete restrict,
 constraint research_encrypted_response_sensitive_consent_check check (
  (consent_confirmed=true and consent_confirmed_at is not null
   and nullif(btrim(consent_purpose),'') is not null
   and nullif(btrim(consent_scope),'') is not null)
  or
  (consent_confirmed=false and consent_confirmed_at is null
   and consent_purpose is null and consent_scope is null)
 ),
 constraint research_encrypted_response_ciphertext_size_check
  check (octet_length(ciphertext) between 32 and 2097152)
);

-- Idempotency ledger for offline response batches. No direct client table access.
create table public.research_response_batches (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 interview_id uuid not null,
 client_batch_id uuid not null,
 expected_revision integer not null check (expected_revision >= 0),
 payload_fingerprint text not null check (length(payload_fingerprint)=32 and payload_fingerprint !~ '[^a-f0-9]'),
 saved_count integer not null check (saved_count >= 0),
 new_revision integer not null check (new_revision > 0),
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 unique (interview_id, client_batch_id),
 foreign key (interview_id, vdc_id)
  references public.research_interviews(id, vdc_id) on delete restrict
);

create table public.research_review_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 interview_id uuid not null,
 event_type text not null check (event_type in
  ('submitted','review_started','returned','resubmitted','verified','rejected','approved','published','withdrawn')),
 decision text,
 reason text,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 unique (id, vdc_id),
 foreign key (interview_id, vdc_id)
  references public.research_interviews(id, vdc_id) on delete restrict,
 check (event_type not in ('returned','rejected') or nullif(btrim(coalesce(reason,'')),'') is not null)
);

create table public.research_findings (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 title text not null,
 finding_summary text not null,
 methodology_note text,
 evidence_reference text,
 status text not null default 'draft' check (status in
  ('draft','submitted','under_review','verified','approved','published','returned','rejected')),
 prepared_by uuid not null references auth.users(id) on delete restrict,
 approved_by uuid references auth.users(id) on delete restrict,
 approved_at timestamptz,
 published_by uuid references auth.users(id) on delete restrict,
 published_at timestamptz,
 disclosure_reviewed boolean not null default false,
 disclosure_reviewed_by uuid references auth.users(id) on delete restrict,
 disclosure_reviewed_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique (id, vdc_id),
 foreign key (study_id, vdc_id)
  references public.research_studies(id, vdc_id) on delete restrict,
 check ((approved_by is null)=(approved_at is null)),
 check ((published_by is null)=(published_at is null)),
 check (status not in ('approved','published') or (approved_by is not null and approved_at is not null)),
 check (approved_by is null or approved_by <> prepared_by),
 check (disclosure_reviewed_by is null or disclosure_reviewed_by <> prepared_by),
 check (disclosure_reviewed_by is null or approved_by is null or disclosure_reviewed_by <> approved_by),
 check (published_by is null or approved_by is null or published_by <> approved_by),
 check (not disclosure_reviewed or (disclosure_reviewed_by is not null and disclosure_reviewed_at is not null)),
 check (status <> 'published' or (approved_at is not null and published_by is not null and disclosure_reviewed))
);

-- Separate immutable lifecycle history for research findings.
create table public.research_finding_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 finding_id uuid not null,
 event_type text not null check (event_type in
  ('submitted','review_started','returned','verified','approved','rejected','disclosure_reviewed','published','withdrawn')),
 reason text,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 revision_number integer not null default 1 check (revision_number > 0),
 created_at timestamptz not null default now(),
 foreign key (finding_id, vdc_id)
  references public.research_findings(id, vdc_id) on delete restrict,
 check (event_type not in ('returned','rejected') or nullif(btrim(coalesce(reason,'')),'') is not null)
);

create table public.research_aggregate_snapshots (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 questionnaire_version_id uuid not null,
 snapshot_code text not null,
 period_start date,
 period_end date,
 methodology text not null,
 denominator integer not null check (denominator >= 0),
 aggregate_data jsonb not null check (jsonb_typeof(aggregate_data)='object'),
 minimum_cell_size smallint not null default 5 check (minimum_cell_size >= 5),
 created_by uuid not null references auth.users(id) on delete restrict,
 disclosure_reviewed boolean not null default false,
 disclosure_reviewed_by uuid references auth.users(id) on delete restrict,
 disclosure_reviewed_at timestamptz,
 status text not null default 'draft' check (status in ('draft','returned','approved','published','withdrawn','rejected')),
 approved_by uuid references auth.users(id) on delete restrict,
 approved_at timestamptz,
 published_by uuid references auth.users(id) on delete restrict,
 published_at timestamptz,
 created_at timestamptz not null default now(),
 unique (vdc_id, snapshot_code),
 unique (id, vdc_id),
 foreign key (study_id, vdc_id)
  references public.research_studies(id, vdc_id) on delete restrict,
 foreign key (questionnaire_version_id, vdc_id)
  references public.research_questionnaire_versions(id, vdc_id) on delete restrict,
 check (period_end is null or period_start is null or period_end >= period_start),
 check ((approved_by is null)=(approved_at is null)),
 check ((published_by is null)=(published_at is null)),
 check (not disclosure_reviewed or (disclosure_reviewed_by is not null and disclosure_reviewed_at is not null)),
 check (disclosure_reviewed_by is null or disclosure_reviewed_by <> created_by),
 check (approved_by is null or approved_by <> created_by),
 check (approved_by is null or disclosure_reviewed_by is null or approved_by <> disclosure_reviewed_by),
 check (published_by is null or approved_by is null or published_by <> approved_by),
 check (status not in ('approved','published') or (approved_by is not null and approved_at is not null)),
 check (status <> 'published' or (disclosure_reviewed and published_by is not null and published_at is not null))
);

-- Immutable lifecycle history for aggregate snapshot disclosure, approval and publication.
create table public.research_snapshot_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 snapshot_id uuid not null,
 event_type text not null check (event_type in
  ('created','updated','disclosure_reviewed','approved','published','returned','withdrawn')),
 reason text,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 foreign key (snapshot_id,vdc_id)
  references public.research_aggregate_snapshots(id,vdc_id) on delete restrict,
 check (event_type not in ('returned','withdrawn') or nullif(btrim(coalesce(reason,'')),'') is not null)
);

-- Append-only audit trail for restricted record reads, exports and access denials.
create table public.research_access_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 action text not null check (action in (
  'view_identity','view_interview','view_sensitive_response','export','denied',
  'consent_withdrawal','retention_schedule','identity_anonymisation'
  )),
 target_table text not null,
 target_record_id uuid,
 purpose text,
 created_at timestamptz not null default now(),
 foreign key (vdc_id) references public.vdcs(id) on delete restrict
);

-- Device enrolment trust boundary. No direct authenticated table writes.
-- ECDH and ECDSA are separate key pairs; ECDSA is only for proof-of-possession.
create table public.research_device_registrations (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 user_id uuid not null references auth.users(id) on delete restrict,
 device_label text not null check (length(btrim(device_label)) between 1 and 80),
 platform text not null check (platform in ('android_native','pwa')),
 key_algorithm text not null check (key_algorithm='ECDH-P256'),
 public_key_jwk jsonb not null,
 public_key_fingerprint text not null check (public_key_fingerprint ~ '^[a-f0-9]{64}
-- Published questionnaire versions and their question trees are immutable.
create or replace function public.research_guard_published_version()
returns trigger
language plpgsql
set search_path = ''
as $function$
declare
 v_old_version_id uuid;
 v_new_version_id uuid;
begin
 if tg_table_name='research_questionnaire_versions' then
  if tg_op='INSERT' then
   if new.status='published' then
    raise exception using errcode='55000', message='PUBLISH_QUESTIONNAIRE_THROUGH_APPROVED_WORKFLOW';
   end if;
   return new;
  end if;
  if old.status='published' or old.immutable_at is not null then
   raise exception using errcode='55000', message='PUBLISHED_QUESTIONNAIRE_VERSION_IMMUTABLE';
  end if;
  if new.status='published'
    and current_setting('app.research_publish_authorized',true) is distinct from 'on' then
   raise exception using errcode='42501', message='PUBLISH_THROUGH_VALIDATED_WORKFLOW_ONLY';
  end if;
 else
  if tg_op='UPDATE' or tg_op='DELETE' then
   v_old_version_id := (to_jsonb(old)->>'questionnaire_version_id')::uuid;
  end if;
  if tg_op='INSERT' or tg_op='UPDATE' then
   v_new_version_id := (to_jsonb(new)->>'questionnaire_version_id')::uuid;
  end if;
  -- Lock the parent version so publication cannot race a child insert/update.
  perform 1
  from public.research_questionnaire_versions qv
  where qv.id in (v_old_version_id,v_new_version_id)
  order by qv.id
  for share;
  if exists (
   select 1 from public.research_questionnaire_versions qv
   where qv.status='published'
    and qv.id in (v_old_version_id,v_new_version_id)
  ) then
   raise exception using errcode='55000', message='PUBLISHED_QUESTIONNAIRE_CONTENT_IMMUTABLE';
  end if;
 end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$function$;

drop trigger if exists research_versions_immutable on public.research_questionnaire_versions;
create trigger research_versions_immutable
 before insert or update or delete on public.research_questionnaire_versions
 for each row execute function public.research_guard_published_version();

drop trigger if exists research_questions_version_guard on public.research_questions;
create trigger research_questions_version_guard
 before insert or update or delete on public.research_questions
 for each row execute function public.research_guard_published_version();

drop trigger if exists research_options_version_guard on public.research_question_options;
create trigger research_options_version_guard
 before insert or update or delete on public.research_question_options
 for each row execute function public.research_guard_published_version();

drop trigger if exists research_rules_version_guard on public.research_question_rules;
create trigger research_rules_version_guard
 before insert or update or delete on public.research_question_rules
 for each row execute function public.research_guard_published_version();

create or replace function public.research_reject_event_mutation()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
 raise exception using errcode='55000', message='RESEARCH_EVENT_LOG_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_review_events_append_only on public.research_review_events;
create trigger research_review_events_append_only
 before update or delete on public.research_review_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_finding_events_append_only on public.research_finding_events;
create trigger research_finding_events_append_only
 before update or delete on public.research_finding_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_snapshot_events_append_only on public.research_snapshot_events;
create trigger research_snapshot_events_append_only
 before update or delete on public.research_snapshot_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_access_events_append_only on public.research_access_events;
create trigger research_access_events_append_only
 before update or delete on public.research_access_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_device_events_append_only on public.research_device_events;
create trigger research_device_events_append_only
 before update or delete on public.research_device_events
 for each row execute function public.research_reject_event_mutation();
create index research_studies_vdc_status_idx on public.research_studies(vdc_id,status);
create index research_questionnaires_vdc_active_idx on public.research_questionnaires(vdc_id,is_active);
create index research_versions_questionnaire_status_idx on public.research_questionnaire_versions(vdc_id,questionnaire_id,status);
create index research_questions_version_order_idx on public.research_questions(vdc_id,questionnaire_version_id,display_order);
create index research_assignments_assignee_status_idx on public.research_assignments(vdc_id,assigned_to,status);
create index research_respondents_study_idx on public.research_respondents_private(vdc_id,study_id);
create index research_interviews_assignment_status_idx on public.research_interviews(vdc_id,assignment_id,status);
create index research_interviews_enumerator_time_idx on public.research_interviews(vdc_id,enumerator_user_id,created_at desc);
create index research_responses_interview_idx on public.research_responses(vdc_id,interview_id);
create index research_review_events_interview_time_idx on public.research_review_events(vdc_id,interview_id,created_at);
create index research_findings_study_status_idx on public.research_findings(vdc_id,study_id,status);
create index research_finding_events_finding_time_idx on public.research_finding_events(vdc_id,finding_id,created_at);
create index research_snapshots_study_status_idx on public.research_aggregate_snapshots(vdc_id,study_id,status);
create index research_access_events_actor_time_idx on public.research_access_events(vdc_id,actor_user_id,created_at desc);

-- Enable RLS on every tenant table before any authenticated grants.
alter table public.research_studies enable row level security;
alter table public.research_questionnaires enable row level security;
alter table public.research_questionnaire_versions enable row level security;
alter table public.research_study_instruments enable row level security;
alter table public.research_questions enable row level security;
alter table public.research_question_options enable row level security;
alter table public.research_question_rules enable row level security;
alter table public.research_assignments enable row level security;
alter table public.research_respondents_private enable row level security;
alter table public.research_interviews enable row level security;
alter table public.research_responses enable row level security;
alter table public.research_response_batches enable row level security;
alter table public.research_sensitive_responses enable row level security;
alter table public.research_review_events enable row level security;
alter table public.research_findings enable row level security;
alter table public.research_finding_events enable row level security;
alter table public.research_aggregate_snapshots enable row level security;
alter table public.research_snapshot_events enable row level security;
alter table public.research_access_events enable row level security;
alter table public.research_device_registrations enable row level security;
alter table public.research_device_enrolment_challenges enable row level security;
alter table public.research_device_events enable row level security;

-- Management access to configuration tables.
create policy research_studies_manage on public.research_studies for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_questionnaires_manage on public.research_questionnaires for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_versions_manage on public.research_questionnaire_versions for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_study_instruments_manage on public.research_study_instruments for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_questions_manage on public.research_questions for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_options_manage on public.research_question_options for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_rules_manage on public.research_question_rules for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));

-- Security-definer helper avoids recursive RLS joins between instrument/version tables.
create or replace function public.research_has_active_assignment_for_version(
 p_vdc_id uuid,p_study_id uuid,p_questionnaire_version_id uuid
)
returns boolean
language sql
security definer
stable
set search_path = ''
as $function$
 select exists (
  select 1
  from public.research_assignments a
  join public.research_studies st on st.id=a.study_id and st.vdc_id=a.vdc_id
  join public.research_study_instruments si on si.study_id=st.id and si.vdc_id=st.vdc_id
  join public.research_questionnaire_versions qv
   on qv.id=si.questionnaire_version_id and qv.vdc_id=si.vdc_id
  where a.vdc_id=p_vdc_id and a.study_id=p_study_id
   and si.questionnaire_version_id=p_questionnaire_version_id
   and a.assigned_to=(select auth.uid()) and a.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
   and st.status='active' and qv.status='published'
   and public.has_vdc_permission('collect_research',p_vdc_id)
 );
$function$;

revoke execute on function public.research_has_active_assignment_for_version(uuid,uuid,uuid) from public, anon;
grant execute on function public.research_has_active_assignment_for_version(uuid,uuid,uuid) to authenticated;

-- Enumerators can read only published instruments attached to their active assignments.
create policy research_studies_assigned_read on public.research_studies for select to authenticated
 using (exists (
  select 1 from public.research_assignments a
  where a.study_id=research_studies.id and a.vdc_id=research_studies.vdc_id
   and a.assigned_to=(select auth.uid()) and a.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
   and public.has_vdc_permission('collect_research',a.vdc_id)
 ));

create policy research_questionnaires_assigned_read on public.research_questionnaires for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_id=research_questionnaires.id
   and si.vdc_id=research_questionnaires.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_versions_assigned_read on public.research_questionnaire_versions for select to authenticated
 using (status='published' and exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_questionnaire_versions.id
   and si.vdc_id=research_questionnaire_versions.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_instruments_assigned_read on public.research_study_instruments for select to authenticated
 using (public.research_has_active_assignment_for_version(
  vdc_id,study_id,questionnaire_version_id));

create policy research_questions_assigned_read on public.research_questions for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_questions.questionnaire_version_id
   and si.vdc_id=research_questions.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_options_assigned_read on public.research_question_options for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_question_options.questionnaire_version_id
   and si.vdc_id=research_question_options.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_rules_assigned_read on public.research_question_rules for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_question_rules.questionnaire_version_id
   and si.vdc_id=research_question_rules.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

-- Assignment managers and the named assignee may see their own assignment.
create policy research_assignments_read on public.research_assignments for select to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id)
  or (assigned_to=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id)));
create policy research_assignments_manage on public.research_assignments for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));

-- Identity table: no direct INSERT/UPDATE/DELETE grants; controlled RPCs are required.
create policy research_respondents_private_restricted_read on public.research_respondents_private for select to authenticated
 using (public.has_vdc_permission('view_restricted_research',vdc_id));

-- Assigned enumerators see only interviews assigned to them; reviewers/verification roles see VDC submissions.
create policy research_interviews_read on public.research_interviews for select to authenticated
 using (
  (enumerator_user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id))
  or public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
create policy research_interviews_collect on public.research_interviews for insert to authenticated
 with check (enumerator_user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id));
create policy research_interviews_update on public.research_interviews for update to authenticated
 using (enumerator_user_id=(select auth.uid()) and status in ('draft','returned')
  and public.has_vdc_permission('collect_research',vdc_id))
 with check (enumerator_user_id=(select auth.uid()) and status in ('draft','returned')
  and public.has_vdc_permission('collect_research',vdc_id));

create policy research_responses_read on public.research_responses for select to authenticated
 using (exists (select 1 from public.research_interviews i
  where i.id=interview_id and i.vdc_id=research_responses.vdc_id
   and ((i.enumerator_user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',i.vdc_id))
    or public.has_vdc_permission('review_research',i.vdc_id)
    or public.has_vdc_permission('verify_research',i.vdc_id)
    or public.has_vdc_permission('audit_research_history',i.vdc_id))));
create policy research_responses_collect on public.research_responses for all to authenticated
 using (exists (select 1 from public.research_interviews i
  where i.id=interview_id and i.vdc_id=research_responses.vdc_id
   and i.enumerator_user_id=(select auth.uid()) and i.status in ('draft','returned')
   and public.has_vdc_permission('collect_research',i.vdc_id)))
 with check (exists (select 1 from public.research_interviews i
  where i.id=interview_id and i.vdc_id=research_responses.vdc_id
   and i.enumerator_user_id=(select auth.uid()) and i.status in ('draft','returned')
   and public.has_vdc_permission('collect_research',i.vdc_id)));

create policy research_review_events_read on public.research_review_events for select to authenticated
 using (
  public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or exists (
   select 1 from public.research_interviews i
   where i.id=research_review_events.interview_id and i.vdc_id=research_review_events.vdc_id
    and i.enumerator_user_id=(select auth.uid())
    and public.has_vdc_permission('collect_research',i.vdc_id)
  )
 );
create policy research_review_events_insert on public.research_review_events for insert to authenticated
 with check (
  actor_user_id=(select auth.uid()) and (
   (event_type in ('review_started','returned') and public.has_vdc_permission('review_research',vdc_id))
   or (event_type='verified' and public.has_vdc_permission('verify_research',vdc_id))
   or (event_type='approved' and public.has_vdc_permission('approve_research_findings',vdc_id))
   or (event_type='published' and public.has_vdc_permission('publish_research_statistics',vdc_id))
   or (event_type in ('submitted','resubmitted','withdrawn') and public.has_vdc_permission('collect_research',vdc_id))
  )
 );

create policy research_findings_read on public.research_findings for select to authenticated
 using (
  (status in ('approved','published') and public.has_vdc_permission('view_research_aggregates',vdc_id))
  or public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
create policy research_findings_manage on public.research_findings for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));

create policy research_finding_events_read on public.research_finding_events for select to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));

create policy research_snapshots_read on public.research_aggregate_snapshots for select to authenticated
 using ((status in ('approved','published') and public.has_vdc_permission('view_research_aggregates',vdc_id))
  or public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));
create policy research_snapshots_manage on public.research_aggregate_snapshots for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id));

create policy research_snapshot_events_read on public.research_snapshot_events for select to authenticated
 using (public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));

create policy research_device_registrations_read on public.research_device_registrations for select to authenticated
 using ((user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id))
  or public.has_vdc_permission('manage_research_devices',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));
create policy research_device_events_read on public.research_device_events for select to authenticated
 using (public.has_vdc_permission('manage_research_devices',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));
-- No authenticated policy or grant exists for challenge rows.
create policy research_access_events_read on public.research_access_events for select to authenticated
 using (public.has_vdc_permission('audit_research_history',vdc_id));
create policy research_access_events_insert on public.research_access_events for insert to authenticated
 with check (actor_user_id=(select auth.uid()) and public.has_vdc_permission('audit_research_history',vdc_id));

-- Explicit grants: no blanket ALL grant and no direct grants on private identity.
revoke all on public.research_studies, public.research_questionnaires,
 public.research_questionnaire_versions, public.research_study_instruments,
 public.research_questions, public.research_question_options, public.research_question_rules,
 public.research_assignments, public.research_respondents_private, public.research_interviews,
 public.research_responses, public.research_response_batches, public.research_sensitive_responses, public.research_review_events, public.research_findings,
 public.research_finding_events, public.research_aggregate_snapshots, public.research_snapshot_events, public.research_access_events,
 public.research_device_registrations, public.research_device_enrolment_challenges, public.research_device_events from public, anon, authenticated;

grant select, insert, update on public.research_studies,
 public.research_questionnaires, public.research_questionnaire_versions,
 public.research_study_instruments, public.research_questions,
 public.research_question_options, public.research_question_rules to authenticated;
grant select, insert, update on public.research_assignments to authenticated;
-- Workflow writes are RPC-only. Direct authenticated access is read-only;
-- controlled RPCs must be implemented and tested before enabling writes.
grant select on public.research_device_registrations, public.research_device_events to authenticated;
grant select on public.research_interviews, public.research_responses,
 public.research_review_events, public.research_findings, public.research_finding_events,
 public.research_aggregate_snapshots, public.research_snapshot_events, public.research_access_events to authenticated;
-- No direct grants on research_respondents_private.

comment on column public.research_aggregate_snapshots.minimum_cell_size is
'Provisional disclosure floor of five records per published cell. A VDC may adopt a higher threshold under its approved disclosure policy; this schema does not permit a lower value.';
comment on table public.research_respondents_private is
'Highly restricted identity data stored as client-side encrypted ciphertext. No direct authenticated table grants; use audited, permission-checked RPCs only.';
comment on table public.research_sensitive_responses is
'Client-side encrypted sensitive answers only. No direct authenticated grants or read policy; audited RPC access is required.';
comment on table public.research_review_events is
'Append-only lifecycle history. Authenticated users receive SELECT and INSERT only.';
comment on table public.research_finding_events is
'Append-only findings lifecycle history. Authenticated users receive SELECT only; controlled RPCs append events.';
comment on table public.research_device_registrations is
'VDC-scoped research device registrations. ECDH and ECDSA public keys are separate; proof and approval are separate gates. No direct authenticated writes.';
comment on table public.research_device_enrolment_challenges is
'Short-lived single-use public-key possession challenges. Trusted verifier service only; no direct authenticated access.';
comment on table public.research_device_events is
'Append-only device security audit events. Never store private keys, signatures, challenge values or respondent plaintext.';
comment on table public.research_access_events is
'Append-only access audit trail. Authenticated users receive SELECT and INSERT only.';

commit;

-- REMAINING RELEASE GATES BEFORE THIS CAN BECOME A MIGRATION:
-- 1. Execute and test the complete schema/RPC set on an isolated PostgreSQL/Supabase-compatible test database.
-- 2. Implement respondent identity create/link, consent withdrawal, retention and anonymisation RPCs.
-- 3. Complete client-side key management, recovery, rotation and encrypted IndexedDB integration.
-- 4. Calculate aggregate statistics from verified response data; snapshot RPCs currently validate supplied cells only.
-- 5. Add adversarial tests for cross-VDC isolation, permissions, workflow transitions, idempotency,
--    conditional rules, sensitive-data access, disclosure controls and separation of duties.
-- 6. Review Data API grants, function ownership, RLS bypass behaviour and key lifecycle before production.
-- 7. Do not assign any new research permission to a role without separate VDC approval.
-- 8. Implement and test the trusted P-256 proof-verification Edge Function and service-only proof completion RPC.
-- 9. Test device RLS, tenant isolation, challenge expiry/replay, approval separation and terminal revocation.
),
 proof_algorithm text not null check (proof_algorithm='ECDSA-P256-SHA256'),
 proof_signing_public_key_jwk jsonb not null,
 proof_signing_fingerprint text not null check (proof_signing_fingerprint ~ '^[a-f0-9]{64}
-- Published questionnaire versions and their question trees are immutable.
create or replace function public.research_guard_published_version()
returns trigger
language plpgsql
set search_path = ''
as $function$
declare
 v_old_version_id uuid;
 v_new_version_id uuid;
begin
 if tg_table_name='research_questionnaire_versions' then
  if tg_op='INSERT' then
   if new.status='published' then
    raise exception using errcode='55000', message='PUBLISH_QUESTIONNAIRE_THROUGH_APPROVED_WORKFLOW';
   end if;
   return new;
  end if;
  if old.status='published' or old.immutable_at is not null then
   raise exception using errcode='55000', message='PUBLISHED_QUESTIONNAIRE_VERSION_IMMUTABLE';
  end if;
  if new.status='published'
    and current_setting('app.research_publish_authorized',true) is distinct from 'on' then
   raise exception using errcode='42501', message='PUBLISH_THROUGH_VALIDATED_WORKFLOW_ONLY';
  end if;
 else
  if tg_op='UPDATE' or tg_op='DELETE' then
   v_old_version_id := (to_jsonb(old)->>'questionnaire_version_id')::uuid;
  end if;
  if tg_op='INSERT' or tg_op='UPDATE' then
   v_new_version_id := (to_jsonb(new)->>'questionnaire_version_id')::uuid;
  end if;
  -- Lock the parent version so publication cannot race a child insert/update.
  perform 1
  from public.research_questionnaire_versions qv
  where qv.id in (v_old_version_id,v_new_version_id)
  order by qv.id
  for share;
  if exists (
   select 1 from public.research_questionnaire_versions qv
   where qv.status='published'
    and qv.id in (v_old_version_id,v_new_version_id)
  ) then
   raise exception using errcode='55000', message='PUBLISHED_QUESTIONNAIRE_CONTENT_IMMUTABLE';
  end if;
 end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$function$;

drop trigger if exists research_versions_immutable on public.research_questionnaire_versions;
create trigger research_versions_immutable
 before insert or update or delete on public.research_questionnaire_versions
 for each row execute function public.research_guard_published_version();

drop trigger if exists research_questions_version_guard on public.research_questions;
create trigger research_questions_version_guard
 before insert or update or delete on public.research_questions
 for each row execute function public.research_guard_published_version();

drop trigger if exists research_options_version_guard on public.research_question_options;
create trigger research_options_version_guard
 before insert or update or delete on public.research_question_options
 for each row execute function public.research_guard_published_version();

drop trigger if exists research_rules_version_guard on public.research_question_rules;
create trigger research_rules_version_guard
 before insert or update or delete on public.research_question_rules
 for each row execute function public.research_guard_published_version();

create or replace function public.research_reject_event_mutation()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
 raise exception using errcode='55000', message='RESEARCH_EVENT_LOG_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_review_events_append_only on public.research_review_events;
create trigger research_review_events_append_only
 before update or delete on public.research_review_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_finding_events_append_only on public.research_finding_events;
create trigger research_finding_events_append_only
 before update or delete on public.research_finding_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_snapshot_events_append_only on public.research_snapshot_events;
create trigger research_snapshot_events_append_only
 before update or delete on public.research_snapshot_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_access_events_append_only on public.research_access_events;
create trigger research_access_events_append_only
 before update or delete on public.research_access_events
 for each row execute function public.research_reject_event_mutation();

create index research_studies_vdc_status_idx on public.research_studies(vdc_id,status);
create index research_questionnaires_vdc_active_idx on public.research_questionnaires(vdc_id,is_active);
create index research_versions_questionnaire_status_idx on public.research_questionnaire_versions(vdc_id,questionnaire_id,status);
create index research_questions_version_order_idx on public.research_questions(vdc_id,questionnaire_version_id,display_order);
create index research_assignments_assignee_status_idx on public.research_assignments(vdc_id,assigned_to,status);
create index research_respondents_study_idx on public.research_respondents_private(vdc_id,study_id);
create index research_interviews_assignment_status_idx on public.research_interviews(vdc_id,assignment_id,status);
create index research_interviews_enumerator_time_idx on public.research_interviews(vdc_id,enumerator_user_id,created_at desc);
create index research_responses_interview_idx on public.research_responses(vdc_id,interview_id);
create index research_review_events_interview_time_idx on public.research_review_events(vdc_id,interview_id,created_at);
create index research_findings_study_status_idx on public.research_findings(vdc_id,study_id,status);
create index research_finding_events_finding_time_idx on public.research_finding_events(vdc_id,finding_id,created_at);
create index research_snapshots_study_status_idx on public.research_aggregate_snapshots(vdc_id,study_id,status);
create index research_access_events_actor_time_idx on public.research_access_events(vdc_id,actor_user_id,created_at desc);

-- Enable RLS on every tenant table before any authenticated grants.
alter table public.research_studies enable row level security;
alter table public.research_questionnaires enable row level security;
alter table public.research_questionnaire_versions enable row level security;
alter table public.research_study_instruments enable row level security;
alter table public.research_questions enable row level security;
alter table public.research_question_options enable row level security;
alter table public.research_question_rules enable row level security;
alter table public.research_assignments enable row level security;
alter table public.research_respondents_private enable row level security;
alter table public.research_interviews enable row level security;
alter table public.research_responses enable row level security;
alter table public.research_response_batches enable row level security;
alter table public.research_sensitive_responses enable row level security;
alter table public.research_review_events enable row level security;
alter table public.research_findings enable row level security;
alter table public.research_finding_events enable row level security;
alter table public.research_aggregate_snapshots enable row level security;
alter table public.research_snapshot_events enable row level security;
alter table public.research_access_events enable row level security;

-- Management access to configuration tables.
create policy research_studies_manage on public.research_studies for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_questionnaires_manage on public.research_questionnaires for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_versions_manage on public.research_questionnaire_versions for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_study_instruments_manage on public.research_study_instruments for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_questions_manage on public.research_questions for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_options_manage on public.research_question_options for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_rules_manage on public.research_question_rules for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));

-- Security-definer helper avoids recursive RLS joins between instrument/version tables.
create or replace function public.research_has_active_assignment_for_version(
 p_vdc_id uuid,p_study_id uuid,p_questionnaire_version_id uuid
)
returns boolean
language sql
security definer
stable
set search_path = ''
as $function$
 select exists (
  select 1
  from public.research_assignments a
  join public.research_studies st on st.id=a.study_id and st.vdc_id=a.vdc_id
  join public.research_study_instruments si on si.study_id=st.id and si.vdc_id=st.vdc_id
  join public.research_questionnaire_versions qv
   on qv.id=si.questionnaire_version_id and qv.vdc_id=si.vdc_id
  where a.vdc_id=p_vdc_id and a.study_id=p_study_id
   and si.questionnaire_version_id=p_questionnaire_version_id
   and a.assigned_to=(select auth.uid()) and a.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
   and st.status='active' and qv.status='published'
   and public.has_vdc_permission('collect_research',p_vdc_id)
 );
$function$;

revoke execute on function public.research_has_active_assignment_for_version(uuid,uuid,uuid) from public, anon;
grant execute on function public.research_has_active_assignment_for_version(uuid,uuid,uuid) to authenticated;

-- Enumerators can read only published instruments attached to their active assignments.
create policy research_studies_assigned_read on public.research_studies for select to authenticated
 using (exists (
  select 1 from public.research_assignments a
  where a.study_id=research_studies.id and a.vdc_id=research_studies.vdc_id
   and a.assigned_to=(select auth.uid()) and a.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
   and public.has_vdc_permission('collect_research',a.vdc_id)
 ));

create policy research_questionnaires_assigned_read on public.research_questionnaires for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_id=research_questionnaires.id
   and si.vdc_id=research_questionnaires.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_versions_assigned_read on public.research_questionnaire_versions for select to authenticated
 using (status='published' and exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_questionnaire_versions.id
   and si.vdc_id=research_questionnaire_versions.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_instruments_assigned_read on public.research_study_instruments for select to authenticated
 using (public.research_has_active_assignment_for_version(
  vdc_id,study_id,questionnaire_version_id));

create policy research_questions_assigned_read on public.research_questions for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_questions.questionnaire_version_id
   and si.vdc_id=research_questions.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_options_assigned_read on public.research_question_options for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_question_options.questionnaire_version_id
   and si.vdc_id=research_question_options.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_rules_assigned_read on public.research_question_rules for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_question_rules.questionnaire_version_id
   and si.vdc_id=research_question_rules.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

-- Assignment managers and the named assignee may see their own assignment.
create policy research_assignments_read on public.research_assignments for select to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id)
  or (assigned_to=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id)));
create policy research_assignments_manage on public.research_assignments for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));

-- Identity table: no direct INSERT/UPDATE/DELETE grants; controlled RPCs are required.
create policy research_respondents_private_restricted_read on public.research_respondents_private for select to authenticated
 using (public.has_vdc_permission('view_restricted_research',vdc_id));

-- Assigned enumerators see only interviews assigned to them; reviewers/verification roles see VDC submissions.
create policy research_interviews_read on public.research_interviews for select to authenticated
 using (
  (enumerator_user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id))
  or public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
create policy research_interviews_collect on public.research_interviews for insert to authenticated
 with check (enumerator_user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id));
create policy research_interviews_update on public.research_interviews for update to authenticated
 using (enumerator_user_id=(select auth.uid()) and status in ('draft','returned')
  and public.has_vdc_permission('collect_research',vdc_id))
 with check (enumerator_user_id=(select auth.uid()) and status in ('draft','returned')
  and public.has_vdc_permission('collect_research',vdc_id));

create policy research_responses_read on public.research_responses for select to authenticated
 using (exists (select 1 from public.research_interviews i
  where i.id=interview_id and i.vdc_id=research_responses.vdc_id
   and ((i.enumerator_user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',i.vdc_id))
    or public.has_vdc_permission('review_research',i.vdc_id)
    or public.has_vdc_permission('verify_research',i.vdc_id)
    or public.has_vdc_permission('audit_research_history',i.vdc_id))));
create policy research_responses_collect on public.research_responses for all to authenticated
 using (exists (select 1 from public.research_interviews i
  where i.id=interview_id and i.vdc_id=research_responses.vdc_id
   and i.enumerator_user_id=(select auth.uid()) and i.status in ('draft','returned')
   and public.has_vdc_permission('collect_research',i.vdc_id)))
 with check (exists (select 1 from public.research_interviews i
  where i.id=interview_id and i.vdc_id=research_responses.vdc_id
   and i.enumerator_user_id=(select auth.uid()) and i.status in ('draft','returned')
   and public.has_vdc_permission('collect_research',i.vdc_id)));

create policy research_review_events_read on public.research_review_events for select to authenticated
 using (
  public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or exists (
   select 1 from public.research_interviews i
   where i.id=research_review_events.interview_id and i.vdc_id=research_review_events.vdc_id
    and i.enumerator_user_id=(select auth.uid())
    and public.has_vdc_permission('collect_research',i.vdc_id)
  )
 );
create policy research_review_events_insert on public.research_review_events for insert to authenticated
 with check (
  actor_user_id=(select auth.uid()) and (
   (event_type in ('review_started','returned') and public.has_vdc_permission('review_research',vdc_id))
   or (event_type='verified' and public.has_vdc_permission('verify_research',vdc_id))
   or (event_type='approved' and public.has_vdc_permission('approve_research_findings',vdc_id))
   or (event_type='published' and public.has_vdc_permission('publish_research_statistics',vdc_id))
   or (event_type in ('submitted','resubmitted','withdrawn') and public.has_vdc_permission('collect_research',vdc_id))
  )
 );

create policy research_findings_read on public.research_findings for select to authenticated
 using (
  (status in ('approved','published') and public.has_vdc_permission('view_research_aggregates',vdc_id))
  or public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
create policy research_findings_manage on public.research_findings for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));

create policy research_finding_events_read on public.research_finding_events for select to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));

create policy research_snapshots_read on public.research_aggregate_snapshots for select to authenticated
 using ((status in ('approved','published') and public.has_vdc_permission('view_research_aggregates',vdc_id))
  or public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));
create policy research_snapshots_manage on public.research_aggregate_snapshots for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id));

create policy research_snapshot_events_read on public.research_snapshot_events for select to authenticated
 using (public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));

create policy research_access_events_read on public.research_access_events for select to authenticated
 using (public.has_vdc_permission('audit_research_history',vdc_id));
create policy research_access_events_insert on public.research_access_events for insert to authenticated
 with check (actor_user_id=(select auth.uid()) and public.has_vdc_permission('audit_research_history',vdc_id));

-- Explicit grants: no blanket ALL grant and no direct grants on private identity.
revoke all on public.research_studies, public.research_questionnaires,
 public.research_questionnaire_versions, public.research_study_instruments,
 public.research_questions, public.research_question_options, public.research_question_rules,
 public.research_assignments, public.research_respondents_private, public.research_interviews,
 public.research_responses, public.research_response_batches, public.research_sensitive_responses, public.research_review_events, public.research_findings,
 public.research_finding_events, public.research_aggregate_snapshots, public.research_snapshot_events, public.research_access_events from public, anon, authenticated;

grant select, insert, update on public.research_studies,
 public.research_questionnaires, public.research_questionnaire_versions,
 public.research_study_instruments, public.research_questions,
 public.research_question_options, public.research_question_rules to authenticated;
grant select, insert, update on public.research_assignments to authenticated;
-- Workflow writes are RPC-only. Direct authenticated access is read-only;
-- controlled RPCs must be implemented and tested before enabling writes.
grant select on public.research_interviews, public.research_responses,
 public.research_review_events, public.research_findings, public.research_finding_events,
 public.research_aggregate_snapshots, public.research_snapshot_events, public.research_access_events to authenticated;
-- No direct grants on research_respondents_private.

comment on column public.research_aggregate_snapshots.minimum_cell_size is
'Provisional disclosure floor of five records per published cell. A VDC may adopt a higher threshold under its approved disclosure policy; this schema does not permit a lower value.';
comment on table public.research_respondents_private is
'Highly restricted identity data stored as client-side encrypted ciphertext. No direct authenticated table grants; use audited, permission-checked RPCs only.';
comment on table public.research_sensitive_responses is
'Client-side encrypted sensitive answers only. No direct authenticated grants or read policy; audited RPC access is required.';
comment on table public.research_review_events is
'Append-only lifecycle history. Authenticated users receive SELECT and INSERT only.';
comment on table public.research_finding_events is
'Append-only findings lifecycle history. Authenticated users receive SELECT only; controlled RPCs append events.';
comment on table public.research_access_events is
'Append-only access audit trail. Authenticated users receive SELECT and INSERT only.';

commit;

-- REMAINING RELEASE GATES BEFORE THIS CAN BECOME A MIGRATION:
-- 1. Execute and test the complete schema/RPC set on an isolated PostgreSQL/Supabase-compatible test database.
-- 2. Implement respondent identity create/link, consent withdrawal, retention and anonymisation RPCs.
-- 3. Complete client-side key management, recovery, rotation and encrypted IndexedDB integration.
-- 4. Calculate aggregate statistics from verified response data; snapshot RPCs currently validate supplied cells only.
-- 5. Add adversarial tests for cross-VDC isolation, permissions, workflow transitions, idempotency,
--    conditional rules, sensitive-data access, disclosure controls and separation of duties.
-- 6. Review Data API grants, function ownership, RLS bypass behaviour and key lifecycle before production.
-- 7. Do not assign any new research permission to a role without separate VDC approval.
),
 key_version integer not null default 1 check (key_version>0),
 assurance_level text not null default 'browser_non_hardware'
  check (assurance_level in ('android_hardware_backed','android_software_backed','browser_non_hardware','unverified')),
 status text not null default 'pending_proof'
  check (status in ('pending_proof','pending_approval','active','suspended','revoked')),
 proof_verified_at timestamptz,
 approved_by uuid references auth.users(id) on delete restrict,
 approved_at timestamptz,
 approval_reason text,
 suspended_by uuid references auth.users(id) on delete restrict,
 suspended_at timestamptz,
 revoked_by uuid references auth.users(id) on delete restrict,
 revoked_at timestamptz,
 revocation_reason text,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique (id,vdc_id),
 check ((status not in ('pending_approval','active','suspended','revoked')) or proof_verified_at is not null),
 check ((status<>'active') or (approved_by is not null and approved_at is not null)),
 check ((status<>'revoked') or (revoked_by is not null and revoked_at is not null and nullif(btrim(coalesce(revocation_reason,'')),'') is not null))
);

create table public.research_device_enrolment_challenges (
 id uuid primary key default gen_random_uuid(),
 device_registration_id uuid not null,
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 user_id uuid not null references auth.users(id) on delete restrict,
 challenge_value text not null unique,
 key_fingerprint text not null check (key_fingerprint ~ '^[a-f0-9]{64}
-- Published questionnaire versions and their question trees are immutable.
create or replace function public.research_guard_published_version()
returns trigger
language plpgsql
set search_path = ''
as $function$
declare
 v_old_version_id uuid;
 v_new_version_id uuid;
begin
 if tg_table_name='research_questionnaire_versions' then
  if tg_op='INSERT' then
   if new.status='published' then
    raise exception using errcode='55000', message='PUBLISH_QUESTIONNAIRE_THROUGH_APPROVED_WORKFLOW';
   end if;
   return new;
  end if;
  if old.status='published' or old.immutable_at is not null then
   raise exception using errcode='55000', message='PUBLISHED_QUESTIONNAIRE_VERSION_IMMUTABLE';
  end if;
  if new.status='published'
    and current_setting('app.research_publish_authorized',true) is distinct from 'on' then
   raise exception using errcode='42501', message='PUBLISH_THROUGH_VALIDATED_WORKFLOW_ONLY';
  end if;
 else
  if tg_op='UPDATE' or tg_op='DELETE' then
   v_old_version_id := (to_jsonb(old)->>'questionnaire_version_id')::uuid;
  end if;
  if tg_op='INSERT' or tg_op='UPDATE' then
   v_new_version_id := (to_jsonb(new)->>'questionnaire_version_id')::uuid;
  end if;
  -- Lock the parent version so publication cannot race a child insert/update.
  perform 1
  from public.research_questionnaire_versions qv
  where qv.id in (v_old_version_id,v_new_version_id)
  order by qv.id
  for share;
  if exists (
   select 1 from public.research_questionnaire_versions qv
   where qv.status='published'
    and qv.id in (v_old_version_id,v_new_version_id)
  ) then
   raise exception using errcode='55000', message='PUBLISHED_QUESTIONNAIRE_CONTENT_IMMUTABLE';
  end if;
 end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$function$;

drop trigger if exists research_versions_immutable on public.research_questionnaire_versions;
create trigger research_versions_immutable
 before insert or update or delete on public.research_questionnaire_versions
 for each row execute function public.research_guard_published_version();

drop trigger if exists research_questions_version_guard on public.research_questions;
create trigger research_questions_version_guard
 before insert or update or delete on public.research_questions
 for each row execute function public.research_guard_published_version();

drop trigger if exists research_options_version_guard on public.research_question_options;
create trigger research_options_version_guard
 before insert or update or delete on public.research_question_options
 for each row execute function public.research_guard_published_version();

drop trigger if exists research_rules_version_guard on public.research_question_rules;
create trigger research_rules_version_guard
 before insert or update or delete on public.research_question_rules
 for each row execute function public.research_guard_published_version();

create or replace function public.research_reject_event_mutation()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
 raise exception using errcode='55000', message='RESEARCH_EVENT_LOG_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_review_events_append_only on public.research_review_events;
create trigger research_review_events_append_only
 before update or delete on public.research_review_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_finding_events_append_only on public.research_finding_events;
create trigger research_finding_events_append_only
 before update or delete on public.research_finding_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_snapshot_events_append_only on public.research_snapshot_events;
create trigger research_snapshot_events_append_only
 before update or delete on public.research_snapshot_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_access_events_append_only on public.research_access_events;
create trigger research_access_events_append_only
 before update or delete on public.research_access_events
 for each row execute function public.research_reject_event_mutation();

create index research_studies_vdc_status_idx on public.research_studies(vdc_id,status);
create index research_questionnaires_vdc_active_idx on public.research_questionnaires(vdc_id,is_active);
create index research_versions_questionnaire_status_idx on public.research_questionnaire_versions(vdc_id,questionnaire_id,status);
create index research_questions_version_order_idx on public.research_questions(vdc_id,questionnaire_version_id,display_order);
create index research_assignments_assignee_status_idx on public.research_assignments(vdc_id,assigned_to,status);
create index research_respondents_study_idx on public.research_respondents_private(vdc_id,study_id);
create index research_interviews_assignment_status_idx on public.research_interviews(vdc_id,assignment_id,status);
create index research_interviews_enumerator_time_idx on public.research_interviews(vdc_id,enumerator_user_id,created_at desc);
create index research_responses_interview_idx on public.research_responses(vdc_id,interview_id);
create index research_review_events_interview_time_idx on public.research_review_events(vdc_id,interview_id,created_at);
create index research_findings_study_status_idx on public.research_findings(vdc_id,study_id,status);
create index research_finding_events_finding_time_idx on public.research_finding_events(vdc_id,finding_id,created_at);
create index research_snapshots_study_status_idx on public.research_aggregate_snapshots(vdc_id,study_id,status);
create index research_access_events_actor_time_idx on public.research_access_events(vdc_id,actor_user_id,created_at desc);

-- Enable RLS on every tenant table before any authenticated grants.
alter table public.research_studies enable row level security;
alter table public.research_questionnaires enable row level security;
alter table public.research_questionnaire_versions enable row level security;
alter table public.research_study_instruments enable row level security;
alter table public.research_questions enable row level security;
alter table public.research_question_options enable row level security;
alter table public.research_question_rules enable row level security;
alter table public.research_assignments enable row level security;
alter table public.research_respondents_private enable row level security;
alter table public.research_interviews enable row level security;
alter table public.research_responses enable row level security;
alter table public.research_response_batches enable row level security;
alter table public.research_sensitive_responses enable row level security;
alter table public.research_review_events enable row level security;
alter table public.research_findings enable row level security;
alter table public.research_finding_events enable row level security;
alter table public.research_aggregate_snapshots enable row level security;
alter table public.research_snapshot_events enable row level security;
alter table public.research_access_events enable row level security;

-- Management access to configuration tables.
create policy research_studies_manage on public.research_studies for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_questionnaires_manage on public.research_questionnaires for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_versions_manage on public.research_questionnaire_versions for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_study_instruments_manage on public.research_study_instruments for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_questions_manage on public.research_questions for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_options_manage on public.research_question_options for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_rules_manage on public.research_question_rules for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));

-- Security-definer helper avoids recursive RLS joins between instrument/version tables.
create or replace function public.research_has_active_assignment_for_version(
 p_vdc_id uuid,p_study_id uuid,p_questionnaire_version_id uuid
)
returns boolean
language sql
security definer
stable
set search_path = ''
as $function$
 select exists (
  select 1
  from public.research_assignments a
  join public.research_studies st on st.id=a.study_id and st.vdc_id=a.vdc_id
  join public.research_study_instruments si on si.study_id=st.id and si.vdc_id=st.vdc_id
  join public.research_questionnaire_versions qv
   on qv.id=si.questionnaire_version_id and qv.vdc_id=si.vdc_id
  where a.vdc_id=p_vdc_id and a.study_id=p_study_id
   and si.questionnaire_version_id=p_questionnaire_version_id
   and a.assigned_to=(select auth.uid()) and a.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
   and st.status='active' and qv.status='published'
   and public.has_vdc_permission('collect_research',p_vdc_id)
 );
$function$;

revoke execute on function public.research_has_active_assignment_for_version(uuid,uuid,uuid) from public, anon;
grant execute on function public.research_has_active_assignment_for_version(uuid,uuid,uuid) to authenticated;

-- Enumerators can read only published instruments attached to their active assignments.
create policy research_studies_assigned_read on public.research_studies for select to authenticated
 using (exists (
  select 1 from public.research_assignments a
  where a.study_id=research_studies.id and a.vdc_id=research_studies.vdc_id
   and a.assigned_to=(select auth.uid()) and a.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
   and public.has_vdc_permission('collect_research',a.vdc_id)
 ));

create policy research_questionnaires_assigned_read on public.research_questionnaires for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_id=research_questionnaires.id
   and si.vdc_id=research_questionnaires.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_versions_assigned_read on public.research_questionnaire_versions for select to authenticated
 using (status='published' and exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_questionnaire_versions.id
   and si.vdc_id=research_questionnaire_versions.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_instruments_assigned_read on public.research_study_instruments for select to authenticated
 using (public.research_has_active_assignment_for_version(
  vdc_id,study_id,questionnaire_version_id));

create policy research_questions_assigned_read on public.research_questions for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_questions.questionnaire_version_id
   and si.vdc_id=research_questions.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_options_assigned_read on public.research_question_options for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_question_options.questionnaire_version_id
   and si.vdc_id=research_question_options.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_rules_assigned_read on public.research_question_rules for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_question_rules.questionnaire_version_id
   and si.vdc_id=research_question_rules.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

-- Assignment managers and the named assignee may see their own assignment.
create policy research_assignments_read on public.research_assignments for select to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id)
  or (assigned_to=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id)));
create policy research_assignments_manage on public.research_assignments for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));

-- Identity table: no direct INSERT/UPDATE/DELETE grants; controlled RPCs are required.
create policy research_respondents_private_restricted_read on public.research_respondents_private for select to authenticated
 using (public.has_vdc_permission('view_restricted_research',vdc_id));

-- Assigned enumerators see only interviews assigned to them; reviewers/verification roles see VDC submissions.
create policy research_interviews_read on public.research_interviews for select to authenticated
 using (
  (enumerator_user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id))
  or public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
create policy research_interviews_collect on public.research_interviews for insert to authenticated
 with check (enumerator_user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id));
create policy research_interviews_update on public.research_interviews for update to authenticated
 using (enumerator_user_id=(select auth.uid()) and status in ('draft','returned')
  and public.has_vdc_permission('collect_research',vdc_id))
 with check (enumerator_user_id=(select auth.uid()) and status in ('draft','returned')
  and public.has_vdc_permission('collect_research',vdc_id));

create policy research_responses_read on public.research_responses for select to authenticated
 using (exists (select 1 from public.research_interviews i
  where i.id=interview_id and i.vdc_id=research_responses.vdc_id
   and ((i.enumerator_user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',i.vdc_id))
    or public.has_vdc_permission('review_research',i.vdc_id)
    or public.has_vdc_permission('verify_research',i.vdc_id)
    or public.has_vdc_permission('audit_research_history',i.vdc_id))));
create policy research_responses_collect on public.research_responses for all to authenticated
 using (exists (select 1 from public.research_interviews i
  where i.id=interview_id and i.vdc_id=research_responses.vdc_id
   and i.enumerator_user_id=(select auth.uid()) and i.status in ('draft','returned')
   and public.has_vdc_permission('collect_research',i.vdc_id)))
 with check (exists (select 1 from public.research_interviews i
  where i.id=interview_id and i.vdc_id=research_responses.vdc_id
   and i.enumerator_user_id=(select auth.uid()) and i.status in ('draft','returned')
   and public.has_vdc_permission('collect_research',i.vdc_id)));

create policy research_review_events_read on public.research_review_events for select to authenticated
 using (
  public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or exists (
   select 1 from public.research_interviews i
   where i.id=research_review_events.interview_id and i.vdc_id=research_review_events.vdc_id
    and i.enumerator_user_id=(select auth.uid())
    and public.has_vdc_permission('collect_research',i.vdc_id)
  )
 );
create policy research_review_events_insert on public.research_review_events for insert to authenticated
 with check (
  actor_user_id=(select auth.uid()) and (
   (event_type in ('review_started','returned') and public.has_vdc_permission('review_research',vdc_id))
   or (event_type='verified' and public.has_vdc_permission('verify_research',vdc_id))
   or (event_type='approved' and public.has_vdc_permission('approve_research_findings',vdc_id))
   or (event_type='published' and public.has_vdc_permission('publish_research_statistics',vdc_id))
   or (event_type in ('submitted','resubmitted','withdrawn') and public.has_vdc_permission('collect_research',vdc_id))
  )
 );

create policy research_findings_read on public.research_findings for select to authenticated
 using (
  (status in ('approved','published') and public.has_vdc_permission('view_research_aggregates',vdc_id))
  or public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
create policy research_findings_manage on public.research_findings for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));

create policy research_finding_events_read on public.research_finding_events for select to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));

create policy research_snapshots_read on public.research_aggregate_snapshots for select to authenticated
 using ((status in ('approved','published') and public.has_vdc_permission('view_research_aggregates',vdc_id))
  or public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));
create policy research_snapshots_manage on public.research_aggregate_snapshots for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id));

create policy research_snapshot_events_read on public.research_snapshot_events for select to authenticated
 using (public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));

create policy research_access_events_read on public.research_access_events for select to authenticated
 using (public.has_vdc_permission('audit_research_history',vdc_id));
create policy research_access_events_insert on public.research_access_events for insert to authenticated
 with check (actor_user_id=(select auth.uid()) and public.has_vdc_permission('audit_research_history',vdc_id));

-- Explicit grants: no blanket ALL grant and no direct grants on private identity.
revoke all on public.research_studies, public.research_questionnaires,
 public.research_questionnaire_versions, public.research_study_instruments,
 public.research_questions, public.research_question_options, public.research_question_rules,
 public.research_assignments, public.research_respondents_private, public.research_interviews,
 public.research_responses, public.research_response_batches, public.research_sensitive_responses, public.research_review_events, public.research_findings,
 public.research_finding_events, public.research_aggregate_snapshots, public.research_snapshot_events, public.research_access_events from public, anon, authenticated;

grant select, insert, update on public.research_studies,
 public.research_questionnaires, public.research_questionnaire_versions,
 public.research_study_instruments, public.research_questions,
 public.research_question_options, public.research_question_rules to authenticated;
grant select, insert, update on public.research_assignments to authenticated;
-- Workflow writes are RPC-only. Direct authenticated access is read-only;
-- controlled RPCs must be implemented and tested before enabling writes.
grant select on public.research_interviews, public.research_responses,
 public.research_review_events, public.research_findings, public.research_finding_events,
 public.research_aggregate_snapshots, public.research_snapshot_events, public.research_access_events to authenticated;
-- No direct grants on research_respondents_private.

comment on column public.research_aggregate_snapshots.minimum_cell_size is
'Provisional disclosure floor of five records per published cell. A VDC may adopt a higher threshold under its approved disclosure policy; this schema does not permit a lower value.';
comment on table public.research_respondents_private is
'Highly restricted identity data stored as client-side encrypted ciphertext. No direct authenticated table grants; use audited, permission-checked RPCs only.';
comment on table public.research_sensitive_responses is
'Client-side encrypted sensitive answers only. No direct authenticated grants or read policy; audited RPC access is required.';
comment on table public.research_review_events is
'Append-only lifecycle history. Authenticated users receive SELECT and INSERT only.';
comment on table public.research_finding_events is
'Append-only findings lifecycle history. Authenticated users receive SELECT only; controlled RPCs append events.';
comment on table public.research_access_events is
'Append-only access audit trail. Authenticated users receive SELECT and INSERT only.';

commit;

-- REMAINING RELEASE GATES BEFORE THIS CAN BECOME A MIGRATION:
-- 1. Execute and test the complete schema/RPC set on an isolated PostgreSQL/Supabase-compatible test database.
-- 2. Implement respondent identity create/link, consent withdrawal, retention and anonymisation RPCs.
-- 3. Complete client-side key management, recovery, rotation and encrypted IndexedDB integration.
-- 4. Calculate aggregate statistics from verified response data; snapshot RPCs currently validate supplied cells only.
-- 5. Add adversarial tests for cross-VDC isolation, permissions, workflow transitions, idempotency,
--    conditional rules, sensitive-data access, disclosure controls and separation of duties.
-- 6. Review Data API grants, function ownership, RLS bypass behaviour and key lifecycle before production.
-- 7. Do not assign any new research permission to a role without separate VDC approval.
),
 proof_signing_fingerprint text not null check (proof_signing_fingerprint ~ '^[a-f0-9]{64}
-- Published questionnaire versions and their question trees are immutable.
create or replace function public.research_guard_published_version()
returns trigger
language plpgsql
set search_path = ''
as $function$
declare
 v_old_version_id uuid;
 v_new_version_id uuid;
begin
 if tg_table_name='research_questionnaire_versions' then
  if tg_op='INSERT' then
   if new.status='published' then
    raise exception using errcode='55000', message='PUBLISH_QUESTIONNAIRE_THROUGH_APPROVED_WORKFLOW';
   end if;
   return new;
  end if;
  if old.status='published' or old.immutable_at is not null then
   raise exception using errcode='55000', message='PUBLISHED_QUESTIONNAIRE_VERSION_IMMUTABLE';
  end if;
  if new.status='published'
    and current_setting('app.research_publish_authorized',true) is distinct from 'on' then
   raise exception using errcode='42501', message='PUBLISH_THROUGH_VALIDATED_WORKFLOW_ONLY';
  end if;
 else
  if tg_op='UPDATE' or tg_op='DELETE' then
   v_old_version_id := (to_jsonb(old)->>'questionnaire_version_id')::uuid;
  end if;
  if tg_op='INSERT' or tg_op='UPDATE' then
   v_new_version_id := (to_jsonb(new)->>'questionnaire_version_id')::uuid;
  end if;
  -- Lock the parent version so publication cannot race a child insert/update.
  perform 1
  from public.research_questionnaire_versions qv
  where qv.id in (v_old_version_id,v_new_version_id)
  order by qv.id
  for share;
  if exists (
   select 1 from public.research_questionnaire_versions qv
   where qv.status='published'
    and qv.id in (v_old_version_id,v_new_version_id)
  ) then
   raise exception using errcode='55000', message='PUBLISHED_QUESTIONNAIRE_CONTENT_IMMUTABLE';
  end if;
 end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$function$;

drop trigger if exists research_versions_immutable on public.research_questionnaire_versions;
create trigger research_versions_immutable
 before insert or update or delete on public.research_questionnaire_versions
 for each row execute function public.research_guard_published_version();

drop trigger if exists research_questions_version_guard on public.research_questions;
create trigger research_questions_version_guard
 before insert or update or delete on public.research_questions
 for each row execute function public.research_guard_published_version();

drop trigger if exists research_options_version_guard on public.research_question_options;
create trigger research_options_version_guard
 before insert or update or delete on public.research_question_options
 for each row execute function public.research_guard_published_version();

drop trigger if exists research_rules_version_guard on public.research_question_rules;
create trigger research_rules_version_guard
 before insert or update or delete on public.research_question_rules
 for each row execute function public.research_guard_published_version();

create or replace function public.research_reject_event_mutation()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
 raise exception using errcode='55000', message='RESEARCH_EVENT_LOG_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_review_events_append_only on public.research_review_events;
create trigger research_review_events_append_only
 before update or delete on public.research_review_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_finding_events_append_only on public.research_finding_events;
create trigger research_finding_events_append_only
 before update or delete on public.research_finding_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_snapshot_events_append_only on public.research_snapshot_events;
create trigger research_snapshot_events_append_only
 before update or delete on public.research_snapshot_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_access_events_append_only on public.research_access_events;
create trigger research_access_events_append_only
 before update or delete on public.research_access_events
 for each row execute function public.research_reject_event_mutation();

create index research_studies_vdc_status_idx on public.research_studies(vdc_id,status);
create index research_questionnaires_vdc_active_idx on public.research_questionnaires(vdc_id,is_active);
create index research_versions_questionnaire_status_idx on public.research_questionnaire_versions(vdc_id,questionnaire_id,status);
create index research_questions_version_order_idx on public.research_questions(vdc_id,questionnaire_version_id,display_order);
create index research_assignments_assignee_status_idx on public.research_assignments(vdc_id,assigned_to,status);
create index research_respondents_study_idx on public.research_respondents_private(vdc_id,study_id);
create index research_interviews_assignment_status_idx on public.research_interviews(vdc_id,assignment_id,status);
create index research_interviews_enumerator_time_idx on public.research_interviews(vdc_id,enumerator_user_id,created_at desc);
create index research_responses_interview_idx on public.research_responses(vdc_id,interview_id);
create index research_review_events_interview_time_idx on public.research_review_events(vdc_id,interview_id,created_at);
create index research_findings_study_status_idx on public.research_findings(vdc_id,study_id,status);
create index research_finding_events_finding_time_idx on public.research_finding_events(vdc_id,finding_id,created_at);
create index research_snapshots_study_status_idx on public.research_aggregate_snapshots(vdc_id,study_id,status);
create index research_access_events_actor_time_idx on public.research_access_events(vdc_id,actor_user_id,created_at desc);

-- Enable RLS on every tenant table before any authenticated grants.
alter table public.research_studies enable row level security;
alter table public.research_questionnaires enable row level security;
alter table public.research_questionnaire_versions enable row level security;
alter table public.research_study_instruments enable row level security;
alter table public.research_questions enable row level security;
alter table public.research_question_options enable row level security;
alter table public.research_question_rules enable row level security;
alter table public.research_assignments enable row level security;
alter table public.research_respondents_private enable row level security;
alter table public.research_interviews enable row level security;
alter table public.research_responses enable row level security;
alter table public.research_response_batches enable row level security;
alter table public.research_sensitive_responses enable row level security;
alter table public.research_review_events enable row level security;
alter table public.research_findings enable row level security;
alter table public.research_finding_events enable row level security;
alter table public.research_aggregate_snapshots enable row level security;
alter table public.research_snapshot_events enable row level security;
alter table public.research_access_events enable row level security;

-- Management access to configuration tables.
create policy research_studies_manage on public.research_studies for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_questionnaires_manage on public.research_questionnaires for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_versions_manage on public.research_questionnaire_versions for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_study_instruments_manage on public.research_study_instruments for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_questions_manage on public.research_questions for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_options_manage on public.research_question_options for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_rules_manage on public.research_question_rules for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));

-- Security-definer helper avoids recursive RLS joins between instrument/version tables.
create or replace function public.research_has_active_assignment_for_version(
 p_vdc_id uuid,p_study_id uuid,p_questionnaire_version_id uuid
)
returns boolean
language sql
security definer
stable
set search_path = ''
as $function$
 select exists (
  select 1
  from public.research_assignments a
  join public.research_studies st on st.id=a.study_id and st.vdc_id=a.vdc_id
  join public.research_study_instruments si on si.study_id=st.id and si.vdc_id=st.vdc_id
  join public.research_questionnaire_versions qv
   on qv.id=si.questionnaire_version_id and qv.vdc_id=si.vdc_id
  where a.vdc_id=p_vdc_id and a.study_id=p_study_id
   and si.questionnaire_version_id=p_questionnaire_version_id
   and a.assigned_to=(select auth.uid()) and a.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
   and st.status='active' and qv.status='published'
   and public.has_vdc_permission('collect_research',p_vdc_id)
 );
$function$;

revoke execute on function public.research_has_active_assignment_for_version(uuid,uuid,uuid) from public, anon;
grant execute on function public.research_has_active_assignment_for_version(uuid,uuid,uuid) to authenticated;

-- Enumerators can read only published instruments attached to their active assignments.
create policy research_studies_assigned_read on public.research_studies for select to authenticated
 using (exists (
  select 1 from public.research_assignments a
  where a.study_id=research_studies.id and a.vdc_id=research_studies.vdc_id
   and a.assigned_to=(select auth.uid()) and a.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
   and public.has_vdc_permission('collect_research',a.vdc_id)
 ));

create policy research_questionnaires_assigned_read on public.research_questionnaires for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_id=research_questionnaires.id
   and si.vdc_id=research_questionnaires.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_versions_assigned_read on public.research_questionnaire_versions for select to authenticated
 using (status='published' and exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_questionnaire_versions.id
   and si.vdc_id=research_questionnaire_versions.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_instruments_assigned_read on public.research_study_instruments for select to authenticated
 using (public.research_has_active_assignment_for_version(
  vdc_id,study_id,questionnaire_version_id));

create policy research_questions_assigned_read on public.research_questions for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_questions.questionnaire_version_id
   and si.vdc_id=research_questions.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_options_assigned_read on public.research_question_options for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_question_options.questionnaire_version_id
   and si.vdc_id=research_question_options.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_rules_assigned_read on public.research_question_rules for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_question_rules.questionnaire_version_id
   and si.vdc_id=research_question_rules.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

-- Assignment managers and the named assignee may see their own assignment.
create policy research_assignments_read on public.research_assignments for select to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id)
  or (assigned_to=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id)));
create policy research_assignments_manage on public.research_assignments for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));

-- Identity table: no direct INSERT/UPDATE/DELETE grants; controlled RPCs are required.
create policy research_respondents_private_restricted_read on public.research_respondents_private for select to authenticated
 using (public.has_vdc_permission('view_restricted_research',vdc_id));

-- Assigned enumerators see only interviews assigned to them; reviewers/verification roles see VDC submissions.
create policy research_interviews_read on public.research_interviews for select to authenticated
 using (
  (enumerator_user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id))
  or public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
create policy research_interviews_collect on public.research_interviews for insert to authenticated
 with check (enumerator_user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id));
create policy research_interviews_update on public.research_interviews for update to authenticated
 using (enumerator_user_id=(select auth.uid()) and status in ('draft','returned')
  and public.has_vdc_permission('collect_research',vdc_id))
 with check (enumerator_user_id=(select auth.uid()) and status in ('draft','returned')
  and public.has_vdc_permission('collect_research',vdc_id));

create policy research_responses_read on public.research_responses for select to authenticated
 using (exists (select 1 from public.research_interviews i
  where i.id=interview_id and i.vdc_id=research_responses.vdc_id
   and ((i.enumerator_user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',i.vdc_id))
    or public.has_vdc_permission('review_research',i.vdc_id)
    or public.has_vdc_permission('verify_research',i.vdc_id)
    or public.has_vdc_permission('audit_research_history',i.vdc_id))));
create policy research_responses_collect on public.research_responses for all to authenticated
 using (exists (select 1 from public.research_interviews i
  where i.id=interview_id and i.vdc_id=research_responses.vdc_id
   and i.enumerator_user_id=(select auth.uid()) and i.status in ('draft','returned')
   and public.has_vdc_permission('collect_research',i.vdc_id)))
 with check (exists (select 1 from public.research_interviews i
  where i.id=interview_id and i.vdc_id=research_responses.vdc_id
   and i.enumerator_user_id=(select auth.uid()) and i.status in ('draft','returned')
   and public.has_vdc_permission('collect_research',i.vdc_id)));

create policy research_review_events_read on public.research_review_events for select to authenticated
 using (
  public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or exists (
   select 1 from public.research_interviews i
   where i.id=research_review_events.interview_id and i.vdc_id=research_review_events.vdc_id
    and i.enumerator_user_id=(select auth.uid())
    and public.has_vdc_permission('collect_research',i.vdc_id)
  )
 );
create policy research_review_events_insert on public.research_review_events for insert to authenticated
 with check (
  actor_user_id=(select auth.uid()) and (
   (event_type in ('review_started','returned') and public.has_vdc_permission('review_research',vdc_id))
   or (event_type='verified' and public.has_vdc_permission('verify_research',vdc_id))
   or (event_type='approved' and public.has_vdc_permission('approve_research_findings',vdc_id))
   or (event_type='published' and public.has_vdc_permission('publish_research_statistics',vdc_id))
   or (event_type in ('submitted','resubmitted','withdrawn') and public.has_vdc_permission('collect_research',vdc_id))
  )
 );

create policy research_findings_read on public.research_findings for select to authenticated
 using (
  (status in ('approved','published') and public.has_vdc_permission('view_research_aggregates',vdc_id))
  or public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
create policy research_findings_manage on public.research_findings for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));

create policy research_finding_events_read on public.research_finding_events for select to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));

create policy research_snapshots_read on public.research_aggregate_snapshots for select to authenticated
 using ((status in ('approved','published') and public.has_vdc_permission('view_research_aggregates',vdc_id))
  or public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));
create policy research_snapshots_manage on public.research_aggregate_snapshots for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id));

create policy research_snapshot_events_read on public.research_snapshot_events for select to authenticated
 using (public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));

create policy research_access_events_read on public.research_access_events for select to authenticated
 using (public.has_vdc_permission('audit_research_history',vdc_id));
create policy research_access_events_insert on public.research_access_events for insert to authenticated
 with check (actor_user_id=(select auth.uid()) and public.has_vdc_permission('audit_research_history',vdc_id));

-- Explicit grants: no blanket ALL grant and no direct grants on private identity.
revoke all on public.research_studies, public.research_questionnaires,
 public.research_questionnaire_versions, public.research_study_instruments,
 public.research_questions, public.research_question_options, public.research_question_rules,
 public.research_assignments, public.research_respondents_private, public.research_interviews,
 public.research_responses, public.research_response_batches, public.research_sensitive_responses, public.research_review_events, public.research_findings,
 public.research_finding_events, public.research_aggregate_snapshots, public.research_snapshot_events, public.research_access_events from public, anon, authenticated;

grant select, insert, update on public.research_studies,
 public.research_questionnaires, public.research_questionnaire_versions,
 public.research_study_instruments, public.research_questions,
 public.research_question_options, public.research_question_rules to authenticated;
grant select, insert, update on public.research_assignments to authenticated;
-- Workflow writes are RPC-only. Direct authenticated access is read-only;
-- controlled RPCs must be implemented and tested before enabling writes.
grant select on public.research_interviews, public.research_responses,
 public.research_review_events, public.research_findings, public.research_finding_events,
 public.research_aggregate_snapshots, public.research_snapshot_events, public.research_access_events to authenticated;
-- No direct grants on research_respondents_private.

comment on column public.research_aggregate_snapshots.minimum_cell_size is
'Provisional disclosure floor of five records per published cell. A VDC may adopt a higher threshold under its approved disclosure policy; this schema does not permit a lower value.';
comment on table public.research_respondents_private is
'Highly restricted identity data stored as client-side encrypted ciphertext. No direct authenticated table grants; use audited, permission-checked RPCs only.';
comment on table public.research_sensitive_responses is
'Client-side encrypted sensitive answers only. No direct authenticated grants or read policy; audited RPC access is required.';
comment on table public.research_review_events is
'Append-only lifecycle history. Authenticated users receive SELECT and INSERT only.';
comment on table public.research_finding_events is
'Append-only findings lifecycle history. Authenticated users receive SELECT only; controlled RPCs append events.';
comment on table public.research_access_events is
'Append-only access audit trail. Authenticated users receive SELECT and INSERT only.';

commit;

-- REMAINING RELEASE GATES BEFORE THIS CAN BECOME A MIGRATION:
-- 1. Execute and test the complete schema/RPC set on an isolated PostgreSQL/Supabase-compatible test database.
-- 2. Implement respondent identity create/link, consent withdrawal, retention and anonymisation RPCs.
-- 3. Complete client-side key management, recovery, rotation and encrypted IndexedDB integration.
-- 4. Calculate aggregate statistics from verified response data; snapshot RPCs currently validate supplied cells only.
-- 5. Add adversarial tests for cross-VDC isolation, permissions, workflow transitions, idempotency,
--    conditional rules, sensitive-data access, disclosure controls and separation of duties.
-- 6. Review Data API grants, function ownership, RLS bypass behaviour and key lifecycle before production.
-- 7. Do not assign any new research permission to a role without separate VDC approval.
),
 expires_at timestamptz not null,
 consumed_at timestamptz,
 verification_result text check (verification_result in ('verified','invalid','expired')),
 created_at timestamptz not null default now(),
 foreign key (device_registration_id,vdc_id)
  references public.research_device_registrations(id,vdc_id) on delete restrict,
 check (expires_at>created_at)
);

create table public.research_device_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 device_registration_id uuid not null,
 actor_user_id uuid references auth.users(id) on delete restrict,
 event_type text not null check (event_type in (
  'enrolment_requested','proof_verified','proof_failed','approval_granted',
  'approval_denied','suspended','reactivated','revoked','operation_denied'
 )),
 reason_code text,
 outcome text not null check (outcome in ('success','denied','failed')),
 created_at timestamptz not null default now(),
 foreign key (device_registration_id,vdc_id)
  references public.research_device_registrations(id,vdc_id) on delete restrict
);

create index research_devices_user_vdc_status_idx
 on public.research_device_registrations(vdc_id,user_id,status);
create index research_device_challenges_pending_idx
 on public.research_device_enrolment_challenges(device_registration_id,expires_at)
 where consumed_at is null;
create index research_device_events_vdc_time_idx
 on public.research_device_events(vdc_id,created_at desc);
-- Indexes for tenant, workflow, assignment and reporting access patterns.
-- Published questionnaire versions and their question trees are immutable.
create or replace function public.research_guard_published_version()
returns trigger
language plpgsql
set search_path = ''
as $function$
declare
 v_old_version_id uuid;
 v_new_version_id uuid;
begin
 if tg_table_name='research_questionnaire_versions' then
  if tg_op='INSERT' then
   if new.status='published' then
    raise exception using errcode='55000', message='PUBLISH_QUESTIONNAIRE_THROUGH_APPROVED_WORKFLOW';
   end if;
   return new;
  end if;
  if old.status='published' or old.immutable_at is not null then
   raise exception using errcode='55000', message='PUBLISHED_QUESTIONNAIRE_VERSION_IMMUTABLE';
  end if;
  if new.status='published'
    and current_setting('app.research_publish_authorized',true) is distinct from 'on' then
   raise exception using errcode='42501', message='PUBLISH_THROUGH_VALIDATED_WORKFLOW_ONLY';
  end if;
 else
  if tg_op='UPDATE' or tg_op='DELETE' then
   v_old_version_id := (to_jsonb(old)->>'questionnaire_version_id')::uuid;
  end if;
  if tg_op='INSERT' or tg_op='UPDATE' then
   v_new_version_id := (to_jsonb(new)->>'questionnaire_version_id')::uuid;
  end if;
  -- Lock the parent version so publication cannot race a child insert/update.
  perform 1
  from public.research_questionnaire_versions qv
  where qv.id in (v_old_version_id,v_new_version_id)
  order by qv.id
  for share;
  if exists (
   select 1 from public.research_questionnaire_versions qv
   where qv.status='published'
    and qv.id in (v_old_version_id,v_new_version_id)
  ) then
   raise exception using errcode='55000', message='PUBLISHED_QUESTIONNAIRE_CONTENT_IMMUTABLE';
  end if;
 end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$function$;

drop trigger if exists research_versions_immutable on public.research_questionnaire_versions;
create trigger research_versions_immutable
 before insert or update or delete on public.research_questionnaire_versions
 for each row execute function public.research_guard_published_version();

drop trigger if exists research_questions_version_guard on public.research_questions;
create trigger research_questions_version_guard
 before insert or update or delete on public.research_questions
 for each row execute function public.research_guard_published_version();

drop trigger if exists research_options_version_guard on public.research_question_options;
create trigger research_options_version_guard
 before insert or update or delete on public.research_question_options
 for each row execute function public.research_guard_published_version();

drop trigger if exists research_rules_version_guard on public.research_question_rules;
create trigger research_rules_version_guard
 before insert or update or delete on public.research_question_rules
 for each row execute function public.research_guard_published_version();

create or replace function public.research_reject_event_mutation()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
 raise exception using errcode='55000', message='RESEARCH_EVENT_LOG_IS_APPEND_ONLY';
end;
$function$;

drop trigger if exists research_review_events_append_only on public.research_review_events;
create trigger research_review_events_append_only
 before update or delete on public.research_review_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_finding_events_append_only on public.research_finding_events;
create trigger research_finding_events_append_only
 before update or delete on public.research_finding_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_snapshot_events_append_only on public.research_snapshot_events;
create trigger research_snapshot_events_append_only
 before update or delete on public.research_snapshot_events
 for each row execute function public.research_reject_event_mutation();

drop trigger if exists research_access_events_append_only on public.research_access_events;
create trigger research_access_events_append_only
 before update or delete on public.research_access_events
 for each row execute function public.research_reject_event_mutation();

create index research_studies_vdc_status_idx on public.research_studies(vdc_id,status);
create index research_questionnaires_vdc_active_idx on public.research_questionnaires(vdc_id,is_active);
create index research_versions_questionnaire_status_idx on public.research_questionnaire_versions(vdc_id,questionnaire_id,status);
create index research_questions_version_order_idx on public.research_questions(vdc_id,questionnaire_version_id,display_order);
create index research_assignments_assignee_status_idx on public.research_assignments(vdc_id,assigned_to,status);
create index research_respondents_study_idx on public.research_respondents_private(vdc_id,study_id);
create index research_interviews_assignment_status_idx on public.research_interviews(vdc_id,assignment_id,status);
create index research_interviews_enumerator_time_idx on public.research_interviews(vdc_id,enumerator_user_id,created_at desc);
create index research_responses_interview_idx on public.research_responses(vdc_id,interview_id);
create index research_review_events_interview_time_idx on public.research_review_events(vdc_id,interview_id,created_at);
create index research_findings_study_status_idx on public.research_findings(vdc_id,study_id,status);
create index research_finding_events_finding_time_idx on public.research_finding_events(vdc_id,finding_id,created_at);
create index research_snapshots_study_status_idx on public.research_aggregate_snapshots(vdc_id,study_id,status);
create index research_access_events_actor_time_idx on public.research_access_events(vdc_id,actor_user_id,created_at desc);

-- Enable RLS on every tenant table before any authenticated grants.
alter table public.research_studies enable row level security;
alter table public.research_questionnaires enable row level security;
alter table public.research_questionnaire_versions enable row level security;
alter table public.research_study_instruments enable row level security;
alter table public.research_questions enable row level security;
alter table public.research_question_options enable row level security;
alter table public.research_question_rules enable row level security;
alter table public.research_assignments enable row level security;
alter table public.research_respondents_private enable row level security;
alter table public.research_interviews enable row level security;
alter table public.research_responses enable row level security;
alter table public.research_response_batches enable row level security;
alter table public.research_sensitive_responses enable row level security;
alter table public.research_review_events enable row level security;
alter table public.research_findings enable row level security;
alter table public.research_finding_events enable row level security;
alter table public.research_aggregate_snapshots enable row level security;
alter table public.research_snapshot_events enable row level security;
alter table public.research_access_events enable row level security;

-- Management access to configuration tables.
create policy research_studies_manage on public.research_studies for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_questionnaires_manage on public.research_questionnaires for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_versions_manage on public.research_questionnaire_versions for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_study_instruments_manage on public.research_study_instruments for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_questions_manage on public.research_questions for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_options_manage on public.research_question_options for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));
create policy research_rules_manage on public.research_question_rules for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));

-- Security-definer helper avoids recursive RLS joins between instrument/version tables.
create or replace function public.research_has_active_assignment_for_version(
 p_vdc_id uuid,p_study_id uuid,p_questionnaire_version_id uuid
)
returns boolean
language sql
security definer
stable
set search_path = ''
as $function$
 select exists (
  select 1
  from public.research_assignments a
  join public.research_studies st on st.id=a.study_id and st.vdc_id=a.vdc_id
  join public.research_study_instruments si on si.study_id=st.id and si.vdc_id=st.vdc_id
  join public.research_questionnaire_versions qv
   on qv.id=si.questionnaire_version_id and qv.vdc_id=si.vdc_id
  where a.vdc_id=p_vdc_id and a.study_id=p_study_id
   and si.questionnaire_version_id=p_questionnaire_version_id
   and a.assigned_to=(select auth.uid()) and a.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
   and st.status='active' and qv.status='published'
   and public.has_vdc_permission('collect_research',p_vdc_id)
 );
$function$;

revoke execute on function public.research_has_active_assignment_for_version(uuid,uuid,uuid) from public, anon;
grant execute on function public.research_has_active_assignment_for_version(uuid,uuid,uuid) to authenticated;

-- Enumerators can read only published instruments attached to their active assignments.
create policy research_studies_assigned_read on public.research_studies for select to authenticated
 using (exists (
  select 1 from public.research_assignments a
  where a.study_id=research_studies.id and a.vdc_id=research_studies.vdc_id
   and a.assigned_to=(select auth.uid()) and a.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
   and public.has_vdc_permission('collect_research',a.vdc_id)
 ));

create policy research_questionnaires_assigned_read on public.research_questionnaires for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_id=research_questionnaires.id
   and si.vdc_id=research_questionnaires.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_versions_assigned_read on public.research_questionnaire_versions for select to authenticated
 using (status='published' and exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_questionnaire_versions.id
   and si.vdc_id=research_questionnaire_versions.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_instruments_assigned_read on public.research_study_instruments for select to authenticated
 using (public.research_has_active_assignment_for_version(
  vdc_id,study_id,questionnaire_version_id));

create policy research_questions_assigned_read on public.research_questions for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_questions.questionnaire_version_id
   and si.vdc_id=research_questions.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_options_assigned_read on public.research_question_options for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_question_options.questionnaire_version_id
   and si.vdc_id=research_question_options.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

create policy research_rules_assigned_read on public.research_question_rules for select to authenticated
 using (exists (
  select 1 from public.research_study_instruments si
  where si.questionnaire_version_id=research_question_rules.questionnaire_version_id
   and si.vdc_id=research_question_rules.vdc_id
   and public.research_has_active_assignment_for_version(
    si.vdc_id,si.study_id,si.questionnaire_version_id)
 ));

-- Assignment managers and the named assignee may see their own assignment.
create policy research_assignments_read on public.research_assignments for select to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id)
  or (assigned_to=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id)));
create policy research_assignments_manage on public.research_assignments for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));

-- Identity table: no direct INSERT/UPDATE/DELETE grants; controlled RPCs are required.
create policy research_respondents_private_restricted_read on public.research_respondents_private for select to authenticated
 using (public.has_vdc_permission('view_restricted_research',vdc_id));

-- Assigned enumerators see only interviews assigned to them; reviewers/verification roles see VDC submissions.
create policy research_interviews_read on public.research_interviews for select to authenticated
 using (
  (enumerator_user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id))
  or public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
create policy research_interviews_collect on public.research_interviews for insert to authenticated
 with check (enumerator_user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',vdc_id));
create policy research_interviews_update on public.research_interviews for update to authenticated
 using (enumerator_user_id=(select auth.uid()) and status in ('draft','returned')
  and public.has_vdc_permission('collect_research',vdc_id))
 with check (enumerator_user_id=(select auth.uid()) and status in ('draft','returned')
  and public.has_vdc_permission('collect_research',vdc_id));

create policy research_responses_read on public.research_responses for select to authenticated
 using (exists (select 1 from public.research_interviews i
  where i.id=interview_id and i.vdc_id=research_responses.vdc_id
   and ((i.enumerator_user_id=(select auth.uid()) and public.has_vdc_permission('collect_research',i.vdc_id))
    or public.has_vdc_permission('review_research',i.vdc_id)
    or public.has_vdc_permission('verify_research',i.vdc_id)
    or public.has_vdc_permission('audit_research_history',i.vdc_id))));
create policy research_responses_collect on public.research_responses for all to authenticated
 using (exists (select 1 from public.research_interviews i
  where i.id=interview_id and i.vdc_id=research_responses.vdc_id
   and i.enumerator_user_id=(select auth.uid()) and i.status in ('draft','returned')
   and public.has_vdc_permission('collect_research',i.vdc_id)))
 with check (exists (select 1 from public.research_interviews i
  where i.id=interview_id and i.vdc_id=research_responses.vdc_id
   and i.enumerator_user_id=(select auth.uid()) and i.status in ('draft','returned')
   and public.has_vdc_permission('collect_research',i.vdc_id)));

create policy research_review_events_read on public.research_review_events for select to authenticated
 using (
  public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
  or exists (
   select 1 from public.research_interviews i
   where i.id=research_review_events.interview_id and i.vdc_id=research_review_events.vdc_id
    and i.enumerator_user_id=(select auth.uid())
    and public.has_vdc_permission('collect_research',i.vdc_id)
  )
 );
create policy research_review_events_insert on public.research_review_events for insert to authenticated
 with check (
  actor_user_id=(select auth.uid()) and (
   (event_type in ('review_started','returned') and public.has_vdc_permission('review_research',vdc_id))
   or (event_type='verified' and public.has_vdc_permission('verify_research',vdc_id))
   or (event_type='approved' and public.has_vdc_permission('approve_research_findings',vdc_id))
   or (event_type='published' and public.has_vdc_permission('publish_research_statistics',vdc_id))
   or (event_type in ('submitted','resubmitted','withdrawn') and public.has_vdc_permission('collect_research',vdc_id))
  )
 );

create policy research_findings_read on public.research_findings for select to authenticated
 using (
  (status in ('approved','published') and public.has_vdc_permission('view_research_aggregates',vdc_id))
  or public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
create policy research_findings_manage on public.research_findings for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id));

create policy research_finding_events_read on public.research_finding_events for select to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));

create policy research_snapshots_read on public.research_aggregate_snapshots for select to authenticated
 using ((status in ('approved','published') and public.has_vdc_permission('view_research_aggregates',vdc_id))
  or public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));
create policy research_snapshots_manage on public.research_aggregate_snapshots for all to authenticated
 using (public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id))
 with check (public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id));

create policy research_snapshot_events_read on public.research_snapshot_events for select to authenticated
 using (public.has_vdc_permission('review_research',vdc_id)
  or public.has_vdc_permission('verify_research',vdc_id)
  or public.has_vdc_permission('approve_research_findings',vdc_id)
  or public.has_vdc_permission('publish_research_statistics',vdc_id)
  or public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id));

create policy research_access_events_read on public.research_access_events for select to authenticated
 using (public.has_vdc_permission('audit_research_history',vdc_id));
create policy research_access_events_insert on public.research_access_events for insert to authenticated
 with check (actor_user_id=(select auth.uid()) and public.has_vdc_permission('audit_research_history',vdc_id));

-- Explicit grants: no blanket ALL grant and no direct grants on private identity.
revoke all on public.research_studies, public.research_questionnaires,
 public.research_questionnaire_versions, public.research_study_instruments,
 public.research_questions, public.research_question_options, public.research_question_rules,
 public.research_assignments, public.research_respondents_private, public.research_interviews,
 public.research_responses, public.research_response_batches, public.research_sensitive_responses, public.research_review_events, public.research_findings,
 public.research_finding_events, public.research_aggregate_snapshots, public.research_snapshot_events, public.research_access_events from public, anon, authenticated;

grant select, insert, update on public.research_studies,
 public.research_questionnaires, public.research_questionnaire_versions,
 public.research_study_instruments, public.research_questions,
 public.research_question_options, public.research_question_rules to authenticated;
grant select, insert, update on public.research_assignments to authenticated;
-- Workflow writes are RPC-only. Direct authenticated access is read-only;
-- controlled RPCs must be implemented and tested before enabling writes.
grant select on public.research_interviews, public.research_responses,
 public.research_review_events, public.research_findings, public.research_finding_events,
 public.research_aggregate_snapshots, public.research_snapshot_events, public.research_access_events to authenticated;
-- No direct grants on research_respondents_private.

comment on column public.research_aggregate_snapshots.minimum_cell_size is
'Provisional disclosure floor of five records per published cell. A VDC may adopt a higher threshold under its approved disclosure policy; this schema does not permit a lower value.';
comment on table public.research_respondents_private is
'Highly restricted identity data stored as client-side encrypted ciphertext. No direct authenticated table grants; use audited, permission-checked RPCs only.';
comment on table public.research_sensitive_responses is
'Client-side encrypted sensitive answers only. No direct authenticated grants or read policy; audited RPC access is required.';
comment on table public.research_review_events is
'Append-only lifecycle history. Authenticated users receive SELECT and INSERT only.';
comment on table public.research_finding_events is
'Append-only findings lifecycle history. Authenticated users receive SELECT only; controlled RPCs append events.';
comment on table public.research_access_events is
'Append-only access audit trail. Authenticated users receive SELECT and INSERT only.';

commit;

-- REMAINING RELEASE GATES BEFORE THIS CAN BECOME A MIGRATION:
-- 1. Execute and test the complete schema/RPC set on an isolated PostgreSQL/Supabase-compatible test database.
-- 2. Implement respondent identity create/link, consent withdrawal, retention and anonymisation RPCs.
-- 3. Complete client-side key management, recovery, rotation and encrypted IndexedDB integration.
-- 4. Calculate aggregate statistics from verified response data; snapshot RPCs currently validate supplied cells only.
-- 5. Add adversarial tests for cross-VDC isolation, permissions, workflow transitions, idempotency,
--    conditional rules, sensitive-data access, disclosure controls and separation of duties.
-- 6. Review Data API grants, function ownership, RLS bypass behaviour and key lifecycle before production.
-- 7. Do not assign any new research permission to a role without separate VDC approval.
