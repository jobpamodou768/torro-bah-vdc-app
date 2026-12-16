-- PREVIEW-PROJECT ONLY. This narrow RPC already returns account labels for
-- authorised finance roles. Add the Secretary General's verification permission
-- without exposing account numbers, balances, credentials, or direct table access.
-- CREATE OR REPLACE preserves the existing function ACL.

create or replace function public.get_financial_account_labels(target_vdc_id uuid)
returns table(
  account_type text,
  account_id uuid,
  account_label text,
  institution_label text,
  currency text,
  is_active boolean,
  purpose text
)
language plpgsql
stable
security definer
set search_path to ''
as $function$
begin
  if (select auth.uid()) is null or not (
    public.has_vdc_financial_permission(target_vdc_id,'manage_finances')
    or public.has_vdc_financial_permission(target_vdc_id,'view_finances')
    or public.has_vdc_financial_permission(target_vdc_id,'audit_records')
    or public.has_vdc_financial_permission(target_vdc_id,'approve_payments')
    or public.has_vdc_financial_permission(target_vdc_id,'reject_payments')
    or public.has_vdc_financial_permission(target_vdc_id,'verify_payments')
  ) then
    raise exception 'You are not authorised to view financial account references.' using errcode='42501';
  end if;

  return query
    select 'bank'::text,b.id,b.account_name,b.bank_name,b.currency,b.is_active,null::text
      from public.vdc_bank_accounts b where b.vdc_id=target_vdc_id
    union all
    select 'cashbook'::text,c.id,c.cashbook_name,null::text,c.currency,c.is_active,c.purpose
      from public.vdc_cashbooks c where c.vdc_id=target_vdc_id;
end;
$function$;

comment on function public.get_financial_account_labels(uuid) is
  'VDC-scoped read-only account labels for authorised finance roles, including payment verifiers; excludes account numbers, balances, credentials, and write operations.';

notify pgrst, 'reload schema';
