-- Stable option identifiers and server-side answer validation primitives.
-- This migration changes questionnaire definitions only. It creates no response
-- tables, capture endpoints, offline queues, or fieldwork activation path.
begin;

create or replace function public.research_normalize_question_schema(p_schema jsonb)
returns jsonb
language sql immutable set search_path=''
as $function$
 select case when jsonb_typeof(p_schema)='array' then
  (select coalesce(jsonb_agg(
   q || jsonb_build_object(
    'storage_class',coalesce(nullif(q->>'storage_class',''),'protected_encrypted'),
    'sensitivity_category',coalesce(nullif(q->>'sensitivity_category',''),'none'),
    'sensitivity_justification',nullif(btrim(coalesce(q->>'sensitivity_justification','')),''),
    'allow_decline',case when q ? 'allow_decline' then q->'allow_decline' else 'true'::jsonb end,
    'risk_level',coalesce(nullif(q->>'risk_level',''),'moderate'),
    'aggregation_justification',nullif(btrim(coalesce(q->>'aggregation_justification','')),'')
   ) || case when jsonb_typeof(q->'options')='array' then jsonb_build_object('options',
    (select coalesce(jsonb_agg(
      case when jsonb_typeof(o.option_value)='string' then
       jsonb_build_object(
        'id','opt_'||substr(md5(o.option_value#>>'{}'),1,24),
        'label',o.option_value#>>'{}'
       )
      else o.option_value end
      order by o.ordinality
     ),'[]'::jsonb)
     from jsonb_array_elements(q->'options') with ordinality as o(option_value,ordinality))
    ) else '{}'::jsonb end
   order by questions.ordinality
  ),'[]'::jsonb)
  from jsonb_array_elements(p_schema) with ordinality as questions(q,ordinality))
 else p_schema end;
$function$;
revoke all on function public.research_normalize_question_schema(jsonb) from public,anon,authenticated;

create or replace function public.research_validate_question_schema(p_schema jsonb)
returns boolean language plpgsql immutable set search_path=''
as $function$
declare
 q jsonb; qid text; qtype text; seen text[]:='{}'; opts jsonb; opt jsonb;
 qlabel text; v_schema jsonb; v_storage text; v_sensitivity text;
 v_risk text; v_justification text; v_aggregation_justification text;
 option_ids text[]; option_labels text[]; option_id text; option_label text;
begin
 if p_schema is null or jsonb_typeof(p_schema)<>'array'
  or jsonb_array_length(p_schema) not between 1 and 100 then return false; end if;
 v_schema:=public.research_normalize_question_schema(p_schema);
 for q in select value from jsonb_array_elements(v_schema) loop
  if jsonb_typeof(q)<>'object' then return false; end if;
  if exists(select 1 from jsonb_object_keys(q) as fields(field_name)
   where fields.field_name not in ('id','label','type','required','options','storage_class',
    'sensitivity_category','sensitivity_justification','allow_decline','risk_level','aggregation_justification')) then
   return false;
  end if;
  qid:=q->>'id'; qtype:=q->>'type'; qlabel:=q->>'label';
  if qid is null or qid !~ '^[a-z][a-z0-9_]{1,39}$' or qid=any(seen) then return false; end if;
  if qlabel is null or length(btrim(qlabel)) not between 3 and 300 then return false; end if;
  if qtype not in ('text','integer','decimal','boolean','single_choice','multi_choice','date') then return false; end if;
  if jsonb_typeof(q->'required')<>'boolean' or jsonb_typeof(q->'allow_decline')<>'boolean' then return false; end if;
  v_storage:=q->>'storage_class';
  v_sensitivity:=q->>'sensitivity_category';
  v_risk:=q->>'risk_level';
  v_justification:=q->>'sensitivity_justification';
  v_aggregation_justification:=q->>'aggregation_justification';
  if v_storage not in ('protected_encrypted','aggregate_only') then return false; end if;
  if v_sensitivity not in ('none','health','financial','political','legal','biometric','location','other_sensitive') then return false; end if;
  if v_risk not in ('low','moderate','high') then return false; end if;
  if v_sensitivity<>'none' then
   if v_justification is null or length(btrim(v_justification)) not between 10 and 500
    or (q->>'required')::boolean is true or (q->>'allow_decline')::boolean is false
    or v_storage<>'protected_encrypted' then return false; end if;
  elsif nullif(btrim(coalesce(v_justification,'')),'') is not null then
   return false;
  end if;
  if v_storage='aggregate_only' then
   if qtype not in ('boolean','single_choice','multi_choice')
    or v_sensitivity<>'none' or v_risk<>'low'
    or v_aggregation_justification is null
    or length(btrim(v_aggregation_justification)) not between 10 and 500 then return false; end if;
  elsif nullif(btrim(coalesce(v_aggregation_justification,'')),'') is not null then
   return false;
  end if;
  if qtype in ('single_choice','multi_choice') then
   opts:=q->'options';
   if opts is null or jsonb_typeof(opts)<>'array' or jsonb_array_length(opts) not between 2 and 30 then return false; end if;
   option_ids:='{}'; option_labels:='{}';
   for opt in select value from jsonb_array_elements(opts) loop
    if jsonb_typeof(opt)<>'object' or jsonb_object_length(opt)<>2
     or exists(select 1 from jsonb_object_keys(opt) f where f not in ('id','label')) then return false; end if;
    option_id:=opt->>'id'; option_label:=opt->>'label';
    if option_id is null or option_id !~ '^[a-z][a-z0-9_]{1,39}$'
     or option_label is null or length(btrim(option_label)) not between 1 and 100
     or option_id=any(option_ids) or option_label=any(option_labels) then return false; end if;
    option_ids:=array_append(option_ids,option_id);
    option_labels:=array_append(option_labels,option_label);
   end loop;
  elsif q ? 'options' then
   return false;
  end if;
  seen:=array_append(seen,qid);
 end loop;
 return true;
exception when others then return false;
end;$function$;
revoke all on function public.research_validate_question_schema(jsonb) from public,anon,authenticated;

create or replace function public.research_validate_question_answer(p_question jsonb,p_value jsonb)
returns boolean language plpgsql immutable set search_path=''
as $function$
declare
 v_type text; v_options jsonb; v_option_id text; v_item jsonb;
 v_date date; v_seen text[]:='{}'; v_count integer:=0;
begin
 if p_question is null or jsonb_typeof(p_question)<>'object'
  or p_value is null or jsonb_typeof(p_value)='null' then return false; end if;
 v_type:=p_question->>'type'; v_options:=p_question->'options';
 if v_type='text' then
  return jsonb_typeof(p_value)='string'
   and length(p_value#>>'{}')<=4000
   and (not coalesce((p_question->>'required')::boolean,false)
    or length(btrim(p_value#>>'{}'))>0);
 elsif v_type='integer' then
  return jsonb_typeof(p_value)='number'
   and length(p_value#>>'{}')<=32
   and (p_value#>>'{}') ~ '^-?(0|[1-9][0-9]*)$';
 elsif v_type='decimal' then
  return jsonb_typeof(p_value)='number'
   and length(p_value#>>'{}')<=64
   and abs((p_value#>>'{}')::numeric)<=1000000000000000;
 elsif v_type='boolean' then
  return jsonb_typeof(p_value)='boolean';
 elsif v_type='single_choice' then
  return jsonb_typeof(p_value)='string'
   and exists(select 1 from jsonb_array_elements(v_options) o
    where o->>'id'=p_value#>>'{}');
 elsif v_type='multi_choice' then
  if jsonb_typeof(p_value)<>'array' or jsonb_array_length(p_value) not between 1 and 30 then return false; end if;
  for v_item in select value from jsonb_array_elements(p_value) loop
   if jsonb_typeof(v_item)<>'string' then return false; end if;
   v_option_id:=v_item#>>'{}';
   if v_option_id=any(v_seen) or not exists(
    select 1 from jsonb_array_elements(v_options) o where o->>'id'=v_option_id) then return false; end if;
   v_seen:=array_append(v_seen,v_option_id);
   v_count:=v_count+1;
  end loop;
  return v_count between 1 and 30;
 elsif v_type='date' then
  if jsonb_typeof(p_value)<>'string' or (p_value#>>'{}') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2} then return false; end if;
  v_date:=(p_value#>>'{}')::date;
  return to_char(v_date,'YYYY-MM-DD')=p_value#>>'{}';
 end if;
 return false;
exception when others then return false;
end;$function$;
revoke all on function public.research_validate_question_answer(jsonb,jsonb) from public,anon,authenticated;

comment on function public.research_validate_question_answer(jsonb,jsonb) is
 'Pure validation primitive for future response capture. Does not persist or authorize responses.';

commit;
 then return false; end if;
  v_date:=(p_value#>>'{}')::date;
  return to_char(v_date,'YYYY-MM-DD')=p_value#>>'{}';
 end if;
 return false;
exception when others then return false;
end;$function$;
revoke all on function public.research_validate_question_answer(jsonb,jsonb) from public,anon,authenticated;

comment on function public.research_validate_question_answer(jsonb,jsonb) is
 'Pure validation primitive for future response capture. Does not persist or authorize responses.';

commit;
