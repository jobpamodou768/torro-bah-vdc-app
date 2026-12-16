-- MAIN NEXUS PROJECT ONLY. This is a reviewed proposal, intentionally stored
-- outside supabase/migrations until migration ordering and deployment are approved.
--
-- The current Main verifier uses a SHA-256 token hash, but returns member name,
-- membership number/status, VDC name, card serial, and issue timestamp. This
-- replacement preserves anonymous QR verification while returning validity only.
-- Unknown, malformed, replaced, revoked, and non-approved cards all return the
-- same NOT VALID result.

drop function if exists public.verify_vdc_membership_card(text);

create function public.verify_vdc_membership_card(card_token text)
returns table(verification_status text)
language sql
stable
security definer
set search_path to ''
as $function$
  select case when exists (
    select 1
      from public.vdc_membership_cards c
      join public.members m
        on m.id = c.member_id
       and m.vdc_id = c.vdc_id
     where card_token is not null
       and length(btrim(card_token)) between 32 and 256
       and c.card_status = 'active'
       and m.status = 'approved'
       and c.token_hash = extensions.digest(convert_to(btrim(card_token), 'UTF8'), 'sha256')
  ) then 'VALID' else 'NOT VALID' end;
$function$;

revoke all on function public.verify_vdc_membership_card(text)
  from public, anon, authenticated, service_role;
grant execute on function public.verify_vdc_membership_card(text)
  to anon, authenticated, service_role;

comment on function public.verify_vdc_membership_card(text) is
  'Public membership-card QR verifier. Returns validity only; no member, VDC, card serial, membership number, status reason, or issue date is exposed.';
