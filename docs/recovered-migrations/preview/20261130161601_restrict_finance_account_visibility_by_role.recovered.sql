-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130161601
-- Ledger name: restrict_finance_account_visibility_by_role
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

-- Restrict detailed account and VDC currency administration records to the Treasurer's
-- finance-management role and the Auditor's independent read-only audit role.
DROP POLICY IF EXISTS bank_accounts_view ON public.vdc_bank_accounts;
CREATE POLICY bank_accounts_view ON public.vdc_bank_accounts
FOR SELECT TO authenticated
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

DROP POLICY IF EXISTS cashbooks_view ON public.vdc_cashbooks;
CREATE POLICY cashbooks_view ON public.vdc_cashbooks
FOR SELECT TO authenticated
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

DROP POLICY IF EXISTS vdc_currency_settings_read ON public.vdc_currency_settings;
CREATE POLICY vdc_currency_settings_read ON public.vdc_currency_settings
FOR SELECT TO authenticated
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

DROP POLICY IF EXISTS vdc_enabled_currencies_read ON public.vdc_enabled_currencies;
CREATE POLICY vdc_enabled_currencies_read ON public.vdc_enabled_currencies
FOR SELECT TO authenticated
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

DROP POLICY IF EXISTS vdc_exchange_rates_read ON public.vdc_exchange_rates;
CREATE POLICY vdc_exchange_rates_read ON public.vdc_exchange_rates
FOR SELECT TO authenticated
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

-- Return only the minimum account reference needed to inspect a transaction.
-- Never expose account numbers, account-holder names or opening balances through this RPC.
CREATE OR REPLACE FUNCTION public.get_financial_account_labels(target_vdc_id uuid)
RETURNS TABLE (
  account_type text,
  account_id uuid,
  account_label text,
  institution_label text,
  currency text,
  is_active boolean,
  purpose text
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
BEGIN
  IF (SELECT auth.uid()) IS NULL
     OR NOT (
       public.has_vdc_financial_permission(target_vdc_id, 'view_finances')
       OR public.has_vdc_financial_permission(target_vdc_id, 'audit_records')
     ) THEN
    RAISE EXCEPTION 'You are not authorised to view financial account references.'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
    SELECT 'bank'::text, b.id, b.account_name, b.bank_name,
           b.currency, b.is_active, NULL::text
    FROM public.vdc_bank_accounts b
    WHERE b.vdc_id = target_vdc_id
    UNION ALL
    SELECT 'cashbook'::text, c.id, c.cashbook_name, NULL::text,
           c.currency, c.is_active, c.purpose
    FROM public.vdc_cashbooks c
    WHERE c.vdc_id = target_vdc_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.get_financial_account_labels(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_financial_account_labels(uuid) TO authenticated;

-- A signed-in officer may retrieve only their own active operational role codes.
-- System administrator status alone does not grant access to another officer's templates.
CREATE OR REPLACE FUNCTION public.get_my_vdc_role_codes(target_vdc_id uuid)
RETURNS TABLE (role_code text)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT DISTINCT r.role_code
  FROM public.user_accounts ua
  JOIN public.members m ON m.id = ua.member_id
  JOIN public.member_role_assignments a
    ON a.member_id = m.id AND a.vdc_id = m.vdc_id
  JOIN public.roles r ON r.id = a.role_id
  WHERE ua.id = (SELECT auth.uid())
    AND ua.account_status = 'active'
    AND m.status = 'approved'
    AND m.vdc_id = target_vdc_id
    AND a.is_active = true
    AND (a.start_date IS NULL OR a.start_date <= CURRENT_DATE)
    AND (a.end_date IS NULL OR a.end_date >= CURRENT_DATE)
    AND r.is_active = true;
$function$;

REVOKE ALL ON FUNCTION public.get_my_vdc_role_codes(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_vdc_role_codes(uuid) TO authenticated;

