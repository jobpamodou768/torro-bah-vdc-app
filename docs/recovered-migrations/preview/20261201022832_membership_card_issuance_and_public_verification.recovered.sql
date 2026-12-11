-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261201022832
-- Ledger name: membership_card_issuance_and_public_verification
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

create table if not exists public.membership_card_issues (
  id uuid primary key default gen_random_uuid(),
  card_sequence bigint generated always as identity unique,
  card_serial text unique,
  vdc_id uuid not null references public.vdcs(id) on delete restrict,
  member_id uuid not null references public.members(id) on delete restrict,
  verification_token uuid not null unique default gen_random_uuid(),
  status text not null default 'active' check (status in ('active','superseded','revoked')),
  issued_at timestamptz not null default now(),
  issued_by uuid not null references auth.users(id) on delete restrict,
  issue_reason text,
  created_at timestamptz not null default now()
);

create index if not exists membership_card_issues_member_idx
  on public.membership_card_issues(vdc_id, member_id, issued_at desc);

alter table public.membership_card_issues enable row level security;
revoke all on public.membership_card_issues from public, anon;
grant select on public.membership_card_issues to authenticated;

drop policy if exists membership_card_issues_authorised_read on public.membership_card_issues;
create policy membership_card_issues_authorised_read
on public.membership_card_issues
for select to authenticated
using (
  public.has_vdc_permission('manage_members', vdc_id)
  or public.has_vdc_permission('audit_records', vdc_id)
);

create or replace function public.issue_vdc_membership_card(
  target_member_id uuid,
  issue_reason text default null
)
returns table (
  issue_id uuid,
  card_serial text,
  verification_token uuid,
  issued_at timestamptz,
  member_name text,
  membership_number text,
  vdc_name text,
  vdc_district text,
  vdc_region text,
  vdc_country text
)
language plpgsql
security definer
set search_path = ''
as $$
declare
  m record;
  new_issue_id uuid;
  new_sequence bigint;
  new_serial text;
  previous_count integer;
  reason_text text := nullif(btrim(issue_reason), '');
begin
  if auth.uid() is null then
    raise exception 'Authentication required';
  end if;

  select mm.id, mm.vdc_id, mm.full_name, mm.membership_id, mm.status, mm.photo_path
    into m
    from public.members mm
   where mm.id = target_member_id
   for update;

  if not found then
    raise exception 'Member record not found';
  end if;

  if not public.has_vdc_permission('manage_members', m.vdc_id) then
    raise exception 'You do not have permission to issue membership cards';
  end if;

  if m.status <> 'approved' then
    raise exception 'Only approved members can receive a membership card';
  end if;

  if m.photo_path is null or btrim(m.photo_path) = '' then
    raise exception 'A member photograph is required before a card can be issued';
  end if;

  if m.membership_id is null or btrim(m.membership_id) = '' then
    raise exception 'A membership number is required before a card can be issued';
  end if;

  select count(*)::integer into previous_count
    from public.membership_card_issues ci
   where ci.member_id = m.id and ci.vdc_id = m.vdc_id;

  if previous_count > 0 and reason_text is null then
    raise exception 'A written reason is required when reissuing a membership card';
  end if;

  update public.membership_card_issues ci
     set status = 'superseded'
   where ci.member_id = m.id
     and ci.vdc_id = m.vdc_id
     and ci.status = 'active';

  insert into public.membership_card_issues(vdc_id, member_id, issued_by, issue_reason)
  values (m.vdc_id, m.id, auth.uid(), coalesce(reason_text, 'Initial issue'))
  returning id, card_sequence into new_issue_id, new_sequence;

  new_serial := 'TBVDC-CARD-' || to_char(now() at time zone 'UTC', 'YYYY') || '-' || lpad(new_sequence::text, 6, '0');

  update public.membership_card_issues ci
     set card_serial = new_serial
   where ci.id = new_issue_id;

  return query
  select ci.id, ci.card_serial, ci.verification_token, ci.issued_at,
         mm.full_name, mm.membership_id, v.vdc_name, v.district, v.region, v.country
    from public.membership_card_issues ci
    join public.members mm on mm.id = ci.member_id
    join public.vdcs v on v.id = ci.vdc_id
   where ci.id = new_issue_id;
end;
$$;

revoke all on function public.issue_vdc_membership_card(uuid, text) from public, anon;
grant execute on function public.issue_vdc_membership_card(uuid, text) to authenticated;

create or replace function public.verify_vdc_membership_card(card_token text)
returns table (
  card_serial text,
  vdc_name text,
  member_name text,
  membership_number text,
  membership_status text,
  verification_status text,
  issued_at timestamptz
)
language sql
stable
security definer
set search_path = ''
as $$
  select ci.card_serial,
         v.vdc_name,
         m.full_name,
         m.membership_id,
         m.status,
         case when ci.status = 'active' and m.status = 'approved'
              then 'VALID' else 'NOT VALID' end,
         ci.issued_at
    from public.membership_card_issues ci
    join public.members m on m.id = ci.member_id
    join public.vdcs v on v.id = ci.vdc_id
   where ci.verification_token::text = btrim(card_token)
   limit 1;
$$;

revoke all on function public.verify_vdc_membership_card(text) from public;
grant execute on function public.verify_vdc_membership_card(text) to anon, authenticated;

