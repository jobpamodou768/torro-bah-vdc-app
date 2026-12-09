-- Add clear human-readable wording to each question in a versioned instrument.
-- Follow-on migration: migration 008 is already deployed.
begin;
create or replace function public.research_validate_question_schema(p_schema jsonb)
returns boolean language plpgsql immutable set search_path=''
as $function$
declare q jsonb; qid text; qtype text; seen text[]:='{}'; opts jsonb; qlabel text;
begin
 if p_schema is null or jsonb_typeof(p_schema)<>'array'
  or jsonb_array_length(p_schema) not between 1 and 100 then return false; end if;
 for q in select value from jsonb_array_elements(p_schema) loop
  if jsonb_typeof(q)<>'object' then return false; end if;
  qid:=q->>'id'; qtype:=q->>'type'; qlabel:=q->>'label';
  if qid is null or qid !~ '^[a-z][a-z0-9_]{1,39}$' or qid=any(seen) then return false; end if;
  if qlabel is null or length(btrim(qlabel)) not between 3 and 300 then return false; end if;
  if qtype not in ('text','integer','decimal','boolean','single_choice','multi_choice','date') then return false; end if;
  if jsonb_typeof(q->'required')<>'boolean' then return false; end if;
  if qtype in ('single_choice','multi_choice') then
   opts:=q->'options';
   if jsonb_typeof(opts)<>'array' or jsonb_array_length(opts) not between 2 and 30 then return false; end if;
   if exists(select 1 from jsonb_array_elements(opts) o where jsonb_typeof(o)<>'string' or length(btrim(o#>>'{}')) not between 1 and 100) then return false; end if;
  end if;
  seen:=array_append(seen,qid);
 end loop;
 return true;
exception when others then return false;
end;$function$;
revoke all on function public.research_validate_question_schema(jsonb) from public,anon,authenticated;
commit;
