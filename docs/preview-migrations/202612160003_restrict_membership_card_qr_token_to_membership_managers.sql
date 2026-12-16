-- PREVIEW-PROJECT ONLY.
-- Preserve audit access to card metadata, but never return the QR verification
-- token to an Auditor who has audit_records without manage_members.
-- Secretary General retains card reprint capability because that role has
-- manage_members and issue_membership_cards.
create or replace function public.get_vdc_membership_card_details(target_issue_id uuid)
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
  verification_token uuid,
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
  can_retrieve_qr boolean;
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

  can_retrieve_qr := public.has_vdc_permission('manage_members', target_vdc);

  if not (
    can_retrieve_qr
    or public.has_vdc_permission('audit_records', target_vdc)
  ) then
    raise exception 'You do not have permission to view this membership card';
  end if;

  return query
  select ci.id,
         m.id,
         m.full_name,
         m.membership_id,
         m.photo_path,
         m.status,
         v.vdc_name,
         v.district,
         v.region,
         v.country,
         ci.card_serial,
         case when can_retrieve_qr then ci.verification_token else null::uuid end,
         ci.status,
         ci.issued_at,
         ci.issue_reason
  from public.membership_card_issues ci
  join public.members m on m.id = ci.member_id
  join public.vdcs v on v.id = ci.vdc_id
  where ci.id = target_issue_id
    and ci.vdc_id = target_vdc;
end;
$function$;

revoke all on function public.get_vdc_membership_card_details(uuid) from public, anon;
grant execute on function public.get_vdc_membership_card_details(uuid) to authenticated;

comment on function public.get_vdc_membership_card_details(uuid) is
  'Returns VDC-scoped membership card metadata to membership managers and auditors. QR verification token is returned only to users with manage_members permission; audit-only access never receives the token.';

notify pgrst, 'reload schema';
