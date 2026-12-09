-- Test-first contract for the future respondent-response migration.
-- This file is intentionally not yet in CI: it must fail until the response schema
-- and trusted submission RPC are implemented. Synthetic PostgreSQL only.
--
-- Required objects:
--   public.research_response_submissions
--   public.research_response_answers
--   public.research_response_events
--   public.research_submit_response(uuid,uuid,uuid,jsonb,text)
--
-- RPC arguments: VDC ID, fieldwork authorization ID, consent ID, answers JSON,
-- idempotency key. Actor, participant reference, instrument snapshot and timestamps
-- must be derived from trusted server-side records, never supplied by the client.

do $contract$
declare
  v_table text;
  v_proc regprocedure;
  v_rel oid;
  v_role text;
  v_bad_grants integer;
begin
  foreach v_table in array array[
    'research_response_submissions',
    'research_response_answers',
    'research_response_events'
  ] loop
    v_rel:=to_regclass('public.'||v_table);
    if v_rel is null then
      raise exception 'RESPONSE_CONTRACT_MISSING_TABLE: %',v_table;
    end if;
    if not (select c.relrowsecurity from pg_class c where c.oid=v_rel) then
      raise exception 'RESPONSE_CONTRACT_RLS_NOT_ENABLED: %',v_table;
    end if;
    if has_table_privilege('anon',v_rel,'SELECT')
      or has_table_privilege('anon',v_rel,'INSERT')
      or has_table_privilege('anon',v_rel,'UPDATE')
      or has_table_privilege('anon',v_rel,'DELETE') then
      raise exception 'RESPONSE_CONTRACT_ANON_PRIVILEGE_PRESENT: %',v_table;
    end if;
    if has_table_privilege('authenticated',v_rel,'INSERT')
      or has_table_privilege('authenticated',v_rel,'UPDATE')
      or has_table_privilege('authenticated',v_rel,'DELETE') then
      raise exception 'RESPONSE_CONTRACT_DIRECT_CLIENT_WRITE_PRESENT: %',v_table;
    end if;
  end loop;

  v_proc:=to_regprocedure('public.research_submit_response(uuid,uuid,uuid,jsonb,text)');
  if v_proc is null then
    raise exception 'RESPONSE_CONTRACT_SUBMISSION_RPC_MISSING';
  end if;
  if not has_function_privilege('authenticated',v_proc,'EXECUTE') then
    raise exception 'RESPONSE_CONTRACT_AUTHENTICATED_RPC_NOT_GRANTED';
  end if;
  if has_function_privilege('anon',v_proc,'EXECUTE')
    or has_function_privilege('public',v_proc,'EXECUTE') then
    raise exception 'RESPONSE_CONTRACT_RPC_OVEREXPOSED';
  end if;

  -- Submission/answer rows must not be directly mutable by client roles.
  if has_table_privilege('authenticated','public.research_response_submissions','TRUNCATE')
    or has_table_privilege('authenticated','public.research_response_answers','TRUNCATE')
    or has_table_privilege('authenticated','public.research_response_events','TRUNCATE') then
    raise exception 'RESPONSE_CONTRACT_CLIENT_TRUNCATE_PRESENT';
  end if;

  -- Every response table must have at least one restrictive policy path;
  -- RLS enabled with no policy is acceptable default-deny, but read access
  -- must be deliberately granted by policy and never via broad table grants.
  if not exists(
    select 1 from pg_policies
    where schemaname='public' and tablename='research_response_events'
      and cmd='SELECT' and roles @> array['authenticated']::name[]
  ) then
    raise exception 'RESPONSE_CONTRACT_AUDIT_READ_POLICY_MISSING';
  end if;

  -- Audit history must be protected by a mutation-blocking trigger.
  if not exists(
    select 1
    from pg_trigger t
    join pg_class c on c.oid=t.tgrelid
    join pg_proc p on p.oid=t.tgfoid
    join pg_namespace n on n.oid=p.pronamespace
    where c.oid=to_regclass('public.research_response_events')
      and not t.tgisinternal
      and (t.tgtype & 16)=16 -- UPDATE
      and (t.tgtype & 8)=8   -- DELETE
  ) then
    raise exception 'RESPONSE_CONTRACT_AUDIT_IMMUTABILITY_TRIGGER_MISSING';
  end if;

  -- Submission identity and idempotency must be protected by unique constraints.
  if not exists(
    select 1 from pg_indexes
    where schemaname='public' and tablename='research_response_submissions'
      and indexdef ilike '%idempotency_key%'
      and indexdef ilike '%unique%'
  ) then
    raise exception 'RESPONSE_CONTRACT_IDEMPOTENCY_UNIQUE_INDEX_MISSING';
  end if;
  if not exists(
    select 1 from pg_indexes
    where schemaname='public' and tablename='research_response_submissions'
      and indexdef ilike '%consent_id%'
      and indexdef ilike '%unique%'
  ) then
    raise exception 'RESPONSE_CONTRACT_ONE_SUBMISSION_PER_CONSENT_UNIQUE_INDEX_MISSING';
  end if;

  -- Participant identity must not be stored as a direct name/contact field.
  if exists(
    select 1 from information_schema.columns
    where table_schema='public' and table_name='research_response_submissions'
      and column_name in ('full_name','phone','telephone','email','national_id','address','gps_latitude','gps_longitude')
  ) then
    raise exception 'RESPONSE_CONTRACT_DIRECT_IDENTIFIER_COLUMN_PRESENT';
  end if;
end;
$contract$;

-- Behavioral tests to be added with the migration fixture:
-- 1. Valid active consent + exact authorized fieldwork + assigned enumerator succeeds.
-- 2. Declined/withdrawn consent, revoked/expired authorization, inactive assignment,
--    retired/digest-mismatched instrument, and cross-VDC/study references are denied.
-- 3. Client-supplied actor, participant, instrument, digest, VDC or study spoofing denied.
-- 4. Invalid question keys/types/options/required answers and oversized payload denied.
-- 5. Any failure rolls back submission, answers and audit event atomically.
-- 6. Same idempotency key + same canonical payload returns same receipt; changed payload denied.
-- 7. Concurrent retries create one submission and one event set.
-- 8. Withdrawal/revocation racing submission has deterministic lock-ordered denial after commit.
-- 9. Enumerator, manager and auditor read scopes are isolated; Chairperson does not gain raw data
--    merely by holding publication endorsement; anon and unassigned users see no rows.
-- 10. Corrections are append-only revisions; withdrawal disposition and retention are audited.
