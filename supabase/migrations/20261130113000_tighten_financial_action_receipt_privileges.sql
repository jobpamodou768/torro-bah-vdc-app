-- Restrict client privileges on immutable financial action receipts.
-- RLS remains the row-level control; table grants now expose read-only access.
REVOKE ALL PRIVILEGES ON TABLE public.financial_action_receipts FROM anon, authenticated;
GRANT SELECT ON TABLE public.financial_action_receipts TO authenticated;
