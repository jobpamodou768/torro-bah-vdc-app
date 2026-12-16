-- PREVIEW-PROJECT ONLY. Apply after 202612160003_restrict_membership_card_qr_token_to_membership_managers.sql.
--
-- Public QR verification is intentionally anonymous, but the public response
-- must not disclose a member's name, membership number, card serial, VDC,
-- membership status, or issue date. The QR credential proves validity only.
-- Unknown, malformed, superseded, revoked, and non-approved credentials all
-- return the same NOT VALID result to avoid a status/existence oracle.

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
      from public.membership_card_issues ci
      join public.members m on m.id = ci.member_id
     where card_token is not null
       and length(btrim(card_token)) between 32 and 256
       and ci.status = 'active'
       and m.status = 'approved'
       and (
         (ci.token_hash is not null and
          ci.token_hash = extensions.digest(convert_to(btrim(card_token), 'UTF8'), 'sha256'))
         or
         (ci.verification_token is not null and
          ci.verification_token::text = btrim(card_token))
       )
  ) then 'VALID' else 'NOT VALID' end;
$function$;

revoke all on function public.verify_vdc_membership_card(text)
  from public, anon, authenticated, service_role;
grant execute on function public.verify_vdc_membership_card(text)
  to anon, authenticated, service_role;

comment on function public.verify_vdc_membership_card(text) is
  'Public membership-card QR verifier. Returns validity only; no member, VDC, card serial, membership number, or issue-date data is exposed.';

notify pgrst, 'reload schema';
