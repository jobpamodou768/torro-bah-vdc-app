-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261204033354
-- Ledger name: allow_secretary_general_transaction_verification_visibility
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.

drop policy if exists financial_transactions_view on public.financial_transactions;
create policy financial_transactions_view
on public.financial_transactions
for select
to authenticated
using (
  created_by = (select auth.uid())
  or public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  or public.has_vdc_financial_permission(vdc_id, 'verify_payments')
  or public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  or public.has_vdc_financial_permission(vdc_id, 'reject_payments')
  or public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

drop policy if exists financial_transaction_approvals_view on public.financial_transaction_approvals;
create policy financial_transaction_approvals_view
on public.financial_transaction_approvals
for select
to authenticated
using (
  exists (
    select 1
    from public.financial_transactions t
    where t.id = financial_transaction_approvals.transaction_id
      and t.vdc_id = financial_transaction_approvals.vdc_id
      and t.created_by = (select auth.uid())
  )
  or public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  or public.has_vdc_financial_permission(vdc_id, 'verify_payments')
  or public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  or public.has_vdc_financial_permission(vdc_id, 'reject_payments')
  or public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

drop policy if exists financial_transaction_receipts_view on public.financial_transaction_action_receipts;
create policy financial_transaction_receipts_view
on public.financial_transaction_action_receipts
for select
to authenticated
using (
  actor_user_id = (select auth.uid())
  or recipient_user_id = (select auth.uid())
  or public.has_vdc_financial_permission(vdc_id, 'manage_finances')
  or public.has_vdc_financial_permission(vdc_id, 'verify_payments')
  or public.has_vdc_financial_permission(vdc_id, 'approve_payments')
  or public.has_vdc_financial_permission(vdc_id, 'reject_payments')
  or public.has_vdc_financial_permission(vdc_id, 'audit_records')
);

