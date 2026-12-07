-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130130155
-- Ledger name: protect_enabled_currencies_used_by_open_finance
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

begin;

create or replace function public.prevent_disabling_vdc_main_currency()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
 if old.is_enabled and not new.is_enabled then
  if exists(select 1 from public.vdc_currency_settings s where s.vdc_id=old.vdc_id and s.main_currency=old.currency_code) then
   raise exception 'The VDC main currency cannot be disabled. Select another enabled main currency first.';
  end if;
  if exists(select 1 from public.vdc_bank_accounts a where a.vdc_id=old.vdc_id and a.currency=old.currency_code and a.is_active)
   or exists(select 1 from public.vdc_cashbooks a where a.vdc_id=old.vdc_id and a.currency=old.currency_code and a.is_active) then
   raise exception 'Currency cannot be disabled while an active bank account or cashbook uses it.';
  end if;
  if exists(select 1 from public.financial_payment_requests r where r.vdc_id=old.vdc_id and r.currency=old.currency_code
    and r.status in ('draft','pending_verification','pending_approval','approved')) then
   raise exception 'Currency cannot be disabled while payment requests remain open.';
  end if;
  if exists(select 1 from public.financial_transactions t where t.vdc_id=old.vdc_id
    and (t.currency=old.currency_code or t.destination_currency=old.currency_code)
    and t.status in ('draft','pending_verification','pending_approval','approved')) then
   raise exception 'Currency cannot be disabled while transactions remain unposted or awaiting a decision.';
  end if;
  if exists(select 1 from public.financial_delegations d where d.vdc_id=old.vdc_id and d.currency=old.currency_code
    and d.status='active' and current_date between d.start_date and d.end_date) then
   raise exception 'Currency cannot be disabled while an active delegation uses it.';
  end if;
  if exists(select 1 from public.financial_approval_limits l where l.vdc_id=old.vdc_id and l.currency=old.currency_code
    and l.effective_from<=current_date and (l.effective_until is null or l.effective_until>=current_date)) then
   raise exception 'Currency cannot be disabled while a current approval limit uses it.';
  end if;
 end if;
 if not old.is_enabled and new.is_enabled then
  new.disabled_at:=null; new.disabled_by:=null; new.enabled_at:=now(); new.enabled_by:=auth.uid();
 elsif old.is_enabled and not new.is_enabled then
  new.disabled_at:=now(); new.disabled_by:=auth.uid();
 end if;
 return new;
end $$;

do $$
declare
 v_oid regprocedure; v_def text; v_new text; v_guard text;
begin
 v_guard := $guard$PERFORM 1 FROM public.vdc_enabled_currencies ec WHERE ec.vdc_id = VDCVAR AND ec.currency_code = v_currency AND ec.is_enabled = true FOR SHARE;
IF NOT FOUND THEN RAISE EXCEPTION 'Transaction currency is not enabled for this VDC.'; END IF;
IF v_type = 'transfer' THEN
 PERFORM 1 FROM public.vdc_enabled_currencies ec WHERE ec.vdc_id = VDCVAR AND ec.currency_code = v_destination_currency AND ec.is_enabled = true FOR SHARE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Destination currency is not enabled for this VDC.'; END IF;
END IF;
$guard$;

 v_oid:='public.submit_financial_transaction(uuid)'::regprocedure;
 v_def:=pg_get_functiondef(v_oid);
 v_new:=regexp_replace(v_def,'IF[[:space:]]+v_account_type[[:space:]]*=[[:space:]]*''bank''[[:space:]]+THEN',
   replace(v_guard,'VDCVAR','v_vdc') || 'IF v_account_type = ''bank'' THEN','i');
 if v_new=v_def then raise exception 'Could not add currency lock checks to submit_financial_transaction.'; end if;
 execute v_new;

 v_oid:='public.post_financial_transaction(uuid)'::regprocedure;
 v_def:=pg_get_functiondef(v_oid);
 v_new:=regexp_replace(v_def,'IF[[:space:]]+v_account_type[[:space:]]*=[[:space:]]*''bank''[[:space:]]+THEN',
   replace(v_guard,'VDCVAR','v_vdc_id') || 'IF v_account_type = ''bank'' THEN','i');
 if v_new=v_def then raise exception 'Could not add currency lock checks to post_financial_transaction.'; end if;
 execute v_new;
end $$;

commit;

