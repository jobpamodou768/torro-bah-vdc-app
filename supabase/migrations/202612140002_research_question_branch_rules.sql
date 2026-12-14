-- Ordered, server-validated adaptive questionnaire branching.
-- Branch rules are part of question_schema and therefore part of the immutable
-- instrument digest. This migration creates no response storage or fieldwork path.
begin;

-- Keep the existing, fully featured validator as the base validator. The wrapper
-- removes only the recognised display_if key before invoking it, then validates
-- the branch graph against the normalised stable-option schema.
alter function public.research_validate_question_schema(jsonb)
 rename to research_validate_question_schema_base;
revoke all on function public.research_validate_question_schema_base(jsonb)
 from public,anon,authenticated;

create or replace function public.research_validate_question_schema(p_schema jsonb)
returns boolean
language plpgsql immutable set search_path=''
as $function$
declare
 v_schema jsonb;
 v_base jsonb;
 v_question jsonb;
 v_parent jsonb;
 v_rule jsonb;
 v_seen text[]:='{}';
 v_id text;
 v_parent_id text;
 v_value text;
 v_operator text;
 v_index integer:=0;
begin
 if p_schema is null or jsonb_typeof(p_schema)<>'array'
  or jsonb_array_length(p_schema) not between 1 and 100 then return false; end if;

 v_schema:=public.research_normalize_question_schema(p_schema);
 select coalesce(jsonb_agg(q - 'display_if' order by ordinality),'[]'::jsonb)
 into v_base
 from jsonb_array_elements(v_schema) with ordinality as items(q,ordinality);

 if not public.research_validate_question_schema_base(v_base) then return false; end if;

 for v_question in select value from jsonb_array_elements(v_schema) loop
  v_index:=v_index+1;
  v_id:=v_question->>'id';
  if v_question ? 'display_if' then
   v_rule:=v_question->'display_if';
   if jsonb_typeof(v_rule)<>'object'
    or (select count(*) from jsonb_object_keys(v_rule))<>3
    or exists(select 1 from jsonb_object_keys(v_rule) k
      where k not in ('question_id','operator','value')) then return false; end if;

   v_parent_id:=v_rule->>'question_id';
   v_operator:=v_rule->>'operator';
   v_value:=v_rule->>'value';
   if v_parent_id is null or not (v_parent_id=any(v_seen))
    or v_operator is distinct from 'equals'
    or v_value is null or length(btrim(v_value))=0 then return false; end if;

   select q into v_parent
   from jsonb_array_elements(v_schema) with ordinality as prior(q,ordinality)
   where q->>'id'=v_parent_id and ordinality<v_index;

   if v_parent is null or v_parent->>'type'<>'single_choice'
    or not exists(
      select 1 from jsonb_array_elements(v_parent->'options') as options(option_item)
      where option_item->>'label'=v_value
    ) then return false; end if;
  end if;
  v_seen:=array_append(v_seen,v_id);
 end loop;
 return true;
exception when others then return false;
end;
$function$;

revoke all on function public.research_validate_question_schema(jsonb)
 from public,anon,authenticated;

comment on function public.research_validate_question_schema(jsonb) is
 'Validates complete instrument schema, privacy classification, stable options and ordered display_if branch rules. Branches must reference an earlier single-choice question and one of its labels.';

commit;
