-- Disposable synthetic setup for a genuine two-session disclosure race test.
drop schema if exists research_concurrent_release_test cascade;
create schema research_concurrent_release_test;
create table research_concurrent_release_test.release_history (
  release_id bigint generated always as identity primary key,
  vdc_code text not null,
  protected_unit_type text not null,
  protected_unit_tokens text[] not null,
  released_at timestamptz not null default clock_timestamp()
);
create or replace function research_concurrent_release_test.attempt_release(
  p_vdc text, p_unit_type text, p_tokens text[]
) returns bigint language plpgsql set search_path = ''
as $function$
declare v_scope text; v_id bigint;
begin
  if nullif(btrim(p_vdc),'') is null or nullif(btrim(p_unit_type),'') is null
     or p_tokens is null or cardinality(p_tokens)=0 then
    raise exception 'INVALID_SYNTHETIC_COHORT';
  end if;
  v_scope := p_vdc || '::' || p_unit_type;
  perform pg_advisory_xact_lock(hashtextextended(v_scope,0));
  -- Deliberately widen the race window so the second independent session
  -- reaches the same scope while the first transaction owns the lock.
  perform pg_sleep(2);
  if exists (
    select 1 from research_concurrent_release_test.release_history h
    where h.vdc_code=p_vdc and h.protected_unit_type=p_unit_type
      and h.protected_unit_tokens && p_tokens
  ) then
    raise exception 'OVERLAPPING_COHORT_BLOCKED' using errcode='55000';
  end if;
  insert into research_concurrent_release_test.release_history(vdc_code,protected_unit_type,protected_unit_tokens)
  values(p_vdc,p_unit_type,p_tokens) returning release_id into v_id;
  return v_id;
end;
$function$;
