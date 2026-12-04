-- Research workflow controls: study authorisation, questionnaire publication and submission review.
-- Additive follow-up to 202612040001_research_statistics_foundation.sql.
-- Apply only after the foundation migration has been tested in a disposable Supabase project.

alter table public.vdc_research_studies
  add column if not exists secretary_reviewed_by uuid references auth.users(id) on delete restrict,
  add column if not exists secretary_reviewed_at timestamptz,
  add column if not exists secretary_review_notes text,
  add column if not exists chairperson_activated_by uuid references auth.users(id) on delete restrict,
  add column if not exists chairperson_activated_at timestamptz;

alter table public.vdc_research_studies
  drop constraint if exists vdc_research_studies_status_check;
alter table public.vdc_research_studies
  add constraint vdc_research_studies_status_check
  check (status in ('draft','approved','active','paused','completed','archived','rejected'));

alter table public.vdc_research_events
  drop constraint if exists vdc_research_events_event_type_check;
alter table public.vdc_research_events
  add constraint vdc_research_events_event_type_check
  check (event_type in (
    'study_created','study_updated','study_secretary_approved','study_rejected',
    'study_activated','study_paused','study_completed',
    'questionnaire_created','questionnaire_published',
    'submission_created','submission_verified','submission_correction_requested',
    'submission_excluded'
  ));

create or replace function public.review_vdc_research_study(
  p_study_id uuid,
  p_decision text,
  p_comments text default null
)
returns public.vdc_research_studies
language plpgsql
security definer
set search_path=''
as $$
declare
  v_study public.vdc_research_studies;
  v_roles text[];
  v_actor uuid := (select auth.uid());
  v_event text;
begin
  if v_actor is null then raise exception 'Authentication is required'; end if;

  select s.* into v_study
  from public.vdc_research_studies s
  where s.id=p_study_id
    and s.vdc_id in (
      select m.vdc_id
      from public.user_accounts ua
      join public.members m on m.id=ua.member_id
      where ua.id=v_actor and ua.account_status='active' and m.status='approved'
    )
  for update;

  if not found then raise exception 'Study not found or active VDC membership is required'; end if;

  select coalesce(array_agg(r.role_code),array[]::text[])
    into v_roles
  from public.get_my_vdc_role_codes(v_study.vdc_id) r;

  if p_decision='secretary_approve' then
    if not ('secretary_general'=any(v_roles)) then
      raise exception 'Only the Secretary General may review a study for approval';
    end if;
    if v_study.status<>'draft' then raise exception 'Only draft studies can receive Secretary General review'; end if;
    if v_study.created_by=v_actor then raise exception 'The study creator cannot approve their own study'; end if;
    update public.vdc_research_studies
      set status='approved', secretary_reviewed_by=v_actor,
          secretary_reviewed_at=now(), secretary_review_notes=nullif(btrim(p_comments),''),
          updated_at=now()
      where id=p_study_id returning * into v_study;
    v_event:='study_secretary_approved';

  elsif p_decision='chairperson_activate' then
    if not ('chairperson'=any(v_roles)) then
      raise exception 'Only the Chairperson may activate an approved study';
    end if;
    if v_study.status<>'approved' or v_study.secretary_reviewed_by is null then
      raise exception 'The study must first be approved by the Secretary General';
    end if;
    if v_study.created_by=v_actor or v_study.secretary_reviewed_by=v_actor then
      raise exception 'Study creator and Secretary General reviewer cannot activate the study';
    end if;
    update public.vdc_research_studies
      set status='active', chairperson_activated_by=v_actor,
          chairperson_activated_at=now(), updated_at=now()
      where id=p_study_id returning * into v_study;
    v_event:='study_activated';

  elsif p_decision='reject' then
    if not ('secretary_general'=any(v_roles)) then
      raise exception 'Only the Secretary General may reject a draft study';
    end if;
    if v_study.status<>'draft' or v_study.created_by=v_actor then
      raise exception 'Only a different Secretary General may reject a draft study';
    end if;
    if nullif(btrim(p_comments),'') is null then
      raise exception 'A written reason is required when rejecting a study';
    end if;
    update public.vdc_research_studies
      set status='rejected', secretary_reviewed_by=v_actor,
          secretary_reviewed_at=now(), secretary_review_notes=btrim(p_comments),
          updated_at=now()
      where id=p_study_id returning * into v_study;
    v_event:='study_rejected';

  elsif p_decision='pause' then
    if not ('chairperson'=any(v_roles)) then raise exception 'Only the Chairperson may pause a study'; end if;
    if v_study.status<>'active' then raise exception 'Only active studies can be paused'; end if;
    update public.vdc_research_studies set status='paused',updated_at=now()
      where id=p_study_id returning * into v_study;
    v_event:='study_paused';

  elsif p_decision='complete' then
    if not ('chairperson'=any(v_roles)) then raise exception 'Only the Chairperson may complete a study'; end if;
    if v_study.status not in ('active','paused') then raise exception 'Only active or paused studies can be completed'; end if;
    update public.vdc_research_studies set status='completed',updated_at=now()
      where id=p_study_id returning * into v_study;
    v_event:='study_completed';

  else
    raise exception 'Unsupported study decision';
  end if;

  insert into public.vdc_research_events(vdc_id,study_id,event_type,event_note,actor_user_id)
  values (v_study.vdc_id,v_study.id,v_event,nullif(btrim(p_comments),''),v_actor);
  return v_study;
end;
$$;

create or replace function public.publish_vdc_research_questionnaire(p_questionnaire_id uuid)
returns public.vdc_research_questionnaires
language plpgsql
security definer
set search_path=''
as $$
declare
  v_questionnaire public.vdc_research_questionnaires;
  v_study public.vdc_research_studies;
  v_actor uuid := (select auth.uid());
  v_questions jsonb;
  v_count integer;
  v_unique_count integer;
begin
  if v_actor is null then raise exception 'Authentication is required'; end if;

  select q.* into v_questionnaire
  from public.vdc_research_questionnaires q
  join public.vdc_research_studies s on s.id=q.study_id
  where q.id=p_questionnaire_id
    and s.vdc_id in (
      select m.vdc_id from public.user_accounts ua
      join public.members m on m.id=ua.member_id
      where ua.id=v_actor and ua.account_status='active' and m.status='approved'
    )
  for update of q;

  if not found then raise exception 'Questionnaire not found or active VDC membership is required'; end if;
  select * into v_study from public.vdc_research_studies where id=v_questionnaire.study_id for update;

  if not exists (
    select 1 from public.get_my_vdc_role_codes(v_study.vdc_id) r
    where r.role_code='secretary_general'
  ) then raise exception 'Only the Secretary General may publish a questionnaire'; end if;
  if v_questionnaire.status<>'draft' then raise exception 'Only draft questionnaire versions can be published'; end if;
  if v_study.status not in ('approved','active') then raise exception 'The study must be approved before questionnaire publication'; end if;
  if v_questionnaire.created_by=v_actor then raise exception 'The questionnaire author cannot publish their own version'; end if;

  v_questions:=v_questionnaire.schema_json->'questions';
  if jsonb_typeof(v_questions)<>'array' or jsonb_array_length(v_questions)=0 then
    raise exception 'Questionnaire schema must contain a non-empty questions array';
  end if;

  select count(*),count(distinct q->>'key')
    into v_count,v_unique_count
  from jsonb_array_elements(v_questions) as item(question);
  if v_count<>v_unique_count then raise exception 'Every question must have a unique stable key'; end if;

  if exists (
    select 1 from jsonb_array_elements(v_questions) as item(question)
    where coalesce(length(btrim(question->>'key')),0)=0
       or coalesce(length(btrim(question->>'label')),0)=0
       or coalesce(question->>'type','') not in (
         'short_text','long_text','integer','decimal','date','single_choice',
         'multiple_choice','yes_no','rating_1_to_5','ranked_choice','count_band',
         'location_band','consent'
       )
  ) then raise exception 'Each question needs a key, label and supported response type'; end if;

  update public.vdc_research_questionnaires
    set status='published',published_at=now()
    where id=p_questionnaire_id returning * into v_questionnaire;

  insert into public.vdc_research_events(vdc_id,study_id,event_type,event_note,actor_user_id)
  values (v_study.vdc_id,v_study.id,'questionnaire_published',
          'Published questionnaire version '||v_questionnaire.version_number,v_actor);
  return v_questionnaire;
end;
$$;

create or replace function public.review_vdc_research_submission(
  p_submission_id uuid,
  p_decision text,
  p_comments text default null
)
returns public.vdc_research_submissions
language plpgsql
security definer
set search_path=''
as $$
declare
  v_submission public.vdc_research_submissions;
  v_actor uuid := (select auth.uid());
  v_event text;
begin
  if v_actor is null then raise exception 'Authentication is required'; end if;

  select * into v_submission
  from public.vdc_research_submissions s
  where s.id=p_submission_id
    and s.vdc_id in (
      select m.vdc_id from public.user_accounts ua
      join public.members m on m.id=ua.member_id
      where ua.id=v_actor and ua.account_status='active' and m.status='approved'
    )
  for update;

  if not found then raise exception 'Submission not found or active VDC membership is required'; end if;
  if v_submission.enumerator_user_id=v_actor then raise exception 'Enumerators cannot review their own submissions'; end if;
  if not exists (
    select 1 from public.get_my_vdc_role_codes(v_submission.vdc_id) r
    where r.role_code='secretary_general'
  ) then raise exception 'Only the Secretary General may verify or disposition submissions'; end if;
  if v_submission.review_status<>'pending' and v_submission.review_status<>'needs_correction' then
    raise exception 'Only pending or returned submissions can be reviewed';
  end if;

  if p_decision='verify' then
    update public.vdc_research_submissions
      set review_status='verified',reviewed_by=v_actor,reviewed_at=now(),
          review_notes=nullif(btrim(p_comments),'')
      where id=p_submission_id returning * into v_submission;
    v_event:='submission_verified';
  elsif p_decision='needs_correction' then
    if nullif(btrim(p_comments),'') is null then raise exception 'A correction request must include a written reason'; end if;
    update public.vdc_research_submissions
      set review_status='needs_correction',reviewed_by=v_actor,reviewed_at=now(),
          review_notes=btrim(p_comments)
      where id=p_submission_id returning * into v_submission;
    v_event:='submission_correction_requested';
  elsif p_decision='exclude' then
    if nullif(btrim(p_comments),'') is null then raise exception 'Exclusion requires a written reason'; end if;
    update public.vdc_research_submissions
      set review_status='excluded',reviewed_by=v_actor,reviewed_at=now(),
          review_notes=btrim(p_comments)
      where id=p_submission_id returning * into v_submission;
    v_event:='submission_excluded';
  else
    raise exception 'Unsupported submission review decision';
  end if;

  insert into public.vdc_research_events(vdc_id,study_id,submission_id,event_type,event_note,actor_user_id)
  values (v_submission.vdc_id,v_submission.study_id,v_submission.id,v_event,
          coalesce(nullif(btrim(p_comments),''), 'Reviewed'),v_actor);
  return v_submission;
end;
$$;

revoke all on function public.review_vdc_research_study(uuid,text,text) from public;
revoke all on function public.publish_vdc_research_questionnaire(uuid) from public;
revoke all on function public.review_vdc_research_submission(uuid,text,text) from public;
grant execute on function public.review_vdc_research_study(uuid,text,text) to authenticated;
grant execute on function public.publish_vdc_research_questionnaire(uuid) to authenticated;
grant execute on function public.review_vdc_research_submission(uuid,text,text) to authenticated;
