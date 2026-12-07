-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130113044
-- Ledger name: preview_create_public_triggers
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
CREATE TRIGGER protect_financial_approval_limits_trigger BEFORE INSERT OR DELETE OR UPDATE ON financial_approval_limits FOR EACH ROW EXECUTE FUNCTION protect_financial_approval_limits();
CREATE TRIGGER financial_approval_receipt AFTER INSERT ON financial_approvals FOR EACH ROW EXECUTE FUNCTION create_financial_decision_receipt();
CREATE TRIGGER validate_financial_approval_trigger BEFORE INSERT ON financial_approvals FOR EACH ROW EXECUTE FUNCTION validate_financial_approval();
CREATE TRIGGER protect_debt_repayment_history_trigger BEFORE DELETE OR UPDATE ON financial_debt_repayments FOR EACH ROW EXECUTE FUNCTION protect_debt_repayment_history();
CREATE TRIGGER validate_debt_repayment_trigger BEFORE INSERT ON financial_debt_repayments FOR EACH ROW EXECUTE FUNCTION validate_financial_debt_repayment();
CREATE TRIGGER check_delegation_issuer_trigger BEFORE INSERT ON financial_delegations FOR EACH ROW EXECUTE FUNCTION check_delegation_issuer();
CREATE TRIGGER validate_delegation_authority_trigger BEFORE INSERT ON financial_delegations FOR EACH ROW EXECUTE FUNCTION validate_delegation_authority();
CREATE TRIGGER validate_financial_delegation_trigger BEFORE INSERT OR UPDATE ON financial_delegations FOR EACH ROW EXECUTE FUNCTION validate_financial_delegation();
CREATE TRIGGER protect_financial_ledger_entry_trigger BEFORE DELETE OR UPDATE ON financial_ledger_entries FOR EACH ROW EXECUTE FUNCTION protect_financial_ledger_entry();
CREATE TRIGGER financial_payment_request_receipt AFTER INSERT ON financial_payment_requests FOR EACH ROW EXECUTE FUNCTION create_financial_request_receipt();
CREATE TRIGGER protect_new_payment_request_trigger BEFORE INSERT ON financial_payment_requests FOR EACH ROW EXECUTE FUNCTION protect_new_payment_request();
CREATE TRIGGER validate_payment_request_member_trigger BEFORE INSERT OR UPDATE OF requested_for_member_id, vdc_id ON financial_payment_requests FOR EACH ROW EXECUTE FUNCTION validate_payment_request_member();
CREATE TRIGGER protect_financial_transaction_trigger BEFORE INSERT OR DELETE OR UPDATE ON financial_transactions FOR EACH ROW EXECUTE FUNCTION protect_financial_transaction();
CREATE TRIGGER members_assign_membership_id BEFORE INSERT OR UPDATE OF status ON members FOR EACH ROW EXECUTE FUNCTION assign_membership_id();
CREATE TRIGGER members_audit_changes AFTER INSERT OR UPDATE ON members FOR EACH ROW EXECUTE FUNCTION log_member_changes();
CREATE TRIGGER members_protect_membership_id BEFORE UPDATE OF membership_id ON members FOR EACH ROW EXECUTE FUNCTION protect_membership_id();
CREATE TRIGGER applications_register_approved_member AFTER UPDATE OF application_status ON membership_applications FOR EACH ROW EXECUTE FUNCTION register_approved_applicant();
CREATE TRIGGER applications_require_two_verifications BEFORE INSERT OR UPDATE ON membership_applications FOR EACH ROW EXECUTE FUNCTION check_membership_verification();
CREATE TRIGGER applications_require_two_verifications_on_update BEFORE UPDATE OF application_status ON membership_applications FOR EACH ROW EXECUTE FUNCTION check_membership_verification();
CREATE TRIGGER protect_membership_verification_decision BEFORE UPDATE OF decision ON membership_verifications FOR EACH ROW EXECUTE FUNCTION protect_verification_decision();
CREATE TRIGGER protect_vdc_document_update BEFORE DELETE OR UPDATE ON vdc_documents FOR EACH ROW EXECUTE FUNCTION protect_vdc_document();
CREATE TRIGGER validate_vdc_document_links_trigger BEFORE INSERT ON vdc_documents FOR EACH ROW EXECUTE FUNCTION validate_vdc_document_links();
CREATE TRIGGER validate_vdc_group_member_scope_trigger BEFORE INSERT OR UPDATE ON vdc_group_members FOR EACH ROW EXECUTE FUNCTION validate_vdc_group_member_scope();
