-- DESIGN DRAFT ONLY — DO NOT EXECUTE.
-- Core interview lifecycle RPCs for Research, Statistics & Community Intelligence.
-- Requires the schema in research-community-intelligence-schema-draft.sql.
-- These functions are a reviewable implementation draft, not production-ready.
--
-- Security model:
-- * SECURITY DEFINER functions use an empty search_path and fully qualified names.
-- * Actor identity always comes from auth.uid(); no actor ID is accepted from clients.
-- * Each operation checks the existing VDC permission engine.
-- * Interview and response writes are RPC-only; direct authenticated grants are read-only.
-- * Events and state changes are written in the same transaction.
--
-- Before execution, test on a disposable Supabase branch and complete the TODO gates
-- at the bottom. Never run against Main or Preview as part of this draft.

begin;

-- Add immutable consent wording snapshot to each interview.
alter table public.research_interviews
 add column if not exists consent_text_snapshot text;

-- Keep interview lifecycle separate from finding publication lifecycle.
alter table public.research_interviews
 drop constraint if exists research_interviews_status_check;
alter table public.research_interviews
 add constraint research_interviews_status_check
 check (status in ('draft','submitted','under_review','returned','verified','withdrawn'));

-- Create a new interview for the authenticated enumerator's active assignment.
create or replace function public.research_create_interview(
 p_vdc_id uuid,
 p_study_id uuid,
 p_questionnaire_version_id uuid,
 p_assignment_id uuid,
 p_respondent_type text,
 p_respondent_roles text[],
 p_client_submission_id uuid,
 p_consent_given boolean,
 p_consent_method text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_existing public.research_interviews%rowtype;
 v_version_consent text;
 v_new_id uuid;
begin
 if v_actor is null then
  raise exception using errcode='28000', message='AUTH_REQUIRED';
 end if;
 if not public.has_vdc_permission('collect_research',p_vdc_id) then
  raise exception using errcode='42501', message='RESEARCH_COLLECTION_NOT_AUTHORISED';
 end if;
 if p_client_submission_id is null then
  raise exception using errcode='22023', message='CLIENT_SUBMISSION_ID_REQUIRED';
 end if;
 if p_consent_given is distinct from true or nullif(btrim(coalesce(p_consent_method,'')),'') is null then
  raise exception using errcode='22023', message='INFORMED_CONSENT_REQUIRED';
 end if;
 if p_respondent_type not in ('household','individual','institution','business','community_group') then
  raise exception using errcode='22023', message='INVALID_RESPONDENT_TYPE';
 end if;

 select i.* into v_existing
 from public.research_interviews i
 where i.vdc_id=p_vdc_id and i.client_submission_id=p_client_submission_id;

 if found then
  if v_existing.enumerator_user_id <> v_actor
     or v_existing.study_id <> p_study_id
     or v_existing.questionnaire_version_id <> p_questionnaire_version_id then
   raise exception using errcode='23505', message='IDEMPOTENCY_KEY_CONFLICT';
  end if;
  return v_existing.id;
 end if;

 if not exists (
  select 1 from public.research_assignments a
  join public.research_studies s on s.id=a.study_id and s.vdc_id=a.vdc_id
  where a.id=p_assignment_id and a.vdc_id=p_vdc_id
   and a.study_id=p_study_id and a.assigned_to=v_actor
   and a.status='active'
   and (a.starts_at is null or a.starts_at <= now())
   and (a.ends_at is null or a.ends_at >= now())
   and s.status='active'
 ) then
  raise exception using errcode='42501', message='ACTIVE_ASSIGNED_STUDY_REQUIRED';
 end if;

 select qv.consent_text into v_version_consent
 from public.research_questionnaire_versions qv
 join public.research_study_instruments si
  on si.questionnaire_version_id=qv.id and si.vdc_id=qv.vdc_id
 where qv.id=p_questionnaire_version_id
  and qv.vdc_id=p_vdc_id
  and qv.status='published'
  and si.study_id=p_study_id;

 if v_version_consent is null then
  raise exception using errcode='22023', message='PUBLISHED_STUDY_QUESTIONNAIRE_REQUIRED';
 end if;

 insert into public.research_interviews(
  vdc_id,study_id,questionnaire_version_id,assignment_id,
  respondent_type,respondent_roles,consent_given,consent_at,
  consent_method,consent_text_snapshot,status,enumerator_user_id,
  client_submission_id
 )
 values(
  p_vdc_id,p_study_id,p_questionnaire_version_id,p_assignment_id,
  p_respondent_type,coalesce(p_respondent_roles,'{}'::text[]),true,now(),
  p_consent_method,v_version_consent,'draft',v_actor,p_client_submission_id
 )
 returning id into v_new_id;

 return v_new_id;
end;
$function$;

-- Validate response JSON against the pinned question type and published option set.
create or replace function public.research_validate_response_value(
 p_interview_id uuid,p_question_id uuid,p_value jsonb
)
returns void
language plpgsql
security definer
stable
set search_path = ''
as $function$
declare
 v_question public.research_questions%rowtype;
 v_text text;
 v_numeric numeric;
 v_lat numeric;
 v_lon numeric;
begin
 select q.* into v_question
 from public.research_questions q
 join public.research_interviews i
  on i.vdc_id=q.vdc_id and i.questionnaire_version_id=q.questionnaire_version_id
 where i.id=p_interview_id and q.id=p_question_id;
 if not found then raise exception using errcode='22023',message='QUESTION_NOT_IN_INTERVIEW_VERSION'; end if;
 if p_value is null or jsonb_typeof(p_value)='null' then
  raise exception using errcode='22023',message='ANSWER_VALUE_REQUIRED';
 end if;

 case v_question.response_type
  when 'short_text' then
   if jsonb_typeof(p_value)<>'string' then raise exception using errcode='22023',message='SHORT_TEXT_REQUIRED'; end if;
   v_text := p_value #>> '{}';
   if length(v_text)>2000 then raise exception using errcode='22023',message='SHORT_TEXT_TOO_LONG'; end if;
   if v_question.validation_rules ? 'min_length'
     and length(v_text)<(v_question.validation_rules->>'min_length')::integer then
    raise exception using errcode='22023',message='TEXT_BELOW_MINIMUM_LENGTH';
   end if;
   if v_question.validation_rules ? 'max_length'
     and length(v_text)>(v_question.validation_rules->>'max_length')::integer then
    raise exception using errcode='22023',message='TEXT_ABOVE_MAXIMUM_LENGTH';
   end if;
  when 'long_text' then
   if jsonb_typeof(p_value)<>'string' then raise exception using errcode='22023',message='LONG_TEXT_REQUIRED'; end if;
   v_text := p_value #>> '{}';
   if length(v_text)>20000 then raise exception using errcode='22023',message='LONG_TEXT_TOO_LONG'; end if;
  when 'integer','decimal' then
   if jsonb_typeof(p_value)<>'number' then raise exception using errcode='22023',message='NUMERIC_ANSWER_REQUIRED'; end if;
   v_numeric := (p_value #>> '{}')::numeric;
   if v_question.response_type='integer' and trunc(v_numeric)<>v_numeric then
    raise exception using errcode='22023',message='INTEGER_ANSWER_REQUIRED';
   end if;
   if v_question.validation_rules ? 'min'
     and v_numeric<(v_question.validation_rules->>'min')::numeric then
    raise exception using errcode='22023',message='ANSWER_BELOW_MINIMUM';
   end if;
   if v_question.validation_rules ? 'max'
     and v_numeric>(v_question.validation_rules->>'max')::numeric then
    raise exception using errcode='22023',message='ANSWER_ABOVE_MAXIMUM';
   end if;
  when 'date' then
   if jsonb_typeof(p_value)<>'string' then raise exception using errcode='22023',message='DATE_ANSWER_REQUIRED'; end if;
   v_text := p_value #>> '{}';
   if v_text !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}
-- Sensitive questions are rejected here and require a separately protected workflow.
create or replace function public.research_save_response_batch(
 p_interview_id uuid,
 p_expected_revision integer,
 p_client_batch_id uuid,
 p_responses jsonb
)
returns table(saved_count integer,new_revision integer)
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview public.research_interviews%rowtype;
 v_item jsonb;
 v_question_id uuid;
 v_status text;
 v_value jsonb;
 v_saved integer := 0;
 v_row_count integer := 0;
 v_existing_batch public.research_response_batches%rowtype;
begin
 if v_actor is null then
  raise exception using errcode='28000', message='AUTH_REQUIRED';
 end if;
 if p_client_batch_id is null then
  raise exception using errcode='22023', message='CLIENT_BATCH_ID_REQUIRED';
 end if;
 if p_responses is null or jsonb_typeof(p_responses) is distinct from 'array' then
  raise exception using errcode='22023', message='RESPONSES_MUST_BE_ARRAY';
 end if;
 if jsonb_array_length(p_responses)=0 then
  raise exception using errcode='22023', message='NONEMPTY_RESPONSES_ARRAY_REQUIRED';
 end if;

 select i.* into v_interview
 from public.research_interviews i
 where i.id=p_interview_id
 for update;

 if not found then
  raise exception using errcode='P0002', message='INTERVIEW_NOT_FOUND';
 end if;
 if v_interview.enumerator_user_id <> v_actor
   or not public.has_vdc_permission('collect_research',v_interview.vdc_id) then
  raise exception using errcode='42501', message='INTERVIEW_NOT_ASSIGNED_TO_ACTOR';
 end if;
 select b.* into v_existing_batch
 from public.research_response_batches b
 where b.interview_id=v_interview.id and b.client_batch_id=p_client_batch_id;

 if found then
  if v_existing_batch.vdc_id<>v_interview.vdc_id
     or v_existing_batch.created_by<>v_actor
     or v_existing_batch.expected_revision<>p_expected_revision then
   raise exception using errcode='23505', message='BATCH_IDEMPOTENCY_KEY_CONFLICT';
  end if;
  return query select v_existing_batch.saved_count,v_existing_batch.new_revision;
  return;
 end if;

 if v_interview.status not in ('draft','returned') then
  raise exception using errcode='55000', message='INTERVIEW_IS_LOCKED';
 end if;

 if not exists (
  select 1 from public.research_assignments a
  join public.research_studies st on st.id=a.study_id and st.vdc_id=a.vdc_id
  where a.id=v_interview.assignment_id and a.vdc_id=v_interview.vdc_id
   and a.study_id=v_interview.study_id and a.assigned_to=v_actor
   and a.status='active' and st.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
 ) then
  raise exception using errcode='42501', message='ACTIVE_ASSIGNMENT_REQUIRED';
 end if;

 if v_interview.revision_number <> p_expected_revision then
  raise exception using errcode='40001', message='REVISION_CONFLICT';
 end if;

 if exists (
  select 1
  from jsonb_array_elements(p_responses) e(value)
  group by e.value->>'question_id'
  having count(*)>1
 ) then
  raise exception using errcode='22023', message='DUPLICATE_QUESTION_IN_BATCH';
 end if;

 for v_item in select value from jsonb_array_elements(p_responses)
 loop
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023', message='EACH_RESPONSE_MUST_BE_OBJECT';
  end if;
  begin
   v_question_id := (v_item->>'question_id')::uuid;
  exception when others then
   raise exception using errcode='22023', message='INVALID_QUESTION_ID';
  end;

  v_status := coalesce(v_item->>'answer_status','answered');
  v_value := v_item->'answer_value';

  if v_status not in ('answered','not_applicable','dont_know','prefer_not_to_answer','skipped') then
   raise exception using errcode='22023', message='INVALID_ANSWER_STATUS';
  end if;

  if not exists (
   select 1 from public.research_questions q
   where q.id=v_question_id
    and q.vdc_id=v_interview.vdc_id
    and q.questionnaire_version_id=v_interview.questionnaire_version_id
    and q.is_sensitive=false
  ) then
   raise exception using errcode='42501', message='QUESTION_NOT_AVAILABLE_FOR_GENERAL_RESPONSE';
  end if;
  if not public.research_question_is_visible(v_interview.id,v_question_id) then
   raise exception using errcode='22023',message='QUESTION_NOT_VISIBLE_IN_ACTIVE_ROUTE';
  end if;

  if v_status='answered' then
   perform public.research_validate_response_value(v_interview.id,v_question_id,v_value);
  else
   v_value := null;
  end if;

  insert into public.research_responses(
   vdc_id,interview_id,questionnaire_version_id,question_id,
   answer_value,answer_status,answered_by,answered_at
  )
  values(
   v_interview.vdc_id,v_interview.id,v_interview.questionnaire_version_id,
   v_question_id,v_value,v_status,v_actor,now()
  )
  on conflict (interview_id,question_id) do update
   set answer_value=excluded.answer_value,
       answer_status=excluded.answer_status,
       answered_by=excluded.answered_by,
       answered_at=excluded.answered_at
   where public.research_responses.vdc_id=excluded.vdc_id;

  get diagnostics v_row_count = row_count;
  if v_row_count<>1 then
   raise exception using errcode='23505', message='RESPONSE_ROW_CONFLICT';
  end if;
  v_saved := v_saved+1;
 end loop;

 update public.research_interviews
 set revision_number=revision_number+1,updated_at=now()
 where id=v_interview.id and vdc_id=v_interview.vdc_id;

 insert into public.research_response_batches(
  vdc_id,interview_id,client_batch_id,expected_revision,
  saved_count,new_revision,created_by
 ) values (
  v_interview.vdc_id,v_interview.id,p_client_batch_id,p_expected_revision,
  v_saved,v_interview.revision_number+1,v_actor
 );

 return query select v_saved,v_interview.revision_number+1;
end;
$function$;

-- Publish only after the server-side questionnaire rule validator returns no issues.
create or replace function public.research_publish_questionnaire_version(p_version_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_vdc_id uuid;
 v_status text;
 v_result uuid;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select qv.vdc_id,qv.status into v_vdc_id,v_status
 from public.research_questionnaire_versions qv
 where qv.id=p_version_id
 for update;
 if not found then raise exception using errcode='P0002',message='QUESTIONNAIRE_VERSION_NOT_FOUND'; end if;
 if not public.has_vdc_permission('manage_research',v_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if v_status not in ('draft','field_test') then
  raise exception using errcode='55000',message='QUESTIONNAIRE_VERSION_NOT_PUBLISHABLE';
 end if;
 if exists (
  select 1 from public.research_validate_questionnaire_version(p_version_id)
 ) then
  raise exception using errcode='22023',message='QUESTIONNAIRE_RULE_VALIDATION_FAILED';
 end if;
 perform set_config('app.research_publish_authorized','on',true);
 update public.research_questionnaire_versions
 set status='published',immutable_at=now(),published_by=v_actor,published_at=now()
 where id=p_version_id and vdc_id=v_vdc_id
 returning id into v_result;
 return v_result;
end;
$function$;

-- Server-authoritative conditional rule evaluator.
create or replace function public.research_rule_matches(
 p_interview_id uuid, p_source_question_id uuid, p_operator text, p_comparison_value jsonb
)
returns boolean
language plpgsql
security definer
stable
set search_path = ''
as $function$
declare
 v_status text;
 v_answer jsonb;
 v_text text;
 v_comparison_text text;
begin
 select r.answer_status,r.answer_value into v_status,v_answer
 from public.research_responses r
 where r.interview_id=p_interview_id and r.question_id=p_source_question_id;
 if p_operator='answered' then
  return v_status='answered' and v_answer is not null;
 elsif p_operator='not_answered' then
  return v_status is distinct from 'answered' or v_answer is null;
 elsif v_status is distinct from 'answered' or v_answer is null then
  return false;
 end if;
 case p_operator
  when 'equals' then return v_answer=p_comparison_value;
  when 'not_equals' then return v_answer<>p_comparison_value;
  when 'contains' then
   if jsonb_typeof(v_answer)='array' then return v_answer @> jsonb_build_array(p_comparison_value); end if;
   if jsonb_typeof(v_answer)='string' and jsonb_typeof(p_comparison_value)='string' then
    v_text := v_answer #>> '{}'; v_comparison_text := p_comparison_value #>> '{}';
    return strpos(v_text,v_comparison_text)>0;
   end if;
   return false;
  when 'not_contains' then
   if jsonb_typeof(v_answer)='array' then return not (v_answer @> jsonb_build_array(p_comparison_value)); end if;
   if jsonb_typeof(v_answer)='string' and jsonb_typeof(p_comparison_value)='string' then
    v_text := v_answer #>> '{}'; v_comparison_text := p_comparison_value #>> '{}';
    return strpos(v_text,v_comparison_text)=0;
   end if;
   return false;
  when 'greater_than' then
   if jsonb_typeof(v_answer)='number' and jsonb_typeof(p_comparison_value)='number' then
    return (v_answer #>> '{}')::numeric > (p_comparison_value #>> '{}')::numeric;
   end if;
   return false;
  when 'less_than' then
   if jsonb_typeof(v_answer)='number' and jsonb_typeof(p_comparison_value)='number' then
    return (v_answer #>> '{}')::numeric < (p_comparison_value #>> '{}')::numeric;
   end if;
   return false;
  else return false;
 end case;
end;
$function$;

create or replace function public.research_question_is_visible(
 p_interview_id uuid,p_question_id uuid
)
returns boolean
language sql
security definer
stable
set search_path = ''
as $function$
 select exists (
  select 1 from public.research_interviews i
  join public.research_questions q
   on q.vdc_id=i.vdc_id and q.questionnaire_version_id=i.questionnaire_version_id
  where i.id=p_interview_id and q.id=p_question_id
   and not exists (
    select 1 from public.research_question_rules rule
    where rule.vdc_id=i.vdc_id and rule.questionnaire_version_id=i.questionnaire_version_id
     and rule.target_question_id=q.id and rule.rule_type='hide'
     and public.research_rule_matches(i.id,rule.source_question_id,rule.operator,rule.comparison_value)
   )
   and (
    not exists (
     select 1 from public.research_question_rules rule
     where rule.vdc_id=i.vdc_id and rule.questionnaire_version_id=i.questionnaire_version_id
      and rule.target_question_id=q.id and rule.rule_type in ('show','follow_up')
    )
    or exists (
     select 1 from public.research_question_rules rule
     where rule.vdc_id=i.vdc_id and rule.questionnaire_version_id=i.questionnaire_version_id
      and rule.target_question_id=q.id and rule.rule_type in ('show','follow_up')
      and public.research_rule_matches(i.id,rule.source_question_id,rule.operator,rule.comparison_value)
    )
   )
 );
$function$;

create or replace function public.research_question_is_required_visible(
 p_interview_id uuid,p_question_id uuid
)
returns boolean
language sql
security definer
stable
set search_path = ''
as $function$
 select exists (
  select 1 from public.research_interviews i
  join public.research_questions q
   on q.vdc_id=i.vdc_id and q.questionnaire_version_id=i.questionnaire_version_id
  where i.id=p_interview_id and q.id=p_question_id
   and not q.is_sensitive
   and public.research_question_is_visible(i.id,q.id)
   and (
    q.is_required
    or exists (
     select 1 from public.research_question_rules rule
     where rule.vdc_id=i.vdc_id and rule.questionnaire_version_id=i.questionnaire_version_id
      and rule.target_question_id=q.id and rule.rule_type='require'
      and public.research_rule_matches(i.id,rule.source_question_id,rule.operator,rule.comparison_value)
    )
   )
 );
$function$;

create or replace function public.research_get_question_states(p_interview_id uuid)
returns table(question_id uuid,is_visible boolean,is_required boolean,skip_to_question_id uuid)
language plpgsql
security definer
stable
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview public.research_interviews%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select i.* into v_interview from public.research_interviews i where i.id=p_interview_id;
 if not found then raise exception using errcode='P0002',message='INTERVIEW_NOT_FOUND'; end if;
 if not ((v_interview.enumerator_user_id=v_actor and public.has_vdc_permission('collect_research',v_interview.vdc_id))
   or public.has_vdc_permission('review_research',v_interview.vdc_id)) then
  raise exception using errcode='42501',message='QUESTION_ROUTE_NOT_AUTHORISED';
 end if;
 return query
 select q.id,
  public.research_question_is_visible(v_interview.id,q.id),
  public.research_question_is_required_visible(v_interview.id,q.id),
  (
   select rule.target_question_id
   from public.research_question_rules rule
   join public.research_questions target
    on target.id=rule.target_question_id and target.vdc_id=rule.vdc_id
     and target.questionnaire_version_id=rule.questionnaire_version_id
   where rule.vdc_id=q.vdc_id and rule.questionnaire_version_id=q.questionnaire_version_id
    and rule.source_question_id=q.id and rule.rule_type='skip_to'
    and public.research_rule_matches(v_interview.id,rule.source_question_id,rule.operator,rule.comparison_value)
   order by target.display_order,target.id limit 1
  )
 from public.research_questions q
 where q.vdc_id=v_interview.vdc_id
  and q.questionnaire_version_id=v_interview.questionnaire_version_id
 order by q.display_order,q.id;
end;
$function$;

create or replace function public.research_validate_questionnaire_version(p_version_id uuid)
returns table(issue_code text,question_code text,rule_id uuid,detail text)
language plpgsql
security definer
stable
set search_path = ''
as $function$
declare
 v_vdc_id uuid;
begin
 select qv.vdc_id into v_vdc_id
 from public.research_questionnaire_versions qv
 where qv.id=p_version_id;
 if not found then raise exception using errcode='P0002',message='QUESTIONNAIRE_VERSION_NOT_FOUND'; end if;
 if not public.has_vdc_permission('manage_research',v_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;

 return query
 select 'SENSITIVE_SOURCE_NOT_ALLOWED'::text,source.question_code,r.id,
  'Sensitive answers cannot drive conditional routing in this release'
 from public.research_question_rules r
 join public.research_questions source on source.id=r.source_question_id
  and source.vdc_id=r.vdc_id and source.questionnaire_version_id=r.questionnaire_version_id
 where r.questionnaire_version_id=p_version_id and source.is_sensitive;

 return query
 select 'SENSITIVE_QUESTION_CANNOT_BE_REQUIRED'::text,target.question_code,r.id,
  'Sensitive questions must remain optional'
 from public.research_question_rules r
 join public.research_questions target on target.id=r.target_question_id
  and target.vdc_id=r.vdc_id and target.questionnaire_version_id=r.questionnaire_version_id
 where r.questionnaire_version_id=p_version_id and r.rule_type='require'
  and target.is_sensitive;

 return query
 select 'INVALID_OPERATOR_FOR_QUESTION_TYPE'::text,source.question_code,r.id,
  'The rule operator is incompatible with the source question response type'
 from public.research_question_rules r
 join public.research_questions source on source.id=r.source_question_id
  and source.vdc_id=r.vdc_id and source.questionnaire_version_id=r.questionnaire_version_id
 where r.questionnaire_version_id=p_version_id
  and (
   (r.operator in ('greater_than','less_than') and source.response_type not in ('integer','decimal'))
   or (r.operator in ('contains','not_contains') and source.response_type not in ('short_text','long_text','multiple_choice'))
   or (source.response_type='none' and r.operator not in ('answered','not_answered'))
  );

 return query
 select 'INVALID_COMPARISON_VALUE'::text,source.question_code,r.id,
  'Comparison value is missing or has the wrong JSON type'
 from public.research_question_rules r
 join public.research_questions source on source.id=r.source_question_id
  and source.vdc_id=r.vdc_id and source.questionnaire_version_id=r.questionnaire_version_id
 where r.questionnaire_version_id=p_version_id
  and (
   (r.operator in ('answered','not_answered') and r.comparison_value is not null)
   or (r.operator not in ('answered','not_answered') and r.comparison_value is null)
   or (source.response_type in ('integer','decimal') and r.operator not in ('answered','not_answered')
       and jsonb_typeof(r.comparison_value)<>'number')
   or (source.response_type='boolean' and r.operator not in ('answered','not_answered')
       and jsonb_typeof(r.comparison_value)<>'boolean')
   or (source.response_type in ('short_text','long_text','date','single_choice','multiple_choice')
       and r.operator not in ('answered','not_answered')
       and jsonb_typeof(r.comparison_value)<>'string')
   or (source.response_type='location' and r.operator not in ('answered','not_answered')
       and jsonb_typeof(r.comparison_value)<>'object')
  );

 return query
 select 'SKIP_TARGET_NOT_LATER'::text,source.question_code,r.id,
  'A skip_to destination must appear after its source question'
 from public.research_question_rules r
 join public.research_questions source on source.id=r.source_question_id
 join public.research_questions target on target.id=r.target_question_id
 where r.questionnaire_version_id=p_version_id and r.rule_type='skip_to'
  and target.display_order<=source.display_order;

 return query
 select 'MULTIPLE_SKIP_TARGETS'::text,source.question_code,null::uuid,
  'Only one skip_to destination may be configured for a source question'
 from public.research_question_rules r
 join public.research_questions source on source.id=r.source_question_id
 where r.questionnaire_version_id=p_version_id and r.rule_type='skip_to'
 group by source.question_code,source.id
 having count(*)>1;

 return query
 with recursive walk(start_id,node_id,path,cycle) as (
  select r.source_question_id,r.target_question_id,
   array[r.source_question_id,r.target_question_id]::uuid[],
   r.target_question_id=r.source_question_id
  from public.research_question_rules r
  where r.questionnaire_version_id=p_version_id
  union all
  select w.start_id,r.target_question_id,w.path||r.target_question_id,
   r.target_question_id=any(w.path)
  from walk w
  join public.research_question_rules r
   on r.source_question_id=w.node_id
   and r.questionnaire_version_id=p_version_id
  where not w.cycle
 )
 select 'ROUTING_CYCLE'::text,q.question_code,null::uuid,
  'The question routing graph contains a cycle'
 from walk w
 join public.research_questions q on q.id=w.start_id
 where w.cycle
 group by q.question_code,q.id;
end;
$function$;

-- Submit a complete interview. Conditional-rule evaluation is a required follow-up;
-- this initial draft conservatively checks every required question in the version.
create or replace function public.research_submit_interview(
 p_interview_id uuid,
 p_expected_revision integer
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview public.research_interviews%rowtype;
begin
 if v_actor is null then
  raise exception using errcode='28000', message='AUTH_REQUIRED';
 end if;

 select i.* into v_interview
 from public.research_interviews i
 where i.id=p_interview_id
 for update;

 if not found then
  raise exception using errcode='P0002', message='INTERVIEW_NOT_FOUND';
 end if;
 if v_interview.enumerator_user_id <> v_actor
   or not public.has_vdc_permission('collect_research',v_interview.vdc_id) then
  raise exception using errcode='42501', message='INTERVIEW_NOT_ASSIGNED_TO_ACTOR';
 end if;
 if v_interview.status not in ('draft','returned') then
  raise exception using errcode='55000', message='INVALID_INTERVIEW_TRANSITION';
 end if;
 if v_interview.revision_number <> p_expected_revision then
  raise exception using errcode='40001', message='REVISION_CONFLICT';
 end if;
 if v_interview.consent_given is not true
   or v_interview.consent_at is null
   or nullif(btrim(coalesce(v_interview.consent_method,'')),'') is null
   or nullif(btrim(coalesce(v_interview.consent_text_snapshot,'')),'') is null then
  raise exception using errcode='22023', message='INFORMED_CONSENT_REQUIRED';
 end if;
 if not exists (
  select 1 from public.research_assignments a
  join public.research_studies s on s.id=a.study_id and s.vdc_id=a.vdc_id
  where a.id=v_interview.assignment_id and a.vdc_id=v_interview.vdc_id
   and a.study_id=v_interview.study_id and a.assigned_to=v_actor
   and a.status='active' and s.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
 ) then
  raise exception using errcode='42501', message='ACTIVE_ASSIGNMENT_REQUIRED';
 end if;
 if not exists (
  select 1 from public.research_questionnaire_versions qv
  where qv.id=v_interview.questionnaire_version_id
   and qv.vdc_id=v_interview.vdc_id and qv.status='published'
 ) then
  raise exception using errcode='55000', message='QUESTIONNAIRE_VERSION_NOT_PUBLISHED';
 end if;
 if exists (
  select 1 from public.research_questions q
  where q.vdc_id=v_interview.vdc_id
   and q.questionnaire_version_id=v_interview.questionnaire_version_id
   and public.research_question_is_required_visible(v_interview.id,q.id)
   and not exists (
    select 1 from public.research_responses r
    where r.interview_id=v_interview.id and r.vdc_id=v_interview.vdc_id
     and r.question_id=q.id
     and r.answer_status in ('answered','not_applicable','dont_know','prefer_not_to_answer')
   )
 ) then
  raise exception using errcode='22023', message='REQUIRED_QUESTIONS_INCOMPLETE';
 end if;

 update public.research_interviews
 set status='submitted',submitted_at=now(),updated_at=now(),
     revision_number=revision_number+1
 where id=v_interview.id and vdc_id=v_interview.vdc_id;

 insert into public.research_review_events(vdc_id,interview_id,event_type,actor_user_id)
 values(v_interview.vdc_id,v_interview.id,
  case when v_interview.status='returned' then 'resubmitted' else 'submitted' end,v_actor);

 return 'submitted';
end;
$function$;

-- Reviewer starts a review. Reviewers cannot review their own field interview.
create or replace function public.research_start_review(p_interview_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview public.research_interviews%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select i.* into v_interview from public.research_interviews i
 where i.id=p_interview_id for update;
 if not found then raise exception using errcode='P0002',message='INTERVIEW_NOT_FOUND'; end if;
 if not public.has_vdc_permission('review_research',v_interview.vdc_id) then
  raise exception using errcode='42501',message='REVIEW_NOT_AUTHORISED';
 end if;
 if v_interview.enumerator_user_id=v_actor then
  raise exception using errcode='42501',message='SELF_REVIEW_PROHIBITED';
 end if;
 if v_interview.status<>'submitted' then
  raise exception using errcode='55000',message='INVALID_INTERVIEW_TRANSITION';
 end if;
 update public.research_interviews set status='under_review',updated_at=now()
 where id=v_interview.id and vdc_id=v_interview.vdc_id;
 insert into public.research_review_events(vdc_id,interview_id,event_type,actor_user_id)
 values(v_interview.vdc_id,v_interview.id,'review_started',v_actor);
 return 'under_review';
end;
$function$;

-- Return an interview to the enumerator. A written correction reason is mandatory.
create or replace function public.research_return_interview(
 p_interview_id uuid,p_reason text
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview public.research_interviews%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null then
  raise exception using errcode='22023',message='RETURN_REASON_REQUIRED';
 end if;
 select i.* into v_interview from public.research_interviews i
 where i.id=p_interview_id for update;
 if not found then raise exception using errcode='P0002',message='INTERVIEW_NOT_FOUND'; end if;
 if not public.has_vdc_permission('review_research',v_interview.vdc_id) then
  raise exception using errcode='42501',message='REVIEW_NOT_AUTHORISED';
 end if;
 if v_interview.enumerator_user_id=v_actor then
  raise exception using errcode='42501',message='SELF_REVIEW_PROHIBITED';
 end if;
 if v_interview.status<>'under_review' then
  raise exception using errcode='55000',message='INVALID_INTERVIEW_TRANSITION';
 end if;
 update public.research_interviews set status='returned',updated_at=now()
 where id=v_interview.id and vdc_id=v_interview.vdc_id;
 insert into public.research_review_events(vdc_id,interview_id,event_type,reason,actor_user_id)
 values(v_interview.vdc_id,v_interview.id,'returned',btrim(p_reason),v_actor);
 return 'returned';
end;
$function$;

-- Independent verification. The verifier cannot be the enumerator or any reviewer.
create or replace function public.research_verify_interview(p_interview_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview public.research_interviews%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select i.* into v_interview from public.research_interviews i
 where i.id=p_interview_id for update;
 if not found then raise exception using errcode='P0002',message='INTERVIEW_NOT_FOUND'; end if;
 if not public.has_vdc_permission('verify_research',v_interview.vdc_id) then
  raise exception using errcode='42501',message='VERIFICATION_NOT_AUTHORISED';
 end if;
 if v_interview.enumerator_user_id=v_actor then
  raise exception using errcode='42501',message='SELF_VERIFICATION_PROHIBITED';
 end if;
 if v_interview.status<>'under_review' then
  raise exception using errcode='55000',message='INVALID_INTERVIEW_TRANSITION';
 end if;
 if exists (
  select 1 from public.research_review_events e
  where e.vdc_id=v_interview.vdc_id and e.interview_id=v_interview.id
   and e.actor_user_id=v_actor
   and e.event_type in ('review_started','returned')
 ) then
  raise exception using errcode='42501',message='VERIFIER_MUST_BE_INDEPENDENT_OF_REVIEWER';
 end if;
 update public.research_interviews set status='verified',updated_at=now()
 where id=v_interview.id and vdc_id=v_interview.vdc_id;
 insert into public.research_review_events(vdc_id,interview_id,event_type,actor_user_id)
 values(v_interview.vdc_id,v_interview.id,'verified',v_actor);
 return 'verified';
end;
$function$;

-- Findings workflow: preparation, independent review, verification, approval,
-- disclosure review and publication are separate permission-checked stages.
create or replace function public.research_create_finding(
 p_vdc_id uuid,p_study_id uuid,p_title text,p_summary text,
 p_methodology_note text,p_evidence_reference text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_id uuid;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_title,'')),'') is null
   or nullif(btrim(coalesce(p_summary,'')),'') is null then
  raise exception using errcode='22023',message='FINDING_TITLE_AND_SUMMARY_REQUIRED';
 end if;
 if not exists(select 1 from public.research_studies st
  where st.id=p_study_id and st.vdc_id=p_vdc_id) then
  raise exception using errcode='23503',message='STUDY_NOT_IN_VDC';
 end if;
 insert into public.research_findings(
  vdc_id,study_id,title,finding_summary,methodology_note,evidence_reference,prepared_by
 ) values (
  p_vdc_id,p_study_id,btrim(p_title),btrim(p_summary),
  nullif(btrim(coalesce(p_methodology_note,'')),''),
  nullif(btrim(coalesce(p_evidence_reference,'')),''),
  v_actor
 ) returning id into v_id;
 return v_id;
end;
$function$;

create or replace function public.research_update_finding(
 p_finding_id uuid,p_title text,p_summary text,
 p_methodology_note text,p_evidence_reference text
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if v_finding.prepared_by<>v_actor
   or not public.has_vdc_permission('manage_research',v_finding.vdc_id) then
  raise exception using errcode='42501',message='FINDING_EDIT_NOT_AUTHORISED';
 end if;
 if v_finding.status not in ('draft','returned') then
  raise exception using errcode='55000',message='FINDING_IS_LOCKED';
 end if;
 if nullif(btrim(coalesce(p_title,'')),'') is null
   or nullif(btrim(coalesce(p_summary,'')),'') is null then
  raise exception using errcode='22023',message='FINDING_TITLE_AND_SUMMARY_REQUIRED';
 end if;
 update public.research_findings set
  title=btrim(p_title),finding_summary=btrim(p_summary),
  methodology_note=nullif(btrim(coalesce(p_methodology_note,'')),''),
  evidence_reference=nullif(btrim(coalesce(p_evidence_reference,'')),''),
  updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 return 'updated';
end;
$function$;

create or replace function public.research_submit_finding(p_finding_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if v_finding.prepared_by<>v_actor
   or not public.has_vdc_permission('manage_research',v_finding.vdc_id) then
  raise exception using errcode='42501',message='FINDING_SUBMISSION_NOT_AUTHORISED';
 end if;
 if v_finding.status not in ('draft','returned') then
  raise exception using errcode='55000',message='INVALID_FINDING_TRANSITION';
 end if;
 update public.research_findings set status='submitted',updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'submitted',v_actor);
 return 'submitted';
end;
$function$;

create or replace function public.research_start_finding_review(p_finding_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if not public.has_vdc_permission('review_research',v_finding.vdc_id) then
  raise exception using errcode='42501',message='FINDING_REVIEW_NOT_AUTHORISED';
 end if;
 if v_finding.prepared_by=v_actor then
  raise exception using errcode='42501',message='SELF_REVIEW_PROHIBITED';
 end if;
 if v_finding.status<>'submitted' then
  raise exception using errcode='55000',message='INVALID_FINDING_TRANSITION';
 end if;
 update public.research_findings set status='under_review',updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'review_started',v_actor);
 return 'under_review';
end;
$function$;

create or replace function public.research_return_finding(p_finding_id uuid,p_reason text)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null then
  raise exception using errcode='22023',message='RETURN_REASON_REQUIRED';
 end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if not public.has_vdc_permission('review_research',v_finding.vdc_id)
   or v_finding.prepared_by=v_actor then
  raise exception using errcode='42501',message='FINDING_REVIEW_NOT_AUTHORISED';
 end if;
 if v_finding.status<>'under_review' then
  raise exception using errcode='55000',message='INVALID_FINDING_TRANSITION';
 end if;
 update public.research_findings set status='returned',updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,reason,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'returned',btrim(p_reason),v_actor);
 return 'returned';
end;
$function$;

create or replace function public.research_verify_finding(p_finding_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if not public.has_vdc_permission('verify_research',v_finding.vdc_id) then
  raise exception using errcode='42501',message='FINDING_VERIFICATION_NOT_AUTHORISED';
 end if;
 if v_finding.prepared_by=v_actor then
  raise exception using errcode='42501',message='SELF_VERIFICATION_PROHIBITED';
 end if;
 if v_finding.status<>'under_review' then
  raise exception using errcode='55000',message='INVALID_FINDING_TRANSITION';
 end if;
 if exists(select 1 from public.research_finding_events e
  where e.vdc_id=v_finding.vdc_id and e.finding_id=v_finding.id
   and e.actor_user_id=v_actor and e.event_type='review_started') then
  raise exception using errcode='42501',message='VERIFIER_MUST_BE_INDEPENDENT_OF_REVIEWER';
 end if;
 update public.research_findings set status='verified',updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'verified',v_actor);
 return 'verified';
end;
$function$;

create or replace function public.research_approve_finding(p_finding_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if not public.has_vdc_permission('approve_research_findings',v_finding.vdc_id) then
  raise exception using errcode='42501',message='FINDING_APPROVAL_NOT_AUTHORISED';
 end if;
 if v_finding.status<>'verified' or v_finding.prepared_by=v_actor then
  raise exception using errcode='55000',message='INVALID_FINDING_APPROVAL';
 end if;
 if exists(select 1 from public.research_finding_events e
  where e.vdc_id=v_finding.vdc_id and e.finding_id=v_finding.id
   and e.actor_user_id=v_actor and e.event_type in ('review_started','verified')) then
  raise exception using errcode='42501',message='APPROVER_MUST_BE_INDEPENDENT';
 end if;
 update public.research_findings set status='approved',approved_by=v_actor,
  approved_at=now(),updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'approved',v_actor);
 return 'approved';
end;
$function$;

create or replace function public.research_review_finding_disclosure(p_finding_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if not public.has_vdc_permission('verify_research',v_finding.vdc_id)
   or v_finding.status<>'approved'
   or v_actor in (v_finding.prepared_by,v_finding.approved_by) then
  raise exception using errcode='42501',message='FINDING_DISCLOSURE_REVIEW_NOT_AUTHORISED';
 end if;
 update public.research_findings set disclosure_reviewed=true,
  disclosure_reviewed_by=v_actor,disclosure_reviewed_at=now(),updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'disclosure_reviewed',v_actor);
 return 'disclosure_reviewed';
end;
$function$;

create or replace function public.research_publish_finding(p_finding_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if not public.has_vdc_permission('publish_research_statistics',v_finding.vdc_id) then
  raise exception using errcode='42501',message='FINDING_PUBLICATION_NOT_AUTHORISED';
 end if;
 if v_finding.status<>'approved' or not v_finding.disclosure_reviewed
   or v_actor in (v_finding.prepared_by,v_finding.approved_by,v_finding.disclosure_reviewed_by) then
  raise exception using errcode='55000',message='FINDING_NOT_READY_FOR_PUBLICATION';
 end if;
 update public.research_findings set status='published',published_by=v_actor,
  published_at=now(),updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'published',v_actor);
 return 'published';
end;
$function$;

create or replace function public.research_reject_finding(p_finding_id uuid,p_reason text)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null then
  raise exception using errcode='22023',message='REJECTION_REASON_REQUIRED';
 end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if not public.has_vdc_permission('approve_research_findings',v_finding.vdc_id)
   or v_finding.status<>'verified'
   or v_actor=v_finding.prepared_by then
  raise exception using errcode='42501',message='FINDING_REJECTION_NOT_AUTHORISED';
 end if;
 if exists(select 1 from public.research_finding_events e
  where e.vdc_id=v_finding.vdc_id and e.finding_id=v_finding.id
   and e.actor_user_id=v_actor and e.event_type in ('review_started','verified')) then
  raise exception using errcode='42501',message='REJECTOR_MUST_BE_INDEPENDENT';
 end if;
 update public.research_findings set status='rejected',updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,reason,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'rejected',btrim(p_reason),v_actor);
 return 'rejected';
end;
$function$;

-- Aggregate snapshot validation: cells below the configured minimum are suppressed,
-- with both count and percentage withheld. Raw identifiers are prohibited.
create or replace function public.research_validate_aggregate_snapshot(p_snapshot_id uuid)
returns table(issue_code text,detail text)
language plpgsql
security definer
stable
set search_path = ''
as $function$
declare
 v_snapshot public.research_aggregate_snapshots%rowtype;
begin
 select s.* into v_snapshot from public.research_aggregate_snapshots s
 where s.id=p_snapshot_id;
 if not found then raise exception using errcode='P0002',message='AGGREGATE_SNAPSHOT_NOT_FOUND'; end if;
 if not (
  public.has_vdc_permission('manage_research',v_snapshot.vdc_id)
  or public.has_vdc_permission('verify_research',v_snapshot.vdc_id)
  or public.has_vdc_permission('approve_research_findings',v_snapshot.vdc_id)
  or public.has_vdc_permission('publish_research_statistics',v_snapshot.vdc_id)
  or public.has_vdc_permission('audit_research_history',v_snapshot.vdc_id)
 ) then
  raise exception using errcode='42501',message='AGGREGATE_VALIDATION_NOT_AUTHORISED';
 end if;
 if jsonb_typeof(v_snapshot.aggregate_data->'cells') is distinct from 'array' then
  return query select 'CELLS_ARRAY_REQUIRED'::text,'aggregate_data.cells must be an array'::text;
  return;
 end if;
 if jsonb_array_length(v_snapshot.aggregate_data->'cells')=0 then
  return query select 'CELLS_REQUIRED'::text,'At least one aggregate cell is required'::text;
  return;
 end if;
 if v_snapshot.denominator<v_snapshot.minimum_cell_size then
  return query select 'DENOMINATOR_BELOW_MINIMUM'::text,'The denominator is too small for publication'::text;
  return;
 end if;
 if v_snapshot.aggregate_data-'cells'<>'{}'::jsonb then
  return query select 'UNSUPPORTED_AGGREGATE_FIELDS'::text,'Only the validated cells array may be published'::text;
  return;
 end if;
 if v_snapshot.aggregate_data::text ~* '"(respondent_id|household_id|full_name|phone|email|exact_address)"[[:space:]]*:' then
  return query select 'IDENTIFIER_FIELD_PROHIBITED'::text,'Aggregate output must not contain direct respondent identifiers'::text;
 end if;
 if exists (
  select 1 from jsonb_array_elements(v_snapshot.aggregate_data->'cells') c(value)
  where jsonb_typeof(c.value) is distinct from 'object'
    or jsonb_typeof(c.value->'label') is distinct from 'string'
    or jsonb_typeof(c.value->'suppressed') is distinct from 'boolean'
    or not (c.value ? 'count')
    or (
     c.value->'suppressed'='true'::jsonb
     and c.value->'count' is distinct from 'null'::jsonb
    )
    or (c.value-'label'-'count'-'suppressed'-'percentage'<>'{}'::jsonb)
    or (
     c.value->'suppressed'='true'::jsonb
     and c.value ? 'percentage'
     and c.value->'percentage' is distinct from 'null'::jsonb
    )
    or (
     c.value->'suppressed'='false'::jsonb
     and case
      when jsonb_typeof(c.value->'count')='number' then
       (c.value->>'count')::numeric < v_snapshot.minimum_cell_size
       or (c.value->>'count')::numeric > v_snapshot.denominator
      else true
     end
    )
    or (
     c.value ? 'percentage'
     and c.value->'suppressed'='false'::jsonb
     and case
      when jsonb_typeof(c.value->'percentage')='number' then
       (c.value->>'percentage')::numeric<0
       or (c.value->>'percentage')::numeric>100
      else true
     end
    )
 ) then
  return query select 'SMALL_CELL_OR_INVALID_CELL'::text,
   'Every cell must include a label, count and suppression flag; counts below the minimum must hide both count and percentage'::text;
 end if;
end;
$function$;

create or replace function public.research_create_aggregate_snapshot(
 p_vdc_id uuid,p_study_id uuid,p_questionnaire_version_id uuid,
 p_snapshot_code text,p_period_start date,p_period_end date,
 p_methodology text,p_denominator integer,p_aggregate_data jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_id uuid;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_snapshot_code,'')),'') is null
   or nullif(btrim(coalesce(p_methodology,'')),'') is null
   or p_denominator<0 or p_aggregate_data is null
   or jsonb_typeof(p_aggregate_data) is distinct from 'object' then
  raise exception using errcode='22023',message='INVALID_AGGREGATE_SNAPSHOT_INPUT';
 end if;
 if not exists (
  select 1 from public.research_studies st
  join public.research_study_instruments si
   on si.study_id=st.id and si.vdc_id=st.vdc_id
  join public.research_questionnaire_versions qv
   on qv.vdc_id=st.vdc_id and qv.id=si.questionnaire_version_id
  where st.id=p_study_id and st.vdc_id=p_vdc_id
   and st.status in ('active','completed')
   and qv.id=p_questionnaire_version_id and qv.status='published'
 ) then
  raise exception using errcode='23503',message='PUBLISHED_STUDY_INSTRUMENT_REQUIRED';
 end if;
 insert into public.research_aggregate_snapshots(
  vdc_id,study_id,questionnaire_version_id,snapshot_code,period_start,period_end,
  methodology,denominator,aggregate_data,created_by
 ) values (
  p_vdc_id,p_study_id,p_questionnaire_version_id,btrim(p_snapshot_code),
  p_period_start,p_period_end,btrim(p_methodology),p_denominator,p_aggregate_data,v_actor
 ) returning id into v_id;
 insert into public.research_snapshot_events(vdc_id,snapshot_id,event_type,actor_user_id)
 values(p_vdc_id,v_id,'created',v_actor);
 return v_id;
end;
$function$;

create or replace function public.research_update_aggregate_snapshot(
 p_snapshot_id uuid,p_methodology text,p_denominator integer,p_aggregate_data jsonb
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_snapshot public.research_aggregate_snapshots%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select s.* into v_snapshot from public.research_aggregate_snapshots s
 where s.id=p_snapshot_id for update;
 if not found then raise exception using errcode='P0002',message='AGGREGATE_SNAPSHOT_NOT_FOUND'; end if;
 if v_snapshot.created_by<>v_actor
   or not public.has_vdc_permission('manage_research',v_snapshot.vdc_id) then
  raise exception using errcode='42501',message='AGGREGATE_EDIT_NOT_AUTHORISED';
 end if;
 if v_snapshot.status not in ('draft','returned') then
  raise exception using errcode='55000',message='AGGREGATE_SNAPSHOT_LOCKED';
 end if;
 if nullif(btrim(coalesce(p_methodology,'')),'') is null
   or p_denominator<0 or p_aggregate_data is null
   or jsonb_typeof(p_aggregate_data) is distinct from 'object' then
  raise exception using errcode='22023',message='INVALID_AGGREGATE_SNAPSHOT_INPUT';
 end if;
 update public.research_aggregate_snapshots set
  methodology=btrim(p_methodology),denominator=p_denominator,aggregate_data=p_aggregate_data,
  status='draft',disclosure_reviewed=false,disclosure_reviewed_by=null,disclosure_reviewed_at=null,
  approved_by=null,approved_at=null,published_by=null,published_at=null
 where id=v_snapshot.id and vdc_id=v_snapshot.vdc_id;
 insert into public.research_snapshot_events(vdc_id,snapshot_id,event_type,actor_user_id)
 values(v_snapshot.vdc_id,v_snapshot.id,'updated',v_actor);
 return 'updated';
end;
$function$;

create or replace function public.research_review_snapshot_disclosure(p_snapshot_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_snapshot public.research_aggregate_snapshots%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select s.* into v_snapshot from public.research_aggregate_snapshots s
 where s.id=p_snapshot_id for update;
 if not found then raise exception using errcode='P0002',message='AGGREGATE_SNAPSHOT_NOT_FOUND'; end if;
 if not public.has_vdc_permission('verify_research',v_snapshot.vdc_id)
   or v_snapshot.status not in ('draft','returned')
   or v_snapshot.disclosure_reviewed
   or v_actor=v_snapshot.created_by then
  raise exception using errcode='42501',message='DISCLOSURE_REVIEW_NOT_AUTHORISED';
 end if;
 if exists(select 1 from public.research_validate_aggregate_snapshot(v_snapshot.id)) then
  raise exception using errcode='22023',message='AGGREGATE_DISCLOSURE_VALIDATION_FAILED';
 end if;
 update public.research_aggregate_snapshots set disclosure_reviewed=true,
  disclosure_reviewed_by=v_actor,disclosure_reviewed_at=now()
 where id=v_snapshot.id and vdc_id=v_snapshot.vdc_id;
 insert into public.research_snapshot_events(vdc_id,snapshot_id,event_type,actor_user_id)
 values(v_snapshot.vdc_id,v_snapshot.id,'disclosure_reviewed',v_actor);
 return 'disclosure_reviewed';
end;
$function$;

create or replace function public.research_approve_aggregate_snapshot(p_snapshot_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_snapshot public.research_aggregate_snapshots%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select s.* into v_snapshot from public.research_aggregate_snapshots s
 where s.id=p_snapshot_id for update;
 if not found then raise exception using errcode='P0002',message='AGGREGATE_SNAPSHOT_NOT_FOUND'; end if;
 if not public.has_vdc_permission('approve_research_findings',v_snapshot.vdc_id)
   or v_snapshot.status not in ('draft','returned')
   or not v_snapshot.disclosure_reviewed
   or v_actor in (v_snapshot.created_by,v_snapshot.disclosure_reviewed_by) then
  raise exception using errcode='42501',message='AGGREGATE_APPROVAL_NOT_AUTHORISED';
 end if;
 update public.research_aggregate_snapshots set status='approved',
  approved_by=v_actor,approved_at=now()
 where id=v_snapshot.id and vdc_id=v_snapshot.vdc_id;
 insert into public.research_snapshot_events(vdc_id,snapshot_id,event_type,actor_user_id)
 values(v_snapshot.vdc_id,v_snapshot.id,'approved',v_actor);
 return 'approved';
end;
$function$;

create or replace function public.research_publish_aggregate_snapshot(p_snapshot_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_snapshot public.research_aggregate_snapshots%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select s.* into v_snapshot from public.research_aggregate_snapshots s
 where s.id=p_snapshot_id for update;
 if not found then raise exception using errcode='P0002',message='AGGREGATE_SNAPSHOT_NOT_FOUND'; end if;
 if not public.has_vdc_permission('publish_research_statistics',v_snapshot.vdc_id)
   or v_snapshot.status<>'approved' or not v_snapshot.disclosure_reviewed
   or v_actor in (v_snapshot.created_by,v_snapshot.disclosure_reviewed_by,v_snapshot.approved_by) then
  raise exception using errcode='42501',message='AGGREGATE_PUBLICATION_NOT_AUTHORISED';
 end if;
 if exists(select 1 from public.research_validate_aggregate_snapshot(v_snapshot.id)) then
  raise exception using errcode='22023',message='AGGREGATE_DISCLOSURE_VALIDATION_FAILED';
 end if;
 update public.research_aggregate_snapshots set status='published',
  published_by=v_actor,published_at=now()
 where id=v_snapshot.id and vdc_id=v_snapshot.vdc_id;
 insert into public.research_snapshot_events(vdc_id,snapshot_id,event_type,actor_user_id)
 values(v_snapshot.vdc_id,v_snapshot.id,'published',v_actor);
 return 'published';
end;
$function$;

create or replace function public.research_return_aggregate_snapshot(p_snapshot_id uuid,p_reason text)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_snapshot public.research_aggregate_snapshots%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null then
  raise exception using errcode='22023',message='RETURN_REASON_REQUIRED';
 end if;
 select s.* into v_snapshot from public.research_aggregate_snapshots s
 where s.id=p_snapshot_id for update;
 if not found then raise exception using errcode='P0002',message='AGGREGATE_SNAPSHOT_NOT_FOUND'; end if;
 if not public.has_vdc_permission('verify_research',v_snapshot.vdc_id)
   or v_snapshot.status not in ('draft','returned')
   or v_snapshot.created_by=v_actor then
  raise exception using errcode='42501',message='AGGREGATE_RETURN_NOT_AUTHORISED';
 end if;
 update public.research_aggregate_snapshots set status='returned',
  disclosure_reviewed=false,disclosure_reviewed_by=null,disclosure_reviewed_at=null
 where id=v_snapshot.id and vdc_id=v_snapshot.vdc_id;
 insert into public.research_snapshot_events(vdc_id,snapshot_id,event_type,reason,actor_user_id)
 values(v_snapshot.vdc_id,v_snapshot.id,'returned',btrim(p_reason),v_actor);
 return 'returned';
end;
$function$;

-- Store sensitive answers as client-side encrypted ciphertext only.
-- The encryption key is never stored in this database.
create or replace function public.research_save_sensitive_response(
 p_interview_id uuid,
 p_question_id uuid,
 p_ciphertext_base64 text,
 p_key_version text,
 p_consent_purpose text,
 p_consent_scope text,
 p_consent_confirmed boolean
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview public.research_interviews%rowtype;
 v_ciphertext bytea;
 v_response_id uuid;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if p_consent_confirmed is distinct from true
   or nullif(btrim(coalesce(p_consent_purpose,'')),'') is null
   or nullif(btrim(coalesce(p_consent_scope,'')),'') is null then
  raise exception using errcode='22023',message='SPECIFIC_SENSITIVE_DATA_CONSENT_REQUIRED';
 end if;
 if nullif(btrim(coalesce(p_key_version,'')),'') is null
   or p_ciphertext_base64 is null
   or p_ciphertext_base64 !~ '^[A-Za-z0-9+/]+={0,2} the functions still perform
-- explicit permission and ownership checks for every request.
revoke execute on function public.research_create_interview(uuid,uuid,uuid,uuid,text,text[],uuid,boolean,text) from public, anon;
revoke execute on function public.research_save_response_batch(uuid,integer,uuid,jsonb) from public, anon;
revoke execute on function public.research_submit_interview(uuid,integer) from public, anon;
revoke execute on function public.research_start_review(uuid) from public, anon;
revoke execute on function public.research_return_interview(uuid,text) from public, anon;
revoke execute on function public.research_verify_interview(uuid) from public, anon;
revoke execute on function public.research_save_sensitive_response(uuid,uuid,text,text,text,text,boolean) from public, anon;
revoke execute on function public.research_read_sensitive_response(uuid,text) from public, anon;

grant execute on function public.research_create_interview(uuid,uuid,uuid,uuid,text,text[],uuid,boolean,text) to authenticated;
grant execute on function public.research_save_response_batch(uuid,integer,uuid,jsonb) to authenticated;
grant execute on function public.research_submit_interview(uuid,integer) to authenticated;
grant execute on function public.research_start_review(uuid) to authenticated;
grant execute on function public.research_return_interview(uuid,text) to authenticated;
grant execute on function public.research_verify_interview(uuid) to authenticated;
grant execute on function public.research_save_sensitive_response(uuid,uuid,text,text,text,text,boolean) to authenticated;
grant execute on function public.research_read_sensitive_response(uuid,text) to authenticated;

commit;

-- REQUIRED HARDENING / TEST GATES BEFORE THIS CAN BECOME A MIGRATION:
-- 1. Evaluate conditional question rules server-side; the submission check above
--    intentionally does not yet implement the full branching evaluator.
-- 2. Add a protected sensitive-response table and dedicated consent-aware RPCs.
--    This general response RPC explicitly rejects sensitive questions.
-- 3. Add study withdrawal, consent withdrawal and retention/anonymisation RPCs.
-- 4. Add finding creation/review/verification/approval and snapshot approval/publish RPCs.
-- 5. Add append-only triggers and immutable questionnaire-version triggers.
-- 6. Add response-batch idempotency keys and conflict-safe sync semantics.
-- 7. Test self-review, self-verification, cross-VDC IDs, inactive assignments,
--    stale revisions, duplicate submission IDs, and all permission-denial paths.
-- 8. Verify actual table/column grants, sequence privileges, function owner,
--    RLS behaviour and Data API exposure in an isolated test branch.
-- 9. Do not assign any of the new permission codes to roles without separate approval.
 then
  raise exception using errcode='22023',message='INVALID_ENCRYPTED_PAYLOAD';
 end if;
 v_ciphertext := decode(p_ciphertext_base64,'base64');
 if octet_length(v_ciphertext)<32 then
  raise exception using errcode='22023',message='ENCRYPTED_PAYLOAD_TOO_SHORT';
 end if;

 select i.* into v_interview
 from public.research_interviews i
 where i.id=p_interview_id
 for update;
 if not found then raise exception using errcode='P0002',message='INTERVIEW_NOT_FOUND'; end if;
 if v_interview.enumerator_user_id<>v_actor
   or not public.has_vdc_permission('collect_research',v_interview.vdc_id) then
  raise exception using errcode='42501',message='INTERVIEW_NOT_ASSIGNED_TO_ACTOR';
 end if;
 if v_interview.status not in ('draft','returned') then
  raise exception using errcode='55000',message='INTERVIEW_IS_LOCKED';
 end if;
 if not exists (
  select 1 from public.research_questions q
  where q.id=p_question_id and q.vdc_id=v_interview.vdc_id
   and q.questionnaire_version_id=v_interview.questionnaire_version_id
   and q.is_sensitive=true
 ) then
  raise exception using errcode='22023',message='SENSITIVE_QUESTION_REQUIRED';
 end if;
 if not public.research_question_is_visible(v_interview.id,p_question_id) then
  raise exception using errcode='22023',message='SENSITIVE_QUESTION_NOT_VISIBLE_IN_ACTIVE_ROUTE';
 end if;
 if not exists (
  select 1 from public.research_assignments a
  join public.research_studies st on st.id=a.study_id and st.vdc_id=a.vdc_id
  where a.id=v_interview.assignment_id and a.vdc_id=v_interview.vdc_id
   and a.study_id=v_interview.study_id and a.assigned_to=v_actor
   and a.status='active' and st.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
 ) then
  raise exception using errcode='42501',message='ACTIVE_ASSIGNMENT_REQUIRED';
 end if;

 insert into public.research_sensitive_responses(
  vdc_id,interview_id,questionnaire_version_id,question_id,
  ciphertext,encryption_algorithm,key_version,consent_purpose,
  consent_scope,consent_confirmed,consent_confirmed_at,captured_by,captured_at
 ) values (
  v_interview.vdc_id,v_interview.id,v_interview.questionnaire_version_id,p_question_id,
  v_ciphertext,'AES-256-GCM',btrim(p_key_version),btrim(p_consent_purpose),
  btrim(p_consent_scope),true,now(),v_actor,now()
 )
 on conflict (interview_id,question_id) do update
 set ciphertext=excluded.ciphertext,
     encryption_algorithm=excluded.encryption_algorithm,
     key_version=excluded.key_version,
     consent_purpose=excluded.consent_purpose,
     consent_scope=excluded.consent_scope,
     consent_confirmed=true,
     consent_confirmed_at=now(),
     captured_by=v_actor,
     captured_at=now()
 where public.research_sensitive_responses.captured_by=v_actor
 returning id into v_response_id;

 if v_response_id is null then
  raise exception using errcode='42501',message='SENSITIVE_RESPONSE_UPDATE_NOT_AUTHORISED';
 end if;

 update public.research_interviews
 set revision_number=revision_number+1,updated_at=now()
 where id=v_interview.id and vdc_id=v_interview.vdc_id;
 return v_response_id;
end;
$function$;

-- Restricted reads require a documented purpose and create an access audit event
-- in the same transaction before ciphertext is returned to the authorised client.
create or replace function public.research_read_sensitive_response(
 p_sensitive_response_id uuid,
 p_access_purpose text
)
returns table(
 ciphertext_base64 text,
 encryption_algorithm text,
 key_version text,
 consent_purpose text,
 consent_scope text
)
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_response public.research_sensitive_responses%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if nullif(btrim(coalesce(p_access_purpose,'')),'') is null then
  raise exception using errcode='22023',message='ACCESS_PURPOSE_REQUIRED';
 end if;

 select sr.* into v_response
 from public.research_sensitive_responses sr
 where sr.id=p_sensitive_response_id
 for share;
 if not found then raise exception using errcode='P0002',message='SENSITIVE_RESPONSE_NOT_FOUND'; end if;
 if not public.has_vdc_permission('view_restricted_research',v_response.vdc_id) then
  raise exception using errcode='42501',message='RESTRICTED_RESEARCH_ACCESS_DENIED';
 end if;
 if not exists (
  select 1 from public.research_interviews i
  where i.id=v_response.interview_id and i.vdc_id=v_response.vdc_id
   and i.status<>'withdrawn'
 ) then
  raise exception using errcode='55000',message='INTERVIEW_NOT_AVAILABLE';
 end if;

 insert into public.research_access_events(
  vdc_id,actor_user_id,action,target_table,target_record_id,purpose
 ) values (
  v_response.vdc_id,v_actor,'view_sensitive_response',
  'research_sensitive_responses',v_response.id,btrim(p_access_purpose)
 );

 return query select encode(v_response.ciphertext,'base64'),
  v_response.encryption_algorithm,v_response.key_version,
  v_response.consent_purpose,v_response.consent_scope;
end;
$function$;

revoke execute on function public.research_rule_matches(uuid,uuid,text,jsonb) from public, anon;
revoke execute on function public.research_question_is_visible(uuid,uuid) from public, anon;
revoke execute on function public.research_validate_response_value(uuid,uuid,jsonb) from public, anon;
revoke execute on function public.research_question_is_required_visible(uuid,uuid) from public, anon;
revoke execute on function public.research_get_question_states(uuid) from public, anon;
grant execute on function public.research_get_question_states(uuid) to authenticated;

revoke execute on function public.research_validate_questionnaire_version(uuid) from public, anon;
revoke execute on function public.research_publish_questionnaire_version(uuid) from public, anon;
grant execute on function public.research_validate_questionnaire_version(uuid) to authenticated;
grant execute on function public.research_publish_questionnaire_version(uuid) to authenticated;

revoke execute on function public.research_create_finding(uuid,text,text,text,text) from public, anon;
grant execute on function public.research_create_finding(uuid,text,text,text,text) to authenticated;
revoke execute on function public.research_update_finding(uuid,text,text,text,text) from public, anon;
grant execute on function public.research_update_finding(uuid,text,text,text,text) to authenticated;
revoke execute on function public.research_submit_finding(uuid) from public, anon;
grant execute on function public.research_submit_finding(uuid) to authenticated;
revoke execute on function public.research_start_finding_review(uuid) from public, anon;
grant execute on function public.research_start_finding_review(uuid) to authenticated;
revoke execute on function public.research_return_finding(uuid,text) from public, anon;
grant execute on function public.research_return_finding(uuid,text) to authenticated;
revoke execute on function public.research_verify_finding(uuid) from public, anon;
grant execute on function public.research_verify_finding(uuid) to authenticated;
revoke execute on function public.research_approve_finding(uuid) from public, anon;
grant execute on function public.research_approve_finding(uuid) to authenticated;
revoke execute on function public.research_review_finding_disclosure(uuid) from public, anon;
grant execute on function public.research_review_finding_disclosure(uuid) to authenticated;
revoke execute on function public.research_publish_finding(uuid) from public, anon;
grant execute on function public.research_publish_finding(uuid) to authenticated;
revoke execute on function public.research_reject_finding(uuid,text) from public, anon;
grant execute on function public.research_reject_finding(uuid,text) to authenticated;

revoke execute on function public.research_validate_aggregate_snapshot(uuid) from public, anon;
grant execute on function public.research_validate_aggregate_snapshot(uuid) to authenticated;
revoke execute on function public.research_create_aggregate_snapshot(uuid,uuid,uuid,text,date,date,text,integer,jsonb) from public, anon;
grant execute on function public.research_create_aggregate_snapshot(uuid,uuid,uuid,text,date,date,text,integer,jsonb) to authenticated;
revoke execute on function public.research_update_aggregate_snapshot(uuid,text,integer,jsonb) from public, anon;
grant execute on function public.research_update_aggregate_snapshot(uuid,text,integer,jsonb) to authenticated;
revoke execute on function public.research_review_snapshot_disclosure(uuid) from public, anon;
grant execute on function public.research_review_snapshot_disclosure(uuid) to authenticated;
revoke execute on function public.research_approve_aggregate_snapshot(uuid) from public, anon;
grant execute on function public.research_approve_aggregate_snapshot(uuid) to authenticated;
revoke execute on function public.research_publish_aggregate_snapshot(uuid) from public, anon;
grant execute on function public.research_publish_aggregate_snapshot(uuid) to authenticated;
revoke execute on function public.research_return_aggregate_snapshot(uuid,text) from public, anon;
grant execute on function public.research_return_aggregate_snapshot(uuid,text) to authenticated;

-- Restrict all workflow RPCs to authenticated callers; the functions still perform
-- explicit permission and ownership checks for every request.
revoke execute on function public.research_create_interview(uuid,uuid,uuid,uuid,text,text[],uuid,boolean,text) from public, anon;
revoke execute on function public.research_save_response_batch(uuid,integer,uuid,jsonb) from public, anon;
revoke execute on function public.research_submit_interview(uuid,integer) from public, anon;
revoke execute on function public.research_start_review(uuid) from public, anon;
revoke execute on function public.research_return_interview(uuid,text) from public, anon;
revoke execute on function public.research_verify_interview(uuid) from public, anon;

grant execute on function public.research_create_interview(uuid,uuid,uuid,uuid,text,text[],uuid,boolean,text) to authenticated;
grant execute on function public.research_save_response_batch(uuid,integer,uuid,jsonb) to authenticated;
grant execute on function public.research_submit_interview(uuid,integer) to authenticated;
grant execute on function public.research_start_review(uuid) to authenticated;
grant execute on function public.research_return_interview(uuid,text) to authenticated;
grant execute on function public.research_verify_interview(uuid) to authenticated;

commit;

-- REQUIRED HARDENING / TEST GATES BEFORE THIS CAN BECOME A MIGRATION:
-- 1. Evaluate conditional question rules server-side; the submission check above
--    intentionally does not yet implement the full branching evaluator.
-- 2. Add a protected sensitive-response table and dedicated consent-aware RPCs.
--    This general response RPC explicitly rejects sensitive questions.
-- 3. Add study withdrawal, consent withdrawal and retention/anonymisation RPCs.
-- 4. Add finding creation/review/verification/approval and snapshot approval/publish RPCs.
-- 5. Add append-only triggers and immutable questionnaire-version triggers.
-- 6. Add response-batch idempotency keys and conflict-safe sync semantics.
-- 7. Test self-review, self-verification, cross-VDC IDs, inactive assignments,
--    stale revisions, duplicate submission IDs, and all permission-denial paths.
-- 8. Verify actual table/column grants, sequence privileges, function owner,
--    RLS behaviour and Data API exposure in an isolated test branch.
-- 9. Do not assign any of the new permission codes to roles without separate approval.
 then
    raise exception using errcode='22023',message='DATE_MUST_BE_ISO_FORMAT';
   end if;
   begin
    perform v_text::date;
   exception when others then
    raise exception using errcode='22023',message='INVALID_CALENDAR_DATE';
   end;
  when 'boolean' then
   if jsonb_typeof(p_value)<>'boolean' then raise exception using errcode='22023',message='BOOLEAN_ANSWER_REQUIRED'; end if;
  when 'single_choice' then
   if jsonb_typeof(p_value)<>'string' or not exists (
    select 1 from public.research_question_options o
    where o.question_id=v_question.id and o.vdc_id=v_question.vdc_id
     and o.questionnaire_version_id=v_question.questionnaire_version_id
     and o.option_code=p_value #>> '{}' and o.is_active
   ) then
    raise exception using errcode='22023',message='INVALID_SINGLE_CHOICE';
   end if;
  when 'multiple_choice' then
   if jsonb_typeof(p_value)<>'array' or jsonb_array_length(p_value)=0 then
    raise exception using errcode='22023',message='NONEMPTY_CHOICE_ARRAY_REQUIRED';
   end if;
   if exists (
    select 1 from jsonb_array_elements(p_value) e(value)
    where jsonb_typeof(e.value)<>'string'
     or not exists (
      select 1 from public.research_question_options o
      where o.question_id=v_question.id and o.vdc_id=v_question.vdc_id
       and o.questionnaire_version_id=v_question.questionnaire_version_id
       and o.option_code=e.value #>> '{}' and o.is_active
     )
   ) then
    raise exception using errcode='22023',message='INVALID_MULTIPLE_CHOICE';
   end if;
   if (select count(*) from jsonb_array_elements(p_value))<>
      (select count(distinct value) from jsonb_array_elements_text(p_value)) then
    raise exception using errcode='22023',message='DUPLICATE_CHOICE_VALUES';
   end if;
  when 'location' then
   if jsonb_typeof(p_value)<>'object' then raise exception using errcode='22023',message='LOCATION_OBJECT_REQUIRED'; end if;
   if (p_value ? 'lat')<>(p_value ? 'long') then
    raise exception using errcode='22023',message='LOCATION_COORDINATES_MUST_BE_PAIRED';
   end if;
   if p_value ? 'lat' then
    if jsonb_typeof(p_value->'lat')<>'number' or jsonb_typeof(p_value->'long')<>'number' then
     raise exception using errcode='22023',message='LOCATION_COORDINATES_MUST_BE_NUMERIC';
    end if;
    v_lat := (p_value->>'lat')::numeric; v_lon := (p_value->>'long')::numeric;
    if v_lat < -90 or v_lat > 90 or v_lon < -180 or v_lon > 180 then
     raise exception using errcode='22023',message='LOCATION_COORDINATES_OUT_OF_RANGE';
    end if;
   end if;
  when 'none' then
   raise exception using errcode='22023',message='NON_RESPONSE_QUESTION_CANNOT_BE_ANSWERED';
  else
   raise exception using errcode='22023',message='UNSUPPORTED_RESPONSE_TYPE';
 end case;
end;
$function$;

-- Save ordinary, non-sensitive responses for an owned draft/returned interview.
-- Sensitive questions are rejected here and require a separately protected workflow.
create or replace function public.research_save_response_batch(
 p_interview_id uuid,
 p_expected_revision integer,
 p_client_batch_id uuid,
 p_responses jsonb
)
returns table(saved_count integer,new_revision integer)
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview public.research_interviews%rowtype;
 v_item jsonb;
 v_question_id uuid;
 v_status text;
 v_value jsonb;
 v_saved integer := 0;
 v_row_count integer := 0;
 v_existing_batch public.research_response_batches%rowtype;
begin
 if v_actor is null then
  raise exception using errcode='28000', message='AUTH_REQUIRED';
 end if;
 if p_client_batch_id is null then
  raise exception using errcode='22023', message='CLIENT_BATCH_ID_REQUIRED';
 end if;
 if p_responses is null or jsonb_typeof(p_responses) is distinct from 'array' then
  raise exception using errcode='22023', message='RESPONSES_MUST_BE_ARRAY';
 end if;
 if jsonb_array_length(p_responses)=0 then
  raise exception using errcode='22023', message='NONEMPTY_RESPONSES_ARRAY_REQUIRED';
 end if;

 select i.* into v_interview
 from public.research_interviews i
 where i.id=p_interview_id
 for update;

 if not found then
  raise exception using errcode='P0002', message='INTERVIEW_NOT_FOUND';
 end if;
 if v_interview.enumerator_user_id <> v_actor
   or not public.has_vdc_permission('collect_research',v_interview.vdc_id) then
  raise exception using errcode='42501', message='INTERVIEW_NOT_ASSIGNED_TO_ACTOR';
 end if;
 select b.* into v_existing_batch
 from public.research_response_batches b
 where b.interview_id=v_interview.id and b.client_batch_id=p_client_batch_id;

 if found then
  if v_existing_batch.vdc_id<>v_interview.vdc_id
     or v_existing_batch.created_by<>v_actor
     or v_existing_batch.expected_revision<>p_expected_revision then
   raise exception using errcode='23505', message='BATCH_IDEMPOTENCY_KEY_CONFLICT';
  end if;
  return query select v_existing_batch.saved_count,v_existing_batch.new_revision;
  return;
 end if;

 if v_interview.status not in ('draft','returned') then
  raise exception using errcode='55000', message='INTERVIEW_IS_LOCKED';
 end if;

 if not exists (
  select 1 from public.research_assignments a
  join public.research_studies st on st.id=a.study_id and st.vdc_id=a.vdc_id
  where a.id=v_interview.assignment_id and a.vdc_id=v_interview.vdc_id
   and a.study_id=v_interview.study_id and a.assigned_to=v_actor
   and a.status='active' and st.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
 ) then
  raise exception using errcode='42501', message='ACTIVE_ASSIGNMENT_REQUIRED';
 end if;

 if v_interview.revision_number <> p_expected_revision then
  raise exception using errcode='40001', message='REVISION_CONFLICT';
 end if;

 if exists (
  select 1
  from jsonb_array_elements(p_responses) e(value)
  group by e.value->>'question_id'
  having count(*)>1
 ) then
  raise exception using errcode='22023', message='DUPLICATE_QUESTION_IN_BATCH';
 end if;

 for v_item in select value from jsonb_array_elements(p_responses)
 loop
  if jsonb_typeof(v_item) is distinct from 'object' then
   raise exception using errcode='22023', message='EACH_RESPONSE_MUST_BE_OBJECT';
  end if;
  begin
   v_question_id := (v_item->>'question_id')::uuid;
  exception when others then
   raise exception using errcode='22023', message='INVALID_QUESTION_ID';
  end;

  v_status := coalesce(v_item->>'answer_status','answered');
  v_value := v_item->'answer_value';

  if v_status not in ('answered','not_applicable','dont_know','prefer_not_to_answer','skipped') then
   raise exception using errcode='22023', message='INVALID_ANSWER_STATUS';
  end if;

  if not exists (
   select 1 from public.research_questions q
   where q.id=v_question_id
    and q.vdc_id=v_interview.vdc_id
    and q.questionnaire_version_id=v_interview.questionnaire_version_id
    and q.is_sensitive=false
  ) then
   raise exception using errcode='42501', message='QUESTION_NOT_AVAILABLE_FOR_GENERAL_RESPONSE';
  end if;
  if not public.research_question_is_visible(v_interview.id,v_question_id) then
   raise exception using errcode='22023',message='QUESTION_NOT_VISIBLE_IN_ACTIVE_ROUTE';
  end if;

  if v_status='answered' and (v_value is null or v_value='null'::jsonb) then
   raise exception using errcode='22023', message='ANSWER_VALUE_REQUIRED';
  end if;
  if v_status<>'answered' then
   v_value := null;
  end if;

  insert into public.research_responses(
   vdc_id,interview_id,questionnaire_version_id,question_id,
   answer_value,answer_status,answered_by,answered_at
  )
  values(
   v_interview.vdc_id,v_interview.id,v_interview.questionnaire_version_id,
   v_question_id,v_value,v_status,v_actor,now()
  )
  on conflict (interview_id,question_id) do update
   set answer_value=excluded.answer_value,
       answer_status=excluded.answer_status,
       answered_by=excluded.answered_by,
       answered_at=excluded.answered_at
   where public.research_responses.vdc_id=excluded.vdc_id;

  get diagnostics v_row_count = row_count;
  if v_row_count<>1 then
   raise exception using errcode='23505', message='RESPONSE_ROW_CONFLICT';
  end if;
  v_saved := v_saved+1;
 end loop;

 update public.research_interviews
 set revision_number=revision_number+1,updated_at=now()
 where id=v_interview.id and vdc_id=v_interview.vdc_id;

 insert into public.research_response_batches(
  vdc_id,interview_id,client_batch_id,expected_revision,
  saved_count,new_revision,created_by
 ) values (
  v_interview.vdc_id,v_interview.id,p_client_batch_id,p_expected_revision,
  v_saved,v_interview.revision_number+1,v_actor
 );

 return query select v_saved,v_interview.revision_number+1;
end;
$function$;

-- Publish only after the server-side questionnaire rule validator returns no issues.
create or replace function public.research_publish_questionnaire_version(p_version_id uuid)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_vdc_id uuid;
 v_status text;
 v_result uuid;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select qv.vdc_id,qv.status into v_vdc_id,v_status
 from public.research_questionnaire_versions qv
 where qv.id=p_version_id
 for update;
 if not found then raise exception using errcode='P0002',message='QUESTIONNAIRE_VERSION_NOT_FOUND'; end if;
 if not public.has_vdc_permission('manage_research',v_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if v_status not in ('draft','field_test') then
  raise exception using errcode='55000',message='QUESTIONNAIRE_VERSION_NOT_PUBLISHABLE';
 end if;
 if exists (
  select 1 from public.research_validate_questionnaire_version(p_version_id)
 ) then
  raise exception using errcode='22023',message='QUESTIONNAIRE_RULE_VALIDATION_FAILED';
 end if;
 perform set_config('app.research_publish_authorized','on',true);
 update public.research_questionnaire_versions
 set status='published',immutable_at=now(),published_by=v_actor,published_at=now()
 where id=p_version_id and vdc_id=v_vdc_id
 returning id into v_result;
 return v_result;
end;
$function$;

-- Server-authoritative conditional rule evaluator.
create or replace function public.research_rule_matches(
 p_interview_id uuid, p_source_question_id uuid, p_operator text, p_comparison_value jsonb
)
returns boolean
language plpgsql
security definer
stable
set search_path = ''
as $function$
declare
 v_status text;
 v_answer jsonb;
 v_text text;
 v_comparison_text text;
begin
 select r.answer_status,r.answer_value into v_status,v_answer
 from public.research_responses r
 where r.interview_id=p_interview_id and r.question_id=p_source_question_id;
 if p_operator='answered' then
  return v_status='answered' and v_answer is not null;
 elsif p_operator='not_answered' then
  return v_status is distinct from 'answered' or v_answer is null;
 elsif v_status is distinct from 'answered' or v_answer is null then
  return false;
 end if;
 case p_operator
  when 'equals' then return v_answer=p_comparison_value;
  when 'not_equals' then return v_answer<>p_comparison_value;
  when 'contains' then
   if jsonb_typeof(v_answer)='array' then return v_answer @> jsonb_build_array(p_comparison_value); end if;
   if jsonb_typeof(v_answer)='string' and jsonb_typeof(p_comparison_value)='string' then
    v_text := v_answer #>> '{}'; v_comparison_text := p_comparison_value #>> '{}';
    return strpos(v_text,v_comparison_text)>0;
   end if;
   return false;
  when 'not_contains' then
   if jsonb_typeof(v_answer)='array' then return not (v_answer @> jsonb_build_array(p_comparison_value)); end if;
   if jsonb_typeof(v_answer)='string' and jsonb_typeof(p_comparison_value)='string' then
    v_text := v_answer #>> '{}'; v_comparison_text := p_comparison_value #>> '{}';
    return strpos(v_text,v_comparison_text)=0;
   end if;
   return false;
  when 'greater_than' then
   if jsonb_typeof(v_answer)='number' and jsonb_typeof(p_comparison_value)='number' then
    return (v_answer #>> '{}')::numeric > (p_comparison_value #>> '{}')::numeric;
   end if;
   return false;
  when 'less_than' then
   if jsonb_typeof(v_answer)='number' and jsonb_typeof(p_comparison_value)='number' then
    return (v_answer #>> '{}')::numeric < (p_comparison_value #>> '{}')::numeric;
   end if;
   return false;
  else return false;
 end case;
end;
$function$;

create or replace function public.research_question_is_visible(
 p_interview_id uuid,p_question_id uuid
)
returns boolean
language sql
security definer
stable
set search_path = ''
as $function$
 select exists (
  select 1 from public.research_interviews i
  join public.research_questions q
   on q.vdc_id=i.vdc_id and q.questionnaire_version_id=i.questionnaire_version_id
  where i.id=p_interview_id and q.id=p_question_id
   and not exists (
    select 1 from public.research_question_rules rule
    where rule.vdc_id=i.vdc_id and rule.questionnaire_version_id=i.questionnaire_version_id
     and rule.target_question_id=q.id and rule.rule_type='hide'
     and public.research_rule_matches(i.id,rule.source_question_id,rule.operator,rule.comparison_value)
   )
   and (
    not exists (
     select 1 from public.research_question_rules rule
     where rule.vdc_id=i.vdc_id and rule.questionnaire_version_id=i.questionnaire_version_id
      and rule.target_question_id=q.id and rule.rule_type in ('show','follow_up')
    )
    or exists (
     select 1 from public.research_question_rules rule
     where rule.vdc_id=i.vdc_id and rule.questionnaire_version_id=i.questionnaire_version_id
      and rule.target_question_id=q.id and rule.rule_type in ('show','follow_up')
      and public.research_rule_matches(i.id,rule.source_question_id,rule.operator,rule.comparison_value)
    )
   )
 );
$function$;

create or replace function public.research_question_is_required_visible(
 p_interview_id uuid,p_question_id uuid
)
returns boolean
language sql
security definer
stable
set search_path = ''
as $function$
 select exists (
  select 1 from public.research_interviews i
  join public.research_questions q
   on q.vdc_id=i.vdc_id and q.questionnaire_version_id=i.questionnaire_version_id
  where i.id=p_interview_id and q.id=p_question_id
   and not q.is_sensitive
   and public.research_question_is_visible(i.id,q.id)
   and (
    q.is_required
    or exists (
     select 1 from public.research_question_rules rule
     where rule.vdc_id=i.vdc_id and rule.questionnaire_version_id=i.questionnaire_version_id
      and rule.target_question_id=q.id and rule.rule_type='require'
      and public.research_rule_matches(i.id,rule.source_question_id,rule.operator,rule.comparison_value)
    )
   )
 );
$function$;

create or replace function public.research_get_question_states(p_interview_id uuid)
returns table(question_id uuid,is_visible boolean,is_required boolean,skip_to_question_id uuid)
language plpgsql
security definer
stable
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview public.research_interviews%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select i.* into v_interview from public.research_interviews i where i.id=p_interview_id;
 if not found then raise exception using errcode='P0002',message='INTERVIEW_NOT_FOUND'; end if;
 if not ((v_interview.enumerator_user_id=v_actor and public.has_vdc_permission('collect_research',v_interview.vdc_id))
   or public.has_vdc_permission('review_research',v_interview.vdc_id)) then
  raise exception using errcode='42501',message='QUESTION_ROUTE_NOT_AUTHORISED';
 end if;
 return query
 select q.id,
  public.research_question_is_visible(v_interview.id,q.id),
  public.research_question_is_required_visible(v_interview.id,q.id),
  (
   select rule.target_question_id
   from public.research_question_rules rule
   join public.research_questions target
    on target.id=rule.target_question_id and target.vdc_id=rule.vdc_id
     and target.questionnaire_version_id=rule.questionnaire_version_id
   where rule.vdc_id=q.vdc_id and rule.questionnaire_version_id=q.questionnaire_version_id
    and rule.source_question_id=q.id and rule.rule_type='skip_to'
    and public.research_rule_matches(v_interview.id,rule.source_question_id,rule.operator,rule.comparison_value)
   order by target.display_order,target.id limit 1
  )
 from public.research_questions q
 where q.vdc_id=v_interview.vdc_id
  and q.questionnaire_version_id=v_interview.questionnaire_version_id
 order by q.display_order,q.id;
end;
$function$;

create or replace function public.research_validate_questionnaire_version(p_version_id uuid)
returns table(issue_code text,question_code text,rule_id uuid,detail text)
language plpgsql
security definer
stable
set search_path = ''
as $function$
declare
 v_vdc_id uuid;
begin
 select qv.vdc_id into v_vdc_id
 from public.research_questionnaire_versions qv
 where qv.id=p_version_id;
 if not found then raise exception using errcode='P0002',message='QUESTIONNAIRE_VERSION_NOT_FOUND'; end if;
 if not public.has_vdc_permission('manage_research',v_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;

 return query
 select 'SENSITIVE_SOURCE_NOT_ALLOWED'::text,source.question_code,r.id,
  'Sensitive answers cannot drive conditional routing in this release'
 from public.research_question_rules r
 join public.research_questions source on source.id=r.source_question_id
  and source.vdc_id=r.vdc_id and source.questionnaire_version_id=r.questionnaire_version_id
 where r.questionnaire_version_id=p_version_id and source.is_sensitive;

 return query
 select 'SENSITIVE_QUESTION_CANNOT_BE_REQUIRED'::text,target.question_code,r.id,
  'Sensitive questions must remain optional'
 from public.research_question_rules r
 join public.research_questions target on target.id=r.target_question_id
  and target.vdc_id=r.vdc_id and target.questionnaire_version_id=r.questionnaire_version_id
 where r.questionnaire_version_id=p_version_id and r.rule_type='require'
  and target.is_sensitive;

 return query
 select 'INVALID_OPERATOR_FOR_QUESTION_TYPE'::text,source.question_code,r.id,
  'The rule operator is incompatible with the source question response type'
 from public.research_question_rules r
 join public.research_questions source on source.id=r.source_question_id
  and source.vdc_id=r.vdc_id and source.questionnaire_version_id=r.questionnaire_version_id
 where r.questionnaire_version_id=p_version_id
  and (
   (r.operator in ('greater_than','less_than') and source.response_type not in ('integer','decimal'))
   or (r.operator in ('contains','not_contains') and source.response_type not in ('short_text','long_text','multiple_choice'))
   or (source.response_type='none' and r.operator not in ('answered','not_answered'))
  );

 return query
 select 'INVALID_COMPARISON_VALUE'::text,source.question_code,r.id,
  'Comparison value is missing or has the wrong JSON type'
 from public.research_question_rules r
 join public.research_questions source on source.id=r.source_question_id
  and source.vdc_id=r.vdc_id and source.questionnaire_version_id=r.questionnaire_version_id
 where r.questionnaire_version_id=p_version_id
  and (
   (r.operator in ('answered','not_answered') and r.comparison_value is not null)
   or (r.operator not in ('answered','not_answered') and r.comparison_value is null)
   or (source.response_type in ('integer','decimal') and r.operator not in ('answered','not_answered')
       and jsonb_typeof(r.comparison_value)<>'number')
   or (source.response_type='boolean' and r.operator not in ('answered','not_answered')
       and jsonb_typeof(r.comparison_value)<>'boolean')
   or (source.response_type in ('short_text','long_text','date','single_choice','multiple_choice')
       and r.operator not in ('answered','not_answered')
       and jsonb_typeof(r.comparison_value)<>'string')
   or (source.response_type='location' and r.operator not in ('answered','not_answered')
       and jsonb_typeof(r.comparison_value)<>'object')
  );

 return query
 select 'SKIP_TARGET_NOT_LATER'::text,source.question_code,r.id,
  'A skip_to destination must appear after its source question'
 from public.research_question_rules r
 join public.research_questions source on source.id=r.source_question_id
 join public.research_questions target on target.id=r.target_question_id
 where r.questionnaire_version_id=p_version_id and r.rule_type='skip_to'
  and target.display_order<=source.display_order;

 return query
 select 'MULTIPLE_SKIP_TARGETS'::text,source.question_code,null::uuid,
  'Only one skip_to destination may be configured for a source question'
 from public.research_question_rules r
 join public.research_questions source on source.id=r.source_question_id
 where r.questionnaire_version_id=p_version_id and r.rule_type='skip_to'
 group by source.question_code,source.id
 having count(*)>1;

 return query
 with recursive walk(start_id,node_id,path,cycle) as (
  select r.source_question_id,r.target_question_id,
   array[r.source_question_id,r.target_question_id]::uuid[],
   r.target_question_id=r.source_question_id
  from public.research_question_rules r
  where r.questionnaire_version_id=p_version_id
  union all
  select w.start_id,r.target_question_id,w.path||r.target_question_id,
   r.target_question_id=any(w.path)
  from walk w
  join public.research_question_rules r
   on r.source_question_id=w.node_id
   and r.questionnaire_version_id=p_version_id
  where not w.cycle
 )
 select 'ROUTING_CYCLE'::text,q.question_code,null::uuid,
  'The question routing graph contains a cycle'
 from walk w
 join public.research_questions q on q.id=w.start_id
 where w.cycle
 group by q.question_code,q.id;
end;
$function$;

-- Submit a complete interview. Conditional-rule evaluation is a required follow-up;
-- this initial draft conservatively checks every required question in the version.
create or replace function public.research_submit_interview(
 p_interview_id uuid,
 p_expected_revision integer
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview public.research_interviews%rowtype;
begin
 if v_actor is null then
  raise exception using errcode='28000', message='AUTH_REQUIRED';
 end if;

 select i.* into v_interview
 from public.research_interviews i
 where i.id=p_interview_id
 for update;

 if not found then
  raise exception using errcode='P0002', message='INTERVIEW_NOT_FOUND';
 end if;
 if v_interview.enumerator_user_id <> v_actor
   or not public.has_vdc_permission('collect_research',v_interview.vdc_id) then
  raise exception using errcode='42501', message='INTERVIEW_NOT_ASSIGNED_TO_ACTOR';
 end if;
 if v_interview.status not in ('draft','returned') then
  raise exception using errcode='55000', message='INVALID_INTERVIEW_TRANSITION';
 end if;
 if v_interview.revision_number <> p_expected_revision then
  raise exception using errcode='40001', message='REVISION_CONFLICT';
 end if;
 if v_interview.consent_given is not true
   or v_interview.consent_at is null
   or nullif(btrim(coalesce(v_interview.consent_method,'')),'') is null
   or nullif(btrim(coalesce(v_interview.consent_text_snapshot,'')),'') is null then
  raise exception using errcode='22023', message='INFORMED_CONSENT_REQUIRED';
 end if;
 if not exists (
  select 1 from public.research_assignments a
  join public.research_studies s on s.id=a.study_id and s.vdc_id=a.vdc_id
  where a.id=v_interview.assignment_id and a.vdc_id=v_interview.vdc_id
   and a.study_id=v_interview.study_id and a.assigned_to=v_actor
   and a.status='active' and s.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
 ) then
  raise exception using errcode='42501', message='ACTIVE_ASSIGNMENT_REQUIRED';
 end if;
 if not exists (
  select 1 from public.research_questionnaire_versions qv
  where qv.id=v_interview.questionnaire_version_id
   and qv.vdc_id=v_interview.vdc_id and qv.status='published'
 ) then
  raise exception using errcode='55000', message='QUESTIONNAIRE_VERSION_NOT_PUBLISHED';
 end if;
 if exists (
  select 1 from public.research_questions q
  where q.vdc_id=v_interview.vdc_id
   and q.questionnaire_version_id=v_interview.questionnaire_version_id
   and public.research_question_is_required_visible(v_interview.id,q.id)
   and not exists (
    select 1 from public.research_responses r
    where r.interview_id=v_interview.id and r.vdc_id=v_interview.vdc_id
     and r.question_id=q.id
     and r.answer_status in ('answered','not_applicable','dont_know','prefer_not_to_answer')
   )
 ) then
  raise exception using errcode='22023', message='REQUIRED_QUESTIONS_INCOMPLETE';
 end if;

 update public.research_interviews
 set status='submitted',submitted_at=now(),updated_at=now(),
     revision_number=revision_number+1
 where id=v_interview.id and vdc_id=v_interview.vdc_id;

 insert into public.research_review_events(vdc_id,interview_id,event_type,actor_user_id)
 values(v_interview.vdc_id,v_interview.id,
  case when v_interview.status='returned' then 'resubmitted' else 'submitted' end,v_actor);

 return 'submitted';
end;
$function$;

-- Reviewer starts a review. Reviewers cannot review their own field interview.
create or replace function public.research_start_review(p_interview_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview public.research_interviews%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select i.* into v_interview from public.research_interviews i
 where i.id=p_interview_id for update;
 if not found then raise exception using errcode='P0002',message='INTERVIEW_NOT_FOUND'; end if;
 if not public.has_vdc_permission('review_research',v_interview.vdc_id) then
  raise exception using errcode='42501',message='REVIEW_NOT_AUTHORISED';
 end if;
 if v_interview.enumerator_user_id=v_actor then
  raise exception using errcode='42501',message='SELF_REVIEW_PROHIBITED';
 end if;
 if v_interview.status<>'submitted' then
  raise exception using errcode='55000',message='INVALID_INTERVIEW_TRANSITION';
 end if;
 update public.research_interviews set status='under_review',updated_at=now()
 where id=v_interview.id and vdc_id=v_interview.vdc_id;
 insert into public.research_review_events(vdc_id,interview_id,event_type,actor_user_id)
 values(v_interview.vdc_id,v_interview.id,'review_started',v_actor);
 return 'under_review';
end;
$function$;

-- Return an interview to the enumerator. A written correction reason is mandatory.
create or replace function public.research_return_interview(
 p_interview_id uuid,p_reason text
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview public.research_interviews%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null then
  raise exception using errcode='22023',message='RETURN_REASON_REQUIRED';
 end if;
 select i.* into v_interview from public.research_interviews i
 where i.id=p_interview_id for update;
 if not found then raise exception using errcode='P0002',message='INTERVIEW_NOT_FOUND'; end if;
 if not public.has_vdc_permission('review_research',v_interview.vdc_id) then
  raise exception using errcode='42501',message='REVIEW_NOT_AUTHORISED';
 end if;
 if v_interview.enumerator_user_id=v_actor then
  raise exception using errcode='42501',message='SELF_REVIEW_PROHIBITED';
 end if;
 if v_interview.status<>'under_review' then
  raise exception using errcode='55000',message='INVALID_INTERVIEW_TRANSITION';
 end if;
 update public.research_interviews set status='returned',updated_at=now()
 where id=v_interview.id and vdc_id=v_interview.vdc_id;
 insert into public.research_review_events(vdc_id,interview_id,event_type,reason,actor_user_id)
 values(v_interview.vdc_id,v_interview.id,'returned',btrim(p_reason),v_actor);
 return 'returned';
end;
$function$;

-- Independent verification. The verifier cannot be the enumerator or any reviewer.
create or replace function public.research_verify_interview(p_interview_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview public.research_interviews%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select i.* into v_interview from public.research_interviews i
 where i.id=p_interview_id for update;
 if not found then raise exception using errcode='P0002',message='INTERVIEW_NOT_FOUND'; end if;
 if not public.has_vdc_permission('verify_research',v_interview.vdc_id) then
  raise exception using errcode='42501',message='VERIFICATION_NOT_AUTHORISED';
 end if;
 if v_interview.enumerator_user_id=v_actor then
  raise exception using errcode='42501',message='SELF_VERIFICATION_PROHIBITED';
 end if;
 if v_interview.status<>'under_review' then
  raise exception using errcode='55000',message='INVALID_INTERVIEW_TRANSITION';
 end if;
 if exists (
  select 1 from public.research_review_events e
  where e.vdc_id=v_interview.vdc_id and e.interview_id=v_interview.id
   and e.actor_user_id=v_actor
   and e.event_type in ('review_started','returned')
 ) then
  raise exception using errcode='42501',message='VERIFIER_MUST_BE_INDEPENDENT_OF_REVIEWER';
 end if;
 update public.research_interviews set status='verified',updated_at=now()
 where id=v_interview.id and vdc_id=v_interview.vdc_id;
 insert into public.research_review_events(vdc_id,interview_id,event_type,actor_user_id)
 values(v_interview.vdc_id,v_interview.id,'verified',v_actor);
 return 'verified';
end;
$function$;

-- Findings workflow: preparation, independent review, verification, approval,
-- disclosure review and publication are separate permission-checked stages.
create or replace function public.research_create_finding(
 p_vdc_id uuid,p_study_id uuid,p_title text,p_summary text,
 p_methodology_note text,p_evidence_reference text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_id uuid;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_title,'')),'') is null
   or nullif(btrim(coalesce(p_summary,'')),'') is null then
  raise exception using errcode='22023',message='FINDING_TITLE_AND_SUMMARY_REQUIRED';
 end if;
 if not exists(select 1 from public.research_studies st
  where st.id=p_study_id and st.vdc_id=p_vdc_id) then
  raise exception using errcode='23503',message='STUDY_NOT_IN_VDC';
 end if;
 insert into public.research_findings(
  vdc_id,study_id,title,finding_summary,methodology_note,evidence_reference,prepared_by
 ) values (
  p_vdc_id,p_study_id,btrim(p_title),btrim(p_summary),
  nullif(btrim(coalesce(p_methodology_note,'')),''),
  nullif(btrim(coalesce(p_evidence_reference,'')),''),
  v_actor
 ) returning id into v_id;
 return v_id;
end;
$function$;

create or replace function public.research_update_finding(
 p_finding_id uuid,p_title text,p_summary text,
 p_methodology_note text,p_evidence_reference text
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if v_finding.prepared_by<>v_actor
   or not public.has_vdc_permission('manage_research',v_finding.vdc_id) then
  raise exception using errcode='42501',message='FINDING_EDIT_NOT_AUTHORISED';
 end if;
 if v_finding.status not in ('draft','returned') then
  raise exception using errcode='55000',message='FINDING_IS_LOCKED';
 end if;
 if nullif(btrim(coalesce(p_title,'')),'') is null
   or nullif(btrim(coalesce(p_summary,'')),'') is null then
  raise exception using errcode='22023',message='FINDING_TITLE_AND_SUMMARY_REQUIRED';
 end if;
 update public.research_findings set
  title=btrim(p_title),finding_summary=btrim(p_summary),
  methodology_note=nullif(btrim(coalesce(p_methodology_note,'')),''),
  evidence_reference=nullif(btrim(coalesce(p_evidence_reference,'')),''),
  updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 return 'updated';
end;
$function$;

create or replace function public.research_submit_finding(p_finding_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if v_finding.prepared_by<>v_actor
   or not public.has_vdc_permission('manage_research',v_finding.vdc_id) then
  raise exception using errcode='42501',message='FINDING_SUBMISSION_NOT_AUTHORISED';
 end if;
 if v_finding.status not in ('draft','returned') then
  raise exception using errcode='55000',message='INVALID_FINDING_TRANSITION';
 end if;
 update public.research_findings set status='submitted',updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'submitted',v_actor);
 return 'submitted';
end;
$function$;

create or replace function public.research_start_finding_review(p_finding_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if not public.has_vdc_permission('review_research',v_finding.vdc_id) then
  raise exception using errcode='42501',message='FINDING_REVIEW_NOT_AUTHORISED';
 end if;
 if v_finding.prepared_by=v_actor then
  raise exception using errcode='42501',message='SELF_REVIEW_PROHIBITED';
 end if;
 if v_finding.status<>'submitted' then
  raise exception using errcode='55000',message='INVALID_FINDING_TRANSITION';
 end if;
 update public.research_findings set status='under_review',updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'review_started',v_actor);
 return 'under_review';
end;
$function$;

create or replace function public.research_return_finding(p_finding_id uuid,p_reason text)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null then
  raise exception using errcode='22023',message='RETURN_REASON_REQUIRED';
 end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if not public.has_vdc_permission('review_research',v_finding.vdc_id)
   or v_finding.prepared_by=v_actor then
  raise exception using errcode='42501',message='FINDING_REVIEW_NOT_AUTHORISED';
 end if;
 if v_finding.status<>'under_review' then
  raise exception using errcode='55000',message='INVALID_FINDING_TRANSITION';
 end if;
 update public.research_findings set status='returned',updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,reason,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'returned',btrim(p_reason),v_actor);
 return 'returned';
end;
$function$;

create or replace function public.research_verify_finding(p_finding_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if not public.has_vdc_permission('verify_research',v_finding.vdc_id) then
  raise exception using errcode='42501',message='FINDING_VERIFICATION_NOT_AUTHORISED';
 end if;
 if v_finding.prepared_by=v_actor then
  raise exception using errcode='42501',message='SELF_VERIFICATION_PROHIBITED';
 end if;
 if v_finding.status<>'under_review' then
  raise exception using errcode='55000',message='INVALID_FINDING_TRANSITION';
 end if;
 if exists(select 1 from public.research_finding_events e
  where e.vdc_id=v_finding.vdc_id and e.finding_id=v_finding.id
   and e.actor_user_id=v_actor and e.event_type='review_started') then
  raise exception using errcode='42501',message='VERIFIER_MUST_BE_INDEPENDENT_OF_REVIEWER';
 end if;
 update public.research_findings set status='verified',updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'verified',v_actor);
 return 'verified';
end;
$function$;

create or replace function public.research_approve_finding(p_finding_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if not public.has_vdc_permission('approve_research_findings',v_finding.vdc_id) then
  raise exception using errcode='42501',message='FINDING_APPROVAL_NOT_AUTHORISED';
 end if;
 if v_finding.status<>'verified' or v_finding.prepared_by=v_actor then
  raise exception using errcode='55000',message='INVALID_FINDING_APPROVAL';
 end if;
 if exists(select 1 from public.research_finding_events e
  where e.vdc_id=v_finding.vdc_id and e.finding_id=v_finding.id
   and e.actor_user_id=v_actor and e.event_type in ('review_started','verified')) then
  raise exception using errcode='42501',message='APPROVER_MUST_BE_INDEPENDENT';
 end if;
 update public.research_findings set status='approved',approved_by=v_actor,
  approved_at=now(),updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'approved',v_actor);
 return 'approved';
end;
$function$;

create or replace function public.research_review_finding_disclosure(p_finding_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if not public.has_vdc_permission('verify_research',v_finding.vdc_id)
   or v_finding.status<>'approved'
   or v_actor in (v_finding.prepared_by,v_finding.approved_by) then
  raise exception using errcode='42501',message='FINDING_DISCLOSURE_REVIEW_NOT_AUTHORISED';
 end if;
 update public.research_findings set disclosure_reviewed=true,
  disclosure_reviewed_by=v_actor,disclosure_reviewed_at=now(),updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'disclosure_reviewed',v_actor);
 return 'disclosure_reviewed';
end;
$function$;

create or replace function public.research_publish_finding(p_finding_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if not public.has_vdc_permission('publish_research_statistics',v_finding.vdc_id) then
  raise exception using errcode='42501',message='FINDING_PUBLICATION_NOT_AUTHORISED';
 end if;
 if v_finding.status<>'approved' or not v_finding.disclosure_reviewed
   or v_actor in (v_finding.prepared_by,v_finding.approved_by,v_finding.disclosure_reviewed_by) then
  raise exception using errcode='55000',message='FINDING_NOT_READY_FOR_PUBLICATION';
 end if;
 update public.research_findings set status='published',published_by=v_actor,
  published_at=now(),updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'published',v_actor);
 return 'published';
end;
$function$;

create or replace function public.research_reject_finding(p_finding_id uuid,p_reason text)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_finding public.research_findings%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null then
  raise exception using errcode='22023',message='REJECTION_REASON_REQUIRED';
 end if;
 select f.* into v_finding from public.research_findings f
 where f.id=p_finding_id for update;
 if not found then raise exception using errcode='P0002',message='FINDING_NOT_FOUND'; end if;
 if not public.has_vdc_permission('approve_research_findings',v_finding.vdc_id)
   or v_finding.status<>'verified'
   or v_actor=v_finding.prepared_by then
  raise exception using errcode='42501',message='FINDING_REJECTION_NOT_AUTHORISED';
 end if;
 if exists(select 1 from public.research_finding_events e
  where e.vdc_id=v_finding.vdc_id and e.finding_id=v_finding.id
   and e.actor_user_id=v_actor and e.event_type in ('review_started','verified')) then
  raise exception using errcode='42501',message='REJECTOR_MUST_BE_INDEPENDENT';
 end if;
 update public.research_findings set status='rejected',updated_at=now()
 where id=v_finding.id and vdc_id=v_finding.vdc_id;
 insert into public.research_finding_events(vdc_id,finding_id,event_type,reason,actor_user_id)
 values(v_finding.vdc_id,v_finding.id,'rejected',btrim(p_reason),v_actor);
 return 'rejected';
end;
$function$;

-- Aggregate snapshot validation: cells below the configured minimum are suppressed,
-- with both count and percentage withheld. Raw identifiers are prohibited.
create or replace function public.research_validate_aggregate_snapshot(p_snapshot_id uuid)
returns table(issue_code text,detail text)
language plpgsql
security definer
stable
set search_path = ''
as $function$
declare
 v_snapshot public.research_aggregate_snapshots%rowtype;
begin
 select s.* into v_snapshot from public.research_aggregate_snapshots s
 where s.id=p_snapshot_id;
 if not found then raise exception using errcode='P0002',message='AGGREGATE_SNAPSHOT_NOT_FOUND'; end if;
 if not (
  public.has_vdc_permission('manage_research',v_snapshot.vdc_id)
  or public.has_vdc_permission('verify_research',v_snapshot.vdc_id)
  or public.has_vdc_permission('approve_research_findings',v_snapshot.vdc_id)
  or public.has_vdc_permission('publish_research_statistics',v_snapshot.vdc_id)
  or public.has_vdc_permission('audit_research_history',v_snapshot.vdc_id)
 ) then
  raise exception using errcode='42501',message='AGGREGATE_VALIDATION_NOT_AUTHORISED';
 end if;
 if jsonb_typeof(v_snapshot.aggregate_data->'cells') is distinct from 'array' then
  return query select 'CELLS_ARRAY_REQUIRED'::text,'aggregate_data.cells must be an array'::text;
  return;
 end if;
 if jsonb_array_length(v_snapshot.aggregate_data->'cells')=0 then
  return query select 'CELLS_REQUIRED'::text,'At least one aggregate cell is required'::text;
  return;
 end if;
 if v_snapshot.denominator<v_snapshot.minimum_cell_size then
  return query select 'DENOMINATOR_BELOW_MINIMUM'::text,'The denominator is too small for publication'::text;
  return;
 end if;
 if v_snapshot.aggregate_data-'cells'<>'{}'::jsonb then
  return query select 'UNSUPPORTED_AGGREGATE_FIELDS'::text,'Only the validated cells array may be published'::text;
  return;
 end if;
 if v_snapshot.aggregate_data::text ~* '"(respondent_id|household_id|full_name|phone|email|exact_address)"[[:space:]]*:' then
  return query select 'IDENTIFIER_FIELD_PROHIBITED'::text,'Aggregate output must not contain direct respondent identifiers'::text;
 end if;
 if exists (
  select 1 from jsonb_array_elements(v_snapshot.aggregate_data->'cells') c(value)
  where jsonb_typeof(c.value) is distinct from 'object'
    or jsonb_typeof(c.value->'label') is distinct from 'string'
    or jsonb_typeof(c.value->'suppressed') is distinct from 'boolean'
    or not (c.value ? 'count')
    or (
     c.value->'suppressed'='true'::jsonb
     and c.value->'count' is distinct from 'null'::jsonb
    )
    or (c.value-'label'-'count'-'suppressed'-'percentage'<>'{}'::jsonb)
    or (
     c.value->'suppressed'='true'::jsonb
     and c.value ? 'percentage'
     and c.value->'percentage' is distinct from 'null'::jsonb
    )
    or (
     c.value->'suppressed'='false'::jsonb
     and case
      when jsonb_typeof(c.value->'count')='number' then
       (c.value->>'count')::numeric < v_snapshot.minimum_cell_size
       or (c.value->>'count')::numeric > v_snapshot.denominator
      else true
     end
    )
    or (
     c.value ? 'percentage'
     and c.value->'suppressed'='false'::jsonb
     and case
      when jsonb_typeof(c.value->'percentage')='number' then
       (c.value->>'percentage')::numeric<0
       or (c.value->>'percentage')::numeric>100
      else true
     end
    )
 ) then
  return query select 'SMALL_CELL_OR_INVALID_CELL'::text,
   'Every cell must include a label, count and suppression flag; counts below the minimum must hide both count and percentage'::text;
 end if;
end;
$function$;

create or replace function public.research_create_aggregate_snapshot(
 p_vdc_id uuid,p_study_id uuid,p_questionnaire_version_id uuid,
 p_snapshot_code text,p_period_start date,p_period_end date,
 p_methodology text,p_denominator integer,p_aggregate_data jsonb
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_id uuid;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_snapshot_code,'')),'') is null
   or nullif(btrim(coalesce(p_methodology,'')),'') is null
   or p_denominator<0 or p_aggregate_data is null
   or jsonb_typeof(p_aggregate_data) is distinct from 'object' then
  raise exception using errcode='22023',message='INVALID_AGGREGATE_SNAPSHOT_INPUT';
 end if;
 if not exists (
  select 1 from public.research_studies st
  join public.research_study_instruments si
   on si.study_id=st.id and si.vdc_id=st.vdc_id
  join public.research_questionnaire_versions qv
   on qv.vdc_id=st.vdc_id and qv.id=si.questionnaire_version_id
  where st.id=p_study_id and st.vdc_id=p_vdc_id
   and st.status in ('active','completed')
   and qv.id=p_questionnaire_version_id and qv.status='published'
 ) then
  raise exception using errcode='23503',message='PUBLISHED_STUDY_INSTRUMENT_REQUIRED';
 end if;
 insert into public.research_aggregate_snapshots(
  vdc_id,study_id,questionnaire_version_id,snapshot_code,period_start,period_end,
  methodology,denominator,aggregate_data,created_by
 ) values (
  p_vdc_id,p_study_id,p_questionnaire_version_id,btrim(p_snapshot_code),
  p_period_start,p_period_end,btrim(p_methodology),p_denominator,p_aggregate_data,v_actor
 ) returning id into v_id;
 insert into public.research_snapshot_events(vdc_id,snapshot_id,event_type,actor_user_id)
 values(p_vdc_id,v_id,'created',v_actor);
 return v_id;
end;
$function$;

create or replace function public.research_update_aggregate_snapshot(
 p_snapshot_id uuid,p_methodology text,p_denominator integer,p_aggregate_data jsonb
)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_snapshot public.research_aggregate_snapshots%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select s.* into v_snapshot from public.research_aggregate_snapshots s
 where s.id=p_snapshot_id for update;
 if not found then raise exception using errcode='P0002',message='AGGREGATE_SNAPSHOT_NOT_FOUND'; end if;
 if v_snapshot.created_by<>v_actor
   or not public.has_vdc_permission('manage_research',v_snapshot.vdc_id) then
  raise exception using errcode='42501',message='AGGREGATE_EDIT_NOT_AUTHORISED';
 end if;
 if v_snapshot.status not in ('draft','returned') then
  raise exception using errcode='55000',message='AGGREGATE_SNAPSHOT_LOCKED';
 end if;
 if nullif(btrim(coalesce(p_methodology,'')),'') is null
   or p_denominator<0 or p_aggregate_data is null
   or jsonb_typeof(p_aggregate_data) is distinct from 'object' then
  raise exception using errcode='22023',message='INVALID_AGGREGATE_SNAPSHOT_INPUT';
 end if;
 update public.research_aggregate_snapshots set
  methodology=btrim(p_methodology),denominator=p_denominator,aggregate_data=p_aggregate_data,
  status='draft',disclosure_reviewed=false,disclosure_reviewed_by=null,disclosure_reviewed_at=null,
  approved_by=null,approved_at=null,published_by=null,published_at=null
 where id=v_snapshot.id and vdc_id=v_snapshot.vdc_id;
 insert into public.research_snapshot_events(vdc_id,snapshot_id,event_type,actor_user_id)
 values(v_snapshot.vdc_id,v_snapshot.id,'updated',v_actor);
 return 'updated';
end;
$function$;

create or replace function public.research_review_snapshot_disclosure(p_snapshot_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_snapshot public.research_aggregate_snapshots%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select s.* into v_snapshot from public.research_aggregate_snapshots s
 where s.id=p_snapshot_id for update;
 if not found then raise exception using errcode='P0002',message='AGGREGATE_SNAPSHOT_NOT_FOUND'; end if;
 if not public.has_vdc_permission('verify_research',v_snapshot.vdc_id)
   or v_snapshot.status not in ('draft','returned')
   or v_snapshot.disclosure_reviewed
   or v_actor=v_snapshot.created_by then
  raise exception using errcode='42501',message='DISCLOSURE_REVIEW_NOT_AUTHORISED';
 end if;
 if exists(select 1 from public.research_validate_aggregate_snapshot(v_snapshot.id)) then
  raise exception using errcode='22023',message='AGGREGATE_DISCLOSURE_VALIDATION_FAILED';
 end if;
 update public.research_aggregate_snapshots set disclosure_reviewed=true,
  disclosure_reviewed_by=v_actor,disclosure_reviewed_at=now()
 where id=v_snapshot.id and vdc_id=v_snapshot.vdc_id;
 insert into public.research_snapshot_events(vdc_id,snapshot_id,event_type,actor_user_id)
 values(v_snapshot.vdc_id,v_snapshot.id,'disclosure_reviewed',v_actor);
 return 'disclosure_reviewed';
end;
$function$;

create or replace function public.research_approve_aggregate_snapshot(p_snapshot_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_snapshot public.research_aggregate_snapshots%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select s.* into v_snapshot from public.research_aggregate_snapshots s
 where s.id=p_snapshot_id for update;
 if not found then raise exception using errcode='P0002',message='AGGREGATE_SNAPSHOT_NOT_FOUND'; end if;
 if not public.has_vdc_permission('approve_research_findings',v_snapshot.vdc_id)
   or v_snapshot.status not in ('draft','returned')
   or not v_snapshot.disclosure_reviewed
   or v_actor in (v_snapshot.created_by,v_snapshot.disclosure_reviewed_by) then
  raise exception using errcode='42501',message='AGGREGATE_APPROVAL_NOT_AUTHORISED';
 end if;
 update public.research_aggregate_snapshots set status='approved',
  approved_by=v_actor,approved_at=now()
 where id=v_snapshot.id and vdc_id=v_snapshot.vdc_id;
 insert into public.research_snapshot_events(vdc_id,snapshot_id,event_type,actor_user_id)
 values(v_snapshot.vdc_id,v_snapshot.id,'approved',v_actor);
 return 'approved';
end;
$function$;

create or replace function public.research_publish_aggregate_snapshot(p_snapshot_id uuid)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_snapshot public.research_aggregate_snapshots%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 select s.* into v_snapshot from public.research_aggregate_snapshots s
 where s.id=p_snapshot_id for update;
 if not found then raise exception using errcode='P0002',message='AGGREGATE_SNAPSHOT_NOT_FOUND'; end if;
 if not public.has_vdc_permission('publish_research_statistics',v_snapshot.vdc_id)
   or v_snapshot.status<>'approved' or not v_snapshot.disclosure_reviewed
   or v_actor in (v_snapshot.created_by,v_snapshot.disclosure_reviewed_by,v_snapshot.approved_by) then
  raise exception using errcode='42501',message='AGGREGATE_PUBLICATION_NOT_AUTHORISED';
 end if;
 if exists(select 1 from public.research_validate_aggregate_snapshot(v_snapshot.id)) then
  raise exception using errcode='22023',message='AGGREGATE_DISCLOSURE_VALIDATION_FAILED';
 end if;
 update public.research_aggregate_snapshots set status='published',
  published_by=v_actor,published_at=now()
 where id=v_snapshot.id and vdc_id=v_snapshot.vdc_id;
 insert into public.research_snapshot_events(vdc_id,snapshot_id,event_type,actor_user_id)
 values(v_snapshot.vdc_id,v_snapshot.id,'published',v_actor);
 return 'published';
end;
$function$;

create or replace function public.research_return_aggregate_snapshot(p_snapshot_id uuid,p_reason text)
returns text
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_snapshot public.research_aggregate_snapshots%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if nullif(btrim(coalesce(p_reason,'')),'') is null then
  raise exception using errcode='22023',message='RETURN_REASON_REQUIRED';
 end if;
 select s.* into v_snapshot from public.research_aggregate_snapshots s
 where s.id=p_snapshot_id for update;
 if not found then raise exception using errcode='P0002',message='AGGREGATE_SNAPSHOT_NOT_FOUND'; end if;
 if not public.has_vdc_permission('verify_research',v_snapshot.vdc_id)
   or v_snapshot.status not in ('draft','returned')
   or v_snapshot.created_by=v_actor then
  raise exception using errcode='42501',message='AGGREGATE_RETURN_NOT_AUTHORISED';
 end if;
 update public.research_aggregate_snapshots set status='returned',
  disclosure_reviewed=false,disclosure_reviewed_by=null,disclosure_reviewed_at=null
 where id=v_snapshot.id and vdc_id=v_snapshot.vdc_id;
 insert into public.research_snapshot_events(vdc_id,snapshot_id,event_type,reason,actor_user_id)
 values(v_snapshot.vdc_id,v_snapshot.id,'returned',btrim(p_reason),v_actor);
 return 'returned';
end;
$function$;

-- Store sensitive answers as client-side encrypted ciphertext only.
-- The encryption key is never stored in this database.
create or replace function public.research_save_sensitive_response(
 p_interview_id uuid,
 p_question_id uuid,
 p_ciphertext_base64 text,
 p_key_version text,
 p_consent_purpose text,
 p_consent_scope text,
 p_consent_confirmed boolean
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_interview public.research_interviews%rowtype;
 v_ciphertext bytea;
 v_response_id uuid;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if p_consent_confirmed is distinct from true
   or nullif(btrim(coalesce(p_consent_purpose,'')),'') is null
   or nullif(btrim(coalesce(p_consent_scope,'')),'') is null then
  raise exception using errcode='22023',message='SPECIFIC_SENSITIVE_DATA_CONSENT_REQUIRED';
 end if;
 if nullif(btrim(coalesce(p_key_version,'')),'') is null
   or p_ciphertext_base64 is null
   or p_ciphertext_base64 !~ '^[A-Za-z0-9+/]+={0,2} the functions still perform
-- explicit permission and ownership checks for every request.
revoke execute on function public.research_create_interview(uuid,uuid,uuid,uuid,text,text[],uuid,boolean,text) from public, anon;
revoke execute on function public.research_save_response_batch(uuid,integer,uuid,jsonb) from public, anon;
revoke execute on function public.research_submit_interview(uuid,integer) from public, anon;
revoke execute on function public.research_start_review(uuid) from public, anon;
revoke execute on function public.research_return_interview(uuid,text) from public, anon;
revoke execute on function public.research_verify_interview(uuid) from public, anon;
revoke execute on function public.research_save_sensitive_response(uuid,uuid,text,text,text,text,boolean) from public, anon;
revoke execute on function public.research_read_sensitive_response(uuid,text) from public, anon;

grant execute on function public.research_create_interview(uuid,uuid,uuid,uuid,text,text[],uuid,boolean,text) to authenticated;
grant execute on function public.research_save_response_batch(uuid,integer,uuid,jsonb) to authenticated;
grant execute on function public.research_submit_interview(uuid,integer) to authenticated;
grant execute on function public.research_start_review(uuid) to authenticated;
grant execute on function public.research_return_interview(uuid,text) to authenticated;
grant execute on function public.research_verify_interview(uuid) to authenticated;
grant execute on function public.research_save_sensitive_response(uuid,uuid,text,text,text,text,boolean) to authenticated;
grant execute on function public.research_read_sensitive_response(uuid,text) to authenticated;

commit;

-- REQUIRED HARDENING / TEST GATES BEFORE THIS CAN BECOME A MIGRATION:
-- 1. Evaluate conditional question rules server-side; the submission check above
--    intentionally does not yet implement the full branching evaluator.
-- 2. Add a protected sensitive-response table and dedicated consent-aware RPCs.
--    This general response RPC explicitly rejects sensitive questions.
-- 3. Add study withdrawal, consent withdrawal and retention/anonymisation RPCs.
-- 4. Add finding creation/review/verification/approval and snapshot approval/publish RPCs.
-- 5. Add append-only triggers and immutable questionnaire-version triggers.
-- 6. Add response-batch idempotency keys and conflict-safe sync semantics.
-- 7. Test self-review, self-verification, cross-VDC IDs, inactive assignments,
--    stale revisions, duplicate submission IDs, and all permission-denial paths.
-- 8. Verify actual table/column grants, sequence privileges, function owner,
--    RLS behaviour and Data API exposure in an isolated test branch.
-- 9. Do not assign any of the new permission codes to roles without separate approval.
 then
  raise exception using errcode='22023',message='INVALID_ENCRYPTED_PAYLOAD';
 end if;
 v_ciphertext := decode(p_ciphertext_base64,'base64');
 if octet_length(v_ciphertext)<32 then
  raise exception using errcode='22023',message='ENCRYPTED_PAYLOAD_TOO_SHORT';
 end if;

 select i.* into v_interview
 from public.research_interviews i
 where i.id=p_interview_id
 for update;
 if not found then raise exception using errcode='P0002',message='INTERVIEW_NOT_FOUND'; end if;
 if v_interview.enumerator_user_id<>v_actor
   or not public.has_vdc_permission('collect_research',v_interview.vdc_id) then
  raise exception using errcode='42501',message='INTERVIEW_NOT_ASSIGNED_TO_ACTOR';
 end if;
 if v_interview.status not in ('draft','returned') then
  raise exception using errcode='55000',message='INTERVIEW_IS_LOCKED';
 end if;
 if not exists (
  select 1 from public.research_questions q
  where q.id=p_question_id and q.vdc_id=v_interview.vdc_id
   and q.questionnaire_version_id=v_interview.questionnaire_version_id
   and q.is_sensitive=true
 ) then
  raise exception using errcode='22023',message='SENSITIVE_QUESTION_REQUIRED';
 end if;
 if not public.research_question_is_visible(v_interview.id,p_question_id) then
  raise exception using errcode='22023',message='SENSITIVE_QUESTION_NOT_VISIBLE_IN_ACTIVE_ROUTE';
 end if;
 if not exists (
  select 1 from public.research_assignments a
  join public.research_studies st on st.id=a.study_id and st.vdc_id=a.vdc_id
  where a.id=v_interview.assignment_id and a.vdc_id=v_interview.vdc_id
   and a.study_id=v_interview.study_id and a.assigned_to=v_actor
   and a.status='active' and st.status='active'
   and (a.starts_at is null or a.starts_at<=now())
   and (a.ends_at is null or a.ends_at>=now())
 ) then
  raise exception using errcode='42501',message='ACTIVE_ASSIGNMENT_REQUIRED';
 end if;

 insert into public.research_sensitive_responses(
  vdc_id,interview_id,questionnaire_version_id,question_id,
  ciphertext,encryption_algorithm,key_version,consent_purpose,
  consent_scope,consent_confirmed,consent_confirmed_at,captured_by,captured_at
 ) values (
  v_interview.vdc_id,v_interview.id,v_interview.questionnaire_version_id,p_question_id,
  v_ciphertext,'AES-256-GCM',btrim(p_key_version),btrim(p_consent_purpose),
  btrim(p_consent_scope),true,now(),v_actor,now()
 )
 on conflict (interview_id,question_id) do update
 set ciphertext=excluded.ciphertext,
     encryption_algorithm=excluded.encryption_algorithm,
     key_version=excluded.key_version,
     consent_purpose=excluded.consent_purpose,
     consent_scope=excluded.consent_scope,
     consent_confirmed=true,
     consent_confirmed_at=now(),
     captured_by=v_actor,
     captured_at=now()
 where public.research_sensitive_responses.captured_by=v_actor
 returning id into v_response_id;

 if v_response_id is null then
  raise exception using errcode='42501',message='SENSITIVE_RESPONSE_UPDATE_NOT_AUTHORISED';
 end if;

 update public.research_interviews
 set revision_number=revision_number+1,updated_at=now()
 where id=v_interview.id and vdc_id=v_interview.vdc_id;
 return v_response_id;
end;
$function$;

-- Restricted reads require a documented purpose and create an access audit event
-- in the same transaction before ciphertext is returned to the authorised client.
create or replace function public.research_read_sensitive_response(
 p_sensitive_response_id uuid,
 p_access_purpose text
)
returns table(
 ciphertext_base64 text,
 encryption_algorithm text,
 key_version text,
 consent_purpose text,
 consent_scope text
)
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_response public.research_sensitive_responses%rowtype;
begin
 if v_actor is null then raise exception using errcode='28000',message='AUTH_REQUIRED'; end if;
 if nullif(btrim(coalesce(p_access_purpose,'')),'') is null then
  raise exception using errcode='22023',message='ACCESS_PURPOSE_REQUIRED';
 end if;

 select sr.* into v_response
 from public.research_sensitive_responses sr
 where sr.id=p_sensitive_response_id
 for share;
 if not found then raise exception using errcode='P0002',message='SENSITIVE_RESPONSE_NOT_FOUND'; end if;
 if not public.has_vdc_permission('view_restricted_research',v_response.vdc_id) then
  raise exception using errcode='42501',message='RESTRICTED_RESEARCH_ACCESS_DENIED';
 end if;
 if not exists (
  select 1 from public.research_interviews i
  where i.id=v_response.interview_id and i.vdc_id=v_response.vdc_id
   and i.status<>'withdrawn'
 ) then
  raise exception using errcode='55000',message='INTERVIEW_NOT_AVAILABLE';
 end if;

 insert into public.research_access_events(
  vdc_id,actor_user_id,action,target_table,target_record_id,purpose
 ) values (
  v_response.vdc_id,v_actor,'view_sensitive_response',
  'research_sensitive_responses',v_response.id,btrim(p_access_purpose)
 );

 return query select encode(v_response.ciphertext,'base64'),
  v_response.encryption_algorithm,v_response.key_version,
  v_response.consent_purpose,v_response.consent_scope;
end;
$function$;

revoke execute on function public.research_rule_matches(uuid,uuid,text,jsonb) from public, anon;
revoke execute on function public.research_question_is_visible(uuid,uuid) from public, anon;
revoke execute on function public.research_question_is_required_visible(uuid,uuid) from public, anon;
revoke execute on function public.research_get_question_states(uuid) from public, anon;
grant execute on function public.research_get_question_states(uuid) to authenticated;

revoke execute on function public.research_validate_questionnaire_version(uuid) from public, anon;
revoke execute on function public.research_publish_questionnaire_version(uuid) from public, anon;
grant execute on function public.research_validate_questionnaire_version(uuid) to authenticated;
grant execute on function public.research_publish_questionnaire_version(uuid) to authenticated;

revoke execute on function public.research_create_finding(uuid,text,text,text,text) from public, anon;
grant execute on function public.research_create_finding(uuid,text,text,text,text) to authenticated;
revoke execute on function public.research_update_finding(uuid,text,text,text,text) from public, anon;
grant execute on function public.research_update_finding(uuid,text,text,text,text) to authenticated;
revoke execute on function public.research_submit_finding(uuid) from public, anon;
grant execute on function public.research_submit_finding(uuid) to authenticated;
revoke execute on function public.research_start_finding_review(uuid) from public, anon;
grant execute on function public.research_start_finding_review(uuid) to authenticated;
revoke execute on function public.research_return_finding(uuid,text) from public, anon;
grant execute on function public.research_return_finding(uuid,text) to authenticated;
revoke execute on function public.research_verify_finding(uuid) from public, anon;
grant execute on function public.research_verify_finding(uuid) to authenticated;
revoke execute on function public.research_approve_finding(uuid) from public, anon;
grant execute on function public.research_approve_finding(uuid) to authenticated;
revoke execute on function public.research_review_finding_disclosure(uuid) from public, anon;
grant execute on function public.research_review_finding_disclosure(uuid) to authenticated;
revoke execute on function public.research_publish_finding(uuid) from public, anon;
grant execute on function public.research_publish_finding(uuid) to authenticated;
revoke execute on function public.research_reject_finding(uuid,text) from public, anon;
grant execute on function public.research_reject_finding(uuid,text) to authenticated;

revoke execute on function public.research_validate_aggregate_snapshot(uuid) from public, anon;
grant execute on function public.research_validate_aggregate_snapshot(uuid) to authenticated;
revoke execute on function public.research_create_aggregate_snapshot(uuid,uuid,uuid,text,date,date,text,integer,jsonb) from public, anon;
grant execute on function public.research_create_aggregate_snapshot(uuid,uuid,uuid,text,date,date,text,integer,jsonb) to authenticated;
revoke execute on function public.research_update_aggregate_snapshot(uuid,text,integer,jsonb) from public, anon;
grant execute on function public.research_update_aggregate_snapshot(uuid,text,integer,jsonb) to authenticated;
revoke execute on function public.research_review_snapshot_disclosure(uuid) from public, anon;
grant execute on function public.research_review_snapshot_disclosure(uuid) to authenticated;
revoke execute on function public.research_approve_aggregate_snapshot(uuid) from public, anon;
grant execute on function public.research_approve_aggregate_snapshot(uuid) to authenticated;
revoke execute on function public.research_publish_aggregate_snapshot(uuid) from public, anon;
grant execute on function public.research_publish_aggregate_snapshot(uuid) to authenticated;
revoke execute on function public.research_return_aggregate_snapshot(uuid,text) from public, anon;
grant execute on function public.research_return_aggregate_snapshot(uuid,text) to authenticated;

-- Restrict all workflow RPCs to authenticated callers; the functions still perform
-- explicit permission and ownership checks for every request.
revoke execute on function public.research_create_interview(uuid,uuid,uuid,uuid,text,text[],uuid,boolean,text) from public, anon;
revoke execute on function public.research_save_response_batch(uuid,integer,uuid,jsonb) from public, anon;
revoke execute on function public.research_submit_interview(uuid,integer) from public, anon;
revoke execute on function public.research_start_review(uuid) from public, anon;
revoke execute on function public.research_return_interview(uuid,text) from public, anon;
revoke execute on function public.research_verify_interview(uuid) from public, anon;

grant execute on function public.research_create_interview(uuid,uuid,uuid,uuid,text,text[],uuid,boolean,text) to authenticated;
grant execute on function public.research_save_response_batch(uuid,integer,uuid,jsonb) to authenticated;
grant execute on function public.research_submit_interview(uuid,integer) to authenticated;
grant execute on function public.research_start_review(uuid) to authenticated;
grant execute on function public.research_return_interview(uuid,text) to authenticated;
grant execute on function public.research_verify_interview(uuid) to authenticated;

commit;

-- REQUIRED HARDENING / TEST GATES BEFORE THIS CAN BECOME A MIGRATION:
-- 1. Evaluate conditional question rules server-side; the submission check above
--    intentionally does not yet implement the full branching evaluator.
-- 2. Add a protected sensitive-response table and dedicated consent-aware RPCs.
--    This general response RPC explicitly rejects sensitive questions.
-- 3. Add study withdrawal, consent withdrawal and retention/anonymisation RPCs.
-- 4. Add finding creation/review/verification/approval and snapshot approval/publish RPCs.
-- 5. Add append-only triggers and immutable questionnaire-version triggers.
-- 6. Add response-batch idempotency keys and conflict-safe sync semantics.
-- 7. Test self-review, self-verification, cross-VDC IDs, inactive assignments,
--    stale revisions, duplicate submission IDs, and all permission-denial paths.
-- 8. Verify actual table/column grants, sequence privileges, function owner,
--    RLS behaviour and Data API exposure in an isolated test branch.
-- 9. Do not assign any of the new permission codes to roles without separate approval.
