-- Public QR verification must disclose only the minimum card-check information.
-- The earlier minimise_public_membership_card_verification migration retained
-- member_name and membership_number in its RETURNS TABLE contract.

drop function if exists public.verify_vdc_membership_card(text);

create function public.verify_vdc_membership_card(card_token text)
returns table(
  card_serial text,
  vdc_name text,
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
  from public, anon, authenticated, service_role;
grant execute on function public.verify_vdc_membership_card(text)
  to anon, authenticated, service_role;

comment on function public.verify_vdc_membership_card(text) is
  'Public QR verification. Returns card serial, VDC name, validity status and issue timestamp only; member name and membership number are not disclosed.';

notify pgrst, 'reload schema';
