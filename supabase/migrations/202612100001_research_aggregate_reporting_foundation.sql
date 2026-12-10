-- Aggregate-only Research reporting foundation.
-- No respondent-level export, public endpoint, anonymisation or deletion is introduced.
begin;

insert into public.permissions(permission_code,permission_name,description)
values
 ('prepare_research_reports','Prepare Research Reports','Generate VDC-scoped aggregate-only Research report drafts.'),
 ('review_research_reports','Review Research Reports','Independently review aggregate Research report drafts and disclosure controls.'),
 ('endorse_research_reports','Endorse Research Reports','Provide final Chairperson endorsement or rejection of an audited Research report draft.')
on conflict(permission_code) do nothing;

insert into public.role_permissions(role_id,permission_id)
select r.id,p.id
from public.roles r
join public.permissions p on
 (r.role_code='secretary_general' and p.permission_code='prepare_research_reports')
 or (r.role_code='auditor' and p.permission_code='review_research_reports')
 or (r.role_code='chairperson' and p.permission_code='endorse_research_reports')
on conflict do nothing;

create table if not exists public.research_aggregate_report_runs (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 study_id uuid not null,
 instrument_id uuid not null,
 instrument_version text not null,
 instrument_digest text not null check(instrument_digest ~ '^[0-9a-f]{64}$'),
 generated_by uuid not null references auth.users(id),
 generated_at timestamptz not null default now(),
 source_submission_count bigint not null check(source_submission_count>=0),
 source_snapshot_digest text not null check(source_snapshot_digest ~ '^[0-9a-f]{64} integer not null default 5 check(suppression_threshold>=5),
 calculation_version text not null default 'aggregate-question-summary-v1',
 report_payload jsonb not null check(jsonb_typeof(report_payload)='object'),
 unique(id,vdc_id),
 foreign key(study_id,vdc_id) references public.research_studies(id,vdc_id) on delete restrict,
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
  references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest) on delete restrict
);

create table if not exists public.research_aggregate_report_reviews (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 report_id uuid not null,
 reviewer_user_id uuid not null references auth.users(id),
 outcome text not null check(outcome in ('approved','rejected')),
 rationale text not null check(length(btrim(rationale)) between 20 and 2000),
 reviewed_at timestamptz not null default now(),
 unique(vdc_id,report_id),
 foreign key(report_id,vdc_id) references public.research_aggregate_report_runs(id,vdc_id) on delete restrict
);

create table if not exists public.research_aggregate_report_endorsements (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 report_id uuid not null,
 chairperson_user_id uuid not null references auth.users(id),
 outcome text not null check(outcome in ('endorsed','rejected')),
 rationale text not null check(length(btrim(rationale)) between 20 and 2000),
 decided_at timestamptz not null default now(),
 unique(vdc_id,report_id),
 foreign key(report_id,vdc_id) references public.research_aggregate_report_runs(id,vdc_id) on delete restrict
);

create table if not exists public.research_aggregate_report_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 report_id uuid not null,
 actor_user_id uuid not null references auth.users(id),
 event_type text not null check(event_type in ('aggregate_report_generated','aggregate_report_reviewed','aggregate_report_endorsed','aggregate_report_rejected')),
 event_data jsonb not null default '{}'::jsonb check(jsonb_typeof(event_data)='object'),
 occurred_at timestamptz not null default now(),
 foreign key(report_id,vdc_id) references public.research_aggregate_report_runs(id,vdc_id) on delete restrict
);

create index if not exists research_aggregate_report_runs_study_idx
 on public.research_aggregate_report_runs(vdc_id,study_id,generated_at desc);
create index if not exists research_aggregate_report_events_report_idx
 on public.research_aggregate_report_events(vdc_id,report_id,occurred_at);

alter table public.research_aggregate_report_runs enable row level security;
alter table public.research_aggregate_report_reviews enable row level security;
alter table public.research_aggregate_report_endorsements enable row level security;
alter table public.research_aggregate_report_events enable row level security;

-- All client reads/writes go through scoped RPCs. In particular, source_submission_count
-- is never directly selectable because small cohorts can identify participants.
revoke all on public.research_aggregate_report_runs from public,anon,authenticated;
revoke all on public.research_aggregate_report_reviews from public,anon,authenticated;
revoke all on public.research_aggregate_report_endorsements from public,anon,authenticated;
revoke all on public.research_aggregate_report_events from public,anon,authenticated;

create or replace function public.research_aggregate_report_history_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_AGGREGATE_REPORT_HISTORY_IS_IMMUTABLE';
end;$function$;
revoke all on function public.research_aggregate_report_history_immutable() from public,anon,authenticated;

drop trigger if exists research_aggregate_report_runs_immutable on public.research_aggregate_report_runs;
create trigger research_aggregate_report_runs_immutable before update or delete on public.research_aggregate_report_runs
for each row execute function public.research_aggregate_report_history_immutable();
drop trigger if exists research_aggregate_report_reviews_immutable on public.research_aggregate_report_reviews;
create trigger research_aggregate_report_reviews_immutable before update or delete on public.research_aggregate_report_reviews
for each row execute function public.research_aggregate_report_history_immutable();
drop trigger if exists research_aggregate_report_endorsements_immutable on public.research_aggregate_report_endorsements;
create trigger research_aggregate_report_endorsements_immutable before update or delete on public.research_aggregate_report_endorsements
for each row execute function public.research_aggregate_report_history_immutable();
drop trigger if exists research_aggregate_report_events_immutable on public.research_aggregate_report_events;
create trigger research_aggregate_report_events_immutable before update or delete on public.research_aggregate_report_events
for each row execute function public.research_aggregate_report_history_immutable();

create or replace function public.research_generate_aggregate_report(
 p_vdc_id uuid,p_study_id uuid,p_instrument_id uuid
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_study public.research_studies%rowtype;
 v_instrument public.research_instruments%rowtype;
 v_submission_ids uuid[];
 v_answer_snapshot jsonb:='[]'::jsonb;
 v_source_snapshot_digest text;
 v_total bigint;
 v_report_id uuid;
 v_questions jsonb:='[]'::jsonb;
 v_question jsonb;
 v_question_id text;
 v_question_type text;
 v_answered bigint;
 v_missing bigint;
 v_suppressed boolean;
 v_distribution_suppressed boolean;
 v_distribution jsonb;
 v_average numeric;
 v_question_result jsonb;
 v_threshold constant integer:=5;
begin
 if v_actor is null or not public.has_vdc_permission('prepare_research_reports',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_REPORT_PREPARATION_NOT_AUTHORISED';
 end if;
 select * into v_study from public.research_studies
 where id=p_study_id and vdc_id=p_vdc_id and status='approved';
 if not found then raise exception using errcode='42501',message='RESEARCH_REPORT_STUDY_NOT_APPROVED'; end if;
 select * into v_instrument from public.research_instruments
 where id=p_instrument_id and vdc_id=p_vdc_id and study_id=p_study_id
  and status='approved' and approved_by is not null and approved_by<>created_by;
 if not found then raise exception using errcode='42501',message='RESEARCH_REPORT_INSTRUMENT_NOT_APPROVED'; end if;
 if v_instrument.content_digest<>public.research_instrument_content_digest(
  v_instrument.instrument_code,v_instrument.instrument_version,v_instrument.title,
  v_instrument.purpose,v_instrument.question_schema) then
  raise exception using errcode='22023',message='RESEARCH_REPORT_INSTRUMENT_DIGEST_MISMATCH';
 end if;

 -- Capture eligible submissions and their effective answers in one SQL statement.
 -- Every question metric below is calculated from this immutable in-memory snapshot,
 -- so a concurrent correction cannot mix answer revisions within one report run.
 with eligible_submissions as materialized (
  select s.id,s.vdc_id
  from public.research_response_submissions s
  join public.research_participant_consents c
   on c.id=s.consent_id and c.vdc_id=s.vdc_id and c.study_id=s.study_id
   and c.fieldwork_authorization_id=s.fieldwork_authorization_id
   and c.instrument_id=s.instrument_id and c.instrument_version=s.instrument_version
   and c.instrument_digest=s.instrument_digest and c.participant_ref=s.participant_ref
   and c.consent_decision='agreed' and c.withdrawn_at is null
  join public.research_fieldwork_authorizations fw
   on fw.id=s.fieldwork_authorization_id and fw.vdc_id=s.vdc_id and fw.study_id=s.study_id
   and fw.instrument_id=s.instrument_id and fw.instrument_version=s.instrument_version
   and fw.instrument_digest=s.instrument_digest
  join public.research_enumerator_assignments a
   on a.fieldwork_authorization_id=fw.id and a.vdc_id=s.vdc_id
   and a.enumerator_user_id=s.enumerator_user_id
  where s.vdc_id=p_vdc_id and s.study_id=p_study_id
   and s.instrument_id=v_instrument.id
   and s.instrument_version=v_instrument.instrument_version
   and s.instrument_digest=v_instrument.content_digest
   and s.submitted_at::date between fw.fieldwork_start and fw.fieldwork_end
   and s.submitted_at::date between a.assignment_start and a.assignment_end
   and exists(select 1 from public.research_fieldwork_authorization_events fe
    where fe.authorization_id=fw.id and fe.vdc_id=fw.vdc_id and fe.event_type='authorized')
   and exists(select 1 from public.research_enumerator_assignment_events ae
    where ae.assignment_id=a.id and ae.vdc_id=a.vdc_id and ae.event_type='assigned')
 ),
 snapshot as (
  select
   coalesce(array_agg(distinct e.id order by e.id),array[]::uuid[]) as submission_ids,
   coalesce(jsonb_agg(jsonb_build_object(
    'submission_id',ea.submission_id,'question_id',ea.question_id,'answer_value',ea.answer_value
   ) order by ea.submission_id,ea.question_id) filter(where ea.id is not null),'[]'::jsonb) as effective_answers
  from eligible_submissions e
  left join public.research_response_effective_answers ea
   on ea.vdc_id=e.vdc_id and ea.submission_id=e.id
 )
 select submission_ids,effective_answers into v_submission_ids,v_answer_snapshot from snapshot;
 v_total:=cardinality(v_submission_ids);
 v_source_snapshot_digest:=encode(extensions.digest(convert_to(
  jsonb_build_object('submission_ids',to_jsonb(v_submission_ids),'effective_answers',v_answer_snapshot)::text,
  'UTF8'),'sha256'),'hex');


 for v_question in select value from jsonb_array_elements(v_instrument.question_schema)
 loop
  v_question_id:=v_question->>'id';
  v_question_type:=v_question->>'type';
  select count(*) into v_answered
  from jsonb_array_elements(v_answer_snapshot) as answer_rows(answer)
  where answer_rows.answer->>'question_id'=v_question_id;
  v_missing:=v_total-v_answered;
  v_suppressed:=v_total<v_threshold
   or (v_answered>0 and v_answered<v_threshold)
   or (v_missing>0 and v_missing<v_threshold);
  v_distribution:=null;
  v_distribution_suppressed:=v_suppressed;
  v_average:=null;

  if not v_suppressed and v_question_type in ('boolean','single_choice') then
   select coalesce(bool_or(category_count<v_threshold),false) into v_distribution_suppressed
   from (
    select (answer_rows.answer->'answer_value') #>> '{}' as category,count(*) as category_count
    from jsonb_array_elements(v_answer_snapshot) as answer_rows(answer)
    where answer_rows.answer->>'question_id'=v_question_id
    group by answer_rows.answer->'answer_value'
   ) category_counts;
   if not v_distribution_suppressed then
    select coalesce(jsonb_object_agg(category,category_count),'{}'::jsonb) into v_distribution
    from (
     select ea.answer_value #>> '{}' as category,count(*) as category_count
     from public.research_response_effective_answers ea
     where ea.vdc_id=p_vdc_id and ea.submission_id=any(v_submission_ids)
      and ea.question_id=v_question_id
     group by ea.answer_value
    ) category_counts;
   end if;
  elsif not v_suppressed and v_question_type='multi_choice' then
   select coalesce(bool_or(category_count<v_threshold),false) into v_distribution_suppressed
   from (
    select option_rows.option_value as category,count(*) as category_count
    from jsonb_array_elements(v_answer_snapshot) as answer_rows(answer)
    cross join lateral jsonb_array_elements_text(answer_rows.answer->'answer_value') as option_rows(option_value)
    where answer_rows.answer->>'question_id'=v_question_id
    group by option_rows.option_value
   ) category_counts;
   if not v_distribution_suppressed then
    select coalesce(jsonb_object_agg(category,category_count),'{}'::jsonb) into v_distribution
    from (
     select option_rows.option_value as category,count(*) as category_count
     from public.research_response_effective_answers ea
     cross join lateral jsonb_array_elements_text(ea.answer_value) as option_rows(option_value)
     where ea.vdc_id=p_vdc_id and ea.submission_id=any(v_submission_ids)
      and ea.question_id=v_question_id
     group by option_rows.option_value
    ) category_counts;
   end if;
  elsif not v_suppressed and v_question_type in ('integer','decimal') and v_answered>=v_threshold then
   select round(avg(((answer_rows.answer->'answer_value') #>> '{}')::numeric),2) into v_average
   from jsonb_array_elements(v_answer_snapshot) as answer_rows(answer)
   where answer_rows.answer->>'question_id'=v_question_id;
  end if;

  v_question_result:=jsonb_build_object(
   'question_id',v_question_id,'label',v_question->>'label','type',v_question_type,
   'suppressed',v_suppressed,
   'answered_count',case when v_suppressed then null else v_answered end,
   'missing_count',case when v_suppressed then null else v_missing end,
   'distribution_suppressed',v_distribution_suppressed,
   'distribution',v_distribution,
   'average',v_average
  );
  v_questions:=v_questions||jsonb_build_array(v_question_result);
 end loop;

 insert into public.research_aggregate_report_runs(
  vdc_id,study_id,instrument_id,instrument_version,instrument_digest,
  generated_by,source_submission_count,source_snapshot_digest,suppression_threshold,report_payload
 ) values (
  p_vdc_id,p_study_id,v_instrument.id,v_instrument.instrument_version,v_instrument.content_digest,
  v_actor,v_total,v_source_snapshot_digest,v_threshold,
  jsonb_build_object(
   'study_code',v_study.study_code,'study_title',v_study.title,
   'instrument_code',v_instrument.instrument_code,'instrument_version',v_instrument.instrument_version,
   'instrument_digest',v_instrument.content_digest,'source_snapshot_digest',v_source_snapshot_digest,
   'generated_at',now(),'calculation_version','aggregate-question-summary-v1',
   'suppression_threshold',v_threshold,
   'respondent_count',case when v_total>=v_threshold then v_total else null end,
   'respondent_count_suppressed',v_total<v_threshold,
   'questions',v_questions,
   'privacy_note','Aggregate-only output. Small cells are suppressed. No respondent references or free-text answers are included.'
  )
 ) returning id into v_report_id;

 insert into public.research_aggregate_report_events(vdc_id,report_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_report_id,v_actor,'aggregate_report_generated',
  jsonb_build_object('study_id',p_study_id,'instrument_id',v_instrument.id,
   'instrument_version',v_instrument.instrument_version,'instrument_digest',v_instrument.content_digest,
   'calculation_version','aggregate-question-summary-v1','suppression_threshold',v_threshold));
 return v_report_id;
end;$function$;

create or replace function public.research_list_aggregate_reports(p_vdc_id uuid)
returns table(report_id uuid,study_id uuid,study_code text,study_title text,
 instrument_code text,instrument_version text,generated_at timestamptz,
 review_outcome text,endorsement_outcome text)
language plpgsql security definer set search_path=''
as $function$
begin
 if auth.uid() is null or not (
  public.has_vdc_permission('prepare_research_reports',p_vdc_id)
  or public.has_vdc_permission('review_research_reports',p_vdc_id)
  or public.has_vdc_permission('endorse_research_reports',p_vdc_id)
  or public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then raise exception using errcode='42501',message='RESEARCH_REPORT_READ_NOT_AUTHORISED'; end if;
 return query
 select r.id,r.study_id,s.study_code,s.title,i.instrument_code,r.instrument_version,r.generated_at,
  rv.outcome,en.outcome
 from public.research_aggregate_report_runs r
 join public.research_studies s on s.id=r.study_id and s.vdc_id=r.vdc_id
 join public.research_instruments i on i.id=r.instrument_id and i.vdc_id=r.vdc_id
 left join public.research_aggregate_report_reviews rv on rv.report_id=r.id and rv.vdc_id=r.vdc_id
 left join public.research_aggregate_report_endorsements en on en.report_id=r.id and en.vdc_id=r.vdc_id
 where r.vdc_id=p_vdc_id
 order by r.generated_at desc;
end;$function$;

create or replace function public.research_get_aggregate_report(p_vdc_id uuid,p_report_id uuid)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare v_report public.research_aggregate_report_runs%rowtype;
 v_review public.research_aggregate_report_reviews%rowtype;
 v_endorsement public.research_aggregate_report_endorsements%rowtype;
begin
 if auth.uid() is null or not (
  public.has_vdc_permission('prepare_research_reports',p_vdc_id)
  or public.has_vdc_permission('review_research_reports',p_vdc_id)
  or public.has_vdc_permission('endorse_research_reports',p_vdc_id)
  or public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then raise exception using errcode='42501',message='RESEARCH_REPORT_READ_NOT_AUTHORISED'; end if;
 select * into v_report from public.research_aggregate_report_runs
 where id=p_report_id and vdc_id=p_vdc_id;
 if not found then raise exception using errcode='42501',message='RESEARCH_REPORT_NOT_FOUND'; end if;
 select * into v_review from public.research_aggregate_report_reviews
 where report_id=p_report_id and vdc_id=p_vdc_id;
 select * into v_endorsement from public.research_aggregate_report_endorsements
 where report_id=p_report_id and vdc_id=p_vdc_id;
 return jsonb_build_object(
  'report_id',v_report.id,'study_id',v_report.study_id,
  'source_snapshot_digest',v_report.source_snapshot_digest,'generated_at',v_report.generated_at,'generated_by',v_report.generated_by,
  'report',v_report.report_payload,
  'review',case when v_review.id is null then null else jsonb_build_object(
   'outcome',v_review.outcome,'rationale',v_review.rationale,'reviewed_at',v_review.reviewed_at) end,
  'endorsement',case when v_endorsement.id is null then null else jsonb_build_object(
   'outcome',v_endorsement.outcome,'rationale',v_endorsement.rationale,'decided_at',v_endorsement.decided_at) end
 );
end;$function$;

create or replace function public.research_review_aggregate_report(
 p_vdc_id uuid,p_report_id uuid,p_outcome text,p_rationale text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_report public.research_aggregate_report_runs%rowtype; v_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('review_research_reports',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_REPORT_REVIEW_NOT_AUTHORISED';
 end if;
 if p_outcome is null or p_outcome not in ('approved','rejected') or length(btrim(coalesce(p_rationale,''))) not between 20 and 2000 then
  raise exception using errcode='22023',message='RESEARCH_REPORT_REVIEW_INVALID';
 end if;
 select * into v_report from public.research_aggregate_report_runs
 where id=p_report_id and vdc_id=p_vdc_id for update;
 if not found or v_report.generated_by=v_actor then
  raise exception using errcode='42501',message='INDEPENDENT_RESEARCH_REPORT_REVIEW_REQUIRED';
 end if;
 insert into public.research_aggregate_report_reviews(vdc_id,report_id,reviewer_user_id,outcome,rationale)
 values(p_vdc_id,p_report_id,v_actor,p_outcome,btrim(p_rationale)) returning id into v_id;
 insert into public.research_aggregate_report_events(vdc_id,report_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_report_id,v_actor,'aggregate_report_reviewed',
  jsonb_build_object('review_id',v_id,'outcome',p_outcome));
 return v_id;
end;$function$;

create or replace function public.research_endorse_aggregate_report(
 p_vdc_id uuid,p_report_id uuid,p_outcome text,p_rationale text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_report public.research_aggregate_report_runs%rowtype;
 v_review public.research_aggregate_report_reviews%rowtype; v_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('endorse_research_reports',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_REPORT_ENDORSEMENT_NOT_AUTHORISED';
 end if;
 if p_outcome is null or p_outcome not in ('endorsed','rejected') or length(btrim(coalesce(p_rationale,''))) not between 20 and 2000 then
  raise exception using errcode='22023',message='RESEARCH_REPORT_ENDORSEMENT_INVALID';
 end if;
 select * into v_report from public.research_aggregate_report_runs
 where id=p_report_id and vdc_id=p_vdc_id for update;
 if not found or v_report.generated_by=v_actor then
  raise exception using errcode='42501',message='INDEPENDENT_CHAIRPERSON_REPORT_ENDORSEMENT_REQUIRED';
 end if;
 select * into v_review from public.research_aggregate_report_reviews
 where report_id=p_report_id and vdc_id=p_vdc_id for update;
 if not found or v_review.outcome<>'approved' or v_review.reviewer_user_id=v_actor then
  raise exception using errcode='42501',message='AUDITOR_APPROVAL_REQUIRED_BEFORE_CHAIRPERSON_ENDORSEMENT';
 end if;
 insert into public.research_aggregate_report_endorsements(vdc_id,report_id,chairperson_user_id,outcome,rationale)
 values(p_vdc_id,p_report_id,v_actor,p_outcome,btrim(p_rationale)) returning id into v_id;
 insert into public.research_aggregate_report_events(vdc_id,report_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_report_id,v_actor,
  case when p_outcome='endorsed' then 'aggregate_report_endorsed' else 'aggregate_report_rejected' end,
  jsonb_build_object('endorsement_id',v_id,'outcome',p_outcome));
 return v_id;
end;$function$;

revoke all on function public.research_generate_aggregate_report(uuid,uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_list_aggregate_reports(uuid) from public,anon,authenticated;
revoke all on function public.research_get_aggregate_report(uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_review_aggregate_report(uuid,uuid,text,text) from public,anon,authenticated;
revoke all on function public.research_endorse_aggregate_report(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_generate_aggregate_report(uuid,uuid,uuid) to authenticated;
grant execute on function public.research_list_aggregate_reports(uuid) to authenticated;
grant execute on function public.research_get_aggregate_report(uuid,uuid) to authenticated;
grant execute on function public.research_review_aggregate_report(uuid,uuid,text,text) to authenticated;
grant execute on function public.research_endorse_aggregate_report(uuid,uuid,text,text) to authenticated;

commit;
),
 suppression_threshold integer not null default 5 check(suppression_threshold>=5),
 calculation_version text not null default 'aggregate-question-summary-v1',
 report_payload jsonb not null check(jsonb_typeof(report_payload)='object'),
 unique(id,vdc_id),
 foreign key(study_id,vdc_id) references public.research_studies(id,vdc_id) on delete restrict,
 foreign key(instrument_id,vdc_id,study_id,instrument_version,instrument_digest)
  references public.research_instruments(id,vdc_id,study_id,instrument_version,content_digest) on delete restrict
);

create table if not exists public.research_aggregate_report_reviews (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 report_id uuid not null,
 reviewer_user_id uuid not null references auth.users(id),
 outcome text not null check(outcome in ('approved','rejected')),
 rationale text not null check(length(btrim(rationale)) between 20 and 2000),
 reviewed_at timestamptz not null default now(),
 unique(vdc_id,report_id),
 foreign key(report_id,vdc_id) references public.research_aggregate_report_runs(id,vdc_id) on delete restrict
);

create table if not exists public.research_aggregate_report_endorsements (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 report_id uuid not null,
 chairperson_user_id uuid not null references auth.users(id),
 outcome text not null check(outcome in ('endorsed','rejected')),
 rationale text not null check(length(btrim(rationale)) between 20 and 2000),
 decided_at timestamptz not null default now(),
 unique(vdc_id,report_id),
 foreign key(report_id,vdc_id) references public.research_aggregate_report_runs(id,vdc_id) on delete restrict
);

create table if not exists public.research_aggregate_report_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 report_id uuid not null,
 actor_user_id uuid not null references auth.users(id),
 event_type text not null check(event_type in ('aggregate_report_generated','aggregate_report_reviewed','aggregate_report_endorsed','aggregate_report_rejected')),
 event_data jsonb not null default '{}'::jsonb check(jsonb_typeof(event_data)='object'),
 occurred_at timestamptz not null default now(),
 foreign key(report_id,vdc_id) references public.research_aggregate_report_runs(id,vdc_id) on delete restrict
);

create index if not exists research_aggregate_report_runs_study_idx
 on public.research_aggregate_report_runs(vdc_id,study_id,generated_at desc);
create index if not exists research_aggregate_report_events_report_idx
 on public.research_aggregate_report_events(vdc_id,report_id,occurred_at);

alter table public.research_aggregate_report_runs enable row level security;
alter table public.research_aggregate_report_reviews enable row level security;
alter table public.research_aggregate_report_endorsements enable row level security;
alter table public.research_aggregate_report_events enable row level security;

-- All client reads/writes go through scoped RPCs. In particular, source_submission_count
-- is never directly selectable because small cohorts can identify participants.
revoke all on public.research_aggregate_report_runs from public,anon,authenticated;
revoke all on public.research_aggregate_report_reviews from public,anon,authenticated;
revoke all on public.research_aggregate_report_endorsements from public,anon,authenticated;
revoke all on public.research_aggregate_report_events from public,anon,authenticated;

create or replace function public.research_aggregate_report_history_immutable()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_AGGREGATE_REPORT_HISTORY_IS_IMMUTABLE';
end;$function$;
revoke all on function public.research_aggregate_report_history_immutable() from public,anon,authenticated;

drop trigger if exists research_aggregate_report_runs_immutable on public.research_aggregate_report_runs;
create trigger research_aggregate_report_runs_immutable before update or delete on public.research_aggregate_report_runs
for each row execute function public.research_aggregate_report_history_immutable();
drop trigger if exists research_aggregate_report_reviews_immutable on public.research_aggregate_report_reviews;
create trigger research_aggregate_report_reviews_immutable before update or delete on public.research_aggregate_report_reviews
for each row execute function public.research_aggregate_report_history_immutable();
drop trigger if exists research_aggregate_report_endorsements_immutable on public.research_aggregate_report_endorsements;
create trigger research_aggregate_report_endorsements_immutable before update or delete on public.research_aggregate_report_endorsements
for each row execute function public.research_aggregate_report_history_immutable();
drop trigger if exists research_aggregate_report_events_immutable on public.research_aggregate_report_events;
create trigger research_aggregate_report_events_immutable before update or delete on public.research_aggregate_report_events
for each row execute function public.research_aggregate_report_history_immutable();

create or replace function public.research_generate_aggregate_report(
 p_vdc_id uuid,p_study_id uuid,p_instrument_id uuid
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_study public.research_studies%rowtype;
 v_instrument public.research_instruments%rowtype;
 v_submission_ids uuid[];
 v_total bigint;
 v_report_id uuid;
 v_questions jsonb:='[]'::jsonb;
 v_question jsonb;
 v_question_id text;
 v_question_type text;
 v_answered bigint;
 v_missing bigint;
 v_suppressed boolean;
 v_distribution_suppressed boolean;
 v_distribution jsonb;
 v_average numeric;
 v_question_result jsonb;
 v_threshold constant integer:=5;
begin
 if v_actor is null or not public.has_vdc_permission('prepare_research_reports',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_REPORT_PREPARATION_NOT_AUTHORISED';
 end if;
 select * into v_study from public.research_studies
 where id=p_study_id and vdc_id=p_vdc_id and status='approved';
 if not found then raise exception using errcode='42501',message='RESEARCH_REPORT_STUDY_NOT_APPROVED'; end if;
 select * into v_instrument from public.research_instruments
 where id=p_instrument_id and vdc_id=p_vdc_id and study_id=p_study_id
  and status='approved' and approved_by is not null and approved_by<>created_by;
 if not found then raise exception using errcode='42501',message='RESEARCH_REPORT_INSTRUMENT_NOT_APPROVED'; end if;
 if v_instrument.content_digest<>public.research_instrument_content_digest(
  v_instrument.instrument_code,v_instrument.instrument_version,v_instrument.title,
  v_instrument.purpose,v_instrument.question_schema) then
  raise exception using errcode='22023',message='RESEARCH_REPORT_INSTRUMENT_DIGEST_MISMATCH';
 end if;

 -- Only submissions created under the exact approved instrument, fieldwork and
 -- assignment dates, with agreed consent that has not been withdrawn, are eligible.
 select coalesce(array_agg(s.id order by s.submitted_at,s.id),array[]::uuid[])
 into v_submission_ids
 from public.research_response_submissions s
 join public.research_participant_consents c
  on c.id=s.consent_id and c.vdc_id=s.vdc_id and c.study_id=s.study_id
  and c.fieldwork_authorization_id=s.fieldwork_authorization_id
  and c.instrument_id=s.instrument_id and c.instrument_version=s.instrument_version
  and c.instrument_digest=s.instrument_digest and c.participant_ref=s.participant_ref
  and c.consent_decision='agreed' and c.withdrawn_at is null
 join public.research_fieldwork_authorizations fw
  on fw.id=s.fieldwork_authorization_id and fw.vdc_id=s.vdc_id and fw.study_id=s.study_id
  and fw.instrument_id=s.instrument_id and fw.instrument_version=s.instrument_version
  and fw.instrument_digest=s.instrument_digest
 join public.research_enumerator_assignments a
  on a.fieldwork_authorization_id=fw.id and a.vdc_id=s.vdc_id
  and a.enumerator_user_id=s.enumerator_user_id
 where s.vdc_id=p_vdc_id and s.study_id=p_study_id
  and s.instrument_id=v_instrument.id
  and s.instrument_version=v_instrument.instrument_version
  and s.instrument_digest=v_instrument.content_digest
  and s.submitted_at::date between fw.fieldwork_start and fw.fieldwork_end
  and s.submitted_at::date between a.assignment_start and a.assignment_end
  and exists(select 1 from public.research_fieldwork_authorization_events fe
   where fe.authorization_id=fw.id and fe.vdc_id=fw.vdc_id and fe.event_type='authorized')
  and exists(select 1 from public.research_enumerator_assignment_events ae
   where ae.assignment_id=a.id and ae.vdc_id=a.vdc_id and ae.event_type='assigned');
 v_total:=cardinality(v_submission_ids);

 for v_question in select value from jsonb_array_elements(v_instrument.question_schema)
 loop
  v_question_id:=v_question->>'id';
  v_question_type:=v_question->>'type';
  select count(*) into v_answered
  from jsonb_array_elements(v_answer_snapshot) as answer_rows(answer)
  where answer_rows.answer->>'question_id'=v_question_id;
  v_missing:=v_total-v_answered;
  v_suppressed:=v_total<v_threshold
   or (v_answered>0 and v_answered<v_threshold)
   or (v_missing>0 and v_missing<v_threshold);
  v_distribution:=null;
  v_distribution_suppressed:=v_suppressed;
  v_average:=null;

  if not v_suppressed and v_question_type in ('boolean','single_choice') then
   select coalesce(bool_or(category_count<v_threshold),false) into v_distribution_suppressed
   from (
    select (answer_rows.answer->'answer_value') #>> '{}' as category,count(*) as category_count
    from jsonb_array_elements(v_answer_snapshot) as answer_rows(answer)
    where answer_rows.answer->>'question_id'=v_question_id
    group by answer_rows.answer->'answer_value'
   ) category_counts;
   if not v_distribution_suppressed then
    select coalesce(jsonb_object_agg(category,category_count),'{}'::jsonb) into v_distribution
    from (
     select ea.answer_value #>> '{}' as category,count(*) as category_count
     from public.research_response_effective_answers ea
     where ea.vdc_id=p_vdc_id and ea.submission_id=any(v_submission_ids)
      and ea.question_id=v_question_id
     group by ea.answer_value
    ) category_counts;
   end if;
  elsif not v_suppressed and v_question_type='multi_choice' then
   select coalesce(bool_or(category_count<v_threshold),false) into v_distribution_suppressed
   from (
    select option_rows.option_value as category,count(*) as category_count
    from jsonb_array_elements(v_answer_snapshot) as answer_rows(answer)
    cross join lateral jsonb_array_elements_text(answer_rows.answer->'answer_value') as option_rows(option_value)
    where answer_rows.answer->>'question_id'=v_question_id
    group by option_rows.option_value
   ) category_counts;
   if not v_distribution_suppressed then
    select coalesce(jsonb_object_agg(category,category_count),'{}'::jsonb) into v_distribution
    from (
     select option_rows.option_value as category,count(*) as category_count
     from public.research_response_effective_answers ea
     cross join lateral jsonb_array_elements_text(ea.answer_value) as option_rows(option_value)
     where ea.vdc_id=p_vdc_id and ea.submission_id=any(v_submission_ids)
      and ea.question_id=v_question_id
     group by option_rows.option_value
    ) category_counts;
   end if;
  elsif not v_suppressed and v_question_type in ('integer','decimal') and v_answered>=v_threshold then
   select round(avg(((answer_rows.answer->'answer_value') #>> '{}')::numeric),2) into v_average
   from jsonb_array_elements(v_answer_snapshot) as answer_rows(answer)
   where answer_rows.answer->>'question_id'=v_question_id;
  end if;

  v_question_result:=jsonb_build_object(
   'question_id',v_question_id,'label',v_question->>'label','type',v_question_type,
   'suppressed',v_suppressed,
   'answered_count',case when v_suppressed then null else v_answered end,
   'missing_count',case when v_suppressed then null else v_missing end,
   'distribution_suppressed',v_distribution_suppressed,
   'distribution',v_distribution,
   'average',v_average
  );
  v_questions:=v_questions||jsonb_build_array(v_question_result);
 end loop;

 insert into public.research_aggregate_report_runs(
  vdc_id,study_id,instrument_id,instrument_version,instrument_digest,
  generated_by,source_submission_count,suppression_threshold,report_payload
 ) values (
  p_vdc_id,p_study_id,v_instrument.id,v_instrument.instrument_version,v_instrument.content_digest,
  v_actor,v_total,v_threshold,
  jsonb_build_object(
   'study_code',v_study.study_code,'study_title',v_study.title,
   'instrument_code',v_instrument.instrument_code,'instrument_version',v_instrument.instrument_version,
   'instrument_digest',v_instrument.content_digest,
   'generated_at',now(),'calculation_version','aggregate-question-summary-v1',
   'suppression_threshold',v_threshold,
   'respondent_count',case when v_total>=v_threshold then v_total else null end,
   'respondent_count_suppressed',v_total<v_threshold,
   'questions',v_questions,
   'privacy_note','Aggregate-only output. Small cells are suppressed. No respondent references or free-text answers are included.'
  )
 ) returning id into v_report_id;

 insert into public.research_aggregate_report_events(vdc_id,report_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_report_id,v_actor,'aggregate_report_generated',
  jsonb_build_object('study_id',p_study_id,'instrument_id',v_instrument.id,
   'instrument_version',v_instrument.instrument_version,'instrument_digest',v_instrument.content_digest,
   'calculation_version','aggregate-question-summary-v1','suppression_threshold',v_threshold));
 return v_report_id;
end;$function$;

create or replace function public.research_list_aggregate_reports(p_vdc_id uuid)
returns table(report_id uuid,study_id uuid,study_code text,study_title text,
 instrument_code text,instrument_version text,generated_at timestamptz,
 review_outcome text,endorsement_outcome text)
language plpgsql security definer set search_path=''
as $function$
begin
 if auth.uid() is null or not (
  public.has_vdc_permission('prepare_research_reports',p_vdc_id)
  or public.has_vdc_permission('review_research_reports',p_vdc_id)
  or public.has_vdc_permission('endorse_research_reports',p_vdc_id)
  or public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then raise exception using errcode='42501',message='RESEARCH_REPORT_READ_NOT_AUTHORISED'; end if;
 return query
 select r.id,r.study_id,s.study_code,s.title,i.instrument_code,r.instrument_version,r.generated_at,
  rv.outcome,en.outcome
 from public.research_aggregate_report_runs r
 join public.research_studies s on s.id=r.study_id and s.vdc_id=r.vdc_id
 join public.research_instruments i on i.id=r.instrument_id and i.vdc_id=r.vdc_id
 left join public.research_aggregate_report_reviews rv on rv.report_id=r.id and rv.vdc_id=r.vdc_id
 left join public.research_aggregate_report_endorsements en on en.report_id=r.id and en.vdc_id=r.vdc_id
 where r.vdc_id=p_vdc_id
 order by r.generated_at desc;
end;$function$;

create or replace function public.research_get_aggregate_report(p_vdc_id uuid,p_report_id uuid)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare v_report public.research_aggregate_report_runs%rowtype;
 v_review public.research_aggregate_report_reviews%rowtype;
 v_endorsement public.research_aggregate_report_endorsements%rowtype;
begin
 if auth.uid() is null or not (
  public.has_vdc_permission('prepare_research_reports',p_vdc_id)
  or public.has_vdc_permission('review_research_reports',p_vdc_id)
  or public.has_vdc_permission('endorse_research_reports',p_vdc_id)
  or public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then raise exception using errcode='42501',message='RESEARCH_REPORT_READ_NOT_AUTHORISED'; end if;
 select * into v_report from public.research_aggregate_report_runs
 where id=p_report_id and vdc_id=p_vdc_id;
 if not found then raise exception using errcode='42501',message='RESEARCH_REPORT_NOT_FOUND'; end if;
 select * into v_review from public.research_aggregate_report_reviews
 where report_id=p_report_id and vdc_id=p_vdc_id;
 select * into v_endorsement from public.research_aggregate_report_endorsements
 where report_id=p_report_id and vdc_id=p_vdc_id;
 return jsonb_build_object(
  'report_id',v_report.id,'study_id',v_report.study_id,
  'generated_at',v_report.generated_at,'generated_by',v_report.generated_by,
  'report',v_report.report_payload,
  'review',case when v_review.id is null then null else jsonb_build_object(
   'outcome',v_review.outcome,'rationale',v_review.rationale,'reviewed_at',v_review.reviewed_at) end,
  'endorsement',case when v_endorsement.id is null then null else jsonb_build_object(
   'outcome',v_endorsement.outcome,'rationale',v_endorsement.rationale,'decided_at',v_endorsement.decided_at) end
 );
end;$function$;

create or replace function public.research_review_aggregate_report(
 p_vdc_id uuid,p_report_id uuid,p_outcome text,p_rationale text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_report public.research_aggregate_report_runs%rowtype; v_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('review_research_reports',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_REPORT_REVIEW_NOT_AUTHORISED';
 end if;
 if p_outcome is null or p_outcome not in ('approved','rejected') or length(btrim(coalesce(p_rationale,''))) not between 20 and 2000 then
  raise exception using errcode='22023',message='RESEARCH_REPORT_REVIEW_INVALID';
 end if;
 select * into v_report from public.research_aggregate_report_runs
 where id=p_report_id and vdc_id=p_vdc_id for update;
 if not found or v_report.generated_by=v_actor then
  raise exception using errcode='42501',message='INDEPENDENT_RESEARCH_REPORT_REVIEW_REQUIRED';
 end if;
 insert into public.research_aggregate_report_reviews(vdc_id,report_id,reviewer_user_id,outcome,rationale)
 values(p_vdc_id,p_report_id,v_actor,p_outcome,btrim(p_rationale)) returning id into v_id;
 insert into public.research_aggregate_report_events(vdc_id,report_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_report_id,v_actor,'aggregate_report_reviewed',
  jsonb_build_object('review_id',v_id,'outcome',p_outcome));
 return v_id;
end;$function$;

create or replace function public.research_endorse_aggregate_report(
 p_vdc_id uuid,p_report_id uuid,p_outcome text,p_rationale text
) returns uuid
language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_report public.research_aggregate_report_runs%rowtype;
 v_review public.research_aggregate_report_reviews%rowtype; v_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('endorse_research_reports',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_REPORT_ENDORSEMENT_NOT_AUTHORISED';
 end if;
 if p_outcome is null or p_outcome not in ('endorsed','rejected') or length(btrim(coalesce(p_rationale,''))) not between 20 and 2000 then
  raise exception using errcode='22023',message='RESEARCH_REPORT_ENDORSEMENT_INVALID';
 end if;
 select * into v_report from public.research_aggregate_report_runs
 where id=p_report_id and vdc_id=p_vdc_id for update;
 if not found or v_report.generated_by=v_actor then
  raise exception using errcode='42501',message='INDEPENDENT_CHAIRPERSON_REPORT_ENDORSEMENT_REQUIRED';
 end if;
 select * into v_review from public.research_aggregate_report_reviews
 where report_id=p_report_id and vdc_id=p_vdc_id for update;
 if not found or v_review.outcome<>'approved' or v_review.reviewer_user_id=v_actor then
  raise exception using errcode='42501',message='AUDITOR_APPROVAL_REQUIRED_BEFORE_CHAIRPERSON_ENDORSEMENT';
 end if;
 insert into public.research_aggregate_report_endorsements(vdc_id,report_id,chairperson_user_id,outcome,rationale)
 values(p_vdc_id,p_report_id,v_actor,p_outcome,btrim(p_rationale)) returning id into v_id;
 insert into public.research_aggregate_report_events(vdc_id,report_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_report_id,v_actor,
  case when p_outcome='endorsed' then 'aggregate_report_endorsed' else 'aggregate_report_rejected' end,
  jsonb_build_object('endorsement_id',v_id,'outcome',p_outcome));
 return v_id;
end;$function$;

revoke all on function public.research_generate_aggregate_report(uuid,uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_list_aggregate_reports(uuid) from public,anon,authenticated;
revoke all on function public.research_get_aggregate_report(uuid,uuid) from public,anon,authenticated;
revoke all on function public.research_review_aggregate_report(uuid,uuid,text,text) from public,anon,authenticated;
revoke all on function public.research_endorse_aggregate_report(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_generate_aggregate_report(uuid,uuid,uuid) to authenticated;
grant execute on function public.research_list_aggregate_reports(uuid) to authenticated;
grant execute on function public.research_get_aggregate_report(uuid,uuid) to authenticated;
grant execute on function public.research_review_aggregate_report(uuid,uuid,text,text) to authenticated;
grant execute on function public.research_endorse_aggregate_report(uuid,uuid,text,text) to authenticated;

commit;
