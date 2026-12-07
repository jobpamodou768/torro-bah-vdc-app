-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: generic (epijlomphuouyrucwcqg)
-- Ledger version: 20261201205834
-- Ledger name: harden_membership_card_issue_rpc
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

create or replace function public.issue_vdc_membership_card(target_member_id uuid, issue_reason text default null)
returns table(verification_token text,card_serial text,issued_at timestamptz)
language plpgsql security definer set search_path=''
as $function$
declare
  v_vdc_id uuid; v_status text; v_membership_id text; v_photo_path text;
  v_has_active boolean; v_token text; v_serial text; v_issued_at timestamptz;
begin
  if (select auth.uid()) is null then raise exception 'Authentication required'; end if;
  select m.vdc_id,m.status,m.membership_id,m.photo_path
    into v_vdc_id,v_status,v_membership_id,v_photo_path
  from public.members m where m.id=target_member_id for update;
  if not found or v_vdc_id is null then raise exception 'Member record not found'; end if;
  if not public.has_vdc_permission('issue_membership_cards',v_vdc_id) then
    raise exception 'You do not have permission to issue membership cards';
  end if;
  if v_status<>'approved' or v_membership_id is null or btrim(v_membership_id)='' then
    raise exception 'Only approved members with a membership number can receive a card';
  end if;
  if v_photo_path is null or btrim(v_photo_path)='' then raise exception 'A member photograph is required before card issuance'; end if;
  if not exists(select 1 from storage.objects o where o.bucket_id='vdc-member-photos' and o.name=v_photo_path) then
    raise exception 'The member photograph file could not be found in secure storage';
  end if;
  select exists(select 1 from public.vdc_membership_cards c where c.member_id=target_member_id and c.card_status='active')
    into v_has_active;
  if v_has_active and nullif(btrim(issue_reason),'') is null then
    raise exception 'A reason is required when replacing an existing card';
  end if;
  update public.vdc_membership_cards set card_status='replaced',replaced_at=now()
  where member_id=target_member_id and card_status='active';
  v_token:=encode(extensions.gen_random_bytes(32),'hex');
  v_serial:='TBVDC-CARD-'||extract(year from current_date)::integer::text||'-'||lpad(nextval('public.vdc_membership_card_serial_seq')::text,6,'0');
  insert into public.vdc_membership_cards as inserted_card
    (vdc_id,member_id,card_serial,token_hash,card_status,issue_reason,issued_by)
  values(v_vdc_id,target_member_id,v_serial,extensions.digest(convert_to(v_token,'UTF8'),'sha256'),
    'active',nullif(btrim(issue_reason),''),(select auth.uid()))
  returning inserted_card.issued_at into v_issued_at;
  return query select v_token,v_serial,v_issued_at;
end;
$function$;
revoke all on function public.issue_vdc_membership_card(uuid,text) from public,anon;
grant execute on function public.issue_vdc_membership_card(uuid,text) to authenticated;

