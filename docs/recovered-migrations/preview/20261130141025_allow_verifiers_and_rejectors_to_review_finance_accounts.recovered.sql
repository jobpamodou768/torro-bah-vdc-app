-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130141025
-- Ledger name: allow_verifiers_and_rejectors_to_review_finance_accounts
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
-- Allow officers authorised to verify or reject financial actions to inspect
-- the account and currency details attached to those actions. This is read-only.
DROP POLICY IF EXISTS bank_accounts_view ON public.vdc_bank_accounts;
CREATE POLICY bank_accounts_view
ON public.vdc_bank_accounts
FOR SELECT
TO authenticated
USING (
  has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR has_vdc_financial_permission(vdc_id, 'verify_payments')
  OR has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR has_vdc_financial_permission(vdc_id, 'reject_payments')
  OR has_vdc_financial_permission(vdc_id, 'audit_records')
);

DROP POLICY IF EXISTS cashbooks_view ON public.vdc_cashbooks;
CREATE POLICY cashbooks_view
ON public.vdc_cashbooks
FOR SELECT
TO authenticated
USING (
  has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR has_vdc_financial_permission(vdc_id, 'verify_payments')
  OR has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR has_vdc_financial_permission(vdc_id, 'reject_payments')
  OR has_vdc_financial_permission(vdc_id, 'audit_records')
);

DROP POLICY IF EXISTS vdc_currency_settings_read ON public.vdc_currency_settings;
CREATE POLICY vdc_currency_settings_read
ON public.vdc_currency_settings
FOR SELECT
TO authenticated
USING (
  has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR has_vdc_financial_permission(vdc_id, 'verify_payments')
  OR has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR has_vdc_financial_permission(vdc_id, 'reject_payments')
  OR has_vdc_financial_permission(vdc_id, 'audit_records')
);

DROP POLICY IF EXISTS vdc_enabled_currencies_read ON public.vdc_enabled_currencies;
CREATE POLICY vdc_enabled_currencies_read
ON public.vdc_enabled_currencies
FOR SELECT
TO authenticated
USING (
  has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR has_vdc_financial_permission(vdc_id, 'verify_payments')
  OR has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR has_vdc_financial_permission(vdc_id, 'reject_payments')
  OR has_vdc_financial_permission(vdc_id, 'audit_records')
);

DROP POLICY IF EXISTS vdc_exchange_rates_read ON public.vdc_exchange_rates;
CREATE POLICY vdc_exchange_rates_read
ON public.vdc_exchange_rates
FOR SELECT
TO authenticated
USING (
  has_vdc_financial_permission(vdc_id, 'manage_finances')
  OR has_vdc_financial_permission(vdc_id, 'verify_payments')
  OR has_vdc_financial_permission(vdc_id, 'approve_payments')
  OR has_vdc_financial_permission(vdc_id, 'reject_payments')
  OR has_vdc_financial_permission(vdc_id, 'audit_records')
);

