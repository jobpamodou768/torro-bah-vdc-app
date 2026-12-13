-- Enforce a structured, versioned quality policy before indicator submission.
-- Policy thresholds are part of the immutable approved indicator definition digest.
begin;

create or replace function public.research_indicator_quality_policy_guard()
returns trigger
language plpgsql
set search_path=''
as $function$
declare
 v_rules jsonb:=new.quality_rules;
 v_key_count integer;
begin
 if new.status not in ('submitted','approved') then
  return new;
 end if;

 if tg_op='UPDATE' and old.status in ('submitted','approved') then
  return new;
 end if;

 if jsonb_typeof(v_rules) is distinct from 'object' then
  raise exception using errcode='23514',
   message='RESEARCH_QUALITY_POLICY_INVALID: policy must be a JSON object';
 end if;
 select count(*) into v_key_count from jsonb_object_keys(v_rules);
 if v_key_count<>5 or v_rules->>'policy_version'<>'research-quality-v1'
  or jsonb_typeof(v_rules->'minimum_valid_denominator')<>'number'
  or jsonb_typeof(v_rules->'maximum_missing_rate')<>'number'
  or jsonb_typeof(v_rules->'maximum_invalid_rate')<>'number'
  or jsonb_typeof(v_rules->'minimum_valid_count')<>'number' then
  raise exception using errcode='23514',
   message='RESEARCH_QUALITY_POLICY_INVALID: expected the complete research-quality-v1 policy';
 end if;

 if (v_rules->>'minimum_valid_denominator') !~ '^[0-9]+$'
  or (v_rules->>'minimum_valid_count') !~ '^[0-9]+$' then
  raise exception using errcode='23514',
   message='RESEARCH_QUALITY_POLICY_INVALID: minimum counts must be whole numbers';
 end if;

 if (v_rules->>'minimum_valid_denominator')::numeric<5
  or (v_rules->>'minimum_valid_denominator')::numeric>2147483647
  or (v_rules->>'minimum_valid_count')::numeric<5
  or (v_rules->>'minimum_valid_count')::numeric>2147483647 then
  raise exception using errcode='23514',
   message='RESEARCH_QUALITY_POLICY_INVALID: minimum counts must be at least five and within range';
 end if;

 if (v_rules->>'maximum_missing_rate')::numeric<0
  or (v_rules->>'maximum_missing_rate')::numeric>1
  or (v_rules->>'maximum_invalid_rate')::numeric<0
  or (v_rules->>'maximum_invalid_rate')::numeric>1 then
  raise exception using errcode='23514',
   message='RESEARCH_QUALITY_POLICY_INVALID: missing and invalid rates must be between zero and one';
 end if;

 return new;
end;
$function$;

revoke all on function public.research_indicator_quality_policy_guard() from public,anon,authenticated;

drop trigger if exists research_indicator_quality_policy_validate
 on public.research_indicator_versions;
create trigger research_indicator_quality_policy_validate
 before insert or update of status on public.research_indicator_versions
 for each row execute function public.research_indicator_quality_policy_guard();

commit;
