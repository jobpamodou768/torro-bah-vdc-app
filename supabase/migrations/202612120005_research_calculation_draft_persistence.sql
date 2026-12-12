-- Persist aggregate-only Research calculation drafts with server-side formula checks.
-- Draft inputs are manually supplied aggregates: they are NOT verified respondent-derived statistics.
-- This migration does not enable respondent collection, fieldwork, offline sync or publication.
begin;

create table if not exists public.research_calculation_draft_chain_heads (
 vdc_id uuid primary key references public.vdcs(id) on delete restrict,
 last_sequence bigint not null default 0 check (last_sequence>=0),
 last_hash text not null default repeat('0',64) check (last_hash ~ '^[0-9a-f]{64}$'),
 updated_at timestamptz not null default clock_timestamp()
);

create table if not exists public.research_calculation_drafts (
 id uuid primary key default gen_random_uuid(),
 vdc_id uuid not null references public.vdcs(id) on delete restrict,
 indicator_id uuid not null,
 indicator_version_id uuid not null,
 actor_user_id uuid not null references auth.users(id) on delete restrict,
 chain_sequence bigint not null check (chain_sequence>0),
 previous_hash text not null check (previous_hash ~ '^[0-9a-f]{64}$'),
 entry_hash text not null check (entry_hash ~ '^[0-9a-f]{64}$'),
 payload jsonb not null check (jsonb_typeof(payload)='object'),
 payload_canonical text not null,
 status text not null default 'draft_unverified'
  check (status='draft_unverified'),
 created_at timestamptz not null default clock_timestamp(),
 unique(vdc_id,chain_sequence),
 unique(vdc_id,entry_hash),
 foreign key(indicator_version_id,vdc_id,indicator_id)
  references public.research_indicator_versions(id,vdc_id,indicator_id) on delete restrict,
 check (payload_canonical=payload::text),
 check (entry_hash=encode(extensions.digest(convert_to(payload_canonical,'UTF8'),'sha256'),'hex')),
 check (payload->>'actorId'=actor_user_id::text),
 check (payload->>'vdcId'=vdc_id::text),
 check (payload->>'indicatorId'=indicator_id::text),
 check (payload->>'indicatorVersionId'=indicator_version_id::text),
 check ((payload->>'sequence')::bigint=chain_sequence),
 check (payload->>'previousHash'=previous_hash),
 check (payload->>'status'='draft_unverified'
  and payload->>'qualityStatus'='not_verified'
  and payload->>'publicationEligible'='false')
);

create index if not exists research_calculation_drafts_vdc_time_idx
 on public.research_calculation_drafts(vdc_id,created_at desc);

alter table public.research_calculation_draft_chain_heads enable row level security;
alter table public.research_calculation_drafts enable row level security;
revoke all on public.research_calculation_draft_chain_heads,
 public.research_calculation_drafts from public,anon,authenticated;

create or replace function public.research_calculation_draft_reject_mutation()
returns trigger language plpgsql set search_path=''
as $function$
begin
 raise exception using errcode='55000',message='RESEARCH_CALCULATION_DRAFT_HISTORY_IS_APPEND_ONLY';
end;
$function$;
revoke all on function public.research_calculation_draft_reject_mutation() from public,anon,authenticated;
drop trigger if exists research_calculation_drafts_immutable on public.research_calculation_drafts;
create trigger research_calculation_drafts_immutable
 before update or delete on public.research_calculation_drafts
 for each row execute function public.research_calculation_draft_reject_mutation();

create or replace function public.research_save_calculation_draft(
 p_vdc_id uuid,
 p_indicator_version_id uuid,
 p_numerator_count bigint,
 p_denominator_count bigint default null
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_actor uuid:=auth.uid();
 v_item public.research_indicator_versions%rowtype;
 v_definition public.research_indicator_definitions%rowtype;
 v_operation text;
 v_scale numeric:=1;
 v_precision integer:=0;
 v_value numeric;
 v_binding_count integer:=0;
 v_all_binding_count integer:=0;
 v_numerator_sources integer:=0;
 v_denominator_sources integer:=0;
 v_sources jsonb:='[]'::jsonb;
 v_recorded_at timestamptz:=clock_timestamp();
 v_head public.research_calculation_draft_chain_heads%rowtype;
 v_sequence bigint;
 v_previous_hash text;
 v_receipt jsonb;
 v_payload jsonb;
 v_payload_text text;
 v_entry_hash text;
 v_id uuid;
begin
 if v_actor is null or not public.has_vdc_permission('manage_research_indicators',p_vdc_id) then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_DRAFT_CREATE_NOT_AUTHORISED';
 end if;
 if p_numerator_count is null or p_numerator_count<0
  or p_numerator_count>9007199254740991
  or (p_denominator_count is not null and
   (p_denominator_count<0 or p_denominator_count>9007199254740991)) then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_COUNTS_INVALID';
 end if;

 select * into v_item
 from public.research_indicator_versions
 where id=p_indicator_version_id and vdc_id=p_vdc_id and status='approved'
 for share;
 if not found then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_REQUIRES_APPROVED_INDICATOR_VERSION';
 end if;
 select * into v_definition
 from public.research_indicator_definitions
 where id=v_item.indicator_id and vdc_id=p_vdc_id
 for share;
 if not found or v_definition.retired_at is not null then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_INDICATOR_FAMILY_NOT_ACTIVE';
 end if;
 if v_item.definition_digest is null
  or public.research_indicator_definition_digest(v_item.id,p_vdc_id) is distinct from v_item.definition_digest then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_INDICATOR_DIGEST_MISMATCH';
 end if;

 v_operation:=v_item.formula_spec->>'operation';
 if v_operation='count' then
  if p_denominator_count is not null then
   raise exception using errcode='22023',message='COUNT_INDICATOR_MUST_NOT_SUPPLY_DENOMINATOR';
  end if;
  v_value:=p_numerator_count::numeric;
 elsif v_operation='ratio' then
  if p_denominator_count is null or p_denominator_count=0 then
   raise exception using errcode='22023',message='RATIO_INDICATOR_REQUIRES_NONZERO_DENOMINATOR';
  end if;
  begin
   v_scale:=coalesce(v_item.formula_spec->>'scaleFactor',v_item.formula_spec->>'scale','1')::numeric;
   if v_item.formula_spec ? 'precision' then
    v_precision:=(v_item.formula_spec->>'precision')::integer;
   else
    v_precision:=case v_item.formula_spec->>'rounding'
     when 'whole_number' then 0 when 'integer' then 0
     when 'one_decimal' then 1 when 'two_decimals' then 2
     when 'three_decimals' then 3 else -1 end;
   end if;
  exception when others then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_FORMULA_SETTINGS_INVALID';
  end;
  if v_scale<1 or v_scale>10000 or trunc(v_scale)<>v_scale
   or v_precision<0 or v_precision>6 then
   raise exception using errcode='22023',message='RESEARCH_CALCULATION_FORMULA_SETTINGS_INVALID';
  end if;
  v_value:=round((p_numerator_count::numeric*v_scale)/p_denominator_count::numeric,v_precision);
 else
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_FORMULA_OPERATION_UNSUPPORTED';
 end if;
 if abs(v_value)>9007199254740991 then
  raise exception using errcode='22003',message='RESEARCH_CALCULATION_RESULT_OUT_OF_RANGE';
 end if;

 select (select count(*) from public.research_indicator_source_bindings all_b
   where all_b.vdc_id=p_vdc_id and all_b.indicator_version_id=v_item.id),
  count(*),count(*) filter(where b.source_role='numerator'),
  count(*) filter(where b.source_role='denominator'),
  coalesce(jsonb_agg(jsonb_build_object(
   'id',b.id,'instrumentId',b.instrument_id,'instrumentVersion',b.instrument_version,
   'instrumentDigest',b.instrument_digest,'questionId',b.question_id,
   'sourceRole',b.source_role,'approved',true
  ) order by b.source_role,b.id),'[]'::jsonb)
 into v_all_binding_count,v_binding_count,v_numerator_sources,v_denominator_sources,v_sources
 from public.research_indicator_source_bindings b
 join public.research_instruments i
  on i.id=b.instrument_id and i.vdc_id=b.vdc_id and i.study_id=b.study_id
  and i.instrument_version=b.instrument_version and i.content_digest=b.instrument_digest
 where b.vdc_id=p_vdc_id and b.indicator_version_id=v_item.id
  and i.status='approved'
  and i.content_digest=b.instrument_digest
  and (select count(*) from jsonb_array_elements(i.question_schema) q(value)
       where q.value->>'id'=b.question_id)=1;
 if v_binding_count=0 or v_binding_count<>v_all_binding_count or v_numerator_sources=0
  or (v_operation='ratio' and v_denominator_sources=0) then
  raise exception using errcode='55000',message='RESEARCH_CALCULATION_APPROVED_SOURCE_BINDINGS_INCOMPLETE';
 end if;

 v_receipt:=jsonb_build_object(
  'calculationVersion','research-calculation-v1',
  'indicatorId',v_item.indicator_id,
  'indicatorVersionId',v_item.id,
  'indicatorVersionNo',v_item.version_no,
  'definitionDigest',v_item.definition_digest,
  'operation',v_operation,
  'numeratorCount',p_numerator_count,
  'denominatorCount',p_denominator_count,
  'scaleFactor',v_scale,
  'precision',v_precision,
  'value',v_value,
  'sourceBindings',v_sources
 );

 insert into public.research_calculation_draft_chain_heads(vdc_id,last_sequence,last_hash)
 values(p_vdc_id,0,repeat('0',64))
 on conflict(vdc_id) do nothing;
 select * into v_head from public.research_calculation_draft_chain_heads
 where vdc_id=p_vdc_id for update;
 v_sequence:=v_head.last_sequence+1;
 v_previous_hash:=v_head.last_hash;

 v_payload:=jsonb_build_object(
  'historyVersion','research-calculation-draft-history-v1',
  'status','draft_unverified',
  'qualityStatus','not_verified',
  'publicationEligible',false,
  'aggregateInputOrigin','manual_aggregate_entry',
  'vdcId',p_vdc_id,
  'indicatorId',v_item.indicator_id,
  'indicatorVersionId',v_item.id,
  'actorId',v_actor,
  'recordedAt',to_char(v_recorded_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.MS"Z"'),
  'sequence',v_sequence,
  'previousHash',v_previous_hash,
  'calculationReceipt',v_receipt
 );
 v_payload_text:=v_payload::text;
 v_entry_hash:=encode(extensions.digest(convert_to(v_payload_text,'UTF8'),'sha256'),'hex');

 insert into public.research_calculation_drafts(
  vdc_id,indicator_id,indicator_version_id,actor_user_id,chain_sequence,
  previous_hash,entry_hash,payload,payload_canonical,status,created_at
 ) values (
  p_vdc_id,v_item.indicator_id,v_item.id,v_actor,v_sequence,
  v_previous_hash,v_entry_hash,v_payload,v_payload_text,'draft_unverified',v_recorded_at
 ) returning id into v_id;

 update public.research_calculation_draft_chain_heads
 set last_sequence=v_sequence,last_hash=v_entry_hash,updated_at=v_recorded_at
 where vdc_id=p_vdc_id;

 return jsonb_build_object(
  'id',v_id,'sequence',v_sequence,'previousHash',v_previous_hash,
  'entryHash',v_entry_hash,'payload',v_payload,'payloadCanonical',v_payload_text,
  'status','draft_unverified','createdAt',v_recorded_at
 );
end;
$function$;
revoke all on function public.research_save_calculation_draft(uuid,uuid,bigint,bigint) from public,anon,authenticated;
grant execute on function public.research_save_calculation_draft(uuid,uuid,bigint,bigint) to authenticated;

create or replace function public.research_list_calculation_drafts(
 p_vdc_id uuid,p_limit integer default 25
) returns jsonb
language plpgsql security definer set search_path=''
as $function$
begin
 if auth.uid() is null or (
  not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_DRAFT_READ_NOT_AUTHORISED';
 end if;
 if p_limit is null or p_limit<1 or p_limit>100 then
  raise exception using errcode='22023',message='RESEARCH_CALCULATION_DRAFT_LIMIT_INVALID';
 end if;
 return coalesce((
  select jsonb_agg(jsonb_build_object(
   'id',d.id,'sequence',d.chain_sequence,'previousHash',d.previous_hash,
   'entryHash',d.entry_hash,'payload',d.payload,'payloadCanonical',d.payload_canonical,
   'status',d.status,'createdAt',d.created_at
  ) order by d.chain_sequence desc)
  from (
   select * from public.research_calculation_drafts
   where vdc_id=p_vdc_id order by chain_sequence desc limit p_limit
  ) d
 ),'[]'::jsonb);
end;
$function$;
revoke all on function public.research_list_calculation_drafts(uuid,integer) from public,anon,authenticated;
grant execute on function public.research_list_calculation_drafts(uuid,integer) to authenticated;

create or replace function public.research_verify_calculation_draft_chain(p_vdc_id uuid)
returns jsonb
language plpgsql security definer set search_path=''
as $function$
declare
 v_expected bigint:=1;
 v_previous text:=repeat('0',64);
 v_row record;
 v_hash text;
 v_error text;
 v_head public.research_calculation_draft_chain_heads%rowtype;
begin
 if auth.uid() is null or (
  not public.has_vdc_permission('manage_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('review_research_indicators',p_vdc_id)
  and not public.has_vdc_permission('audit_research_history',p_vdc_id)
 ) then
  raise exception using errcode='42501',message='RESEARCH_CALCULATION_DRAFT_AUDIT_NOT_AUTHORISED';
 end if;
 for v_row in
  select chain_sequence,previous_hash,entry_hash,payload,payload_canonical
  from public.research_calculation_drafts
  where vdc_id=p_vdc_id order by chain_sequence
 loop
  if v_row.chain_sequence<>v_expected then v_error:='sequence_mismatch'; exit; end if;
  if v_row.previous_hash<>v_previous
   or v_row.payload->>'previousHash'<>v_previous then v_error:='previous_hash_mismatch'; exit; end if;
  if v_row.payload_canonical<>v_row.payload::text then v_error:='payload_canonical_mismatch'; exit; end if;
  v_hash:=encode(extensions.digest(convert_to(v_row.payload_canonical,'UTF8'),'sha256'),'hex');
  if v_hash<>v_row.entry_hash then v_error:='entry_hash_mismatch'; exit; end if;
  v_previous:=v_row.entry_hash;
  v_expected:=v_expected+1;
 end loop;
 select * into v_head from public.research_calculation_draft_chain_heads where vdc_id=p_vdc_id;
 if v_error is null and v_expected-1>0
  and (not found or v_head.last_sequence<>v_expected-1 or v_head.last_hash<>v_previous) then
  v_error:='chain_head_mismatch';
 elsif v_error is null and v_expected=1 and found
  and (v_head.last_sequence<>0 or v_head.last_hash<>repeat('0',64)) then
  v_error:='empty_chain_head_mismatch';
 end if;
 return jsonb_build_object(
  'valid',v_error is null,'verifiedEntries',v_expected-1,
  'latestHash',v_previous,'error',v_error
 );
end;
$function$;
revoke all on function public.research_verify_calculation_draft_chain(uuid) from public,anon,authenticated;
grant execute on function public.research_verify_calculation_draft_chain(uuid) to authenticated;

commit;
