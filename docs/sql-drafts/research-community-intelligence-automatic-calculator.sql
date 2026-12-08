-- DRAFT ONLY — automatic aggregate calculator.
-- This is an additive SQL design artifact, not a Supabase migration.
-- Requires the base research schema/RPC drafts and the question eligibility
-- ledger patch to have been reviewed and applied in the same isolated test DB.

begin;

create or replace function public.research_calculate_aggregate_snapshot(
 p_vdc_id uuid,
 p_study_id uuid,
 p_questionnaire_version_id uuid,
 p_snapshot_code text,
 p_period_start date default null,
 p_period_end date default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := (select auth.uid());
 v_question public.research_questions%rowtype;
 v_snapshot_id uuid;
 v_interview_count integer := 0;
 v_revision_watermark integer := 0;
 v_source_fingerprint text;
 v_questions jsonb := '[]'::jsonb;
 v_results jsonb;
 v_eligible_n integer;
 v_valid_n integer;
 v_missing_n integer;
 v_not_applicable_n integer;
 v_dont_know_n integer;
 v_prefer_not_n integer;
 v_numeric_mean numeric;
 v_numeric_median numeric;
 v_numeric_min numeric;
 v_numeric_max numeric;
 v_numeric_q1 numeric;
 v_numeric_q3 numeric;
 v_date_min date;
 v_date_max date;
 v_methodology text :=
  'Automatically calculated from verified interviews only. Eligibility is read from the server-captured question eligibility ledger at the interview current revision. Sensitive questions and responses are excluded. Draft snapshot requires independent disclosure review, approval and publication.';
begin
 if v_actor is null then
  raise exception using errcode='28000',message='AUTH_REQUIRED';
 end if;
 if not public.research_has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if nullif(btrim(coalesce(p_snapshot_code,'')),'') is null then
  raise exception using errcode='22023',message='SNAPSHOT_CODE_REQUIRED';
 end if;
 if p_period_start is not null and p_period_end is not null
   and p_period_end<p_period_start then
  raise exception using errcode='22023',message='INVALID_CALCULATION_PERIOD';
 end if;
 if not exists (
  select 1
  from public.research_studies st
  join public.research_study_instruments si
   on si.study_id=st.id and si.vdc_id=st.vdc_id
  join public.research_questionnaire_versions qv
   on qv.id=si.questionnaire_version_id and qv.vdc_id=st.vdc_id
  where st.id=p_study_id and st.vdc_id=p_vdc_id
   and st.status in ('active','completed')
   and qv.id=p_questionnaire_version_id and qv.status='published'
 ) then
  raise exception using errcode='23503',message='PUBLISHED_STUDY_INSTRUMENT_REQUIRED';
 end if;

 select count(*),coalesce(max(i.revision_number),0),
  md5(coalesce(string_agg(i.id::text || ':' || i.revision_number::text,'|' order by i.id),''))
 into v_interview_count,v_revision_watermark,v_source_fingerprint
 from public.research_interviews i
 where i.vdc_id=p_vdc_id and i.study_id=p_study_id
  and i.questionnaire_version_id=p_questionnaire_version_id
  and i.status='verified'
  and (p_period_start is null or i.submitted_at::date>=p_period_start)
  and (p_period_end is null or i.submitted_at::date<=p_period_end);

 for v_question in
  select q.*
  from public.research_questions q
  where q.vdc_id=p_vdc_id
   and q.questionnaire_version_id=p_questionnaire_version_id
   and q.storage_classification='aggregate_safe'
   and q.response_type<>'none'
  order by q.display_order,q.question_code
 loop
  select
   count(*)::integer,
   count(*) filter (where r.answer_status='answered')::integer,
   count(*) filter (where r.answer_status='not_applicable')::integer,
   count(*) filter (where r.answer_status='dont_know')::integer,
   count(*) filter (where r.answer_status='prefer_not_to_answer')::integer
  into v_eligible_n,v_valid_n,v_not_applicable_n,v_dont_know_n,v_prefer_not_n
  from public.research_question_exposures e
  join public.research_interviews i
   on i.id=e.interview_id and i.vdc_id=e.vdc_id
  left join public.research_responses r
   on r.interview_id=i.id and r.vdc_id=i.vdc_id
   and r.question_id=e.question_id
   and r.questionnaire_version_id=e.questionnaire_version_id
  where e.vdc_id=p_vdc_id
   and e.questionnaire_version_id=p_questionnaire_version_id
   and e.question_id=v_question.id
   and e.eligibility_status='eligible'
   and e.interview_revision_number=i.revision_number
   and i.study_id=p_study_id and i.status='verified'
   and (p_period_start is null or i.submitted_at::date>=p_period_start)
   and (p_period_end is null or i.submitted_at::date<=p_period_end);

  v_missing_n := greatest(v_eligible_n-v_valid_n-v_not_applicable_n-v_dont_know_n-v_prefer_not_n,0);
  v_results := null;

  if v_question.response_type='single_choice' then
   select coalesce(jsonb_agg(jsonb_build_object(
    'option_code',o.option_code,
    'option_label',o.option_label,
    'count',coalesce(c.option_count,0),
    'pct_of_valid',case when v_valid_n=0 then null else coalesce(c.option_count,0)::numeric/v_valid_n*100 end,
    'pct_of_eligible',case when v_eligible_n=0 then null else coalesce(c.option_count,0)::numeric/v_eligible_n*100 end
   ) order by o.display_order,o.option_code),'[]'::jsonb)
   into v_results
   from public.research_question_options o
   left join lateral (
    select count(*)::integer as option_count
    from public.research_responses r
    join public.research_interviews i
     on i.id=r.interview_id and i.vdc_id=r.vdc_id
    join public.research_question_exposures e
     on e.interview_id=i.id and e.vdc_id=i.vdc_id
      and e.question_id=r.question_id
      and e.questionnaire_version_id=r.questionnaire_version_id
      and e.interview_revision_number=i.revision_number
      and e.eligibility_status='eligible'
    where r.vdc_id=p_vdc_id and r.questionnaire_version_id=p_questionnaire_version_id
     and r.question_id=v_question.id and r.answer_status='answered'
     and jsonb_typeof(r.answer_value)='string'
     and r.answer_value #>> '{}'=o.option_code
     and i.study_id=p_study_id and i.status='verified'
     and (p_period_start is null or i.submitted_at::date>=p_period_start)
     and (p_period_end is null or i.submitted_at::date<=p_period_end)
   ) c on true
   where o.vdc_id=p_vdc_id and o.questionnaire_version_id=p_questionnaire_version_id
    and o.question_id=v_question.id and o.is_active;
  elsif v_question.response_type='multiple_choice' then
   select coalesce(jsonb_agg(jsonb_build_object(
    'option_code',o.option_code,
    'option_label',o.option_label,
    'selection_count',coalesce(c.selection_count,0),
    'respondent_count',coalesce(c.respondent_count,0),
    'pct_of_valid_respondents',case when v_valid_n=0 then null else coalesce(c.respondent_count,0)::numeric/v_valid_n*100 end,
    'pct_of_eligible',case when v_eligible_n=0 then null else coalesce(c.respondent_count,0)::numeric/v_eligible_n*100 end
   ) order by o.display_order,o.option_code),'[]'::jsonb)
   into v_results
   from public.research_question_options o
   left join lateral (
    select count(*)::integer as selection_count,
     count(distinct r.interview_id)::integer as respondent_count
    from public.research_responses r
    join public.research_interviews i
     on i.id=r.interview_id and i.vdc_id=r.vdc_id
    join public.research_question_exposures e
     on e.interview_id=i.id and e.vdc_id=i.vdc_id
      and e.question_id=r.question_id
      and e.questionnaire_version_id=r.questionnaire_version_id
      and e.interview_revision_number=i.revision_number
      and e.eligibility_status='eligible'
    cross join lateral jsonb_array_elements_text(
     case when jsonb_typeof(r.answer_value)='array' then r.answer_value else '[]'::jsonb end
    ) selected(option_code)
    where r.vdc_id=p_vdc_id and r.questionnaire_version_id=p_questionnaire_version_id
     and r.question_id=v_question.id and r.answer_status='answered'
     and selected.option_code=o.option_code
     and i.study_id=p_study_id and i.status='verified'
     and (p_period_start is null or i.submitted_at::date>=p_period_start)
     and (p_period_end is null or i.submitted_at::date<=p_period_end)
   ) c on true
   where o.vdc_id=p_vdc_id and o.questionnaire_version_id=p_questionnaire_version_id
    and o.question_id=v_question.id and o.is_active;
  elsif v_question.response_type='boolean' then
   select jsonb_build_object(
    'yes_count',count(*) filter (where r.answer_value='true'::jsonb),
    'no_count',count(*) filter (where r.answer_value='false'::jsonb)
   ) into v_results
   from public.research_responses r
   join public.research_interviews i
    on i.id=r.interview_id and i.vdc_id=r.vdc_id
   join public.research_question_exposures e
    on e.interview_id=i.id and e.vdc_id=i.vdc_id
     and e.question_id=r.question_id
     and e.questionnaire_version_id=r.questionnaire_version_id
     and e.interview_revision_number=i.revision_number
     and e.eligibility_status='eligible'
   where r.vdc_id=p_vdc_id and r.questionnaire_version_id=p_questionnaire_version_id
    and r.question_id=v_question.id and r.answer_status='answered'
    and jsonb_typeof(r.answer_value)='boolean'
    and i.study_id=p_study_id and i.status='verified'
    and (p_period_start is null or i.submitted_at::date>=p_period_start)
    and (p_period_end is null or i.submitted_at::date<=p_period_end);
  elsif v_question.response_type in ('integer','decimal') then
   select count(*)::integer,avg((r.answer_value #>> '{}')::numeric),
    percentile_cont(0.5) within group (order by (r.answer_value #>> '{}')::numeric),
    min((r.answer_value #>> '{}')::numeric),max((r.answer_value #>> '{}')::numeric),
    percentile_cont(0.25) within group (order by (r.answer_value #>> '{}')::numeric),
    percentile_cont(0.75) within group (order by (r.answer_value #>> '{}')::numeric)
   into v_valid_n,v_numeric_mean,v_numeric_median,v_numeric_min,v_numeric_max,v_numeric_q1,v_numeric_q3
   from public.research_responses r
   join public.research_interviews i
    on i.id=r.interview_id and i.vdc_id=r.vdc_id
   join public.research_question_exposures e
    on e.interview_id=i.id and e.vdc_id=i.vdc_id
     and e.question_id=r.question_id
     and e.questionnaire_version_id=r.questionnaire_version_id
     and e.interview_revision_number=i.revision_number
     and e.eligibility_status='eligible'
   where r.vdc_id=p_vdc_id and r.questionnaire_version_id=p_questionnaire_version_id
    and r.question_id=v_question.id and r.answer_status='answered'
    and jsonb_typeof(r.answer_value)='number'
    and i.study_id=p_study_id and i.status='verified'
    and (p_period_start is null or i.submitted_at::date>=p_period_start)
    and (p_period_end is null or i.submitted_at::date<=p_period_end);

   v_missing_n := greatest(v_eligible_n-v_valid_n-v_not_applicable_n-v_dont_know_n-v_prefer_not_n,0);
   v_results := jsonb_build_object(
    'mean',v_numeric_mean,'median',v_numeric_median,'min',v_numeric_min,
    'max',v_numeric_max,'q1',v_numeric_q1,'q3',v_numeric_q3,
    'valid_numeric_n',v_valid_n
   );
  elsif v_question.response_type='date' then
   select count(*)::integer,min((r.answer_value #>> '{}')::date),max((r.answer_value #>> '{}')::date)
   into v_valid_n,v_date_min,v_date_max
   from public.research_responses r
   join public.research_interviews i
    on i.id=r.interview_id and i.vdc_id=r.vdc_id
   join public.research_question_exposures e
    on e.interview_id=i.id and e.vdc_id=i.vdc_id
     and e.question_id=r.question_id
     and e.questionnaire_version_id=r.questionnaire_version_id
     and e.interview_revision_number=i.revision_number
     and e.eligibility_status='eligible'
   where r.vdc_id=p_vdc_id and r.questionnaire_version_id=p_questionnaire_version_id
    and r.question_id=v_question.id and r.answer_status='answered'
    and jsonb_typeof(r.answer_value)='string'
    and (r.answer_value #>> '{}') ~ '^\\d{4}-\\d{2}-\\d{2}$'
    and i.study_id=p_study_id and i.status='verified'
    and (p_period_start is null or i.submitted_at::date>=p_period_start)
    and (p_period_end is null or i.submitted_at::date<=p_period_end);
   v_results := jsonb_build_object('date_min',v_date_min,'date_max',v_date_max,'valid_date_n',v_valid_n);
  else
   -- Free text and location values are never included in calculated output.
   v_results := null;
  end if;

  v_questions := v_questions || jsonb_build_array(jsonb_build_object(
   'question_code',v_question.question_code,
   'response_type',v_question.response_type,
   'unit','verified_interviews',
   'eligible_n',v_eligible_n,
   'valid_n',v_valid_n,
   'missing_n',v_missing_n,
   'not_applicable_n',v_not_applicable_n,
   'dont_know_n',v_dont_know_n,
   'prefer_not_to_answer_n',v_prefer_not_n,
   'multiple_response',v_question.response_type='multiple_choice',
   'results',v_results
  ));
 end loop;

 v_snapshot_id := public.research_create_aggregate_snapshot(
  p_vdc_id,p_study_id,p_questionnaire_version_id,p_snapshot_code,
  p_period_start,p_period_end,v_methodology,v_interview_count,
  jsonb_build_object(
   'source_status','verified_interviews',
   'source_interview_count',v_interview_count,
   'source_revision_watermark',v_revision_watermark,
   'source_data_fingerprint',v_source_fingerprint,
   'calculation_version','1.0',
   'period',jsonb_build_object('start',p_period_start,'end',p_period_end),
   'questions',v_questions
  )
 );
 return v_snapshot_id;
end;
$function$;

revoke execute on function public.research_calculate_aggregate_snapshot(uuid,uuid,uuid,text,date,date)
 from public, anon;
grant execute on function public.research_calculate_aggregate_snapshot(uuid,uuid,uuid,text,date,date)
 to authenticated;

commit;
