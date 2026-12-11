-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261202160137
-- Ledger name: shared_officer_toolkit_records_foundation
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

create table if not exists public.vdc_officer_toolkit_records (
  id uuid primary key default gen_random_uuid(),
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  legacy_record_id text not null,
  record_data jsonb not null check (jsonb_typeof(record_data) = 'object'),
  created_by uuid not null references auth.users(id) on delete restrict,
  created_role_code text not null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint vdc_officer_toolkit_records_legacy_unique unique (vdc_id, created_by, legacy_record_id)
);

create index if not exists vdc_officer_toolkit_records_vdc_created_idx
  on public.vdc_officer_toolkit_records (vdc_id, created_at desc);

create index if not exists vdc_officer_toolkit_records_creator_idx
  on public.vdc_officer_toolkit_records (created_by, created_at desc);

alter table public.vdc_officer_toolkit_records enable row level security;

drop policy if exists vdc_officer_toolkit_records_select on public.vdc_officer_toolkit_records;
create policy vdc_officer_toolkit_records_select
on public.vdc_officer_toolkit_records
for select to authenticated
using (
  created_by = (select auth.uid())
  or exists (
    select 1 from public.get_my_vdc_role_codes(vdc_officer_toolkit_records.vdc_id) r
    where r.role_code in ('secretary_general','chairperson','auditor')
  )
);

drop policy if exists vdc_officer_toolkit_records_insert on public.vdc_officer_toolkit_records;
create policy vdc_officer_toolkit_records_insert
on public.vdc_officer_toolkit_records
for insert to authenticated
with check (
  created_by = (select auth.uid())
  and exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id = ua.member_id
    where ua.id = (select auth.uid())
      and ua.account_status = 'active'
      and m.user_id = ua.id
      and m.vdc_id = vdc_officer_toolkit_records.vdc_id
      and m.status = 'approved'
  )
  and exists (
    select 1 from public.get_my_vdc_role_codes(vdc_officer_toolkit_records.vdc_id) r
    where r.role_code = vdc_officer_toolkit_records.created_role_code
  )
);

drop policy if exists vdc_officer_toolkit_records_update_own_drafts on public.vdc_officer_toolkit_records;
create policy vdc_officer_toolkit_records_update_own_drafts
on public.vdc_officer_toolkit_records
for update to authenticated
using (
  created_by = (select auth.uid())
  and coalesce(record_data->>'status','Draft') = 'Draft'
)
with check (
  created_by = (select auth.uid())
  and coalesce(record_data->>'status','Draft') = 'Draft'
  and exists (
    select 1
    from public.user_accounts ua
    join public.members m on m.id = ua.member_id
    where ua.id = (select auth.uid())
      and ua.account_status = 'active'
      and m.user_id = ua.id
      and m.vdc_id = vdc_officer_toolkit_records.vdc_id
      and m.status = 'approved'
  )
);

revoke all on public.vdc_officer_toolkit_records from anon;
grant select, insert, update on public.vdc_officer_toolkit_records to authenticated;

