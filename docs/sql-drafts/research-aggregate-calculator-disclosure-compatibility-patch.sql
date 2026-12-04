-- Draft-only compatibility and disclosure-suppression patch.
-- This reconciles the automatic calculator's aggregate_data.questions format
-- with the disclosure validator. It does not publish or approve snapshots.
-- Apply only in the isolated local test stack until separately reviewed.

begin;

create or replace function public.research_suppress_calculated_aggregate_data(
  p_aggregate_data jsonb,
  p_minimum_cell_size smallint
)
returns jsonb
language plpgsql
immutable
set search_path = ''
as $function$
declare
  v_question jsonb;
  v_questions jsonb := '[]'::jsonb;
  v_results jsonb;
  v_new_results jsonb;
  v_item jsonb;
  v_new_item jsonb;
  v_key text;
  v_count numeric;
  v_question_suppressed boolean;
  v_result_suppressed boolean;
  v_type text;
begin
  if jsonb_typeof(p_aggregate_data->'questions') is distinct from 'array' then
    return p_aggregate_data;
  end if;

  for v_question in
    select value from jsonb_array_elements(p_aggregate_data->'questions') as q(value)
  loop
    v_type := v_question->>'response_type';
    v_question_suppressed := false;

    foreach v_key in array array[
      'eligible_n','valid_n','missing_n','not_applicable_n',
      'dont_know_n','prefer_not_to_answer_n'
    ]
    loop
      if jsonb_typeof(v_question->v_key)='number' then
        v_count := (v_question->>v_key)::numeric;
        if v_count>0 and v_count<coalesce(p_minimum_cell_size,5) then
          v_question_suppressed := true;
        end if;
      end if;
    end loop;

    if v_question_suppressed then
      v_question := jsonb_set(v_question,'{counts_suppressed}','true'::jsonb,true);
      foreach v_key in array array[
        'eligible_n','valid_n','missing_n','not_applicable_n',
        'dont_know_n','prefer_not_to_answer_n'
      ]
      loop
        v_question := jsonb_set(v_question,array[v_key],'null'::jsonb,true);
      end loop;
    else
      v_question := jsonb_set(v_question,'{counts_suppressed}','false'::jsonb,true);
    end if;

    v_results := v_question->'results';
    v_result_suppressed := v_question_suppressed;

    if jsonb_typeof(v_results)='array' then
      for v_item in select value from jsonb_array_elements(v_results) as x(value)
      loop
        foreach v_key in array array['count','respondent_count']
        loop
          if jsonb_typeof(v_item->v_key)='number' then
            v_count := (v_item->>v_key)::numeric;
            if v_count>0 and v_count<coalesce(p_minimum_cell_size,5) then
              v_result_suppressed := true;
            end if;
          end if;
        end loop;
      end loop;

      v_new_results := '[]'::jsonb;
      for v_item in select value from jsonb_array_elements(v_results) as x(value)
      loop
        v_new_item := jsonb_set(v_item,'{suppressed}',to_jsonb(v_result_suppressed),true);
        if v_result_suppressed then
          foreach v_key in array array[
            'count','selection_count','respondent_count',
            'pct_of_valid','pct_of_eligible','pct_of_valid_respondents'
          ]
          loop
            if v_new_item ? v_key then
              v_new_item := jsonb_set(v_new_item,array[v_key],'null'::jsonb,true);
            end if;
          end loop;
        end if;
        v_new_results := v_new_results || jsonb_build_array(v_new_item);
      end loop;
      v_results := v_new_results;

    elsif jsonb_typeof(v_results)='object' then
      if v_type='boolean' then
        foreach v_key in array array['yes_count','no_count']
        loop
          if jsonb_typeof(v_results->v_key)='number' then
            v_count := (v_results->>v_key)::numeric;
            if v_count>0 and v_count<coalesce(p_minimum_cell_size,5) then
              v_result_suppressed := true;
            end if;
          end if;
        end loop;
      elsif v_type in ('integer','decimal') then
        if jsonb_typeof(v_results->'valid_numeric_n')='number' then
          v_count := (v_results->>'valid_numeric_n')::numeric;
          if v_count>0 and v_count<coalesce(p_minimum_cell_size,5) then
            v_result_suppressed := true;
          end if;
        end if;
      elsif v_type='date' then
        if jsonb_typeof(v_results->'valid_date_n')='number' then
          v_count := (v_results->>'valid_date_n')::numeric;
          if v_count>0 and v_count<coalesce(p_minimum_cell_size,5) then
            v_result_suppressed := true;
          end if;
        end if;
      end if;

      v_results := jsonb_set(v_results,'{suppressed}',to_jsonb(v_result_suppressed),true);
      if v_result_suppressed then
        foreach v_key in array array[
          'yes_count','no_count','mean','median','min','max','q1','q3',
          'valid_numeric_n','date_min','date_max','valid_date_n'
        ]
        loop
          if v_results ? v_key then
            v_results := jsonb_set(v_results,array[v_key],'null'::jsonb,true);
          end if;
        end loop;
      end if;
    end if;

    v_question := jsonb_set(v_question,'{results}',coalesce(v_results,'null'::jsonb),true);
    v_questions := v_questions || jsonb_build_array(v_question);
  end loop;

  return jsonb_set(p_aggregate_data,'{questions}',v_questions,true);
end;
$function$;

revoke all on function public.research_suppress_calculated_aggregate_data(jsonb,smallint)
  from public, anon, authenticated;

create or replace function public.research_suppress_snapshot_before_write()
returns trigger
language plpgsql
set search_path = ''
as $function$
begin
  new.aggregate_data := public.research_suppress_calculated_aggregate_data(
    new.aggregate_data,new.minimum_cell_size
  );
  return new;
end;
$function$;

revoke all on function public.research_suppress_snapshot_before_write()
  from public, anon, authenticated;

drop trigger if exists research_aggregate_small_cell_suppression
  on public.research_aggregate_snapshots;
create trigger research_aggregate_small_cell_suppression
before insert or update of aggregate_data,minimum_cell_size
on public.research_aggregate_snapshots
for each row execute function public.research_suppress_snapshot_before_write();

create or replace function public.research_validate_aggregate_snapshot(p_snapshot_id uuid)
returns table(issue_code text,detail text)
language plpgsql
security definer
stable
set search_path = ''
as $function$
declare
  v_snapshot public.research_aggregate_snapshots%rowtype;
  v_question jsonb;
  v_item jsonb;
  v_question_def public.research_questions%rowtype;
  v_key text;
  v_count numeric;
  v_suppressed boolean;
  v_any_suppressed boolean;
  v_all_suppressed boolean;
  v_type text;
  v_code text;
begin
  select s.* into v_snapshot
  from public.research_aggregate_snapshots s
  where s.id=p_snapshot_id;
  if not found then
    raise exception using errcode='P0002',message='AGGREGATE_SNAPSHOT_NOT_FOUND';
  end if;

  if not (
    public.has_vdc_permission('manage_research',v_snapshot.vdc_id)
    or public.has_vdc_permission('verify_research',v_snapshot.vdc_id)
    or public.has_vdc_permission('approve_research_findings',v_snapshot.vdc_id)
    or public.has_vdc_permission('publish_research_statistics',v_snapshot.vdc_id)
    or public.has_vdc_permission('audit_research_history',v_snapshot.vdc_id)
  ) then
    raise exception using errcode='42501',message='AGGREGATE_VALIDATION_NOT_AUTHORISED';
  end if;

  if v_snapshot.aggregate_data::text ~* '"(respondent_id|household_id|full_name|phone|email|exact_address)"[[:space:]]*:' then
    return query select 'IDENTIFIER_FIELD_PROHIBITED'::text,
      'Aggregate output must not contain direct respondent identifiers'::text;
    return;
  end if;

  -- Manual cell-based snapshots retain the original validation contract.
  if jsonb_typeof(v_snapshot.aggregate_data->'cells')='array' then
    if jsonb_array_length(v_snapshot.aggregate_data->'cells')=0 then
      return query select 'CELLS_REQUIRED'::text,'At least one aggregate cell is required'::text;
      return;
    end if;
    if v_snapshot.aggregate_data-'cells'<>'{}'::jsonb then
      return query select 'UNSUPPORTED_AGGREGATE_FIELDS'::text,
        'Only the validated cells array may be published'::text;
      return;
    end if;
    if v_snapshot.denominator<v_snapshot.minimum_cell_size then
      return query select 'DENOMINATOR_BELOW_MINIMUM'::text,
        'The denominator is too small for publication'::text;
      return;
    end if;
    if exists (
      select 1 from jsonb_array_elements(v_snapshot.aggregate_data->'cells') c(value)
      where jsonb_typeof(c.value) is distinct from 'object'
        or jsonb_typeof(c.value->'label') is distinct from 'string'
        or jsonb_typeof(c.value->'suppressed') is distinct from 'boolean'
        or not (c.value ? 'count')
        or (
          c.value->'suppressed'='true'::jsonb
          and (c.value->'count' is distinct from 'null'::jsonb
            or (c.value ? 'percentage' and c.value->'percentage' is distinct from 'null'::jsonb))
        )
        or (c.value-'label'-'count'-'suppressed'-'percentage'<>'{}'::jsonb)
        or (
          c.value->'suppressed'='false'::jsonb
          and case when jsonb_typeof(c.value->'count')='number' then
            (c.value->>'count')::numeric < v_snapshot.minimum_cell_size
            or (c.value->>'count')::numeric > v_snapshot.denominator
          else true end
        )
        or (
          c.value ? 'percentage'
          and c.value->'suppressed'='false'::jsonb
          and case when jsonb_typeof(c.value->'percentage')='number' then
            (c.value->>'percentage')::numeric<0
            or (c.value->>'percentage')::numeric>100
          else true end
        )
    ) then
      return query select 'SMALL_CELL_OR_INVALID_CELL'::text,
        'Every cell must include a label, count and suppression flag; counts below the minimum must hide both count and percentage'::text;
    end if;
    return;
  end if;

  -- Automatic-calculator snapshots use a question-oriented structure.
  if jsonb_typeof(v_snapshot.aggregate_data->'questions') is distinct from 'array' then
    return query select 'CELLS_OR_QUESTIONS_REQUIRED'::text,
      'aggregate_data must contain a validated cells array or calculator questions array'::text;
    return;
  end if;
  if jsonb_array_length(v_snapshot.aggregate_data->'questions')=0 then
    return query select 'QUESTIONS_REQUIRED'::text,'At least one calculated question is required'::text;
    return;
  end if;
  if v_snapshot.aggregate_data- 'source_status' - 'source_interview_count'
      - 'source_revision_watermark' - 'source_data_fingerprint'
      - 'calculation_version' - 'period' - 'questions' <> '{}'::jsonb then
    return query select 'UNSUPPORTED_AGGREGATE_FIELDS'::text,
      'Automatic aggregate output contains unsupported top-level fields'::text;
    return;
  end if;
  if v_snapshot.aggregate_data->>'source_status' is distinct from 'verified_interviews'
    or jsonb_typeof(v_snapshot.aggregate_data->'source_interview_count') is distinct from 'number'
    or (v_snapshot.aggregate_data->>'source_interview_count')::integer<>v_snapshot.denominator
    or jsonb_typeof(v_snapshot.aggregate_data->'source_revision_watermark') is distinct from 'number'
    or jsonb_typeof(v_snapshot.aggregate_data->'source_data_fingerprint') is distinct from 'string'
    or jsonb_typeof(v_snapshot.aggregate_data->'calculation_version') is distinct from 'string'
    or jsonb_typeof(v_snapshot.aggregate_data->'period') is distinct from 'object' then
    return query select 'SOURCE_METADATA_INVALID'::text,
      'Calculator source metadata does not match the snapshot record'::text;
    return;
  end if;
  if v_snapshot.denominator<v_snapshot.minimum_cell_size then
    return query select 'DENOMINATOR_BELOW_MINIMUM'::text,
      'The verified-interview denominator is too small for publication'::text;
    return;
  end if;

  for v_question in
    select value from jsonb_array_elements(v_snapshot.aggregate_data->'questions') q(value)
  loop
    if jsonb_typeof(v_question) is distinct from 'object'
      or jsonb_typeof(v_question->'question_code') is distinct from 'string'
      or jsonb_typeof(v_question->'response_type') is distinct from 'string'
      or jsonb_typeof(v_question->'unit') is distinct from 'string'
      or jsonb_typeof(v_question->'multiple_response') is distinct from 'boolean'
      or jsonb_typeof(v_question->'counts_suppressed') is distinct from 'boolean'
      or not (v_question ? 'results')
      or (v_question-'question_code'-'response_type'-'unit'-'eligible_n'
        -'valid_n'-'missing_n'-'not_applicable_n'-'dont_know_n'
        -'prefer_not_to_answer_n'-'multiple_response'-'results'-'counts_suppressed'<>'{}'::jsonb) then
      return query select 'INVALID_QUESTION_AGGREGATE'::text,
        'Each question must use the supported calculator aggregate structure'::text;
      continue;
    end if;

    v_code := v_question->>'question_code';
    select q.* into v_question_def
    from public.research_questions q
    where q.vdc_id=v_snapshot.vdc_id
      and q.questionnaire_version_id=v_snapshot.questionnaire_version_id
      and q.question_code=v_code;
    if not found then
      return query select 'QUESTION_NOT_IN_VERSION'::text,
        'An aggregate question does not belong to the snapshot questionnaire version'::text;
      continue;
    end if;
    if v_question_def.is_sensitive then
      return query select 'SENSITIVE_QUESTION_INCLUDED'::text,
        'Sensitive questions must not appear in calculated aggregate output'::text;
      continue;
    end if;
    if v_question->>'response_type' is distinct from v_question_def.response_type then
      return query select 'QUESTION_TYPE_MISMATCH'::text,
        'Aggregate response type does not match the questionnaire definition'::text;
      continue;
    end if;

    v_suppressed := v_question->'counts_suppressed'='true'::jsonb;
    foreach v_key in array array[
      'eligible_n','valid_n','missing_n','not_applicable_n',
      'dont_know_n','prefer_not_to_answer_n'
    ]
    loop
      if v_suppressed then
        if v_question->v_key is distinct from 'null'::jsonb then
          return query select 'SUPPRESSED_QUESTION_COUNTS_NOT_NULL'::text,
            'Suppressed question counts must all be null'::text;
          exit;
        end if;
      else
        if jsonb_typeof(v_question->v_key) is distinct from 'number' then
          return query select 'QUESTION_COUNT_INVALID'::text,
            'Unsuppressed question counts must be numeric'::text;
          exit;
        end if;
        v_count := (v_question->>v_key)::numeric;
        if v_count<0 or v_count>v_snapshot.denominator
          or (v_count>0 and v_count<v_snapshot.minimum_cell_size) then
          return query select 'SMALL_CELL_OR_INVALID_QUESTION_COUNT'::text,
            'Question counts must be zero or at least the minimum cell size and cannot exceed the denominator'::text;
          exit;
        end if;
      end if;
    end loop;

    if jsonb_typeof(v_question->'results')='array'
      and v_question_def.response_type in ('single_choice','multiple_choice') then
      v_any_suppressed := false;
      v_all_suppressed := true;
      for v_item in select value from jsonb_array_elements(v_question->'results') x(value)
      loop
        if jsonb_typeof(v_item) is distinct from 'object'
          or (
            v_question_def.response_type='single_choice'
            and (v_item-'option_code'-'option_label'-'count'-'pct_of_valid'
              -'pct_of_eligible'- 'suppressed'::text <> '{}'::jsonb)
          )
          or (
            v_question_def.response_type='multiple_choice'
            and (v_item-'option_code'-'option_label'-'selection_count'
              -'respondent_count'-'pct_of_valid_respondents'
              -'pct_of_eligible'- 'suppressed'::text <> '{}'::jsonb)
          ) then
          return query select 'INVALID_RESULT_AGGREGATE'::text,
            'Option results contain unsupported fields or an invalid structure'::text;
          exit;
        end if;
        if jsonb_typeof(v_item->'suppressed') is distinct from 'boolean' then
          return query select 'RESULT_SUPPRESSION_FLAG_REQUIRED'::text,
            'Every option result requires a suppression flag'::text;
          exit;
        end if;
        if v_item->'suppressed'='true'::jsonb then
          v_any_suppressed := true;
          if v_item ? 'count' and v_item->'count' is distinct from 'null'::jsonb
            or v_item ? 'selection_count' and v_item->'selection_count' is distinct from 'null'::jsonb
            or v_item ? 'respondent_count' and v_item->'respondent_count' is distinct from 'null'::jsonb
            or v_item ? 'pct_of_valid' and v_item->'pct_of_valid' is distinct from 'null'::jsonb
            or v_item ? 'pct_of_eligible' and v_item->'pct_of_eligible' is distinct from 'null'::jsonb
            or v_item ? 'pct_of_valid_respondents' and v_item->'pct_of_valid_respondents' is distinct from 'null'::jsonb then
            return query select 'SUPPRESSED_OPTION_VALUES_NOT_NULL'::text,
              'Suppressed option counts and percentages must be null'::text;
            exit;
          end if;
        else
          v_all_suppressed := false;
          v_key := case when v_question_def.response_type='single_choice' then 'count' else 'respondent_count' end;
          if jsonb_typeof(v_item->v_key) is distinct from 'number' then
            return query select 'OPTION_COUNT_INVALID'::text,
              'Unsuppressed option counts must be numeric'::text;
            exit;
          end if;
          v_count := (v_item->>v_key)::numeric;
          if v_count<0 or v_count>v_snapshot.denominator
            or v_count>coalesce((v_question->>'valid_n')::numeric,0) then
            return query select 'OPTION_COUNT_OUT_OF_RANGE'::text,
              'Option respondent counts cannot be negative or exceed the question denominator'::text;
            exit;
          end if;
          if v_count>0 and v_count<v_snapshot.minimum_cell_size then
            return query select 'SMALL_OPTION_CELL_UNSUPPRESSED'::text,
              'A small option cell must suppress all option counts and percentages'::text;
            exit;
          end if;
          if exists (
            select 1
            from jsonb_each(v_item) as percentage(key,value)
            where percentage.key = any(
              case when v_question_def.response_type='single_choice'
                then array['pct_of_valid','pct_of_eligible']
                else array['pct_of_valid_respondents','pct_of_eligible']
              end
            )
            and percentage.value is distinct from 'null'::jsonb
            and (
              jsonb_typeof(percentage.value) is distinct from 'number'
              or case when jsonb_typeof(percentage.value)='number' then
                (percentage.value::text)::numeric<0
                or (percentage.value::text)::numeric>100
              else false end
            )
          ) then
            return query select 'OPTION_PERCENTAGE_INVALID'::text,
              'Option percentages must be numeric values between zero and one hundred'::text;
            exit;
          end if;
        end if;
      end loop;
      if v_any_suppressed and not v_all_suppressed then
        return query select 'COMPLEMENTARY_SUPPRESSION_REQUIRED'::text,
          'All option cells must be suppressed together to prevent subtraction disclosure'::text;
      end if;
      if v_suppressed and not v_all_suppressed then
        return query select 'QUESTION_SUPPRESSION_INCOMPLETE'::text,
          'Suppressed question counts require all option results to be suppressed'::text;
      end if;

    elsif jsonb_typeof(v_question->'results')='object'
      and v_question_def.response_type in ('boolean','integer','decimal','date') then
      if (
        (v_question_def.response_type='boolean'
          and ((v_question->'results') - 'yes_count'::text - 'no_count'::text - 'suppressed'::text<>'{}'::jsonb))
        or (v_question_def.response_type in ('integer','decimal')
          and ((v_question->'results') - 'mean'::text - 'median'::text - 'min'::text - 'max'::text - 'q1'::text - 'q3'::text
            - 'valid_numeric_n'::text - 'suppressed'::text<>'{}'::jsonb))
        or (v_question_def.response_type='date'
          and ((v_question->'results') - 'date_min'::text - 'date_max'::text - 'valid_date_n'::text
            - 'suppressed'::text <> '{}'::jsonb))
      ) then
        return query select 'INVALID_RESULT_AGGREGATE'::text,
          'Typed result object contains unsupported fields'::text;
      elsif jsonb_typeof(v_question->'results'->'suppressed') is distinct from 'boolean' then
        return query select 'RESULT_SUPPRESSION_FLAG_REQUIRED'::text,
          'The result object requires a suppression flag'::text;
      else
        v_suppressed := v_question->'results'->'suppressed'='true'::jsonb;
        if v_suppressed then
          foreach v_key in array array[
            'yes_count','no_count','mean','median','min','max','q1','q3',
            'valid_numeric_n','date_min','date_max','valid_date_n'
          ]
          loop
            if v_question->'results'->v_key is distinct from 'null'::jsonb
              and v_question->'results' ? v_key then
              return query select 'SUPPRESSED_RESULT_VALUES_NOT_NULL'::text,
                'Suppressed result values must all be null'::text;
              exit;
            end if;
          end loop;
        else
          if v_question_def.response_type='boolean' then
            foreach v_key in array array['yes_count','no_count'] loop
              if jsonb_typeof(v_question->'results'->v_key) is distinct from 'number' then
                return query select 'RESULT_COUNT_INVALID'::text,
                  'Both unsuppressed boolean counts must be numeric'::text;
                exit;
              end if;
              v_count := (v_question->'results'->>v_key)::numeric;
              if v_count<0 or v_count>v_snapshot.denominator
                or v_count>coalesce((v_question->>'valid_n')::numeric,0) then
                return query select 'RESULT_COUNT_OUT_OF_RANGE'::text,
                  'Boolean counts cannot be negative or exceed the question denominator'::text;
                exit;
              end if;
              if v_count>0 and v_count<v_snapshot.minimum_cell_size then
                return query select 'SMALL_RESULT_CELL_UNSUPPRESSED'::text,
                  'A small boolean category must suppress the full result summary'::text;
                exit;
              end if;
            end loop;
            if (v_question->'results'->>'yes_count')::numeric
              + (v_question->'results'->>'no_count')::numeric
              <> coalesce((v_question->>'valid_n')::numeric,0) then
              return query select 'BOOLEAN_COUNTS_INCONSISTENT'::text,
                'Boolean yes and no counts must sum to the valid response count'::text;
            end if;
          else
            v_key := case when v_question_def.response_type in ('integer','decimal')
              then 'valid_numeric_n' else 'valid_date_n' end;
            if jsonb_typeof(v_question->'results'->v_key) is distinct from 'number' then
              return query select 'RESULT_COUNT_INVALID'::text,
                'Unsuppressed result count must be numeric'::text;
            else
              v_count := (v_question->'results'->>v_key)::numeric;
              if v_count<0 or v_count>v_snapshot.denominator
                or v_count>coalesce((v_question->>'valid_n')::numeric,0) then
                return query select 'RESULT_COUNT_OUT_OF_RANGE'::text,
                  'Typed result counts cannot be negative or exceed the question denominator'::text;
              end if;
              if v_count>0 and v_count<v_snapshot.minimum_cell_size then
                return query select 'SMALL_RESULT_CELL_UNSUPPRESSED'::text,
                  'A small result count must suppress the full result summary'::text;
              end if;
            end if;
          end if;
        end if;
      end if;
    elsif v_question->'results' is distinct from 'null'::jsonb then
      return query select 'RESULT_TYPE_INVALID'::text,
        'Result data does not match the questionnaire response type'::text;
    end if;

    if v_question->'counts_suppressed'='true'::jsonb
      and jsonb_typeof(v_question->'results') in ('array','object')
      and coalesce(v_question->'results'->'suppressed','false'::jsonb) is distinct from 'true'::jsonb
      and not (
        jsonb_typeof(v_question->'results')='array'
        and not exists (
          select 1 from jsonb_array_elements(v_question->'results') x(value)
          where x.value->'suppressed' is distinct from 'true'::jsonb
        )
      ) then
      return query select 'QUESTION_SUPPRESSION_INCOMPLETE'::text,
        'Question-level suppression must also suppress its result values'::text;
    end if;
  end loop;
  return;
end;
$function$;

revoke execute on function public.research_validate_aggregate_snapshot(uuid) from public,anon;
grant execute on function public.research_validate_aggregate_snapshot(uuid) to authenticated;

commit;
