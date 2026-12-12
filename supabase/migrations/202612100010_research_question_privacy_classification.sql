-- Question-level privacy classification for versioned Research instruments.
-- Existing unclassified questions are treated as protected/encrypted by default.
-- No respondent-response tables, collection endpoints, or live fieldwork are enabled.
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
   ) order by ordinality
  ),'[]'::jsonb)
  from jsonb_array_elements(p_schema) with ordinality as questions(q,ordinality))
 else p_schema end;
$function$;
revoke all on function public.research_normalize_question_schema(jsonb) from public,anon,authenticated;

create or replace function public.research_validate_question_schema(p_schema jsonb)
returns boolean language plpgsql immutable set search_path=''
as $function$
declare
 q jsonb; qid text; qtype text; seen text[]:='{}'; opts jsonb;
 qlabel text; v_schema jsonb; v_storage text; v_sensitivity text;
 v_risk text; v_justification text; v_aggregation_justification text;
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
  if qtype is null or qtype not in ('text','integer','decimal','boolean','single_choice','multi_choice','date') then return false; end if;
  if jsonb_typeof(q->'required') is distinct from 'boolean'
    or jsonb_typeof(q->'allow_decline') is distinct from 'boolean' then return false; end if;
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
   if jsonb_typeof(opts)<>'array' or jsonb_array_length(opts) not between 2 and 30 then return false; end if;
   if exists(select 1 from jsonb_array_elements(opts) o
    where jsonb_typeof(o)<>'string' or length(btrim(o#>>'{}')) not between 1 and 100) then return false; end if;
  elsif q ? 'options' then
   return false;
  end if;
  seen:=array_append(seen,qid);
 end loop;
 return true;
exception when others then return false;
end;$function$;
revoke all on function public.research_validate_question_schema(jsonb) from public,anon,authenticated;

create or replace function public.research_create_instrument(
 p_vdc_id uuid,p_study_id uuid,p_code text,p_version text,p_title text,p_purpose text,p_question_schema jsonb
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_id uuid; v_digest text; v_schema jsonb;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_instruments',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_INSTRUMENT_MANAGEMENT_NOT_AUTHORISED';
 end if;
 v_schema:=public.research_normalize_question_schema(p_question_schema);
 if p_code is null or length(p_code) not between 3 and 40 or p_code !~ '^[A-Z0-9]' or p_code ~ '[^A-Z0-9_-]'
  or p_version is null or length(btrim(p_version)) not between 1 and 40
  or p_title is null or length(btrim(p_title)) not between 3 and 160
  or p_purpose is null or length(btrim(p_purpose)) not between 10 and 2000
  or not public.research_validate_question_schema(v_schema) then
  raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_DEFINITION_INVALID';
 end if;
 if not exists(select 1 from public.research_studies s where s.id=p_study_id and s.vdc_id=p_vdc_id and s.status='approved') then
  raise exception using errcode='42501',message='RESEARCH_STUDY_NOT_APPROVED';
 end if;
 v_digest:=public.research_instrument_content_digest(p_code,btrim(p_version),btrim(p_title),btrim(p_purpose),v_schema);
 insert into public.research_instruments(vdc_id,study_id,instrument_code,instrument_version,title,purpose,question_schema,content_digest,created_by)
 values(p_vdc_id,p_study_id,p_code,btrim(p_version),btrim(p_title),btrim(p_purpose),v_schema,v_digest,v_actor)
 returning id into v_id;
 insert into public.research_instrument_events(vdc_id,instrument_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,v_id,v_actor,'instrument_created',jsonb_build_object('code',p_code,'version',btrim(p_version),'question_count',jsonb_array_length(v_schema),'content_digest',v_digest));
 return v_id;
end;$function$;
revoke all on function public.research_create_instrument(uuid,uuid,text,text,text,text,jsonb) from public,anon,authenticated;
grant execute on function public.research_create_instrument(uuid,uuid,text,text,text,text,jsonb) to authenticated;

create or replace function public.research_submit_instrument(p_vdc_id uuid,p_instrument_id uuid)
returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_item public.research_instruments%rowtype;
 v_schema jsonb; v_digest text;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_instruments',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_INSTRUMENT_MANAGEMENT_NOT_AUTHORISED'; end if;
 select * into v_item from public.research_instruments where id=p_instrument_id and vdc_id=p_vdc_id for update;
 if not found or v_item.status<>'draft' then raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_NOT_DRAFT'; end if;
 v_schema:=public.research_normalize_question_schema(v_item.question_schema);
 if not public.research_validate_question_schema(v_schema) then
  raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_PRIVACY_CLASSIFICATION_INVALID'; end if;
 v_digest:=public.research_instrument_content_digest(v_item.instrument_code,v_item.instrument_version,v_item.title,v_item.purpose,v_schema);
 update public.research_instruments set question_schema=v_schema,content_digest=v_digest,status='submitted',updated_at=now()
 where id=p_instrument_id and vdc_id=p_vdc_id;
 insert into public.research_instrument_events(vdc_id,instrument_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_instrument_id,v_actor,'instrument_submitted',
  jsonb_build_object('content_digest',v_digest,'question_count',jsonb_array_length(v_schema)));
 return p_instrument_id;
end;$function$;
revoke all on function public.research_submit_instrument(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_submit_instrument(uuid,uuid) to authenticated;

create or replace function public.research_decide_instrument(
 p_vdc_id uuid,p_instrument_id uuid,p_decision text,p_note text default null
) returns uuid language plpgsql security definer set search_path=''
as $function$
declare v_actor uuid:=auth.uid(); v_item public.research_instruments%rowtype;
 v_schema jsonb; v_digest text;
begin
 if v_actor is null or not public.has_vdc_permission('approve_research_instruments',p_vdc_id)
  or public.has_vdc_permission('manage_research_instruments',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_INSTRUMENT_APPROVAL_NOT_AUTHORISED_OR_ROLE_CONFLICT';
 end if;
 if p_decision is null or p_decision not in ('approve','reject')
  or (p_decision='reject' and length(btrim(coalesce(p_note,''))) not between 5 and 2000)
  or (p_decision='approve' and p_note is not null and length(p_note)>2000) then
  raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_DECISION_INVALID';
 end if;
 select * into v_item from public.research_instruments
 where id=p_instrument_id and vdc_id=p_vdc_id for update;
 if not found or v_item.status<>'submitted' or v_item.created_by=v_actor then
  raise exception using errcode='42501',message='INDEPENDENT_INSTRUMENT_APPROVAL_REQUIRED';
 end if;
 if p_decision='approve' then
  v_schema:=public.research_normalize_question_schema(v_item.question_schema);
  if not public.research_validate_question_schema(v_schema) then
   raise exception using errcode='22023',message='RESEARCH_INSTRUMENT_PRIVACY_CLASSIFICATION_INVALID';
  end if;
 else
  v_schema:=v_item.question_schema;
 end if;
 v_digest:=public.research_instrument_content_digest(v_item.instrument_code,v_item.instrument_version,v_item.title,v_item.purpose,v_schema);
 update public.research_instruments
 set status=case p_decision when 'approve' then 'approved' else 'rejected' end,
  question_schema=v_schema,content_digest=v_digest,
  approved_by=case when p_decision='approve' then v_actor else null end,
  approved_at=case when p_decision='approve' then now() else null end,
  approval_note=nullif(btrim(coalesce(p_note,'')),''),
  updated_at=now()
 where id=p_instrument_id and vdc_id=p_vdc_id;
 insert into public.research_instrument_events(vdc_id,instrument_id,actor_user_id,event_type,event_data)
 values(p_vdc_id,p_instrument_id,v_actor,
  case p_decision when 'approve' then 'instrument_approved' else 'instrument_rejected' end,
  jsonb_build_object('note',nullif(btrim(coalesce(p_note,'')),''),'content_digest',case when p_decision='approve' then v_digest else null end));
 return p_instrument_id;
end;$function$;
revoke all on function public.research_decide_instrument(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.research_decide_instrument(uuid,uuid,text,text) to authenticated;

commit;
