-- DRAFT ONLY: enable RLS on every public application table before policy creation.
-- This intentionally does not create policies. Tables without policies remain inaccessible to API roles.

ALTER TABLE public.account_status_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.delegations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_action_receipts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_approval_limits ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_approvals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_debt_repayments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_debts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_delegations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_ledger_entries ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_payment_requests ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_transaction_approvals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_transaction_postings ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.financial_transactions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.member_role_assignments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.membership_applications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.membership_audit_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.membership_categories ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.membership_status_history ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.membership_verifications ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.permissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.role_permissions ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.roles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.test_table ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vdc_bank_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vdc_cashbooks ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vdc_documents ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vdc_group_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vdc_groups ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vdcs ENABLE ROW LEVEL SECURITY;
