-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261202161602
-- Ledger name: secretary_general_read_only_finance_visibility
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
INSERT INTO public.role_permissions (role_id, permission_id)
SELECT r.id, p.id
FROM public.roles r
JOIN public.permissions p ON p.permission_code = 'view_finances'
WHERE r.role_code = 'secretary_general'
ON CONFLICT DO NOTHING;

DROP POLICY IF EXISTS bank_accounts_view ON public.vdc_bank_accounts;
CREATE POLICY bank_accounts_view ON public.vdc_bank_accounts
FOR SELECT TO authenticated
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
  OR public.has_vdc_financial_permission(vdc_id, 'view_finances')
);

DROP POLICY IF EXISTS cashbooks_view ON public.vdc_cashbooks;
CREATE POLICY cashbooks_view ON public.vdc_cashbooks
FOR SELECT TO authenticated
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
  OR public.has_vdc_financial_permission(vdc_id, 'view_finances')
);

DROP POLICY IF EXISTS vdc_currency_settings_read ON public.vdc_currency_settings;
CREATE POLICY vdc_currency_settings_read ON public.vdc_currency_settings
FOR SELECT TO authenticated
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
  OR public.has_vdc_financial_permission(vdc_id, 'view_finances')
);

DROP POLICY IF EXISTS vdc_enabled_currencies_read ON public.vdc_enabled_currencies;
CREATE POLICY vdc_enabled_currencies_read ON public.vdc_enabled_currencies
FOR SELECT TO authenticated
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
  OR public.has_vdc_financial_permission(vdc_id, 'view_finances')
);

DROP POLICY IF EXISTS vdc_exchange_rates_read ON public.vdc_exchange_rates;
CREATE POLICY vdc_exchange_rates_read ON public.vdc_exchange_rates
FOR SELECT TO authenticated
USING (
  public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR public.has_vdc_financial_permission(vdc_id, 'audit_records')
  OR public.has_vdc_financial_permission(vdc_id, 'view_finances')
);
