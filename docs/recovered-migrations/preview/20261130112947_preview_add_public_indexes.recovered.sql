-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130112947
-- Ledger name: preview_add_public_indexes
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
CREATE INDEX account_status_history_user_id_idx ON public.account_status_history USING btree (user_id);
CREATE INDEX financial_action_receipts_recipient_created_idx ON public.financial_action_receipts USING btree (recipient_user_id, created_at DESC);
CREATE INDEX financial_action_receipts_request_created_idx ON public.financial_action_receipts USING btree (payment_request_id, created_at DESC);
CREATE INDEX financial_ledger_entries_account_idx ON public.financial_ledger_entries USING btree (vdc_id, bank_account_id, cashbook_id);
CREATE INDEX financial_transaction_approvals_history_idx ON public.financial_transaction_approvals USING btree (transaction_id, decision_date);
CREATE INDEX financial_transaction_postings_vdc_idx ON public.financial_transaction_postings USING btree (vdc_id);
CREATE UNIQUE INDEX members_membership_id_unique ON public.members USING btree (membership_id);
CREATE UNIQUE INDEX members_source_application_unique ON public.members USING btree (source_application_id) WHERE (source_application_id IS NOT NULL);
CREATE UNIQUE INDEX members_user_id_unique ON public.members USING btree (user_id) WHERE (user_id IS NOT NULL);
CREATE INDEX membership_applications_status_idx ON public.membership_applications USING btree (application_status);
CREATE UNIQUE INDEX membership_verifications_unique_reviewer ON public.membership_verifications USING btree (application_id, verified_by);
CREATE INDEX vdc_documents_payment_request_idx ON public.vdc_documents USING btree (payment_request_id);
CREATE INDEX vdc_documents_transaction_idx ON public.vdc_documents USING btree (financial_transaction_id);
CREATE INDEX vdc_documents_vdc_idx ON public.vdc_documents USING btree (vdc_id);
CREATE UNIQUE INDEX idx_vdc_group_members_active_member ON public.vdc_group_members USING btree (group_id, member_id) WHERE ((is_active = true) AND (member_id IS NOT NULL));
CREATE INDEX idx_vdc_group_members_group ON public.vdc_group_members USING btree (group_id);
CREATE INDEX idx_vdc_group_members_member ON public.vdc_group_members USING btree (member_id);
CREATE INDEX idx_vdc_group_members_vdc ON public.vdc_group_members USING btree (vdc_id);
CREATE INDEX idx_vdc_groups_vdc_id ON public.vdc_groups USING btree (vdc_id);
