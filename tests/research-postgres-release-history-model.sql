-- Disposable PostgreSQL-only synthetic model for repeated-query disclosure controls.
-- This schema is test-only, is created and dropped in this script, and is NOT production SQL.
-- Protected unit labels are fictional. Never place respondent identifiers or hashes here.

drop schema if exists research_release_model_test cascade;
create schema research_release_model_test;

create table research_release_model_test.release_history (
  release_id bigint generated always as identity primary key,
  vdc_code text not null,
  reporting_profile text not null,
  protected_unit_type text not null,
  snapshot_label text not null,
  period_start date,
  period_end date,
  protected_unit_tokens text[] not null,
  lifecycle_status text not null check (lifecycle_status in ('published','withdrawn','corrected','superseded')),
  released_at timestamptz not null default clock_timestamp(),
  constraint release_tokens_nonempty check (cardinality(protected_unit_tokens) > 0)
);

create or replace function research_release_model_test.prevent_history_mutation()
returns trigger language plpgsql set search_path = ''
as $function$
begin
  raise exception 'RELEASE_HISTORY_IMMUTABLE' using errcode = '55000';
end;
$function$;

create trigger release_history_immutable
before update or delete on research_release_model_test.release_history
for each row execute function research_release_model_test.prevent_history_mutation();

create or replace function research_release_model_test.attempt_release(
  p_vdc_code text,
  p_reporting_profile text,
  p_protected_unit_type text,
  p_snapshot_label text,
  p_period_start date,
  p_period_end date,
  p_protected_unit_tokens text[]
) returns bigint
language plpgsql
set search_path = ''
as $function$
declare
  v_scope text;
  v_release_id bigint;
begin
  if nullif(btrim(p_vdc_code),'') is null
     or nullif(btrim(p_reporting_profile),'') is null
     or nullif(btrim(p_protected_unit_type),'') is null
     or nullif(btrim(p_snapshot_label),'') is null then
    raise exception 'INVALID_RELEASE_SCOPE' using errcode = '22023';
  end if;
  if p_protected_unit_tokens is null
     or cardinality(p_protected_unit_tokens) = 0
     or exists (select 1 from unnest(p_protected_unit_tokens) t where nullif(btrim(t),'') is null)
     or cardinality(p_protected_unit_tokens) <> (select count(distinct t) from unnest(p_protected_unit_tokens) t) then
    raise exception 'INVALID_COHORT_EVIDENCE' using errcode = '22023';
  end if;

  -- Canonical scope is derived inside the database; callers cannot supply a scope hash.
  -- Lock and compare across reporting profiles/studies for the same VDC and
  -- protected-unit namespace; profile/snapshot labels must not reset history.
  v_scope := p_vdc_code || '::' || p_protected_unit_type;

  -- Serialize decisions for the same disclosure scope within the transaction.
  perform pg_advisory_xact_lock(hashtextextended(v_scope, 0));

  if exists (
    select 1
    from research_release_model_test.release_history h
    where h.vdc_code = p_vdc_code
      and h.protected_unit_type = p_protected_unit_type
      and h.protected_unit_tokens && p_protected_unit_tokens
  ) then
    raise exception 'OVERLAPPING_COHORT_BLOCKED' using errcode = '55000';
  end if;

  insert into research_release_model_test.release_history(
    vdc_code, reporting_profile, protected_unit_type, snapshot_label,
    period_start, period_end, protected_unit_tokens, lifecycle_status
  ) values (
    p_vdc_code, p_reporting_profile, p_protected_unit_type, p_snapshot_label,
    p_period_start, p_period_end, p_protected_unit_tokens, 'published'
  ) returning release_id into v_release_id;

  return v_release_id;
end;
$function$;

do $tests$
declare
  v_id bigint;
  v_failed boolean;
begin
  -- First synthetic release.
  v_id := research_release_model_test.attempt_release(
    'SYN-VDC-1','water-profile-v1','synthetic-household',
    'snapshot-A',date '2026-01-01',date '2026-06-30',
    array['SYN-U01','SYN-U02','SYN-U03','SYN-U04','SYN-U05','SYN-U06','SYN-U07','SYN-U08','SYN-U09','SYN-U10']
  );
  if v_id is null then raise exception 'Initial synthetic release failed'; end if;

  -- One-unit difference: overlap must block, regardless of period or snapshot label.
  v_failed := false;
  begin
    perform research_release_model_test.attempt_release(
      'SYN-VDC-1','water-profile-v1','synthetic-household',
      'renamed-snapshot',date '2026-02-01',date '2026-07-31',
      array['SYN-U02','SYN-U03','SYN-U04','SYN-U05','SYN-U06','SYN-U07','SYN-U08','SYN-U09','SYN-U10','SYN-U11']
    );
  exception when sqlstate '55000' then
    if sqlerrm <> 'OVERLAPPING_COHORT_BLOCKED' then raise; end if;
    v_failed := true;
  end;
  if not v_failed then raise exception 'One-unit differencing candidate was not blocked'; end if;

  -- A disjoint cohort in the same scope can proceed.
  v_id := research_release_model_test.attempt_release(
    'SYN-VDC-1','water-profile-v1','synthetic-household',
    'snapshot-disjoint',date '2026-01-01',date '2026-06-30',
    array['SYN-U11','SYN-U12']
  );
  if v_id is null then raise exception 'Disjoint cohort should pass the synthetic model'; end if;

  -- A different reporting profile (representing another study/profile) cannot
  -- reset history when the same protected-unit namespace is linkable.
  v_failed := false;
  begin
    perform research_release_model_test.attempt_release(
      'SYN-VDC-1','forestry-profile-v1','synthetic-household',
      'snapshot-cross-profile',date '2026-01-01',date '2026-06-30',
      array['SYN-U03','SYN-U21']
    );
  exception when sqlstate '55000' then
    if sqlerrm <> 'OVERLAPPING_COHORT_BLOCKED' then raise; end if;
    v_failed := true;
  end;
  if not v_failed then raise exception 'Cross-profile overlap was not blocked'; end if;

  -- Different VDC scope does not collide, even if synthetic labels match.
  v_id := research_release_model_test.attempt_release(
    'SYN-VDC-2','water-profile-v1','synthetic-household',
    'snapshot-other-vdc',date '2026-01-01',date '2026-06-30',
    array['SYN-U01']
  );
  if v_id is null then raise exception 'Separate synthetic VDC scope was incorrectly blocked'; end if;

  -- Lifecycle status changes are prohibited: history remains immutable.
  v_failed := false;
  begin
    update research_release_model_test.release_history
    set lifecycle_status='withdrawn' where snapshot_label='snapshot-A';
  exception when sqlstate '55000' then
    if sqlerrm <> 'RELEASE_HISTORY_IMMUTABLE' then raise; end if;
    v_failed := true;
  end;
  if not v_failed then raise exception 'Release history allowed UPDATE'; end if;

  -- A withdrawn release is represented by a later event in a real design; this model
  -- retains the original disclosure row and still blocks a repeated cohort.
  v_failed := false;
  begin
    perform research_release_model_test.attempt_release(
      'SYN-VDC-1','water-profile-v1','synthetic-household',
      'snapshot-after-withdrawal',date '2026-03-01',date '2026-08-31',
      array['SYN-U01','SYN-U13']
    );
  exception when sqlstate '55000' then
    if sqlerrm <> 'OVERLAPPING_COHORT_BLOCKED' then raise; end if;
    v_failed := true;
  end;
  if not v_failed then raise exception 'Historical cohort was forgotten after lifecycle event'; end if;

  -- Duplicate or empty evidence fails closed.
  v_failed := false;
  begin
    perform research_release_model_test.attempt_release(
      'SYN-VDC-1','water-profile-v1','synthetic-household',
      'bad-duplicate',null,null,array['SYN-U20','SYN-U20']
    );
  exception when sqlstate '22023' then v_failed := true;
  end;
  if not v_failed then raise exception 'Duplicate cohort tokens were accepted'; end if;

  v_failed := false;
  begin
    perform research_release_model_test.attempt_release(
      'SYN-VDC-1','water-profile-v1','synthetic-household',
      'bad-empty',null,null,array[]::text[]
    );
  exception when sqlstate '22023' then v_failed := true;
  end;
  if not v_failed then raise exception 'Empty cohort evidence was accepted'; end if;
end;
$tests$;

drop schema research_release_model_test cascade;
select 'synthetic PostgreSQL release-history model tests passed' as result;
