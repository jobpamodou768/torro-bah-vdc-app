-- Record independent review of evidence references supporting manual aggregate calculation inputs.
-- Evidence metadata is reviewed, not authenticated; respondent provenance and publication remain disabled.
begin;

create table if not exists public.research_calculation_source_evidence_reviews (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 draft_id uuid not null references public.research_calculation_drafts(id) on delete restrict,
 indicator_id uuid not null,
 indicator_version_id uuid not null,
 reviewer_user_id uuid not null references auth.users(id) on delete restrict,
 quality_receipt_hash text not null check (quality_receipt_hash ~ '^[0-9a-f]{64}$'),
 evidence_digest text not null check (evidence_digest ~ '^[0-9a-f]{64}$'),
 review jsonb not null check (jsonb_typeof(review)='object'),
 review_canonical text not null,
 review_hash text not null check (review_hash ~ '^[0-9a-f]{64}$'),
 created_at timestamptz not null default clock_timestamp(),
 unique(vdc_id,draft_id),
 foreign key(indicator_version_id,vdc_id,indicator_id)
  references public.research_indicator_versions(id,vdc_id,indicator_id) on delete restrict,
 check (review_canonical=review::text),
 check (review_hash=encode(extensions.digest(convert_to(review_canonical,'UTF8'),'sha256'),'hex')),
 check (review->>'vdcId'=vdc_id::text),
 check (review->>'draftId'=draft_id::text),
 check (review->>'indicatorId'=indicator_id::text),
 check (review->>'indicatorVersionId'=indicator_version_id::text),
 check (review->>'reviewerId'=reviewer_user_id::text),
 check (review->>'qualityReceiptHash'=quality_receipt_hash),
 check (review->>'evidenceDigest'=evidence_digest),
 check (review->>'evidenceReviewStatus'='reviewed_not_authenticated'
  and review->>'respondentProvenanceStatus'='not_verified'
  and review->>'publicationEligible'='false'
  and review->>'sourceOrigin'='manual_aggregate_entry')
);

create index if not exists research_calculation_source_evidence_reviews_vdc_time_idx
 on public.research_calculation_source_evidence_reviews(vdc_id,created_at desc);
alter table public.research_calculation_source_evidence_reviews enable row level security;
revoke all on public.research_calculation_source_evidence_reviews from public,anon,authenticated;

create or replace function public.research_calculation_source_evidence_review_reject_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_SOURCE_EVIDENCE_REVIEW_IS_IMMUTABLE';
end;
$function$;
revoke all on function public.research_calculation_source_evidence_review_reject_mutation() from public,anon,authenticated;
drop trigger if exists research_calculation_source_evidence_reviews_immutable
 on public.research_calculation_source_evidence_reviews;
create trigger research_calculation_source_evidence_reviews_immutable
 before update or delete on public.research_calculation_source_evidence_reviews
 for each row execute function public.research_calculation_source_evidence_review_reject_mutation();

create or replace function public.research_review_calculation_draft_source_evidence(
 p_vdc_id uuid,p_draft_id uuid,p_evidence_items jsonb
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_draft public.research_calculation_drafts%rowtype;
 v_version public.research_indicator_versions%rowtype;
 v_quality public.research_calculation_draft_quality_receipts%rowtype;
 v_expected_count integer;
 v_supplied_count integer;
 v_matched_count integer;
 v_item jsonb;
 v_binding_id uuid;
 v_reference text;
 v_sha text;
 v_locator text;
 v_method text;
 v_custodian text;
 v_period text;
 v_evidence jsonb:='[]'::jsonb;
 v_evidence_digest text;
 v_review jsonb;
 v_canonical text;
 v_hash text;
 v_created_at timestamptz:=clock_timestamp();
begin
 if v_actor is null or not public.has_vdc_permission('review_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_SOURCE_EVIDENCE_REVIEW_NOT_AUTHORISED';
 end if;
 select * into v_draft from public.research_calculation_drafts
 where id=p_draft_id and vdc_id=p_vdc_id for update;
 if not found then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_DRAFT_NOT_FOUND';
 end if;
 if v_draft.actor_user_id=v_actor then
  raise exception using errcode='42501',message='RESEARCH_SOURCE_EVIDENCE_REVIEW_MUST_BE_INDEPENDENT';
 end if;
 select * into v_version from public.research_indicator_versions
 where id=v_draft.indicator_version_id and vdc_id=p_vdc_id
  and indicator_id=v_draft.indicator_id and status='approved';
 if not found or public.research_indicator_definition_digest(v_version.id,p_vdc_id)
  is distinct from v_version.definition_digest then
  raise exception using errcode='55000',message='RESEARCH_SOURCE_EVIDENCE_INDICATOR_LINEAGE_INVALID';
 end if;
 select * into v_quality from public.research_calculation_draft_quality_receipts
 where vdc_id=p_vdc_id and draft_id=p_draft_id;
 if not found or v_quality.receipt->>'draftEntryHash' is distinct from v_draft.entry_hash then
  raise exception using errcode='55000',message='RESEARCH_SOURCE_EVIDENCE_QUALITY_RECEIPT_REQUIRED';
 end if;
 if jsonb_typeof(p_evidence_items) is distinct from 'array'
  or coalesce(jsonb_array_length(p_evidence_items),0)=0 then
  raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_ITEMS_REQUIRED';
 end if;
 select count(*) into v_expected_count
 from public.research_indicator_source_bindings b
 join public.research_instruments i
  on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
  and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
 where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id
  and i.status='approved'
  and (select count(*) from jsonb_array_elements(i.question_schema) q(value)
       where q.value->>'id'=b.question_id)=1;
 v_supplied_count:=jsonb_array_length(p_evidence_items);
 if v_expected_count=0 or v_supplied_count<>v_expected_count then
  raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_BINDING_SET_INCOMPLETE';
 end if;
 if exists(select 1 from jsonb_array_elements(p_evidence_items) x(value)
  group by x.value->>'sourceBindingId' having count(*)>1) then
  raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_BINDING_DUPLICATED';
 end if;

 for v_item in select value from jsonb_array_elements(p_evidence_items)
 loop
  if coalesce(v_item->>'sourceBindingId','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
   raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_BINDING_ID_INVALID';
  end if;
  v_binding_id:=(v_item->>'sourceBindingId')::uuid;
  v_reference:=nullif(btrim(v_item->>'evidenceReference'),'');
  v_sha:=v_item->>'evidenceSha256';
  v_locator:=nullif(btrim(v_item->>'evidenceLocator'),'');
  v_method:=v_item->>'extractionMethod';
  v_custodian:=nullif(btrim(v_item->>'sourceCustodian'),'');
  v_period:=nullif(btrim(v_item->>'sourcePeriod'),'');
  if v_reference is null or length(v_reference)>500
   or v_sha is null or v_sha !~ '^[0-9a-f]{64}$'
   or v_locator is null or length(v_locator)>500
   or v_method is null or v_method not in ('manual_transcription','tabulation','administrative_register','published_dataset','other_documented')
   or v_custodian is null or length(v_custodian)>180
   or v_period is null or length(v_period)>120 then
   raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_METADATA_INVALID';
  end if;
  if not exists(
   select 1 from public.research_indicator_source_bindings b
   join public.research_instruments i
    on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
    and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
   where b.id=v_binding_id and b.vdc_id=p_vdc_id
    and b.indicator_version_id=v_version.id and i.status='approved'
    and (select count(*) from jsonb_array_elements(i.question_schema) q(value)
         where q.value->>'id'=b.question_id)=1
  ) then
   raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_BINDING_NOT_APPROVED';
  end if;
  select jsonb_build_object(
   'sourceBindingId',b.id,'instrumentId',b.instrument_id,'studyId',b.study_id,
   'instrumentVersion',b.instrument_version,'instrumentDigest',b.instrument_digest,
   'questionId',b.question_id,'sourceRole',b.source_role,
   'evidenceReference',v_reference,'evidenceSha256',v_sha,
   'evidenceLocator',v_locator,'extractionMethod',v_method,
   'sourceCustodian',v_custodian,'sourcePeriod',v_period
  ) into v_item
  from public.research_indicator_source_bindings b
  where b.id=v_binding_id and b.vdc_id=p_vdc_id;
  v_evidence:=v_evidence||jsonb_build_array(v_item);
 end loop;
 select count(*) into v_matched_count
 from jsonb_array_elements(v_evidence) x(value)
 join public.research_indicator_source_bindings b
  on b.id=(x.value->>'sourceBindingId')::uuid
 where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id;
 if v_matched_count<>v_expected_count then
  raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_BINDING_SET_MISMATCH';
 end if;
 if exists(select 1 from public.research_calculation_source_evidence_reviews
  where vdc_id=p_vdc_id and draft_id=p_draft_id) then
  raise exception using errcode='55000',message='RESEARCH_SOURCE_EVIDENCE_REVIEW_ALREADY_EXISTS';
 end if;
 v_evidence_digest:=encode(extensions.digest(convert_to(v_evidence::text,'UTF8'),'sha256'),'hex');
 v_review:=jsonb_build_object(
  'reviewVersion','research-calculation-source-evidence-v1',
  'vdcId',p_vdc_id,'draftId',p_draft_id,'indicatorId',v_version.indicator_id,
  'indicatorVersionId',v_version.id,'draftEntryHash',v_draft.entry_hash,
  'qualityReceiptHash',v_quality.receipt_hash,
  'reviewerId',v_actor,
  'reviewedAt',to_char(v_created_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'evidenceReviewStatus','reviewed_not_authenticated',
  'respondentProvenanceStatus','not_verified',
  'publicationEligible',false,
  'sourceOrigin','manual_aggregate_entry',
  'evidenceCount',jsonb_array_length(v_evidence),
  'evidenceDigest',v_evidence_digest,
  'evidence',v_evidence,
  'reviewScope','Reviewer records evidence references and metadata; this does not authenticate source files, establish respondent-level provenance, or validate the truth of manually supplied aggregate counts.'
 );
 v_canonical:=v_review::text;
 v_hash:=encode(extensions.digest(convert_to(v_canonical,'UTF8'),'sha256'),'hex');
 insert into public.research_calculation_source_evidence_reviews(
  vdc_id,draft_id,indicator_id,indicator_version_id,reviewer_user_id,
  quality_receipt_hash,evidence_digest,review,review_canonical,review_hash,created_at
 ) values(
  p_vdc_id,p_draft_id,v_version.indicator_id,v_version.id,v_actor,
  v_quality.receipt_hash,v_evidence_digest,v_review,v_canonical,v_hash,v_created_at
 );
 return jsonb_build_object('review',v_review,'reviewHash',v_hash,'createdAt',v_created_at);
end;
$function$;
revoke all on function public.research_review_calculation_draft_source_evidence(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.research_review_calculation_draft_source_evidence(uuid,uuid,jsonb) to authenticated;

create or replace function public.research_get_calculation_draft_source_evidence_review(
 p_vdc_id uuid,p_draft_id uuid
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare v_review public.research_calculation_source_evidence_reviews%rowtype;
begin
 if auth.uid() is null or (
  not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='RESEARCH_SOURCE_EVIDENCE_READ_NOT_AUTHORISED';
 end if;
 select * into v_review from public.research_calculation_source_evidence_reviews
 where vdc_id=p_vdc_id and draft_id=p_draft_id;
 if not found then return null; end if;
 return jsonb_build_object('review',v_review.review,
  'reviewHash',v_review.review_hash,'createdAt',v_review.created_at);
end;
$function$;
revoke all on function public.research_get_calculation_draft_source_evidence_review(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_get_calculation_draft_source_evidence_review(uuid,uuid) to authenticated;

commit;

   or v_locator is null or length(v_locator)>500
   or v_method is null or v_method not in ('manual_transcription','tabulation','administrative_register','published_dataset','other_documented')
   or v_custodian is null or length(v_custodian)>180
   or v_period is null or length(v_period)>120 then
   raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_METADATA_INVALID';
  end if;
  if not exists(
   select 1 from public.research_indicator_source_bindings b
   join public.research_instruments i
    on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
    and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
   where b.id=v_binding_id and b.vdc_id=p_vdc_id
    and b.indicator_version_id=v_version.id and i.status='approved'
    and (select count(*) from jsonb_array_elements(i.question_schema) q(value)
         where q.value->>'id'=b.question_id)=1
  ) then
   raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_BINDING_NOT_APPROVED';
  end if;
  select jsonb_build_object(
   'sourceBindingId',b.id,'instrumentId',b.instrument_id,'studyId',b.study_id,
   'instrumentVersion',b.instrument_version,'instrumentDigest',b.instrument_digest,
   'questionId',b.question_id,'sourceRole',b.source_role,
   'evidenceReference',v_reference,'evidenceSha256',v_sha,
   'evidenceLocator',v_locator,'extractionMethod',v_method,
   'sourceCustodian',v_custodian,'sourcePeriod',v_period
  ) into v_item
  from public.research_indicator_source_bindings b
  where b.id=v_binding_id and b.vdc_id=p_vdc_id;
  v_evidence:=v_evidence||jsonb_build_array(v_item);
 end loop;
 select count(*) into v_matched_count
 from jsonb_array_elements(v_evidence) x(value)
 join public.research_indicator_source_bindings b
  on b.id=(x.value->>'sourceBindingId')::uuid
 where b.vdc_id=p_vdc_id and b.indicator_version_id=v_version.id;
 if v_matched_count<>v_expected_count then
  raise exception using errcode='22023',message='RESEARCH_SOURCE_EVIDENCE_BINDING_SET_MISMATCH';
 end if;
 if exists(select 1 from public.research_calculation_source_evidence_reviews
  where vdc_id=p_vdc_id and draft_id=p_draft_id) then
  raise exception using errcode='55000',message='RESEARCH_SOURCE_EVIDENCE_REVIEW_ALREADY_EXISTS';
 end if;
 v_evidence_digest:=encode(extensions.digest(convert_to(v_evidence::text,'UTF8'),'sha256'),'hex');
 v_review:=jsonb_build_object(
  'reviewVersion','research-calculation-source-evidence-v1',
  'vdcId',p_vdc_id,'draftId',p_draft_id,'indicatorId',v_version.indicator_id,
  'indicatorVersionId',v_version.id,'draftEntryHash',v_draft.entry_hash,
  'qualityReceiptHash',v_quality.receipt_hash,
  'reviewerId',v_actor,
  'reviewedAt',to_char(v_created_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'evidenceReviewStatus','reviewed_not_authenticated',
  'respondentProvenanceStatus','not_verified',
  'publicationEligible',false,
  'sourceOrigin','manual_aggregate_entry',
  'evidenceCount',jsonb_array_length(v_evidence),
  'evidenceDigest',v_evidence_digest,
  'evidence',v_evidence,
  'reviewScope','Reviewer records evidence references and metadata; this does not authenticate source files, establish respondent-level provenance, or validate the truth of manually supplied aggregate counts.'
 );
 v_canonical:=v_review::text;
 v_hash:=encode(extensions.digest(convert_to(v_canonical,'UTF8'),'sha256'),'hex');
 insert into public.research_calculation_source_evidence_reviews(
  vdc_id,draft_id,indicator_id,indicator_version_id,reviewer_user_id,
  quality_receipt_hash,evidence_digest,review,review_canonical,review_hash,created_at
 ) values(
  p_vdc_id,p_draft_id,v_version.indicator_id,v_version.id,v_actor,
  v_quality.receipt_hash,v_evidence_digest,v_review,v_canonical,v_hash,v_created_at
 );
 return jsonb_build_object('review',v_review,'reviewHash',v_hash,'createdAt',v_created_at);
end;
$function$;
revoke all on function public.research_review_calculation_draft_source_evidence(uuid,uuid,jsonb) from public,anon,authenticated;
grant execute on function public.research_review_calculation_draft_source_evidence(uuid,uuid,jsonb) to authenticated;

create or replace function public.research_get_calculation_draft_source_evidence_review(
 p_vdc_id uuid,p_draft_id uuid
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare v_review public.research_calculation_source_evidence_reviews%rowtype;
begin
 if auth.uid() is null or (
  not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='RESEARCH_SOURCE_EVIDENCE_READ_NOT_AUTHORISED';
 end if;
 select * into v_review from public.research_calculation_source_evidence_reviews
 where vdc_id=p_vdc_id and draft_id=p_draft_id;
 if not found then return null; end if;
 return jsonb_build_object('review',v_review.review,
  'reviewHash',v_review.review_hash,'createdAt',v_review.created_at);
end;
$function$;
revoke all on function public.research_get_calculation_draft_source_evidence_review(uuid,uuid) from public,anon,authenticated;
grant execute on function public.research_get_calculation_draft_source_evidence_review(uuid,uuid) to authenticated;

commit;
