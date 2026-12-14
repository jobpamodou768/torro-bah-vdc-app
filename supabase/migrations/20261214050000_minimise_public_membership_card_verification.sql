-- Public QR verification returns only the details needed to confirm a card.
-- Do not expose the member's internal membership status separately: the
-- verification_status already communicates whether the card is valid.
drop function if exists public.verify_vdc_membership_card(text);

create function public.verify_vdc_membership_card(card_token text)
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
   where ci.verification_token::text = btrim(card_token)
   limit 1;
$function$;

revoke all on function public.verify_vdc_membership_card(text)
  from public, anon, authenticated;
grant execute on function public.verify_vdc_membership_card(text)
  to anon, authenticated;

comment on function public.verify_vdc_membership_card(text) is
  'Public QR card verification. Returns only card identity and validity fields; internal membership status is not disclosed.';

notify pgrst, 'reload schema';
