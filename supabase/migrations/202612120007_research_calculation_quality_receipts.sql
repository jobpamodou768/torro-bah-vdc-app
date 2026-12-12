-- Persist independent, policy-bound quality assessments for manual aggregate calculation drafts.
-- Assessment results remain unverified: this does not establish respondent provenance or activate fieldwork.
begin;

create table if not exists public.research_calculation_draft_quality_receipts (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 draft_id uuid not null references public.research_calculation_drafts(id) on delete restrict,
 indicator_id uuid not null,
 indicator_version_id uuid not null,
 reviewer_user_id uuid not null references auth.users(id) on delete restrict,
 policy_digest text not null check (policy_digest ~ '^[0-9a-f]{64}$'),
 receipt jsonb not null check (jsonb_typeof(receipt)='object'),
 receipt_canonical text not null,
 receipt_hash text not null check (receipt_hash ~ '^[0-9a-f]{64}$'),
 created_at timestamptz not null default clock_timestamp(),
 unique(vdc_id,draft_id),
 foreign key(indicator_version_id,vdc_id,indicator_id)
  references public.research_indicator_versions(id,vdc_id,indicator_id) on delete restrict,
 check (receipt_canonical=receipt::text),
 check (receipt_hash=encode(extensions.digest(convert_to(receipt_canonical,'UTF8'),'sha256'),'hex')),
 check (receipt->>'vdcId'=vdc_id::text),
 check (receipt->>'draftId'=draft_id::text),
 check (receipt->>'indicatorId'=indicator_id::text),
 check (receipt->>'draftEntryHash' is not null),
 check (receipt->>'indicatorVersionId'=indicator_version_id::text),
 check (receipt->>'reviewerId'=reviewer_user_id::text),
 check (receipt->>'policyDigest'=policy_digest),
 check (receipt->>'verificationStatus'='not_verified'
  and receipt->>'publicationEligible'='false'
  and receipt->>'sourceOrigin'='manual_aggregate_entry')
);

create index if not exists research_calculation_quality_receipts_vdc_time_idx
 on public.research_calculation_draft_quality_receipts(vdc_id,created_at desc);

alter table public.research_calculation_draft_quality_receipts enable row level security;
revoke all on public.research_calculation_draft_quality_receipts from public,anon,authenticated;

create or replace function public.research_calculation_quality_receipt_reject_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_RECEIPT_IS_IMMUTABLE';
end;
$function$;
revoke all on function public.research_calculation_quality_receipt_reject_mutation() from public,anon,authenticated;
drop trigger if exists research_calculation_quality_receipts_immutable
 on public.research_calculation_draft_quality_receipts;
create trigger research_calculation_quality_receipts_immutable
 before update or delete on public.research_calculation_draft_quality_receipts
 for each row execute function public.research_calculation_quality_receipt_reject_mutation();

create or replace function public.research_assess_calculation_draft_quality(
 p_vdc_id uuid,p_draft_id uuid,p_question_results jsonb
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_draft public.research_calculation_drafts%rowtype;
 v_version public.research_indicator_versions%rowtype;
 v_policy jsonb;
 v_source_lineage jsonb;
 v_policy_digest text;
 v_expected_questions integer;
 v_result jsonb;
 v_question_id text;
 v_binding_ids jsonb;
 v_expected_bindings integer;
 v_matched_bindings integer;
 v_eligible bigint;
 v_valid bigint;
 v_missing bigint;
 v_invalid bigint;
 v_not_applicable bigint;
 v_missing_rate numeric;
 v_invalid_rate numeric;
 v_flags jsonb;
 v_item_status text;
 v_results jsonb:='[]'::jsonb;
 v_overall_status text:='pass';
 v_receipt jsonb;
 v_canonical text;
 v_hash text;
 v_created_at timestamptz:=clock_timestamp();
begin
 if v_actor is null or not public.has_vdc_permission('review_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_QUALITY_REVIEW_NOT_AUTHORISED';
 end if;

 select * into v_draft from public.research_calculation_drafts
 where id=p_draft_id and vdc_id=p_vdc_id for update;
 if not found then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_DRAFT_NOT_FOUND';
 end if;
 if v_draft.actor_user_id=v_actor then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_QUALITY_REVIEW_MUST_BE_INDEPENDENT';
 end if;

 select * into v_version from public.research_indicator_versions
 where id=v_draft.indicator_version_id and vdc_id=p_vdc_id
  and indicator_id=v_draft.indicator_id;
 if not found or v_version.definition_digest is null then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_INDICATOR_VERSION_INVALID';
 end if;
 if public.research_indicator_definition_digest(v_version.id,p_vdc_id) is distinct from v_version.definition_digest then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_INDICATOR_DIGEST_MISMATCH';
 end if;

 v_policy:=v_version.quality_rules;
 v_policy_digest:=v_version.definition_digest;
 if jsonb_typeof(v_policy) is distinct from 'object'
  or v_policy->>'policy_version' is distinct from 'research-quality-v1'
  or jsonb_typeof(v_policy->'minimum_valid_denominator') is distinct from 'number'
  or jsonb_typeof(v_policy->'minimum_valid_count') is distinct from 'number'
  or jsonb_typeof(v_policy->'maximum_missing_rate') is distinct from 'number'
  or jsonb_typeof(v_policy->'maximum_invalid_rate') is distinct from 'number' then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_POLICY_INVALID';
 end if;
 if (v_policy->>'minimum_valid_denominator') !~ '^[0-9]+  or coalesce(jsonb_array_length(p_question_results),0)=0 then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_RESULTS_REQUIRED';
 end if;

 select count(distinct b.question_id) into v_expected_questions
 from public.research_indicator_source_bindings b
 join public.research_instruments i
  on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
  and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
 where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id and i.status='approved';
 if v_expected_questions=0 or jsonb_array_length(p_question_results)<>v_expected_questions then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_QUESTION_SET_INCOMPLETE';
 end if;

 for v_result in select value from jsonb_array_elements(p_question_results)
 loop
  v_question_id:=v_result->>'questionId';
  v_binding_ids:=v_result->'sourceBindingIds';
  if coalesce(v_question_id,'') !~ '^[a-z][a-z0-9_]{1,39}   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_LINEAGE_INVALID';
  end if;
  if exists (
   select 1 from jsonb_array_elements_text(v_binding_ids) x(value)
   group by x.value having count(*)>1
  ) then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_BINDING_DUPLICATED';
  end if;

  select count(*),count(*) filter(where b.id::text in (
   select jsonb_array_elements_text(v_binding_ids)
  )),
  coalesce(jsonb_agg(jsonb_build_object(
   'bindingId',b.id,'instrumentId',b.instrument_id,
   'instrumentVersion',b.instrument_version,'instrumentDigest',b.instrument_digest,
   'questionId',b.question_id,'sourceRole',b.source_role
  ) order by b.id),'[]'::jsonb)
  into v_expected_bindings,v_matched_bindings,v_source_lineage
  from public.research_indicator_source_bindings b
  join public.research_instruments i
   on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
   and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
  where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id
   and b.question_id=v_question_id and i.status='approved';
  if v_expected_bindings=0 or v_expected_bindings<>jsonb_array_length(v_binding_ids)
   or v_matched_bindings<>v_expected_bindings then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_BINDING_MISMATCH';
  end if;

  if jsonb_typeof(v_result->'eligibleCount') is distinct from 'number'
   or jsonb_typeof(v_result->'validCount') is distinct from 'number'
   or jsonb_typeof(v_result->'missingCount') is distinct from 'number'
   or jsonb_typeof(v_result->'invalidCount') is distinct from 'number'
   or jsonb_typeof(v_result->'notApplicableCount') is distinct from 'number'
   or coalesce(v_result->>'eligibleCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'validCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'missingCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'invalidCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'notApplicableCount','') !~ '^[0-9]+$' then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_COUNTS_INVALID';
  end if;
  v_eligible:=(v_result->>'eligibleCount')::bigint;
  v_valid:=(v_result->>'validCount')::bigint;
  v_missing:=(v_result->>'missingCount')::bigint;
  v_invalid:=(v_result->>'invalidCount')::bigint;
  v_not_applicable:=(v_result->>'notApplicableCount')::bigint;
  if v_eligible>9007199254740991 or v_valid>9007199254740991
   or v_missing>9007199254740991 or v_invalid>9007199254740991
   or v_not_applicable>9007199254740991
   or v_valid::numeric+v_missing::numeric+v_invalid::numeric+v_not_applicable::numeric<>v_eligible::numeric then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_COUNTS_DO_NOT_RECONCILE';
  end if;

  v_flags:='[]'::jsonb;
  if v_eligible=0 then
   v_flags:=v_flags||jsonb_build_array('no_eligible_cases');
   v_missing_rate:=null; v_invalid_rate:=null;
  else
   v_missing_rate:=round(v_missing::numeric/v_eligible::numeric,4);
   v_invalid_rate:=round(v_invalid::numeric/v_eligible::numeric,4);
   if v_missing_rate>(v_policy->>'maximum_missing_rate')::numeric then
    v_flags:=v_flags||jsonb_build_array('missing_rate_exceeds_policy');
   end if;
   if v_invalid_rate>(v_policy->>'maximum_invalid_rate')::numeric then
    v_flags:=v_flags||jsonb_build_array('invalid_rate_exceeds_policy');
   end if;
  end if;
  if v_eligible<(v_policy->>'minimum_valid_denominator')::bigint then
   v_flags:=v_flags||jsonb_build_array('eligible_count_below_policy');
  end if;
  if v_valid<(v_policy->>'minimum_valid_count')::bigint then
   v_flags:=v_flags||jsonb_build_array('valid_count_below_policy');
  end if;
  v_item_status:=case when jsonb_array_length(v_flags)=0 then 'pass' else 'fail' end;
  if v_item_status='fail' then v_overall_status:='fail'; end if;

  v_results:=v_results||jsonb_build_array(jsonb_build_object(
   'questionId',v_question_id,'sourceBindingIds',v_binding_ids,'sourceLineage',v_source_lineage,
   'eligibleCount',v_eligible,'validCount',v_valid,'missingCount',v_missing,
   'invalidCount',v_invalid,'notApplicableCount',v_not_applicable,
   'missingRate',v_missing_rate,'invalidRate',v_invalid_rate,
   'status',v_item_status,'flags',v_flags
  ));
 end loop;

 if exists (
  select 1 from jsonb_array_elements(v_results) x(value)
  group by x.value->>'questionId' having count(*)>1
 ) then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_QUESTION_DUPLICATED';
 end if;

 if exists(select 1 from public.research_calculation_draft_quality_receipts
  where vdc_id=p_vdc_id and draft_id=p_draft_id) then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_RECEIPT_ALREADY_EXISTS';
 end if;

 v_receipt:=jsonb_build_object(
  'receiptVersion','research-calculation-quality-v1',
  'vdcId',p_vdc_id,'draftId',p_draft_id,
  'indicatorId',v_version.indicator_id,
  'indicatorVersionId',v_version.id,
  'draftEntryHash',v_draft.entry_hash,
  'draftSequence',v_draft.chain_sequence,
  'policyVersion',v_policy->>'policy_version',
  'policyRules',v_policy,
  'policyDigest',v_policy_digest,
  'assessmentStatus',v_overall_status,
  'verificationStatus','not_verified',
  'publicationEligible',false,
  'sourceOrigin','manual_aggregate_entry',
  'reviewerId',v_actor,
  'reviewedAt',to_char(v_created_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'questionCount',jsonb_array_length(v_results),
  'results',v_results
 );
 v_canonical:=v_receipt::text;
 v_hash:=encode(extensions.digest(convert_to(v_canonical,'UTF8'),'sha256'),'hex');
 insert into public.research_calculation_draft_quality_receipts(
  vdc_id,draft_id,indicator_id,indicator_version_id,reviewer_user_id,policy_digest,
  receipt,receipt_canonical,receipt_hash,created_at
 ) values(
  p_vdc_id,p_draft_id,v_version.indicator_id,v_version.id,v_actor,v_policy_digest,
  v_receipt,v_canonical,v_hash,v_created_at
 );
 return jsonb_build_object('receipt',v_receipt,'receiptHash',v_hash,'createdAt',v_created_at);
end;
$function$;
revoke all on function public.research_assess_calculation_draft_quality(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.research_assess_calculation_draft_quality(uuid,uuid,jsonb) to authenticated;

create or replace function public.research_get_calculation_draft_quality(
 p_vdc_id uuid,p_draft_id uuid
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare v_receipt public.research_calculation_draft_quality_receipts%rowtype;
begin
 if auth.uid() is null or (
  not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_QUALITY_READ_NOT_AUTHORISED';
 end if;
 select * into v_receipt from public.research_calculation_draft_quality_receipts
 where vdc_id=p_vdc_id and draft_id=p_draft_id;
 if not found then return null; end if;
 return jsonb_build_object('receipt',v_receipt.receipt,
  'receiptHash',v_receipt.receipt_hash,'createdAt',v_receipt.created_at);
end;
$function$;
revoke all on function public.research_get_calculation_draft_quality(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_get_calculation_draft_quality(uuid,uuid) to authenticated;

commit;

   or jsonb_typeof(v_binding_ids) is distinct from 'array'
   or coalesce(jsonb_array_length(v_binding_ids),0)=0 then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_LINEAGE_INVALID';
  end if;
  if exists (
   select 1 from jsonb_array_elements_text(v_binding_ids) x(value)
   group by x.value having count(*)>1
  ) then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_BINDING_DUPLICATED';
  end if;

  select count(*),count(*) filter(where b.id::text in (
   select jsonb_array_elements_text(v_binding_ids)
  ))
  into v_expected_bindings,v_matched_bindings
  from public.research_indicator_source_bindings b
  join public.research_instruments i
   on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
   and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
  where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id
   and b.question_id=v_question_id and i.status='approved';
  if v_expected_bindings=0 or v_expected_bindings<>jsonb_array_length(v_binding_ids)
   or v_matched_bindings<>v_expected_bindings then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_BINDING_MISMATCH';
  end if;

  if jsonb_typeof(v_result->'eligibleCount')<>'number'
   or jsonb_typeof(v_result->'validCount')<>'number'
   or jsonb_typeof(v_result->'missingCount')<>'number'
   or jsonb_typeof(v_result->'invalidCount')<>'number'
   or jsonb_typeof(v_result->'notApplicableCount')<>'number'
   or coalesce(v_result->>'eligibleCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'validCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'missingCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'invalidCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'notApplicableCount','') !~ '^[0-9]+$' then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_COUNTS_INVALID';
  end if;
  v_eligible:=(v_result->>'eligibleCount')::bigint;
  v_valid:=(v_result->>'validCount')::bigint;
  v_missing:=(v_result->>'missingCount')::bigint;
  v_invalid:=(v_result->>'invalidCount')::bigint;
  v_not_applicable:=(v_result->>'notApplicableCount')::bigint;
  if v_eligible>9007199254740991 or v_valid>9007199254740991
   or v_missing>9007199254740991 or v_invalid>9007199254740991
   or v_not_applicable>9007199254740991
   or v_valid::numeric+v_missing::numeric+v_invalid::numeric+v_not_applicable::numeric<>v_eligible::numeric then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_COUNTS_DO_NOT_RECONCILE';
  end if;

  v_flags:='[]'::jsonb;
  if v_eligible=0 then
   v_flags:=v_flags||jsonb_build_array('no_eligible_cases');
   v_missing_rate:=null; v_invalid_rate:=null;
  else
   v_missing_rate:=round(v_missing::numeric/v_eligible::numeric,4);
   v_invalid_rate:=round(v_invalid::numeric/v_eligible::numeric,4);
   if v_missing_rate>(v_policy->>'maximum_missing_rate')::numeric then
    v_flags:=v_flags||jsonb_build_array('missing_rate_exceeds_policy');
   end if;
   if v_invalid_rate>(v_policy->>'maximum_invalid_rate')::numeric then
    v_flags:=v_flags||jsonb_build_array('invalid_rate_exceeds_policy');
   end if;
  end if;
  if v_eligible<(v_policy->>'minimum_valid_denominator')::bigint then
   v_flags:=v_flags||jsonb_build_array('eligible_count_below_policy');
  end if;
  if v_valid<(v_policy->>'minimum_valid_count')::bigint then
   v_flags:=v_flags||jsonb_build_array('valid_count_below_policy');
  end if;
  v_item_status:=case when jsonb_array_length(v_flags)=0 then 'pass' else 'fail' end;
  if v_item_status='fail' then v_overall_status:='fail'; end if;

  v_results:=v_results||jsonb_build_array(jsonb_build_object(
   'questionId',v_question_id,'sourceBindingIds',v_binding_ids,
   'eligibleCount',v_eligible,'validCount',v_valid,'missingCount',v_missing,
   'invalidCount',v_invalid,'notApplicableCount',v_not_applicable,
   'missingRate',v_missing_rate,'invalidRate',v_invalid_rate,
   'status',v_item_status,'flags',v_flags
  ));
 end loop;

 if exists (
  select 1 from jsonb_array_elements(v_results) x(value)
  group by x.value->>'questionId' having count(*)>1
 ) then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_QUESTION_DUPLICATED';
 end if;

 if exists(select 1 from public.research_calculation_draft_quality_receipts
  where vdc_id=p_vdc_id and draft_id=p_draft_id) then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_RECEIPT_ALREADY_EXISTS';
 end if;

 v_receipt:=jsonb_build_object(
  'receiptVersion','research-calculation-quality-v1',
  'vdcId',p_vdc_id,'draftId',p_draft_id,
  'indicatorVersionId',v_version.id,
  'policyVersion',v_policy->>'policy_version',
  'policyDigest',v_policy_digest,
  'assessmentStatus',v_overall_status,
  'verificationStatus','not_verified',
  'publicationEligible',false,
  'sourceOrigin','manual_aggregate_entry',
  'reviewerId',v_actor,
  'reviewedAt',to_char(v_created_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'questionCount',jsonb_array_length(v_results),
  'results',v_results
 );
 v_canonical:=v_receipt::text;
 v_hash:=encode(extensions.digest(convert_to(v_canonical,'UTF8'),'sha256'),'hex');
 insert into public.research_calculation_draft_quality_receipts(
  vdc_id,draft_id,indicator_version_id,reviewer_user_id,policy_digest,
  receipt,receipt_canonical,receipt_hash,created_at
 ) values(
  p_vdc_id,p_draft_id,v_version.id,v_actor,v_policy_digest,
  v_receipt,v_canonical,v_hash,v_created_at
 );
 return jsonb_build_object('receipt',v_receipt,'receiptHash',v_hash,'createdAt',v_created_at);
end;
$function$;
revoke all on function public.research_assess_calculation_draft_quality(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.research_assess_calculation_draft_quality(uuid,uuid,jsonb) to authenticated;

create or replace function public.research_get_calculation_draft_quality(
 p_vdc_id uuid,p_draft_id uuid
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare v_receipt public.research_calculation_draft_quality_receipts%rowtype;
begin
 if auth.uid() is null or (
  not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_QUALITY_READ_NOT_AUTHORISED';
 end if;
 select * into v_receipt from public.research_calculation_draft_quality_receipts
 where vdc_id=p_vdc_id and draft_id=p_draft_id;
 if not found then return null; end if;
 return jsonb_build_object('receipt',v_receipt.receipt,
  'receiptHash',v_receipt.receipt_hash,'createdAt',v_receipt.created_at);
end;
$function$;
revoke all on function public.research_get_calculation_draft_quality(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_get_calculation_draft_quality(uuid,uuid) to authenticated;

commit;

  or (v_policy->>'minimum_valid_count') !~ '^[0-9]+  or coalesce(jsonb_array_length(p_question_results),0)=0 then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_RESULTS_REQUIRED';
 end if;

 select count(distinct b.question_id) into v_expected_questions
 from public.research_indicator_source_bindings b
 join public.research_instruments i
  on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
  and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
 where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id and i.status='approved';
 if v_expected_questions=0 or jsonb_array_length(p_question_results)<>v_expected_questions then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_QUESTION_SET_INCOMPLETE';
 end if;

 for v_result in select value from jsonb_array_elements(p_question_results)
 loop
  v_question_id:=v_result->>'questionId';
  v_binding_ids:=v_result->'sourceBindingIds';
  if coalesce(v_question_id,'') !~ '^[a-z][a-z0-9_]{1,39}   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_LINEAGE_INVALID';
  end if;
  if exists (
   select 1 from jsonb_array_elements_text(v_binding_ids) x(value)
   group by x.value having count(*)>1
  ) then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_BINDING_DUPLICATED';
  end if;

  select count(*),count(*) filter(where b.id::text in (
   select jsonb_array_elements_text(v_binding_ids)
  )),
  coalesce(jsonb_agg(jsonb_build_object(
   'bindingId',b.id,'instrumentId',b.instrument_id,
   'instrumentVersion',b.instrument_version,'instrumentDigest',b.instrument_digest,
   'questionId',b.question_id,'sourceRole',b.source_role
  ) order by b.id),'[]'::jsonb)
  into v_expected_bindings,v_matched_bindings,v_source_lineage
  from public.research_indicator_source_bindings b
  join public.research_instruments i
   on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
   and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
  where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id
   and b.question_id=v_question_id and i.status='approved';
  if v_expected_bindings=0 or v_expected_bindings<>jsonb_array_length(v_binding_ids)
   or v_matched_bindings<>v_expected_bindings then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_BINDING_MISMATCH';
  end if;

  if jsonb_typeof(v_result->'eligibleCount') is distinct from 'number'
   or jsonb_typeof(v_result->'validCount') is distinct from 'number'
   or jsonb_typeof(v_result->'missingCount') is distinct from 'number'
   or jsonb_typeof(v_result->'invalidCount') is distinct from 'number'
   or jsonb_typeof(v_result->'notApplicableCount') is distinct from 'number'
   or coalesce(v_result->>'eligibleCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'validCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'missingCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'invalidCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'notApplicableCount','') !~ '^[0-9]+$' then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_COUNTS_INVALID';
  end if;
  v_eligible:=(v_result->>'eligibleCount')::bigint;
  v_valid:=(v_result->>'validCount')::bigint;
  v_missing:=(v_result->>'missingCount')::bigint;
  v_invalid:=(v_result->>'invalidCount')::bigint;
  v_not_applicable:=(v_result->>'notApplicableCount')::bigint;
  if v_eligible>9007199254740991 or v_valid>9007199254740991
   or v_missing>9007199254740991 or v_invalid>9007199254740991
   or v_not_applicable>9007199254740991
   or v_valid::numeric+v_missing::numeric+v_invalid::numeric+v_not_applicable::numeric<>v_eligible::numeric then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_COUNTS_DO_NOT_RECONCILE';
  end if;

  v_flags:='[]'::jsonb;
  if v_eligible=0 then
   v_flags:=v_flags||jsonb_build_array('no_eligible_cases');
   v_missing_rate:=null; v_invalid_rate:=null;
  else
   v_missing_rate:=round(v_missing::numeric/v_eligible::numeric,4);
   v_invalid_rate:=round(v_invalid::numeric/v_eligible::numeric,4);
   if v_missing_rate>(v_policy->>'maximum_missing_rate')::numeric then
    v_flags:=v_flags||jsonb_build_array('missing_rate_exceeds_policy');
   end if;
   if v_invalid_rate>(v_policy->>'maximum_invalid_rate')::numeric then
    v_flags:=v_flags||jsonb_build_array('invalid_rate_exceeds_policy');
   end if;
  end if;
  if v_eligible<(v_policy->>'minimum_valid_denominator')::bigint then
   v_flags:=v_flags||jsonb_build_array('eligible_count_below_policy');
  end if;
  if v_valid<(v_policy->>'minimum_valid_count')::bigint then
   v_flags:=v_flags||jsonb_build_array('valid_count_below_policy');
  end if;
  v_item_status:=case when jsonb_array_length(v_flags)=0 then 'pass' else 'fail' end;
  if v_item_status='fail' then v_overall_status:='fail'; end if;

  v_results:=v_results||jsonb_build_array(jsonb_build_object(
   'questionId',v_question_id,'sourceBindingIds',v_binding_ids,'sourceLineage',v_source_lineage,
   'eligibleCount',v_eligible,'validCount',v_valid,'missingCount',v_missing,
   'invalidCount',v_invalid,'notApplicableCount',v_not_applicable,
   'missingRate',v_missing_rate,'invalidRate',v_invalid_rate,
   'status',v_item_status,'flags',v_flags
  ));
 end loop;

 if exists (
  select 1 from jsonb_array_elements(v_results) x(value)
  group by x.value->>'questionId' having count(*)>1
 ) then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_QUESTION_DUPLICATED';
 end if;

 if exists(select 1 from public.research_calculation_draft_quality_receipts
  where vdc_id=p_vdc_id and draft_id=p_draft_id) then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_RECEIPT_ALREADY_EXISTS';
 end if;

 v_receipt:=jsonb_build_object(
  'receiptVersion','research-calculation-quality-v1',
  'vdcId',p_vdc_id,'draftId',p_draft_id,
  'indicatorId',v_version.indicator_id,
  'indicatorVersionId',v_version.id,
  'draftEntryHash',v_draft.entry_hash,
  'draftSequence',v_draft.chain_sequence,
  'policyVersion',v_policy->>'policy_version',
  'policyRules',v_policy,
  'policyDigest',v_policy_digest,
  'assessmentStatus',v_overall_status,
  'verificationStatus','not_verified',
  'publicationEligible',false,
  'sourceOrigin','manual_aggregate_entry',
  'reviewerId',v_actor,
  'reviewedAt',to_char(v_created_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'questionCount',jsonb_array_length(v_results),
  'results',v_results
 );
 v_canonical:=v_receipt::text;
 v_hash:=encode(extensions.digest(convert_to(v_canonical,'UTF8'),'sha256'),'hex');
 insert into public.research_calculation_draft_quality_receipts(
  vdc_id,draft_id,indicator_id,indicator_version_id,reviewer_user_id,policy_digest,
  receipt,receipt_canonical,receipt_hash,created_at
 ) values(
  p_vdc_id,p_draft_id,v_version.indicator_id,v_version.id,v_actor,v_policy_digest,
  v_receipt,v_canonical,v_hash,v_created_at
 );
 return jsonb_build_object('receipt',v_receipt,'receiptHash',v_hash,'createdAt',v_created_at);
end;
$function$;
revoke all on function public.research_assess_calculation_draft_quality(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.research_assess_calculation_draft_quality(uuid,uuid,jsonb) to authenticated;

create or replace function public.research_get_calculation_draft_quality(
 p_vdc_id uuid,p_draft_id uuid
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare v_receipt public.research_calculation_draft_quality_receipts%rowtype;
begin
 if auth.uid() is null or (
  not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_QUALITY_READ_NOT_AUTHORISED';
 end if;
 select * into v_receipt from public.research_calculation_draft_quality_receipts
 where vdc_id=p_vdc_id and draft_id=p_draft_id;
 if not found then return null; end if;
 return jsonb_build_object('receipt',v_receipt.receipt,
  'receiptHash',v_receipt.receipt_hash,'createdAt',v_receipt.created_at);
end;
$function$;
revoke all on function public.research_get_calculation_draft_quality(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_get_calculation_draft_quality(uuid,uuid) to authenticated;

commit;

   or jsonb_typeof(v_binding_ids) is distinct from 'array'
   or coalesce(jsonb_array_length(v_binding_ids),0)=0 then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_LINEAGE_INVALID';
  end if;
  if exists (
   select 1 from jsonb_array_elements_text(v_binding_ids) x(value)
   group by x.value having count(*)>1
  ) then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_BINDING_DUPLICATED';
  end if;

  select count(*),count(*) filter(where b.id::text in (
   select jsonb_array_elements_text(v_binding_ids)
  ))
  into v_expected_bindings,v_matched_bindings
  from public.research_indicator_source_bindings b
  join public.research_instruments i
   on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
   and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
  where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id
   and b.question_id=v_question_id and i.status='approved';
  if v_expected_bindings=0 or v_expected_bindings<>jsonb_array_length(v_binding_ids)
   or v_matched_bindings<>v_expected_bindings then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_BINDING_MISMATCH';
  end if;

  if jsonb_typeof(v_result->'eligibleCount')<>'number'
   or jsonb_typeof(v_result->'validCount')<>'number'
   or jsonb_typeof(v_result->'missingCount')<>'number'
   or jsonb_typeof(v_result->'invalidCount')<>'number'
   or jsonb_typeof(v_result->'notApplicableCount')<>'number'
   or coalesce(v_result->>'eligibleCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'validCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'missingCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'invalidCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'notApplicableCount','') !~ '^[0-9]+$' then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_COUNTS_INVALID';
  end if;
  v_eligible:=(v_result->>'eligibleCount')::bigint;
  v_valid:=(v_result->>'validCount')::bigint;
  v_missing:=(v_result->>'missingCount')::bigint;
  v_invalid:=(v_result->>'invalidCount')::bigint;
  v_not_applicable:=(v_result->>'notApplicableCount')::bigint;
  if v_eligible>9007199254740991 or v_valid>9007199254740991
   or v_missing>9007199254740991 or v_invalid>9007199254740991
   or v_not_applicable>9007199254740991
   or v_valid::numeric+v_missing::numeric+v_invalid::numeric+v_not_applicable::numeric<>v_eligible::numeric then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_COUNTS_DO_NOT_RECONCILE';
  end if;

  v_flags:='[]'::jsonb;
  if v_eligible=0 then
   v_flags:=v_flags||jsonb_build_array('no_eligible_cases');
   v_missing_rate:=null; v_invalid_rate:=null;
  else
   v_missing_rate:=round(v_missing::numeric/v_eligible::numeric,4);
   v_invalid_rate:=round(v_invalid::numeric/v_eligible::numeric,4);
   if v_missing_rate>(v_policy->>'maximum_missing_rate')::numeric then
    v_flags:=v_flags||jsonb_build_array('missing_rate_exceeds_policy');
   end if;
   if v_invalid_rate>(v_policy->>'maximum_invalid_rate')::numeric then
    v_flags:=v_flags||jsonb_build_array('invalid_rate_exceeds_policy');
   end if;
  end if;
  if v_eligible<(v_policy->>'minimum_valid_denominator')::bigint then
   v_flags:=v_flags||jsonb_build_array('eligible_count_below_policy');
  end if;
  if v_valid<(v_policy->>'minimum_valid_count')::bigint then
   v_flags:=v_flags||jsonb_build_array('valid_count_below_policy');
  end if;
  v_item_status:=case when jsonb_array_length(v_flags)=0 then 'pass' else 'fail' end;
  if v_item_status='fail' then v_overall_status:='fail'; end if;

  v_results:=v_results||jsonb_build_array(jsonb_build_object(
   'questionId',v_question_id,'sourceBindingIds',v_binding_ids,
   'eligibleCount',v_eligible,'validCount',v_valid,'missingCount',v_missing,
   'invalidCount',v_invalid,'notApplicableCount',v_not_applicable,
   'missingRate',v_missing_rate,'invalidRate',v_invalid_rate,
   'status',v_item_status,'flags',v_flags
  ));
 end loop;

 if exists (
  select 1 from jsonb_array_elements(v_results) x(value)
  group by x.value->>'questionId' having count(*)>1
 ) then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_QUESTION_DUPLICATED';
 end if;

 if exists(select 1 from public.research_calculation_draft_quality_receipts
  where vdc_id=p_vdc_id and draft_id=p_draft_id) then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_RECEIPT_ALREADY_EXISTS';
 end if;

 v_receipt:=jsonb_build_object(
  'receiptVersion','research-calculation-quality-v1',
  'vdcId',p_vdc_id,'draftId',p_draft_id,
  'indicatorVersionId',v_version.id,
  'policyVersion',v_policy->>'policy_version',
  'policyDigest',v_policy_digest,
  'assessmentStatus',v_overall_status,
  'verificationStatus','not_verified',
  'publicationEligible',false,
  'sourceOrigin','manual_aggregate_entry',
  'reviewerId',v_actor,
  'reviewedAt',to_char(v_created_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'questionCount',jsonb_array_length(v_results),
  'results',v_results
 );
 v_canonical:=v_receipt::text;
 v_hash:=encode(extensions.digest(convert_to(v_canonical,'UTF8'),'sha256'),'hex');
 insert into public.research_calculation_draft_quality_receipts(
  vdc_id,draft_id,indicator_version_id,reviewer_user_id,policy_digest,
  receipt,receipt_canonical,receipt_hash,created_at
 ) values(
  p_vdc_id,p_draft_id,v_version.id,v_actor,v_policy_digest,
  v_receipt,v_canonical,v_hash,v_created_at
 );
 return jsonb_build_object('receipt',v_receipt,'receiptHash',v_hash,'createdAt',v_created_at);
end;
$function$;
revoke all on function public.research_assess_calculation_draft_quality(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.research_assess_calculation_draft_quality(uuid,uuid,jsonb) to authenticated;

create or replace function public.research_get_calculation_draft_quality(
 p_vdc_id uuid,p_draft_id uuid
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare v_receipt public.research_calculation_draft_quality_receipts%rowtype;
begin
 if auth.uid() is null or (
  not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_QUALITY_READ_NOT_AUTHORISED';
 end if;
 select * into v_receipt from public.research_calculation_draft_quality_receipts
 where vdc_id=p_vdc_id and draft_id=p_draft_id;
 if not found then return null; end if;
 return jsonb_build_object('receipt',v_receipt.receipt,
  'receiptHash',v_receipt.receipt_hash,'createdAt',v_receipt.created_at);
end;
$function$;
revoke all on function public.research_get_calculation_draft_quality(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_get_calculation_draft_quality(uuid,uuid) to authenticated;

commit;

  or (v_policy->>'minimum_valid_denominator')::numeric<5
  or (v_policy->>'minimum_valid_count')::numeric<5
  or (v_policy->>'maximum_missing_rate')::numeric<0
  or (v_policy->>'maximum_missing_rate')::numeric>1
  or (v_policy->>'maximum_invalid_rate')::numeric<0
  or (v_policy->>'maximum_invalid_rate')::numeric>1 then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_POLICY_INVALID';
 end if;

 if jsonb_typeof(p_question_results) is distinct from 'array'
  or coalesce(jsonb_array_length(p_question_results),0)=0 then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_RESULTS_REQUIRED';
 end if;

 select count(distinct b.question_id) into v_expected_questions
 from public.research_indicator_source_bindings b
 join public.research_instruments i
  on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
  and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
 where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id and i.status='approved';
 if v_expected_questions=0 or jsonb_array_length(p_question_results)<>v_expected_questions then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_QUESTION_SET_INCOMPLETE';
 end if;

 for v_result in select value from jsonb_array_elements(p_question_results)
 loop
  v_question_id:=v_result->>'questionId';
  v_binding_ids:=v_result->'sourceBindingIds';
  if coalesce(v_question_id,'') !~ '^[a-z][a-z0-9_]{1,39}   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_LINEAGE_INVALID';
  end if;
  if exists (
   select 1 from jsonb_array_elements_text(v_binding_ids) x(value)
   group by x.value having count(*)>1
  ) then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_BINDING_DUPLICATED';
  end if;

  select count(*),count(*) filter(where b.id::text in (
   select jsonb_array_elements_text(v_binding_ids)
  )),
  coalesce(jsonb_agg(jsonb_build_object(
   'bindingId',b.id,'instrumentId',b.instrument_id,
   'instrumentVersion',b.instrument_version,'instrumentDigest',b.instrument_digest,
   'questionId',b.question_id,'sourceRole',b.source_role
  ) order by b.id),'[]'::jsonb)
  into v_expected_bindings,v_matched_bindings,v_source_lineage
  from public.research_indicator_source_bindings b
  join public.research_instruments i
   on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
   and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
  where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id
   and b.question_id=v_question_id and i.status='approved';
  if v_expected_bindings=0 or v_expected_bindings<>jsonb_array_length(v_binding_ids)
   or v_matched_bindings<>v_expected_bindings then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_BINDING_MISMATCH';
  end if;

  if jsonb_typeof(v_result->'eligibleCount') is distinct from 'number'
   or jsonb_typeof(v_result->'validCount') is distinct from 'number'
   or jsonb_typeof(v_result->'missingCount') is distinct from 'number'
   or jsonb_typeof(v_result->'invalidCount') is distinct from 'number'
   or jsonb_typeof(v_result->'notApplicableCount') is distinct from 'number'
   or coalesce(v_result->>'eligibleCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'validCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'missingCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'invalidCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'notApplicableCount','') !~ '^[0-9]+$' then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_COUNTS_INVALID';
  end if;
  v_eligible:=(v_result->>'eligibleCount')::bigint;
  v_valid:=(v_result->>'validCount')::bigint;
  v_missing:=(v_result->>'missingCount')::bigint;
  v_invalid:=(v_result->>'invalidCount')::bigint;
  v_not_applicable:=(v_result->>'notApplicableCount')::bigint;
  if v_eligible>9007199254740991 or v_valid>9007199254740991
   or v_missing>9007199254740991 or v_invalid>9007199254740991
   or v_not_applicable>9007199254740991
   or v_valid::numeric+v_missing::numeric+v_invalid::numeric+v_not_applicable::numeric<>v_eligible::numeric then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_COUNTS_DO_NOT_RECONCILE';
  end if;

  v_flags:='[]'::jsonb;
  if v_eligible=0 then
   v_flags:=v_flags||jsonb_build_array('no_eligible_cases');
   v_missing_rate:=null; v_invalid_rate:=null;
  else
   v_missing_rate:=round(v_missing::numeric/v_eligible::numeric,4);
   v_invalid_rate:=round(v_invalid::numeric/v_eligible::numeric,4);
   if v_missing_rate>(v_policy->>'maximum_missing_rate')::numeric then
    v_flags:=v_flags||jsonb_build_array('missing_rate_exceeds_policy');
   end if;
   if v_invalid_rate>(v_policy->>'maximum_invalid_rate')::numeric then
    v_flags:=v_flags||jsonb_build_array('invalid_rate_exceeds_policy');
   end if;
  end if;
  if v_eligible<(v_policy->>'minimum_valid_denominator')::bigint then
   v_flags:=v_flags||jsonb_build_array('eligible_count_below_policy');
  end if;
  if v_valid<(v_policy->>'minimum_valid_count')::bigint then
   v_flags:=v_flags||jsonb_build_array('valid_count_below_policy');
  end if;
  v_item_status:=case when jsonb_array_length(v_flags)=0 then 'pass' else 'fail' end;
  if v_item_status='fail' then v_overall_status:='fail'; end if;

  v_results:=v_results||jsonb_build_array(jsonb_build_object(
   'questionId',v_question_id,'sourceBindingIds',v_binding_ids,'sourceLineage',v_source_lineage,
   'eligibleCount',v_eligible,'validCount',v_valid,'missingCount',v_missing,
   'invalidCount',v_invalid,'notApplicableCount',v_not_applicable,
   'missingRate',v_missing_rate,'invalidRate',v_invalid_rate,
   'status',v_item_status,'flags',v_flags
  ));
 end loop;

 if exists (
  select 1 from jsonb_array_elements(v_results) x(value)
  group by x.value->>'questionId' having count(*)>1
 ) then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_QUESTION_DUPLICATED';
 end if;

 if exists(select 1 from public.research_calculation_draft_quality_receipts
  where vdc_id=p_vdc_id and draft_id=p_draft_id) then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_RECEIPT_ALREADY_EXISTS';
 end if;

 v_receipt:=jsonb_build_object(
  'receiptVersion','research-calculation-quality-v1',
  'vdcId',p_vdc_id,'draftId',p_draft_id,
  'indicatorId',v_version.indicator_id,
  'indicatorVersionId',v_version.id,
  'draftEntryHash',v_draft.entry_hash,
  'draftSequence',v_draft.chain_sequence,
  'policyVersion',v_policy->>'policy_version',
  'policyRules',v_policy,
  'policyDigest',v_policy_digest,
  'assessmentStatus',v_overall_status,
  'verificationStatus','not_verified',
  'publicationEligible',false,
  'sourceOrigin','manual_aggregate_entry',
  'reviewerId',v_actor,
  'reviewedAt',to_char(v_created_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'questionCount',jsonb_array_length(v_results),
  'results',v_results
 );
 v_canonical:=v_receipt::text;
 v_hash:=encode(extensions.digest(convert_to(v_canonical,'UTF8'),'sha256'),'hex');
 insert into public.research_calculation_draft_quality_receipts(
  vdc_id,draft_id,indicator_id,indicator_version_id,reviewer_user_id,policy_digest,
  receipt,receipt_canonical,receipt_hash,created_at
 ) values(
  p_vdc_id,p_draft_id,v_version.indicator_id,v_version.id,v_actor,v_policy_digest,
  v_receipt,v_canonical,v_hash,v_created_at
 );
 return jsonb_build_object('receipt',v_receipt,'receiptHash',v_hash,'createdAt',v_created_at);
end;
$function$;
revoke all on function public.research_assess_calculation_draft_quality(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.research_assess_calculation_draft_quality(uuid,uuid,jsonb) to authenticated;

create or replace function public.research_get_calculation_draft_quality(
 p_vdc_id uuid,p_draft_id uuid
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare v_receipt public.research_calculation_draft_quality_receipts%rowtype;
begin
 if auth.uid() is null or (
  not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_QUALITY_READ_NOT_AUTHORISED';
 end if;
 select * into v_receipt from public.research_calculation_draft_quality_receipts
 where vdc_id=p_vdc_id and draft_id=p_draft_id;
 if not found then return null; end if;
 return jsonb_build_object('receipt',v_receipt.receipt,
  'receiptHash',v_receipt.receipt_hash,'createdAt',v_receipt.created_at);
end;
$function$;
revoke all on function public.research_get_calculation_draft_quality(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_get_calculation_draft_quality(uuid,uuid) to authenticated;

commit;

   or jsonb_typeof(v_binding_ids) is distinct from 'array'
   or coalesce(jsonb_array_length(v_binding_ids),0)=0 then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_LINEAGE_INVALID';
  end if;
  if exists (
   select 1 from jsonb_array_elements_text(v_binding_ids) x(value)
   group by x.value having count(*)>1
  ) then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_BINDING_DUPLICATED';
  end if;

  select count(*),count(*) filter(where b.id::text in (
   select jsonb_array_elements_text(v_binding_ids)
  ))
  into v_expected_bindings,v_matched_bindings
  from public.research_indicator_source_bindings b
  join public.research_instruments i
   on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
   and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
  where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id
   and b.question_id=v_question_id and i.status='approved';
  if v_expected_bindings=0 or v_expected_bindings<>jsonb_array_length(v_binding_ids)
   or v_matched_bindings<>v_expected_bindings then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_SOURCE_BINDING_MISMATCH';
  end if;

  if jsonb_typeof(v_result->'eligibleCount')<>'number'
   or jsonb_typeof(v_result->'validCount')<>'number'
   or jsonb_typeof(v_result->'missingCount')<>'number'
   or jsonb_typeof(v_result->'invalidCount')<>'number'
   or jsonb_typeof(v_result->'notApplicableCount')<>'number'
   or coalesce(v_result->>'eligibleCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'validCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'missingCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'invalidCount','') !~ '^[0-9]+$'
   or coalesce(v_result->>'notApplicableCount','') !~ '^[0-9]+$' then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_COUNTS_INVALID';
  end if;
  v_eligible:=(v_result->>'eligibleCount')::bigint;
  v_valid:=(v_result->>'validCount')::bigint;
  v_missing:=(v_result->>'missingCount')::bigint;
  v_invalid:=(v_result->>'invalidCount')::bigint;
  v_not_applicable:=(v_result->>'notApplicableCount')::bigint;
  if v_eligible>9007199254740991 or v_valid>9007199254740991
   or v_missing>9007199254740991 or v_invalid>9007199254740991
   or v_not_applicable>9007199254740991
   or v_valid::numeric+v_missing::numeric+v_invalid::numeric+v_not_applicable::numeric<>v_eligible::numeric then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_COUNTS_DO_NOT_RECONCILE';
  end if;

  v_flags:='[]'::jsonb;
  if v_eligible=0 then
   v_flags:=v_flags||jsonb_build_array('no_eligible_cases');
   v_missing_rate:=null; v_invalid_rate:=null;
  else
   v_missing_rate:=round(v_missing::numeric/v_eligible::numeric,4);
   v_invalid_rate:=round(v_invalid::numeric/v_eligible::numeric,4);
   if v_missing_rate>(v_policy->>'maximum_missing_rate')::numeric then
    v_flags:=v_flags||jsonb_build_array('missing_rate_exceeds_policy');
   end if;
   if v_invalid_rate>(v_policy->>'maximum_invalid_rate')::numeric then
    v_flags:=v_flags||jsonb_build_array('invalid_rate_exceeds_policy');
   end if;
  end if;
  if v_eligible<(v_policy->>'minimum_valid_denominator')::bigint then
   v_flags:=v_flags||jsonb_build_array('eligible_count_below_policy');
  end if;
  if v_valid<(v_policy->>'minimum_valid_count')::bigint then
   v_flags:=v_flags||jsonb_build_array('valid_count_below_policy');
  end if;
  v_item_status:=case when jsonb_array_length(v_flags)=0 then 'pass' else 'fail' end;
  if v_item_status='fail' then v_overall_status:='fail'; end if;

  v_results:=v_results||jsonb_build_array(jsonb_build_object(
   'questionId',v_question_id,'sourceBindingIds',v_binding_ids,
   'eligibleCount',v_eligible,'validCount',v_valid,'missingCount',v_missing,
   'invalidCount',v_invalid,'notApplicableCount',v_not_applicable,
   'missingRate',v_missing_rate,'invalidRate',v_invalid_rate,
   'status',v_item_status,'flags',v_flags
  ));
 end loop;

 if exists (
  select 1 from jsonb_array_elements(v_results) x(value)
  group by x.value->>'questionId' having count(*)>1
 ) then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_QUALITY_QUESTION_DUPLICATED';
 end if;

 if exists(select 1 from public.research_calculation_draft_quality_receipts
  where vdc_id=p_vdc_id and draft_id=p_draft_id) then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_QUALITY_RECEIPT_ALREADY_EXISTS';
 end if;

 v_receipt:=jsonb_build_object(
  'receiptVersion','research-calculation-quality-v1',
  'vdcId',p_vdc_id,'draftId',p_draft_id,
  'indicatorVersionId',v_version.id,
  'policyVersion',v_policy->>'policy_version',
  'policyDigest',v_policy_digest,
  'assessmentStatus',v_overall_status,
  'verificationStatus','not_verified',
  'publicationEligible',false,
  'sourceOrigin','manual_aggregate_entry',
  'reviewerId',v_actor,
  'reviewedAt',to_char(v_created_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'questionCount',jsonb_array_length(v_results),
  'results',v_results
 );
 v_canonical:=v_receipt::text;
 v_hash:=encode(extensions.digest(convert_to(v_canonical,'UTF8'),'sha256'),'hex');
 insert into public.research_calculation_draft_quality_receipts(
  vdc_id,draft_id,indicator_version_id,reviewer_user_id,policy_digest,
  receipt,receipt_canonical,receipt_hash,created_at
 ) values(
  p_vdc_id,p_draft_id,v_version.id,v_actor,v_policy_digest,
  v_receipt,v_canonical,v_hash,v_created_at
 );
 return jsonb_build_object('receipt',v_receipt,'receiptHash',v_hash,'createdAt',v_created_at);
end;
$function$;
revoke all on function public.research_assess_calculation_draft_quality(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.research_assess_calculation_draft_quality(uuid,uuid,jsonb) to authenticated;

create or replace function public.research_get_calculation_draft_quality(
 p_vdc_id uuid,p_draft_id uuid
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare v_receipt public.research_calculation_draft_quality_receipts%rowtype;
begin
 if auth.uid() is null or (
  not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_QUALITY_READ_NOT_AUTHORISED';
 end if;
 select * into v_receipt from public.research_calculation_draft_quality_receipts
 where vdc_id=p_vdc_id and draft_id=p_draft_id;
 if not found then return null; end if;
 return jsonb_build_object('receipt',v_receipt.receipt,
  'receiptHash',v_receipt.receipt_hash,'createdAt',v_receipt.created_at);
end;
$function$;
revoke all on function public.research_get_calculation_draft_quality(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_get_calculation_draft_quality(uuid,uuid) to authenticated;

commit;
