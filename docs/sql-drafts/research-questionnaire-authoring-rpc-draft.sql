-- DRAFT ONLY — Research questionnaire authoring and immutable version workflow.
-- Requires the Research schema, storage-classification guard and base RPC drafts.
-- Direct table writes remain revoked; authoring is RPC-only.

begin;

create table public.research_questionnaire_events (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null,
 questionnaire_id uuid not null,
 questionnaire_version_id uuid not null,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 event_type text not null check (event_type in
  ('questionnaire_created','version_created','draft_saved','version_published')),
 event_data jsonb not null default '{}'::jsonb check (jsonb_typeof(event_data)='object'),
 created_at timestamptz not null default now(),
 foreign key (questionnaire_id,vdc_id)
  references public.research_questionnaires(id,vdc_id) on delete restrict,
 foreign key (questionnaire_version_id,vdc_id)
  references public.research_questionnaire_versions(id,vdc_id) on delete restrict
);

create index research_questionnaire_events_vdc_questionnaire_time_idx
 on public.research_questionnaire_events(vdc_id,questionnaire_id,created_at desc);

alter table public.research_questionnaire_events enable row level security;
create policy research_questionnaire_events_read on public.research_questionnaire_events
 for select to authenticated using (
  public.has_vdc_permission('manage_research',vdc_id)
  or public.has_vdc_permission('audit_research_history',vdc_id)
);
create trigger research_questionnaire_events_immutable
 before update or delete on public.research_questionnaire_events
 for each row execute function public.research_reject_event_mutation();
revoke all on public.research_questionnaire_events from public,anon,authenticated;
grant select on public.research_questionnaire_events to authenticated;

create or replace function public.research_record_questionnaire_publish_event()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
 if old.status is distinct from new.status and new.status='published' then
  insert into public.research_questionnaire_events(
   vdc_id,questionnaire_id,questionnaire_version_id,actor_user_id,event_type,event_data
  ) values (
   new.vdc_id,new.questionnaire_id,new.id,new.published_by,'version_published',
   jsonb_build_object('version_number',new.version_number,'published_at',new.published_at)
  );
 end if;
 return new;
end;
$function$;
revoke execute on function public.research_record_questionnaire_publish_event() from public,anon,authenticated;

create trigger research_questionnaire_publish_event
 after update of status on public.research_questionnaire_versions
 for each row execute function public.research_record_questionnaire_publish_event();

create or replace function public.research_create_questionnaire(
 p_vdc_id uuid,
 p_questionnaire_code text,
 p_title text,
 p_category text,
 p_description text,
 p_consent_text text,
 p_instrument_notes text default null
)
returns table(questionnaire_id uuid,version_id uuid)
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := auth.uid();
 v_questionnaire_id uuid;
 v_version_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_questionnaire_code is null or p_questionnaire_code !~ '^[A-Z0-9][A-Z0-9_-]{2,63}$'
  or p_title is null or length(btrim(p_title)) not between 3 and 160
  or p_category is null or length(btrim(p_category)) not between 2 and 80
  or p_description is null or length(btrim(p_description)) not between 10 and 4000
  or p_consent_text is null or length(btrim(p_consent_text)) not between 20 and 8000
  or (p_instrument_notes is not null and length(p_instrument_notes)>4000) then
  raise exception using errcode='22023',message='QUESTIONNAIRE_INPUT_INVALID';
 end if;

 insert into public.research_questionnaires(
  vdc_id,questionnaire_code,title,category,description,created_by
 ) values (
  p_vdc_id,p_questionnaire_code,btrim(p_title),btrim(p_category),btrim(p_description),v_actor
 ) returning id into v_questionnaire_id;

 insert into public.research_questionnaire_versions(
  vdc_id,questionnaire_id,version_number,status,consent_text,instrument_notes,created_by
 ) values (
  p_vdc_id,v_questionnaire_id,1,'draft',btrim(p_consent_text),nullif(btrim(p_instrument_notes),''),v_actor
 ) returning id into v_version_id;

 insert into public.research_questionnaire_events(
  vdc_id,questionnaire_id,questionnaire_version_id,actor_user_id,event_type,event_data
 ) values
  (p_vdc_id,v_questionnaire_id,v_version_id,v_actor,'questionnaire_created',
   jsonb_build_object('questionnaire_code',p_questionnaire_code,'title',btrim(p_title))),
  (p_vdc_id,v_questionnaire_id,v_version_id,v_actor,'version_created',
   jsonb_build_object('version_number',1));

 return query select v_questionnaire_id,v_version_id;
end;
$function$;

create or replace function public.research_create_questionnaire_version(
 p_vdc_id uuid,
 p_questionnaire_id uuid,
 p_consent_text text,
 p_instrument_notes text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := auth.uid();
 v_next_version integer;
 v_version_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if p_consent_text is null or length(btrim(p_consent_text)) not between 20 and 8000
  or (p_instrument_notes is not null and length(p_instrument_notes)>4000) then
  raise exception using errcode='22023',message='QUESTIONNAIRE_VERSION_INPUT_INVALID';
 end if;

 perform 1 from public.research_questionnaires q
 where q.id=p_questionnaire_id and q.vdc_id=p_vdc_id and q.is_active
 for update;
 if not found then
  raise exception using errcode='P0002',message='QUESTIONNAIRE_NOT_FOUND_OR_INACTIVE';
 end if;

 select coalesce(max(qv.version_number),0)+1 into v_next_version
 from public.research_questionnaire_versions qv
 where qv.questionnaire_id=p_questionnaire_id and qv.vdc_id=p_vdc_id;

 insert into public.research_questionnaire_versions(
  vdc_id,questionnaire_id,version_number,status,consent_text,instrument_notes,created_by
 ) values (
  p_vdc_id,p_questionnaire_id,v_next_version,'draft',btrim(p_consent_text),
  nullif(btrim(p_instrument_notes),''),v_actor
 ) returning id into v_version_id;

 insert into public.research_questionnaire_events(
  vdc_id,questionnaire_id,questionnaire_version_id,actor_user_id,event_type,event_data
 ) values (
  p_vdc_id,p_questionnaire_id,v_version_id,v_actor,'version_created',
  jsonb_build_object('version_number',v_next_version)
 );

 return v_version_id;
end;
$function$;

create or replace function public.research_save_questionnaire_draft(
 p_vdc_id uuid,
 p_version_id uuid,
 p_questions jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
 v_actor uuid := auth.uid();
 v_version public.research_questionnaire_versions%rowtype;
 v_question jsonb;
 v_option jsonb;
 v_rule jsonb;
 v_question_id uuid;
 v_source_id uuid;
 v_target_id uuid;
 v_question_ids jsonb := '{}'::jsonb;
 v_code text;
 v_source_code text;
 v_target_code text;
 v_response_type text;
 v_storage_classification text;
 v_sensitive boolean;
 v_required boolean;
 v_allow_skip boolean;
 v_sensitivity_reason text;
 v_question_text text;
 v_validation_rules jsonb;
 v_options jsonb;
 v_rules jsonb;
 v_rule_type text;
 v_operator text;
 v_comparison_value jsonb;
 v_question_count integer := 0;
 v_option_count integer := 0;
 v_rule_count integer := 0;
 v_option_code text;
 v_option_label text;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_MANAGEMENT_NOT_AUTHORISED';
 end if;
 if jsonb_typeof(p_questions) is distinct from 'array' then
  raise exception using errcode='22023',message='QUESTIONNAIRE_QUESTION_ARRAY_INVALID';
 end if;
 if jsonb_array_length(p_questions) not between 1 and 500 then
  raise exception using errcode='22023',message='QUESTIONNAIRE_QUESTION_ARRAY_INVALID';
 end if;

 select qv.* into v_version
 from public.research_questionnaire_versions qv
 where qv.id=p_version_id and qv.vdc_id=p_vdc_id
 for update;
 if not found then
  raise exception using errcode='P0002',message='QUESTIONNAIRE_VERSION_NOT_FOUND';
 end if;
 if v_version.status<>'draft' or v_version.immutable_at is not null then
  raise exception using errcode='55000',message='QUESTIONNAIRE_VERSION_IS_IMMUTABLE';
 end if;
 if exists (
  select 1 from public.research_interviews i
  where i.vdc_id=p_vdc_id and i.questionnaire_version_id=p_version_id
 ) then
  raise exception using errcode='55000',message='QUESTIONNAIRE_VERSION_ALREADY_USED';
 end if;
 if exists (
  select 1 from jsonb_array_elements(p_questions) q
  group by q.value->>'code' having count(*)>1
 ) then
  raise exception using errcode='22023',message='DUPLICATE_QUESTION_CODE';
 end if;

 -- Replace only an unused draft version. Published/used versions are immutable.
 delete from public.research_question_rules
 where vdc_id=p_vdc_id and questionnaire_version_id=p_version_id;
 delete from public.research_question_options
 where vdc_id=p_vdc_id and questionnaire_version_id=p_version_id;
 delete from public.research_questions
 where vdc_id=p_vdc_id and questionnaire_version_id=p_version_id;

 for v_question in select value from jsonb_array_elements(p_questions)
 loop
  v_code := v_question->>'code';
  v_question_text := v_question->>'text';
  v_response_type := v_question->>'responseType';
  v_required := coalesce((v_question->>'required')::boolean,false);
  v_sensitive := coalesce((v_question->>'sensitive')::boolean,false);
  v_sensitivity_reason := nullif(btrim(coalesce(v_question->>'sensitivityReason','')),'');
  v_allow_skip := coalesce((v_question->>'allowPreferNotToAnswer')::boolean,true);
  v_storage_classification := coalesce(v_question->>'storageClassification','protected_encrypted');
  v_validation_rules := coalesce(v_question->'validationRules','{}'::jsonb);
  v_options := coalesce(v_question->'options','[]'::jsonb);
  v_rules := coalesce(v_question->'rules','[]'::jsonb);

  if v_code is null or v_code !~ '^[A-Z][A-Z0-9_]{1,63}$'
   or v_question_text is null or length(btrim(v_question_text)) not between 3 and 2000
   or v_response_type is null
   or v_response_type not in ('short_text','long_text','integer','decimal','date','boolean','single_choice','multiple_choice','location','none')
   or v_storage_classification not in ('protected_encrypted','sensitive_encrypted','aggregate_safe')
   or jsonb_typeof(v_validation_rules) is distinct from 'object'
   or jsonb_typeof(v_options) is distinct from 'array'
   or jsonb_typeof(v_rules) is distinct from 'array' then
   raise exception using errcode='22023',message='QUESTION_DEFINITION_INVALID';
  end if;

  if v_sensitive and (v_required or not v_allow_skip or v_sensitivity_reason is null
    or v_storage_classification<>'sensitive_encrypted') then
   raise exception using errcode='22023',message='SENSITIVE_QUESTION_POLICY_INVALID';
  end if;
  if v_storage_classification='aggregate_safe'
   and (v_sensitive or v_response_type not in ('integer','decimal','boolean','single_choice','multiple_choice','date')) then
   raise exception using errcode='22023',message='AGGREGATE_SAFE_QUESTION_TYPE_INVALID';
  end if;
  if v_response_type='none' and v_required then
   raise exception using errcode='22023',message='INSTRUCTION_QUESTION_CANNOT_BE_REQUIRED';
  end if;
  if v_response_type in ('single_choice','multiple_choice') and jsonb_array_length(v_options)<1 then
   raise exception using errcode='22023',message='CHOICE_QUESTION_OPTIONS_REQUIRED';
  end if;
  if v_response_type not in ('single_choice','multiple_choice') and jsonb_array_length(v_options)>0 then
   raise exception using errcode='22023',message='OPTIONS_NOT_ALLOWED_FOR_RESPONSE_TYPE';
  end if;

  insert into public.research_questions(
   vdc_id,questionnaire_version_id,question_code,question_text,help_text,section_code,
   display_order,response_type,is_required,is_sensitive,sensitivity_reason,
   allow_prefer_not_to_answer,validation_rules,storage_classification
  ) values (
   p_vdc_id,p_version_id,v_code,btrim(v_question_text),
   nullif(btrim(coalesce(v_question->>'helpText','')),''),
   nullif(btrim(coalesce(v_question->>'sectionCode','')),''),
   coalesce((v_question->>'displayOrder')::integer,0),
   v_response_type,v_required,v_sensitive,v_sensitivity_reason,
   v_allow_skip,v_validation_rules,v_storage_classification
  ) returning id into v_question_id;

  v_question_ids := v_question_ids || jsonb_build_object(v_code,v_question_id::text);
  v_question_count := v_question_count+1;

  for v_option in select value from jsonb_array_elements(v_options)
  loop
   v_option_code := v_option->>'code';
   v_option_label := v_option->>'label';
   if v_option_code is null or v_option_code !~ '^[a-zA-Z0-9][a-zA-Z0-9_-]{0,63}$'
    or v_option_label is null or length(btrim(v_option_label)) not between 1 and 160 then
    raise exception using errcode='22023',message='QUESTION_OPTION_INVALID';
   end if;
   insert into public.research_question_options(
    vdc_id,questionnaire_version_id,question_id,option_code,option_label,
    display_order,is_active
   ) values (
    p_vdc_id,p_version_id,v_question_id,v_option_code,btrim(v_option_label),
    coalesce((v_option->>'displayOrder')::integer,0),true
   );
   v_option_count := v_option_count+1;
  end loop;
 end loop;

 -- Resolve rules only after all question IDs exist, preventing cross-version references.
 for v_question in select value from jsonb_array_elements(p_questions)
 loop
  v_target_code := v_question->>'code';
  v_target_id := (v_question_ids->>v_target_code)::uuid;
  v_rules := coalesce(v_question->'rules','[]'::jsonb);
  for v_rule in select value from jsonb_array_elements(v_rules)
  loop
   v_source_code := v_rule->>'sourceQuestionCode';
   v_source_id := (v_question_ids->>v_source_code)::uuid;
   v_rule_type := v_rule->>'ruleType';
   v_operator := v_rule->>'operator';
   v_comparison_value := v_rule->'comparisonValue';
   if v_source_id is null or v_target_id is null or v_source_id=v_target_id
    or v_rule_type not in ('show','hide','require','follow_up','skip_to')
    or v_operator not in ('equals','not_equals','contains','not_contains','greater_than','less_than','answered','not_answered') then
    raise exception using errcode='22023',message='QUESTION_ROUTING_RULE_INVALID';
   end if;
   insert into public.research_question_rules(
    vdc_id,questionnaire_version_id,source_question_id,target_question_id,
    rule_type,operator,comparison_value
   ) values (
    p_vdc_id,p_version_id,v_source_id,v_target_id,v_rule_type,v_operator,v_comparison_value
   );
   v_rule_count := v_rule_count+1;
  end loop;
 end loop;

 insert into public.research_questionnaire_events(
  vdc_id,questionnaire_id,questionnaire_version_id,actor_user_id,event_type,event_data
 ) values (
  p_vdc_id,v_version.questionnaire_id,p_version_id,v_actor,'draft_saved',
  jsonb_build_object('question_count',v_question_count,'option_count',v_option_count,'rule_count',v_rule_count)
 );

 return jsonb_build_object(
  'version_id',p_version_id,
  'question_count',v_question_count,
  'option_count',v_option_count,
  'rule_count',v_rule_count
 );
end;
$function$;

revoke execute on function public.research_create_questionnaire(uuid,text,text,text,text,text,text)
 from public,anon;
grant execute on function public.research_create_questionnaire(uuid,text,text,text,text,text,text) to authenticated;
revoke execute on function public.research_create_questionnaire_version(uuid,uuid,text,text)
 from public,anon;
grant execute on function public.research_create_questionnaire_version(uuid,uuid,text,text) to authenticated;
revoke execute on function public.research_save_questionnaire_draft(uuid,uuid,jsonb)
 from public,anon;
grant execute on function public.research_save_questionnaire_draft(uuid,uuid,jsonb) to authenticated;

commit;
