-- Question-level privacy classification and answer validation for approved instruments.
-- This hardens instrument definitions before any respondent-response storage exists.
begin;

create or replace function public.research_validate_question_schema(p_schema jsonb)
returns boolean
language plpgsql
immutable
set search_path=''
as $function$
declare
  q jsonb;
  qid text;
  qtype text;
  classification text;
  sensitive boolean;
  required_flag boolean;
  decline_flag boolean;
  category text;
  reason text;
  opts jsonb;
  rules jsonb;
  seen text[]:='{}';
  option_labels text[];
  option_value jsonb;
  option_label text;
  rule_key text;
  min_value numeric;
  max_value numeric;
  min_length integer;
  max_length integer;
begin
  if p_schema is null
    or jsonb_typeof(p_schema)<>'array'
    or jsonb_array_length(p_schema) not between 1 and 100 then
    return false;
  end if;

  for q in select value from jsonb_array_elements(p_schema) loop
    if jsonb_typeof(q)<>'object' then return false; end if;

    qid:=q->>'id';
    qtype:=q->>'type';
    classification:=q->>'storage_classification';
    category:=nullif(btrim(q->>'sensitivity_category'),'');
    reason:=nullif(btrim(q->>'sensitivity_reason'),'');
    opts:=q->'options';
    rules:=coalesce(q->'validation_rules','{}'::jsonb);

    if qid is null or qid !~ '^[a-z][a-z0-9_]{1,39}$' or qid=any(seen) then
      return false;
    end if;
    if q->>'label' is null or length(btrim(q->>'label')) not between 3 and 300 then
      return false;
    end if;
    if qtype is null or qtype not in ('text','integer','decimal','boolean','single_choice','multi_choice','date') then
      return false;
    end if;
    if jsonb_typeof(q->'required')<>'boolean'
      or jsonb_typeof(q->'is_sensitive')<>'boolean'
      or jsonb_typeof(q->'allow_prefer_not_to_answer')<>'boolean' then
      return false;
    end if;

    required_flag:=(q->>'required')::boolean;
    sensitive:=(q->>'is_sensitive')::boolean;
    decline_flag:=(q->>'allow_prefer_not_to_answer')::boolean;

    if classification is null or classification not in ('aggregate_safe','protected_encrypted','sensitive_encrypted') then
      return false;
    end if;

    if sensitive then
      if classification<>'sensitive_encrypted'
        or required_flag
        or not decline_flag
        or category is null
        or jsonb_typeof(q->'sensitivity_category')<>'string'
        or jsonb_typeof(q->'sensitivity_reason')<>'string'
        or category not in (
          'religion','religious_affiliation','ethnicity','race','political_opinion',
          'health','medical_history','disability','sexual_orientation','sex_life',
          'criminal_history','biometric','financial_vulnerability','other_sensitive'
        )
        or reason is null
        or length(reason) not between 10 and 1000 then
        return false;
      end if;
    else
      if classification='sensitive_encrypted' or category is not null or reason is not null then
        return false;
      end if;
    end if;

    if classification='aggregate_safe'
      and qtype not in ('boolean','single_choice','multi_choice') then
      return false;
    end if;

    if qtype in ('single_choice','multi_choice') then
      if jsonb_typeof(opts)<>'array' or jsonb_array_length(opts) not between 2 and 30 then
        return false;
      end if;
      option_labels:='{}';
      for option_value in select value from jsonb_array_elements(opts) loop
        if jsonb_typeof(option_value)<>'string' then return false; end if;
        option_label:=btrim(option_value#>>'{}');
        if length(option_label) not between 1 and 100
          or lower(option_label)=any(option_labels) then
          return false;
        end if;
        option_labels:=array_append(option_labels,lower(option_label));
      end loop;
    elsif opts is not null and jsonb_typeof(opts)<>'null'
      and (jsonb_typeof(opts)<>'array' or jsonb_array_length(opts)<>0) then
      return false;
    end if;

    if jsonb_typeof(rules)<>'object' then return false; end if;
    for rule_key in select jsonb_object_keys(rules) loop
      if rule_key not in ('min','max','min_length','max_length') then return false; end if;
    end loop;

    if rules ? 'min' then
      if qtype not in ('integer','decimal') or jsonb_typeof(rules->'min')<>'number' then return false; end if;
      min_value:=(rules->>'min')::numeric;
    else min_value:=null; end if;
    if rules ? 'max' then
      if qtype not in ('integer','decimal') or jsonb_typeof(rules->'max')<>'number' then return false; end if;
      max_value:=(rules->>'max')::numeric;
    else max_value:=null; end if;
    if min_value is not null and max_value is not null and min_value>max_value then return false; end if;

    if rules ? 'min_length' then
      if qtype<>'text' or jsonb_typeof(rules->'min_length')<>'number'
        or (rules->>'min_length')::numeric<0
        or (rules->>'min_length')::numeric>10000
        or trunc((rules->>'min_length')::numeric)<>(rules->>'min_length')::numeric then
        return false;
      end if;
      min_length:=(rules->>'min_length')::integer;
    else min_length:=null; end if;
    if rules ? 'max_length' then
      if qtype<>'text' or jsonb_typeof(rules->'max_length')<>'number'
        or (rules->>'max_length')::numeric<0
        or (rules->>'max_length')::numeric>10000
        or trunc((rules->>'max_length')::numeric)<>(rules->>'max_length')::numeric then
        return false;
      end if;
      max_length:=(rules->>'max_length')::integer;
    else max_length:=null; end if;
    if min_length is not null and max_length is not null and min_length>max_length then return false; end if;

    seen:=array_append(seen,qid);
  end loop;
  return true;
exception when others then
  return false;
end;
$function$;

revoke all on function public.research_validate_question_schema(jsonb)
  from public,anon,authenticated;

create or replace function public.research_instrument_question_schema_guard()
returns trigger
language plpgsql
security definer
set search_path=''
as $function$
begin
  if not public.research_validate_question_schema(new.question_schema) then
    raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_QUESTION_PRIVACY_SCHEMA_INVALID';
  end if;
  return new;
end;
$function$;

revoke all on function public.research_instrument_question_schema_guard()
  from public,anon,authenticated;
drop trigger if exists research_instrument_question_schema_guard on public.research_instruments;
create trigger research_instrument_question_schema_guard
before insert or update of question_schema on public.research_instruments
for each row execute function public.research_instrument_question_schema_guard();

commit;
