-- Question-level privacy classification and respondent decline safeguards.
-- Legacy unclassified questions are interpreted as protected, never aggregate-safe.
-- No respondent-response tables or collection endpoints are created.
begin;

create or replace function public.research_validate_question_schema(p_schema jsonb)
returns boolean language plpgsql immutable set search_path=''
as $function$
declare
 q jsonb; qid text; qtype text; qlabel text; qclass text;
 qcategory text; qjustification text; seen text[]:='{}'; opts jsonb;
begin
 if p_schema is null or jsonb_typeof(p_schema)<>'array'
  or jsonb_array_length(p_schema) not between 1 and 100 then return false; end if;
 for q in select value from jsonb_array_elements(p_schema) loop
  if jsonb_typeof(q)<>'object' then return false; end if;
  qid:=q->>'id'; qtype:=q->>'type'; qlabel:=q->>'label';
  qclass:=coalesce(q->>'privacy_class','protected');
  qcategory:=q->>'sensitivity_category';
  qjustification:=q->>'sensitivity_justification';
  if qid is null or qid !~ '^[a-z][a-z0-9_]{1,39}$' or qid=any(seen) then return false; end if;
  if qlabel is null or length(btrim(qlabel)) not between 3 and 300 then return false; end if;
  if qtype is null or qtype not in ('text','integer','decimal','boolean','single_choice','multi_choice','date') then return false; end if;
  if q->'required' is null or jsonb_typeof(q->'required')<>'boolean' then return false; end if;
  if q->'allow_decline' is not null and jsonb_typeof(q->'allow_decline')<>'boolean' then return false; end if;
  if coalesce((q->>'allow_decline')::boolean,true) is not true then return false; end if;
  if q->'allow_decline' is not null and (q->>'required')::boolean is true then return false; end if;
  if qclass not in ('protected','aggregate_safe','sensitive') then return false; end if;
  if qtype in ('single_choice','multi_choice') then
   opts:=q->'options';
   if jsonb_typeof(opts)<>'array' or jsonb_array_length(opts) not between 2 and 30 then return false; end if;
   if exists(select 1 from jsonb_array_elements(opts) o
    where jsonb_typeof(o)<>'string' or length(btrim(o#>>'{}')) not between 1 and 100) then return false; end if;
  end if;
  if qclass='sensitive' then
   if (q->>'required')::boolean is true
    or qcategory is null or qcategory not in ('health','financial','political','legal','biometric','precise_location','children','other')
    or qjustification is null or length(btrim(qjustification)) not between 20 and 1000 then return false; end if;
  elsif qclass='aggregate_safe' then
   if qtype not in ('boolean','single_choice','multi_choice')
    or (q->>'required')::boolean is true
    or qcategory is not null and qcategory<>'none'
    or qjustification is null or length(btrim(qjustification)) not between 20 and 1000 then return false; end if;
  else
   if qcategory is not null and qcategory<>'none' then return false; end if;
   if qjustification is not null and length(qjustification)>1000 then return false; end if;
  end if;
  seen:=array_append(seen,qid);
 end loop;
 return true;
exception when others then return false;
end;$function$;
revoke all on function public.research_validate_question_schema(jsonb) from public,anon,authenticated;

create or replace function public.research_instrument_privacy_gate()
returns trigger language plpgsql security definer set search_path=''
as $function$
begin
 if new.status in ('submitted','approved')
  and not public.research_validate_question_schema(new.question_schema) then
  raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_QUESTION_PRIVACY_CLASSIFICATION_INVALID';
 end if;
 return new;
end;$function$;
revoke all on function public.research_instrument_privacy_gate() from public,anon,authenticated;
drop trigger if exists research_instrument_privacy_gate on public.research_instruments;
create trigger research_instrument_privacy_gate
before insert or update of status,question_schema on public.research_instruments
for each row execute function public.research_instrument_privacy_gate();

comment on function public.research_validate_question_schema(jsonb) is
'Validates question wording, type, options, privacy class and right to decline. Legacy unclassified questions default to protected; aggregate-safe is never inferred.';
comment on trigger research_instrument_privacy_gate on public.research_instruments is
'Blocks submission or approval of instruments with invalid question-level privacy classification.';

commit;
