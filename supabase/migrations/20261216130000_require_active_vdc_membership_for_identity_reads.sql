-- Close identity-only SELECT exceptions after account/VDC membership loss.
-- The current permission helpers already require active account + approved membership.
-- This migration brings direct owner/actor/recipient branches to the same boundary.
-- No account status or Auth session is changed by this migration.

alter policy financial_transactions_view
on public.financial_transactions
using (
  (
    created_by = (select auth.uid())
    and private.is_approved_vdc_member(vdc_id)
  )
  or has_vdc_financial_permission(vdc_id, 'manage_finances')
  or has_vdc_financial_permission(vdc_id, 'view_finances')
  or has_vdc_financial_permission(vdc_id, 'verify_payments')
  or has_vdc_financial_permission(vdc_id, 'approve_payments')
  or has_vdc_financial_permission(vdc_id, 'reject_payments')
  or has_vdc_financial_permission(vdc_id, 'audit_records')
);

alter policy financial_ledger_entries_view
on public.financial_ledger_entries
using (
  has_vdc_financial_permission(vdc_id, 'manage_finances')
  or has_vdc_financial_permission(vdc_id, 'view_finances')
  or has_vdc_financial_permission(vdc_id, 'audit_records')
  or (
    private.is_approved_vdc_member(vdc_id)
    and exists (
      select 1
      from public.financial_transactions t
      where t.id = financial_ledger_entries.transaction_id
        and t.vdc_id = financial_ledger_entries.vdc_id
        and t.created_by = (select auth.uid())
    )
  )
);

alter policy financial_transaction_approvals_view
on public.financial_transaction_approvals
using (
  (
    private.is_approved_vdc_member(vdc_id)
    and exists (
      select 1
      from public.financial_transactions t
      where t.id = financial_transaction_approvals.transaction_id
        and t.vdc_id = financial_transaction_approvals.vdc_id
        and t.created_by = (select auth.uid())
    )
  )
  or has_vdc_financial_permission(vdc_id, 'manage_finances')
  or has_vdc_financial_permission(vdc_id, 'view_finances')
  or has_vdc_financial_permission(vdc_id, 'verify_payments')
  or has_vdc_financial_permission(vdc_id, 'approve_payments')
  or has_vdc_financial_permission(vdc_id, 'reject_payments')
  or has_vdc_financial_permission(vdc_id, 'audit_records')
);

alter policy financial_transaction_postings_view
on public.financial_transaction_postings
using (
  has_vdc_financial_permission(vdc_id, 'manage_finances')
  or has_vdc_financial_permission(vdc_id, 'view_finances')
  or has_vdc_financial_permission(vdc_id, 'audit_records')
  or has_vdc_financial_permission(vdc_id, 'approve_payments')
  or has_vdc_financial_permission(vdc_id, 'reject_payments')
  or (
    private.is_approved_vdc_member(vdc_id)
    and exists (
      select 1
      from public.financial_transactions t
      where t.id = financial_transaction_postings.transaction_id
        and t.vdc_id = financial_transaction_postings.vdc_id
        and t.created_by = (select auth.uid())
    )
  )
);

alter policy financial_action_receipts_read
on public.financial_action_receipts
using (
  (
    (actor_user_id = (select auth.uid())
      or recipient_user_id = (select auth.uid()))
    and private.is_approved_vdc_member(vdc_id)
  )
  or has_vdc_financial_permission(vdc_id, 'manage_finances')
  or has_vdc_financial_permission(vdc_id, 'view_finances')
  or has_vdc_financial_permission(vdc_id, 'approve_payments')
  or has_vdc_financial_permission(vdc_id, 'audit_records')
);

alter policy financial_transaction_receipts_view
on public.financial_transaction_receipts
using (
  (
    (actor_user_id = (select auth.uid())
      or recipient_user_id = (select auth.uid()))
    and private.is_approved_vdc_member(vdc_id)
  )
  or has_vdc_financial_permission(vdc_id, 'manage_finances')
  or has_vdc_financial_permission(vdc_id, 'view_finances')
  or has_vdc_financial_permission(vdc_id, 'approve_payments')
  or has_vdc_financial_permission(vdc_id, 'audit_records')
);

alter policy research_device_registrations_read
on public.research_device_registrations
using (
  (
    user_id = (select auth.uid())
    and private.is_approved_vdc_member(vdc_id)
  )
  or has_vdc_permission('manage_research_devices', vdc_id)
  or has_vdc_permission('audit_research_history', vdc_id)
);

alter policy research_device_key_versions_read
on public.research_device_key_versions
using (
  (
    user_id = (select auth.uid())
    and private.is_approved_vdc_member(vdc_id)
  )
  or has_vdc_permission('manage_research_devices', vdc_id)
  or has_vdc_permission('audit_research_history', vdc_id)
);

alter policy research_device_sync_batches_read
on public.research_device_sync_batches
using (
  (
    user_id = (select auth.uid())
    and private.is_approved_vdc_member(vdc_id)
  )
  or has_vdc_permission('manage_research_devices', vdc_id)
  or has_vdc_permission('audit_research_history', vdc_id)
);

alter policy research_device_events_read
on public.research_device_events
using (
  (
    exists (
      select 1
      from public.research_device_registrations d
      where d.id = research_device_events.device_registration_id
        and d.vdc_id = research_device_events.vdc_id
        and d.user_id = (select auth.uid())
    )
    and private.is_approved_vdc_member(vdc_id)
  )
  or has_vdc_permission('manage_research_devices', vdc_id)
  or has_vdc_permission('audit_research_history', vdc_id)
);

alter policy research_governance_authorities_read
on public.research_governance_authorities
using (
  (
    delegated_to = (select auth.uid())
    and private.is_approved_vdc_member(vdc_id)
  )
  or has_vdc_permission('manage_delegations', vdc_id)
  or has_vdc_permission('manage_research_governance', vdc_id)
  or has_vdc_permission('audit_research_history', vdc_id)
);

alter policy research_governance_authority_events_read
on public.research_governance_authority_events
using (
  (
    exists (
      select 1
      from public.research_governance_authorities a
      where a.id = research_governance_authority_events.authority_id
        and a.vdc_id = research_governance_authority_events.vdc_id
        and a.delegated_to = (select auth.uid())
    )
    and private.is_approved_vdc_member(vdc_id)
  )
  or has_vdc_permission('manage_delegations', vdc_id)
  or has_vdc_permission('manage_research_governance', vdc_id)
  or has_vdc_permission('audit_research_history', vdc_id)
);
