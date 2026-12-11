-- Interview/response schema and classification gate acceptance.
-- Disposable PostgreSQL only; no respondent data is created.
begin;

do $test$
declare
 v_table text;
 v_tables text[]:=array[
  'research_interviews','research_responses','research_interview_events'
 ];
 v_rel oid;
begin
 foreach v_table in array v_tables loop
  select c.oid into v_rel from pg_class c
  join pg_namespace n on n.oid=c.relnamespace
  where n.nspname='public' and c.relname=v_table and c.relkind='r';
  if v_rel is null then raise exception 'INTERVIEW_SCHEMA_TABLE_MISSING:%',v_table; end if;
  if not (select relrowsecurity from pg_class where oid=v_rel) then
   raise exception 'INTERVIEW_SCHEMA_RLS_DISABLED:%',v_table;
  end if;
  if has_table_privilege('anon',v_rel,'SELECT')
   or has_table_privilege('anon',v_rel,'INSERT')
   or has_table_privilege('authenticated',v_rel,'INSERT')
   or has_table_privilege('authenticated',v_rel,'UPDATE')
   or has_table_privilege('authenticated',v_rel,'DELETE') then
   raise exception 'INTERVIEW_SCHEMA_CLIENT_WRITE_OR_ANON_ACCESS:%',v_table;
  end if;
 end loop;

 if not has_table_privilege('authenticated','public.research_interviews','SELECT')
  or not has_table_privilege('authenticated','public.research_responses','SELECT')
  or not has_table_privilege('service_role','public.research_responses','INSERT')
  or not has_table_privilege('service_role','public.research_responses','UPDATE') then
  raise exception 'INTERVIEW_SCHEMA_REQUIRED_GRANTS_MISSING';
 end if;

 if not has_function_privilege('authenticated',
   'public.research_create_interview(uuid,uuid,uuid,uuid,uuid,uuid,uuid)','EXECUTE')
  or not has_function_privilege('authenticated',
   'public.research_submit_interview(uuid,uuid)','EXECUTE')
  or has_function_privilege('anon',
   'public.research_create_interview(uuid,uuid,uuid,uuid,uuid,uuid,uuid)','EXECUTE')
  or has_function_privilege('anon',
   'public.research_submit_interview(uuid,uuid)','EXECUTE') then
  raise exception 'INTERVIEW_SCHEMA_RPC_GRANTS_INVALID';
 end if;

 if exists(
  select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
  where n.nspname='public'
   and p.proname in ('research_create_interview','research_submit_interview')
   and not coalesce(p.proconfig,'{}'::text[]) @> array['search_path=""']
 ) then
  raise exception 'INTERVIEW_SCHEMA_RPC_SEARCH_PATH_NOT_PINNED';
 end if;

 if position('has_vdc_permission(''collect_research''' in pg_get_functiondef(
   'public.research_create_interview(uuid,uuid,uuid,uuid,uuid,uuid,uuid)'::regprocedure
  ))=0
  or position('has_vdc_permission(''collect_research''' in pg_get_functiondef(
   'public.research_submit_interview(uuid,uuid)'::regprocedure
  ))=0 then
  raise exception 'INTERVIEW_RPC_COLLECTION_PERMISSION_RECHECK_MISSING';
 end if;

 if not exists(
  select 1 from public.permissions p
  join public.role_permissions rp on rp.permission_id=p.id
  join public.roles r on r.id=rp.role_id
  where p.permission_code='collect_research' and r.role_code='research_enumerator'
 ) then
  raise exception 'RESEARCH_ENUMERATOR_COLLECTION_PERMISSION_NOT_SEEDED';
 end if;

 if public.research_validate_question_schema(
  '[{"id":"question_1","type":"text","label":"Synthetic question","required":true,"storage_classification":"aggregate_safe","direct_identifier":false}]'::jsonb
 ) is not true then
  raise exception 'BASE_QUESTION_SCHEMA_VALIDATION_REJECTED';
 end if;
 if public.research_validate_capture_instrument_schema(
  '[{"id":"question_1","type":"text","label":"Synthetic question","required":true,"storage_classification":"aggregate_safe","direct_identifier":false}]'::jsonb
 ) is not true then
  raise exception 'CAPTURE_SCHEMA_VALID_SAFE_QUESTION_REJECTED:base=%',
   public.research_validate_question_schema(
    '[{"id":"question_1","type":"text","label":"Synthetic question","required":true,"storage_classification":"aggregate_safe","direct_identifier":false}]'::jsonb
   );
 end if;
 if public.research_validate_capture_instrument_schema(
  '[{"id":"question_1","type":"text","label":"Synthetic question","required":true}]'::jsonb
 ) is not false then
  raise exception 'CAPTURE_SCHEMA_MISSING_CLASSIFICATION_ACCEPTED';
 end if;
 if public.research_validate_capture_instrument_schema(
  '[{"id":"question_1","type":"text","label":"Synthetic question","required":true,"storage_classification":"aggregate_safe","direct_identifier":true}]'::jsonb
 ) is not false then
  raise exception 'CAPTURE_SCHEMA_DIRECT_IDENTIFIER_ACCEPTED';
 end if;

 if public.research_validate_capture_instrument_schema(
  '[{"id":"question_1","type":"text","label":"Synthetic question","required":true,"storage_classification":"aggregate_safe"}]'::jsonb
 ) is not false then
  raise exception 'CAPTURE_SCHEMA_MISSING_DIRECT_IDENTIFIER_FLAG_ACCEPTED';
 end if;
 if public.research_validate_capture_instrument_schema(
  '[{"id":"question_1","type":"text","label":"Synthetic question","required":true,"storage_classification":null,"direct_identifier":false}]'::jsonb
 ) is not false then
  raise exception 'CAPTURE_SCHEMA_NULL_CLASSIFICATION_ACCEPTED';
 end if;
 if public.research_validate_capture_instrument_schema(
  '[{"id":"question_1","type":"text","label":"Synthetic question","required":true,"storage_classification":"sensitive","direct_identifier":false}]'::jsonb
 ) is not false then
  raise exception 'CAPTURE_SCHEMA_SENSITIVE_QUESTION_ACCEPTED';
 end if;

 if exists(
  select 1 from information_schema.columns
  where table_schema='public' and table_name='research_responses'
   and column_name ~* '(full_name|first_name|last_name|email|phone|address|national_id|passport_number)'
 ) then
  raise exception 'RESEARCH_RESPONSE_SCHEMA_HAS_DIRECT_IDENTIFIER_COLUMN';
 end if;

 if has_function_privilege('anon','public.research_interview_event_immutable()','EXECUTE')
  or has_function_privilege('authenticated','public.research_interview_event_immutable()','EXECUTE') then
  raise exception 'INTERVIEW_EVENT_TRIGGER_FUNCTION_EXPOSED';
 end if;
end;
$test$;

rollback;
