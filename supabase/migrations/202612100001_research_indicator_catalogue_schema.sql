-- VDC-scoped statistical indicator catalogue foundation.
-- Schema-only slice: no role grants, authoring RPCs, calculations, responses or publication.
begin;

insert into public.permissions(permission_code, permission_name, description)
values
 ('manage_research_indicators','Manage Research Indicator Drafts',
  'Create and maintain draft VDC statistical indicator definitions; does not grant review or publication authority.'),
 ('review_research_indicators','Review Research Indicator Definitions',
  'Independently review and decide submitted VDC statistical indicator definitions.')
on conflict (permission_code) do nothing;

create table if not exists public.research_indicator_definitions (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 indicator_code text not null,
 owner_scope text not null default 'vdc'
  check (owner_scope='vdc'),
 created_by uuid not null references auth.users(id) on delete restrict,
 created_at timestamptz not null default now(),
 retired_at timestamptz,
 unique (id,vdc_id),
 unique (vdc_id,indicator_code),
 check (indicator_code ~ '^[A-Z][A-Z0-9_]{2,49}$'),
 check (retired_at is null or retired_at>=created_at)
);

create table if not exists public.research_indicator_versions (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 indicator_id uuid not null,
 version_no integer not null check (version_no>0),
 title text not null,
 domain_code text not null,
 definition_text text not null,
 unit_code text not null,
 numerator_definition text not null,
 denominator_definition text,
 population_definition text not null,
 reference_period text not null,
 geography_level text not null default 'vdc',
 disaggregation_schema jsonb not null default '[]'::jsonb
  check (jsonb_typeof(disaggregation_schema)='array'),
 missing_value_rules jsonb not null default '{}'::jsonb
  check (jsonb_typeof(missing_value_rules)='object'),
 quality_rules jsonb not null default '{}'::jsonb
  check (jsonb_typeof(quality_rules)='object'),
 disclosure_rules jsonb not null default '{}'::jsonb
  check (jsonb_typeof(disclosure_rules)='object'),
 methodology_ref text,
 formula_spec jsonb not null default '{}'::jsonb
  check (jsonb_typeof(formula_spec)='object'),
 definition_digest text,
 status text not null default 'draft'
  check (status in ('draft','submitted','approved','rejected','retired')),
 created_by uuid not null references auth.users(id) on delete restrict,
 submitted_at timestamptz,
 reviewed_by uuid references auth.users(id) on delete restrict,
 reviewed_at timestamptz,
 review_note text,
 supersedes_version_id uuid,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique (id,vdc_id),
 unique (id,vdc_id,indicator_id),
 unique (indicator_id,version_no),
 foreign key (indicator_id,vdc_id)
  references public.research_indicator_definitions(id,vdc_id) on delete restrict,
 foreign key (supersedes_version_id,vdc_id)
  references public.research_indicator_versions(id,vdc_id) on delete restrict,
 check (length(btrim(title)) between 3 and 180),
 check (domain_code ~ '^[a-z][a-z0-9_]{1,39}$'),
 check (length(btrim(definition_text)) between 10 and 5000),
 check (unit_code ~ '^[a-z][a-z0-9_]{1,39}$'),
 check (length(btrim(numerator_definition)) between 5 and 2000),
 check (denominator_definition is null or length(btrim(denominator_definition)) between 5 and 2000),
 check (length(btrim(population_definition)) between 5 and 2000),
 check (length(btrim(reference_period)) between 2 and 120),
 check (geography_level in ('vdc','community','ward','district','region')),
 check (definition_digest is null or definition_digest ~ '^[0-9a-f]{64}$'),
 check (
  (status='draft' and submitted_at is null and reviewed_by is null and reviewed_at is null)
  or (status='submitted' and submitted_at is not null and reviewed_by is null and reviewed_at is null)
  or (status in ('approved','rejected') and submitted_at is not null and reviewed_by is not null and reviewed_at is not null)
  or (status='retired' and submitted_at is not null)
 ),
 check (status='draft' or definition_digest is not null),
 check (reviewed_by is null or reviewed_by<>created_by),
 check (supersedes_version_id is null or supersedes_version_id<>id)
);

create index if not exists research_indicator_definitions_vdc_idx
 on public.research_indicator_definitions(vdc_id,created_at desc);
create index if not exists research_indicator_versions_scope_status_idx
 on public.research_indicator_versions(vdc_id,indicator_id,status,version_no desc);

create table if not exists public.research_indicator_source_bindings (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 indicator_version_id uuid not null,
 instrument_id uuid not null,
 study_id uuid not null,
 instrument_version text not null,
 instrument_digest text not null,
 question_id text not null,
 source_role text not null
  check (source_role in ('numerator','denominator','disaggregation','context')),
 created_at timestamptz not null default now(),
 foreign key (indicator_version_id,vdc_id)
  references public.research_indicator_versions(id,vdc_id) on delete restrict,
 foreign key (instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
  references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest)
  on delete restrict,
 unique (indicator_version_id,source_role,instrument_id,question_id),
 check (question_id ~ '^[a-z][a-z0-9_]{1,39}$'),
 check (instrument_digest ~ '^[0-9a-f]{64}$')
);

create index if not exists research_indicator_source_bindings_version_idx
 on public.research_indicator_source_bindings(vdc_id,indicator_version_id);
create index if not exists research_indicator_source_bindings_instrument_idx
 on public.research_indicator_source_bindings(vdc_id,instrument_id,instrument_version);

create table if not exists public.research_indicator_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 indicator_id uuid not null,
 indicator_version_id uuid,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 event_type text not null
  check (event_type in ('definition_created','version_created','version_updated',
   'version_submitted','version_approved','version_rejected','version_retired')),
 event_data jsonb not null default '{}'::jsonb
  check (jsonb_typeof(event_data)='object'),
 occurred_at timestamptz not null default now(),
 foreign key (indicator_id,vdc_id)
  references public.research_indicator_definitions(id,vdc_id) on delete restrict,
 foreign key (indicator_version_id,vdc_id,indicator_id)
  references public.research_indicator_versions(id,vdc_id,indicator_id) on delete restrict
);

create index if not exists research_indicator_events_scope_time_idx
 on public.research_indicator_events(vdc_id,indicator_id,occurred_at desc);

create or replace function public.research_indicator_reject_event_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_INDICATOR_EVENT_LOG_IS_APPEND_ONLY';
end;
$function$;
revoke all on function public.research_indicator_reject_event_mutation() from public,anon,authenticated;
drop trigger if exists research_indicator_events_immutable on public.research_indicator_events;
create trigger research_indicator_events_immutable
 before update or delete on public.research_indicator_events
 for each row execute function public.research_indicator_reject_event_mutation();

create or replace function public.research_indicator_version_guard()
returns trigger language plpgsql set search_path=''
as $function$
begin
 if tg_op='DELETE' then
  raise exception using errcode='55000',message='RESEARCH_INDICATOR_VERSIONS_CANNOT_BE_DELETED';
 end if;
 if old.status in ('submitted','approved','retired') and (
  new.vdc_id is distinct from old.vdc_id
  or new.indicator_id is distinct from old.indicator_id
  or new.version_no is distinct from old.version_no
  or new.title is distinct from old.title
  or new.domain_code is distinct from old.domain_code
  or new.definition_text is distinct from old.definition_text
  or new.unit_code is distinct from old.unit_code
  or new.numerator_definition is distinct from old.numerator_definition
  or new.denominator_definition is distinct from old.denominator_definition
  or new.population_definition is distinct from old.population_definition
  or new.reference_period is distinct from old.reference_period
  or new.geography_level is distinct from old.geography_level
  or new.disaggregation_schema is distinct from old.disaggregation_schema
  or new.missing_value_rules is distinct from old.missing_value_rules
  or new.quality_rules is distinct from old.quality_rules
  or new.disclosure_rules is distinct from old.disclosure_rules
  or new.methodology_ref is distinct from old.methodology_ref
  or new.formula_spec is distinct from old.formula_spec
  or new.definition_digest is distinct from old.definition_digest
  or new.created_by is distinct from old.created_by
  or new.supersedes_version_id is distinct from old.supersedes_version_id
 ) then
  raise exception using errcode='55000',message='SUBMITTED_OR_FINAL_INDICATOR_VERSION_CONTENT_IS_IMMUTABLE';
 end if;
 if old.status='approved' and new.status not in ('approved','retired') then
  raise exception using errcode='55000',message='APPROVED_INDICATOR_VERSION_CANNOT_BE_REOPENED';
 end if;
 if old.status='retired' and new.status<>'retired' then
  raise exception using errcode='55000',message='RETIRED_INDICATOR_VERSION_CANNOT_BE_REACTIVATED';
 end if;
 return new;
end;
$function$;
revoke all on function public.research_indicator_version_guard() from public,anon,authenticated;
drop trigger if exists research_indicator_versions_guard on public.research_indicator_versions;
create trigger research_indicator_versions_guard
 before update or delete on public.research_indicator_versions
 for each row execute function public.research_indicator_version_guard();

create or replace function public.research_indicator_source_binding_guard()
returns trigger language plpgsql set search_path=''
as $function$
declare
 v_status text;
 v_instrument public.research_instruments%rowtype;
 v_question_count integer;
begin
 select status into v_status
 from public.research_indicator_versions
 where id=new.indicator_version_id and vdc_id=new.vdc_id;
 if not found then
  raise exception using errcode='23503',message='INDICATOR_VERSION_VDC_SCOPE_MISMATCH';
 end if;
 if v_status<>'draft' then
  raise exception using errcode='55000',message='INDICATOR_SOURCES_CAN_ONLY_BE_BOUND_TO_DRAFT_VERSIONS';
 end if;

 select * into v_instrument
 from public.research_instruments
 where id=new.instrument_id and vdc_id=new.vdc_id and study_id=new.study_id
  and instrument_version=new.instrument_version and content_digest=new.instrument_digest
  and status='approved'
 for key share;
 if not found then
  raise exception using errcode='23503',message='SOURCE_MUST_REFERENCE_EXACT_APPROVED_INSTRUMENT_VERSION';
 end if;

 if public.research_instrument_content_digest(
  v_instrument.instrument_code,v_instrument.instrument_version,
  v_instrument.title,v_instrument.purpose,v_instrument.question_schema
 )<>new.instrument_digest then
  raise exception using errcode='23514',message='SOURCE_INSTRUMENT_DIGEST_MISMATCH';
 end if;

 select count(*) into v_question_count
 from jsonb_array_elements(v_instrument.question_schema) as q(value)
 where q.value->>'id'=new.question_id;
 if v_question_count<>1 then
  raise exception using errcode='23514',message='SOURCE_QUESTION_ID_NOT_FOUND_OR_NOT_UNIQUE';
 end if;
 return new;
end;
$function$;
revoke all on function public.research_indicator_source_binding_guard() from public,anon,authenticated;
drop trigger if exists research_indicator_source_binding_validate on public.research_indicator_source_bindings;
create trigger research_indicator_source_binding_validate
 before insert or update on public.research_indicator_source_bindings
 for each row execute function public.research_indicator_source_binding_guard();

create or replace function public.research_indicator_source_binding_immutable()
returns trigger language plpgsql set search_path=''
as $function$
declare v_status text;
begin
 if tg_op='DELETE' then
  select status into v_status from public.research_indicator_versions
   where id=old.indicator_version_id and vdc_id=old.vdc_id;
 else
  select status into v_status from public.research_indicator_versions
   where id=old.indicator_version_id and vdc_id=old.vdc_id;
 end if;
 if v_status is distinct from 'draft' then
  raise exception using errcode='55000',message='SUBMITTED_INDICATOR_SOURCE_BINDINGS_ARE_IMMUTABLE';
 end if;
 if tg_op='DELETE' then return old; end if;
 return new;
end;
$function$;
revoke all on function public.research_indicator_source_binding_immutable() from public,anon,authenticated;
drop trigger if exists research_indicator_source_binding_immutable on public.research_indicator_source_bindings;
create trigger research_indicator_source_binding_immutable
 before update or delete on public.research_indicator_source_bindings
 for each row execute function public.research_indicator_source_binding_immutable();

alter table public.research_indicator_definitions enable row level security;
alter table public.research_indicator_versions enable row level security;
alter table public.research_indicator_source_bindings enable row level security;
alter table public.research_indicator_events enable row level security;

drop policy if exists research_indicator_definitions_read on public.research_indicator_definitions;
create policy research_indicator_definitions_read on public.research_indicator_definitions
 for select to authenticated using (
  public.has_vdc_permission('manage_research_indicators',vdc_id)
  or public.has_vdc_permission('review_research_indicators',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
drop policy if exists research_indicator_versions_read on public.research_indicator_versions;
create policy research_indicator_versions_read on public.research_indicator_versions
 for select to authenticated using (
  public.has_vdc_permission('manage_research_indicators',vdc_id)
  or public.has_vdc_permission('review_research_indicators',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
drop policy if exists research_indicator_source_bindings_read on public.research_indicator_source_bindings;
create policy research_indicator_source_bindings_read on public.research_indicator_source_bindings
 for select to authenticated using (
  public.has_vdc_permission('manage_research_indicators',vdc_id)
  or public.has_vdc_permission('review_research_indicators',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );
drop policy if exists research_indicator_events_read on public.research_indicator_events;
create policy research_indicator_events_read on public.research_indicator_events
 for select to authenticated using (
  public.has_vdc_permission('manage_research_indicators',vdc_id)
  or public.has_vdc_permission('review_research_indicators',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
 );

revoke all on public.research_indicator_definitions,
 public.research_indicator_versions,public.research_indicator_source_bindings,
 public.research_indicator_events from public,anon,authenticated;
grant select on public.research_indicator_definitions,
 public.research_indicator_versions,public.research_indicator_source_bindings,
 public.research_indicator_events to authenticated;

commit;
