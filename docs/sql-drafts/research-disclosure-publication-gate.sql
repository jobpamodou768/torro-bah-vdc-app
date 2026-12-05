-- DRAFT ONLY — fail-closed aggregate publication release gate.
-- No VDC policy is created or enabled by this patch.
-- This gate prevents accidental publication before policy/enforcement sign-off;
-- it does not itself implement repeated-query differencing protection.
-- Apply only after the base Research schema and lifecycle RPC drafts in an
-- isolated disposable PostgreSQL/Supabase environment.

begin;

create schema if not exists research_private authorization postgres;
alter schema research_private owner to postgres;
revoke all on schema research_private from public, anon, authenticated;

create table if not exists research_private.disclosure_publication_policies (
  vdc_id uuid primary key references public.vdcs(id) on delete restrict,
  policy_version text,
  approval_reference text,
  approval_document_sha256 text,
  approved_by uuid references auth.users(id) on delete restrict,
  approved_at timestamptz,
  enforcement_version text,
  enforcement_review_reference text,
  enforcement_verified_by uuid references auth.users(id) on delete restrict,
  enforcement_verified_at timestamptz,
  publication_enabled boolean not null default false,
  created_at timestamptz not null default now(),
  constraint research_disclosure_policy_hash_valid
    check (approval_document_sha256 is null
      or approval_document_sha256 ~ '^[0-9a-f]{64}$'),
  constraint research_disclosure_policy_enable_requires_evidence
    check (
      not publication_enabled
      or (
        nullif(btrim(coalesce(policy_version,'')),'') is not null
        and nullif(btrim(coalesce(approval_reference,'')),'') is not null
        and approval_document_sha256 is not null
        and approved_by is not null
        and approved_at is not null
        and nullif(btrim(coalesce(enforcement_version,'')),'') is not null
        and nullif(btrim(coalesce(enforcement_review_reference,'')),'') is not null
        and enforcement_verified_by is not null
        and enforcement_verified_at is not null
        and approved_by <> enforcement_verified_by
      )
    )
);

alter table research_private.disclosure_publication_policies owner to postgres;
revoke all on research_private.disclosure_publication_policies
  from public, anon, authenticated;

create or replace function research_private.guard_aggregate_publication()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if new.status='published' and not exists (
    select 1
    from research_private.disclosure_publication_policies p
    where p.vdc_id=new.vdc_id
      and p.publication_enabled=true
      and nullif(btrim(coalesce(p.policy_version,'')),'') is not null
      and nullif(btrim(coalesce(p.approval_reference,'')),'') is not null
      and p.approval_document_sha256 is not null
      and p.approved_by is not null
      and p.approved_at is not null
      and nullif(btrim(coalesce(p.enforcement_version,'')),'') is not null
      and nullif(btrim(coalesce(p.enforcement_review_reference,'')),'') is not null
      and p.enforcement_verified_by is not null
      and p.enforcement_verified_at is not null
      and p.approved_by <> p.enforcement_verified_by
  ) then
    raise exception using
      errcode='55000',
      message='DISCLOSURE_PUBLICATION_POLICY_NOT_APPROVED';
  end if;
  return new;
end;
$function$;

alter function research_private.guard_aggregate_publication() owner to postgres;
revoke all on function research_private.guard_aggregate_publication()
  from public, anon, authenticated;

drop trigger if exists research_snapshot_publication_policy_gate
  on public.research_aggregate_snapshots;
create trigger research_snapshot_publication_policy_gate
before insert or update on public.research_aggregate_snapshots
for each row execute function research_private.guard_aggregate_publication();

commit;
