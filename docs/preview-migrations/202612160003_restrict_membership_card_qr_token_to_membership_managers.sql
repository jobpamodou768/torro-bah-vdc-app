-- PREVIEW-PROJECT ONLY. This migration is intentionally stored outside
-- supabase/migrations because the Preview project has a separate schema and
-- must be upgraded/tested independently from the main NEXUS project.
--
-- New cards use 256-bit random QR tokens stored only as SHA-256 hashes.
-- Existing UUID tokens remain valid as legacy credentials until reissued.
-- The raw new token is returned once by issue_vdc_membership_card.
--
-- No existing membership card is invalidated by this migration.

alter table public.membership_card_issues
  add column token_hash bytea;

alter table public.membership_card_issues
  alter column verification_token drop not null,
  alter column verification_token drop default;

alter table public.membership_card_issues
  add constraint membership_card_issues_exactly_one_token_representation
  check (
    (token_hash is not null and octet_length(token_hash) = 32 and verification_token is null)
    or
    (token_hash is null and verification_token is not null)
  ) not valid;

alter table public.membership_card_issues
  validate constraint membership_card_issues_exactly_one_token_representation;

create unique index membership_card_issues_token_hash_uidx
  on public.membership_card_issues(token_hash)
  where token_hash is not null;

-- The issue RPC's return type changes from UUID to text. There are no
-- database-object dependencies on the old RPC; browser clients use PostgREST.
drop function public.issue_vdc_membership_card(uuid, text);

create function public.issue_vdc_membership_card(
  target_member_id uuid,
  issue_reason text default null
)
returns table(
  issue_id uuid,
  card_serial text,
  verification_token text,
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
set search_path to ''
as $function$
declare
  m record;
  new_issue_id uuid;
  new_sequence bigint;
  new_serial text;
  previous_count integer;
  reason_text text := nullif(btrim(issue_reason), '');
  new_token text;
begin
  if (select auth.uid()) is null then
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

  new_token := encode(extensions.gen_random_bytes(32), 'hex');

  insert into public.membership_card_issues(
    vdc_id, member_id, issued_by, issue_reason, verification_token, token_hash
  )
  values (
    m.vdc_id,
    m.id,
    (select auth.uid()),
    coalesce(reason_text, 'Initial issue'),
    null,
    extensions.digest(convert_to(new_token, 'UTF8'), 'sha256')
  )
  returning id, card_sequence into new_issue_id, new_sequence;

  new_serial := 'TBVDC-CARD-' ||
    to_char(now() at time zone 'UTC', 'YYYY') || '-' ||
    lpad(new_sequence::text, 6, '0');

  update public.membership_card_issues ci
     set card_serial = new_serial
   where ci.id = new_issue_id;

  return query
  select ci.id, ci.card_serial, new_token, ci.issued_at,
         mm.full_name, mm.membership_id, v.vdc_name, v.district, v.region, v.country
    from public.membership_card_issues ci
    join public.members mm on mm.id = ci.member_id
    join public.vdcs v on v.id = ci.vdc_id
   where ci.id = new_issue_id;
end;
$function$;

revoke all on function public.issue_vdc_membership_card(uuid, text)
  from public, anon, authenticated, service_role;
grant execute on function public.issue_vdc_membership_card(uuid, text)
  to authenticated, service_role;

-- Card details remain available to the Secretary General and Auditor.
-- Only a membership manager can retrieve a legacy UUID QR token. New hashed
-- tokens are never returned by this detail RPC; they are issued once only.
drop function public.get_vdc_membership_card_details(uuid);

create function public.get_vdc_membership_card_details(target_issue_id uuid)
returns table(
  issue_id uuid,
  member_id uuid,
  member_name text,
  membership_number text,
  member_photo_path text,
  member_status text,
  vdc_name text,
  vdc_district text,
  vdc_region text,
  vdc_country text,
  card_serial text,
  verification_token text,
  card_status text,
  issued_at timestamptz,
  issue_reason text
)
language plpgsql
stable
security definer
set search_path to ''
as $function$
declare
  target_vdc uuid;
  can_retrieve_legacy_qr boolean;
begin
  if (select auth.uid()) is null then
    raise exception 'Authentication required';
  end if;

  select ci.vdc_id into target_vdc
    from public.membership_card_issues ci
   where ci.id = target_issue_id;

  if target_vdc is null then
    raise exception 'Membership card record not found';
  end if;

  can_retrieve_legacy_qr :=
    public.has_vdc_permission('manage_members', target_vdc);

  if not (
    can_retrieve_legacy_qr
    or public.has_vdc_permission('audit_records', target_vdc)
  ) then
    raise exception 'You do not have permission to view this membership card';
  end if;

  return query
    select ci.id, m.id, m.full_name, m.membership_id, m.photo_path, m.status,
           v.vdc_name, v.district, v.region, v.country,
           ci.card_serial,
           case
             when can_retrieve_legacy_qr and ci.token_hash is null and ci.status = 'active'
               then ci.verification_token::text
             else null::text
           end,
           ci.status, ci.issued_at, ci.issue_reason
      from public.membership_card_issues ci
      join public.members m on m.id = ci.member_id
      join public.vdcs v on v.id = ci.vdc_id
     where ci.id = target_issue_id
       and ci.vdc_id = target_vdc;
end;
$function$;

revoke all on function public.get_vdc_membership_card_details(uuid)
  from public, anon, service_role, authenticated;
grant execute on function public.get_vdc_membership_card_details(uuid)
  to authenticated, service_role;

-- Public verification accepts both legacy UUID cards and new hashed-token
-- cards. Its response remains the existing limited verification payload.
create or replace function public.verify_vdc_membership_card(card_token text)
returns table(
  card_serial text,
  vdc_name text,
  member_name text,
  membership_number text,
  verification_status text,
  issued_at timestamptz
)
language sql
stable
security definer
set search_path to ''
as $function$
  select ci.card_serial,
         v.vdc_name,
         m.full_name,
         m.membership_id,
         case when ci.status = 'active' and m.status = 'approved'
              then 'VALID' else 'NOT VALID' end,
         ci.issued_at
    from public.membership_card_issues ci
    join public.members m on m.id = ci.member_id
    join public.vdcs v on v.id = ci.vdc_id
   where card_token is not null
     and length(btrim(card_token)) between 32 and 256
     and (
       (ci.token_hash is not null and
        ci.token_hash = extensions.digest(convert_to(btrim(card_token), 'UTF8'), 'sha256'))
       or
       (ci.verification_token is not null and
        ci.verification_token::text = btrim(card_token))
     )
   limit 1;
$function$;

revoke all on function public.verify_vdc_membership_card(text)
  from public, anon, authenticated, service_role;
grant execute on function public.verify_vdc_membership_card(text)
  to anon, authenticated, service_role;

comment on column public.membership_card_issues.token_hash is
  'SHA-256 hash of the high-entropy QR verification token for newly issued cards. Raw token is returned once at issuance and is never stored.';

comment on function public.issue_vdc_membership_card(uuid, text) is
  'Issues a VDC membership card. Returns a high-entropy QR token once; only its SHA-256 hash is stored. Existing cards remain supported through their legacy UUID token until reissued.';

notify pgrst, 'reload schema';
