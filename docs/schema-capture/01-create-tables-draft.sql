-- DRAFT ONLY: base public table definitions reconstructed from production catalogs.
-- Do NOT apply as a complete schema migration. Constraints, indexes, functions, triggers,
-- grants, and RLS policies are captured separately and must be ordered/reviewed first.
-- No production rows, auth users, secrets, or financial records are included.

CREATE TABLE public."account_status_history" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "user_id" uuid NOT NULL,
  "old_status" text,
  "new_status" text NOT NULL,
  "reason" text,
  "changed_by" uuid,
  "changed_at" timestamp with time zone DEFAULT now()
);

CREATE TABLE public."delegations" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "officer_name" text NOT NULL,
  "delegated_to" text NOT NULL,
  "delegated_duties" text NOT NULL,
  "reason" text,
  "resolution_reference" text NOT NULL,
  "start_date" date NOT NULL,
  "end_date" date NOT NULL,
  "approved_by" uuid,
  "status" text DEFAULT 'active'::text,
  "created_at" timestamp with time zone DEFAULT now()
);

CREATE TABLE public."financial_action_receipts" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "vdc_id" uuid NOT NULL,
  "payment_request_id" uuid NOT NULL,
  "receipt_number" text NOT NULL,
  "event_type" text NOT NULL,
  "actor_user_id" uuid NOT NULL,
  "recipient_user_id" uuid,
  "action_decision" text,
  "action_comments" text,
  "request_snapshot" jsonb NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public."financial_approval_limits" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "vdc_id" uuid NOT NULL,
  "maximum_amount" numeric(15,2) NOT NULL,
  "currency" text DEFAULT 'GMD'::text NOT NULL,
  "resolution_reference" text NOT NULL,
  "resolution_date" date NOT NULL,
  "decision_summary" text,
  "effective_from" date NOT NULL,
  "effective_until" date,
  "approved_by" uuid NOT NULL,
  "recorded_by" uuid NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public."financial_approvals" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "vdc_id" uuid NOT NULL,
  "payment_request_id" uuid NOT NULL,
  "approval_stage" text NOT NULL,
  "decision" text NOT NULL,
  "officer_id" uuid NOT NULL,
  "acted_under_delegation" boolean DEFAULT false NOT NULL,
  "delegation_id" uuid,
  "comments" text,
  "decision_date" timestamp with time zone DEFAULT now() NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public."financial_categories" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "vdc_id" uuid NOT NULL,
  "category_code" text NOT NULL,
  "category_name" text NOT NULL,
  "category_type" text NOT NULL,
  "is_active" boolean DEFAULT true NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public."financial_debt_repayments" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "vdc_id" uuid NOT NULL,
  "debt_id" uuid NOT NULL,
  "transaction_id" uuid NOT NULL,
  "principal_paid" numeric(15,2) DEFAULT 0 NOT NULL,
  "interest_paid" numeric(15,2) DEFAULT 0 NOT NULL,
  "repayment_date" date NOT NULL,
  "reference_number" text,
  "notes" text,
  "recorded_by" uuid NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public."financial_debts" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "vdc_id" uuid NOT NULL,
  "debt_direction" text NOT NULL,
  "debt_category" text NOT NULL,
  "counterparty_name" text NOT NULL,
  "counterparty_contact" text,
  "description" text NOT NULL,
  "principal_amount" numeric(15,2) NOT NULL,
  "currency" text DEFAULT 'GMD'::text NOT NULL,
  "annual_interest_rate" numeric(7,4) DEFAULT 0 NOT NULL,
  "interest_method" text DEFAULT 'none'::text NOT NULL,
  "agreement_date" date,
  "start_date" date,
  "due_date" date,
  "status" text DEFAULT 'draft'::text NOT NULL,
  "related_project" text,
  "agreement_reference" text,
  "created_by" uuid NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public."financial_delegations" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "vdc_id" uuid NOT NULL,
  "delegating_officer" uuid NOT NULL,
  "delegated_officer" uuid NOT NULL,
  "delegation_reason" text NOT NULL,
  "authority_reference" text NOT NULL,
  "start_date" date NOT NULL,
  "end_date" date NOT NULL,
  "status" text DEFAULT 'active'::text NOT NULL,
  "recorded_by" uuid NOT NULL,
  "recorded_at" timestamp with time zone DEFAULT now() NOT NULL,
  "revoked_by" uuid,
  "revoked_at" timestamp with time zone,
  "revocation_reason" text,
  "delegated_permission" text DEFAULT 'approve_payments'::text NOT NULL,
  "maximum_amount" numeric(15,2),
  "currency" text DEFAULT 'GMD'::text NOT NULL
);

CREATE TABLE public."financial_ledger_entries" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "transaction_id" uuid NOT NULL,
  "vdc_id" uuid NOT NULL,
  "entry_leg" text NOT NULL,
  "account_type" text NOT NULL,
  "bank_account_id" uuid,
  "cashbook_id" uuid,
  "movement_type" text NOT NULL,
  "amount" numeric NOT NULL,
  "currency" text DEFAULT 'GMD'::text NOT NULL,
  "posted_by" uuid NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public."financial_payment_requests" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "vdc_id" uuid NOT NULL,
  "request_number" text NOT NULL,
  "request_title" text NOT NULL,
  "purpose" text NOT NULL,
  "amount" numeric(15,2) NOT NULL,
  "currency" text DEFAULT 'GMD'::text NOT NULL,
  "requested_by" uuid NOT NULL,
  "request_date" date DEFAULT CURRENT_DATE NOT NULL,
  "required_date" date,
  "budget_reference" text,
  "status" text DEFAULT 'draft'::text NOT NULL,
  "verified_by" uuid,
  "verified_at" timestamp with time zone,
  "verification_notes" text,
  "approved_by" uuid,
  "approved_at" timestamp with time zone,
  "approval_notes" text,
  "rejected_by" uuid,
  "rejected_at" timestamp with time zone,
  "rejection_reason" text,
  "paid_by" uuid,
  "paid_at" timestamp with time zone,
  "payment_reference" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
  "financial_transaction_id" uuid,
  "requested_for_member_id" uuid
);

CREATE TABLE public."financial_transaction_approvals" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "transaction_id" uuid NOT NULL,
  "vdc_id" uuid NOT NULL,
  "approval_stage" text NOT NULL,
  "decision" text NOT NULL,
  "officer_id" uuid NOT NULL,
  "acted_under_delegation" boolean DEFAULT false NOT NULL,
  "delegation_id" uuid,
  "comments" text,
  "decision_date" timestamp with time zone DEFAULT now() NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public."financial_transaction_postings" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "transaction_id" uuid NOT NULL,
  "vdc_id" uuid NOT NULL,
  "posted_by" uuid NOT NULL,
  "posted_at" timestamp with time zone DEFAULT now() NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public."financial_transactions" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "vdc_id" uuid NOT NULL,
  "transaction_type" text NOT NULL,
  "account_type" text NOT NULL,
  "bank_account_id" uuid,
  "cashbook_id" uuid,
  "destination_account_type" text,
  "destination_bank_account_id" uuid,
  "destination_cashbook_id" uuid,
  "amount" numeric(15,2) NOT NULL,
  "currency" text DEFAULT 'GMD'::text NOT NULL,
  "transaction_date" date NOT NULL,
  "description" text NOT NULL,
  "reference_number" text,
  "status" text DEFAULT 'draft'::text NOT NULL,
  "created_by" uuid DEFAULT auth.uid() NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public."member_role_assignments" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "member_id" uuid NOT NULL,
  "role_id" uuid NOT NULL,
  "start_date" date DEFAULT CURRENT_DATE NOT NULL,
  "end_date" date,
  "is_active" boolean DEFAULT true,
  "assigned_at" timestamp with time zone DEFAULT now(),
  "notes" text,
  "vdc_id" uuid
);

CREATE TABLE public."members" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "full_name" text NOT NULL,
  "phone" text,
  "email" text,
  "category" text,
  "status" text DEFAULT 'pending'::text,
  "membership_id" text,
  "residential_status" text,
  "current_residence" text,
  "registration_date" date,
  "created_at" timestamp with time zone DEFAULT now(),
  "updated_at" timestamp with time zone DEFAULT now(),
  "rejection_reason" text,
  "status_reason" text,
  "status_changed_at" timestamp with time zone,
  "source_application_id" uuid,
  "user_id" uuid,
  "vdc_id" uuid
);

CREATE TABLE public."membership_applications" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "full_name" text NOT NULL,
  "phone" text,
  "email" text,
  "residential_status" text,
  "current_residence" text,
  "category" text NOT NULL,
  "village_connection" text,
  "application_status" text DEFAULT 'pending'::text NOT NULL,
  "submitted_at" timestamp with time zone DEFAULT now(),
  "reviewed_at" timestamp with time zone,
  "rejection_reason" text,
  "applicant_user_id" uuid NOT NULL,
  "reviewed_by" uuid,
  "decision_date" timestamp with time zone
);

CREATE TABLE public."membership_audit_logs" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "actor_user_id" uuid,
  "member_id" uuid,
  "action" text NOT NULL,
  "details" jsonb,
  "created_at" timestamp with time zone DEFAULT now(),
  "old_values" jsonb,
  "new_values" jsonb,
  "reason" text
);

CREATE TABLE public."membership_categories" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "category_code" text,
  "category_name" text,
  "description" text,
  "is_active" boolean DEFAULT true,
  "created_at" timestamp with time zone DEFAULT now()
);

CREATE TABLE public."membership_status_history" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "member_id" uuid NOT NULL,
  "old_status" text,
  "new_status" text NOT NULL,
  "reason" text,
  "changed_at" timestamp with time zone DEFAULT now(),
  "changed_by" uuid
);

CREATE TABLE public."membership_verifications" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "application_id" uuid NOT NULL,
  "officer_role" text NOT NULL,
  "decision" text NOT NULL,
  "comments" text,
  "verified_at" timestamp with time zone DEFAULT now(),
  "verified_by" uuid NOT NULL,
  "verification_method" text
);

CREATE TABLE public."permissions" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "permission_code" text NOT NULL,
  "permission_name" text NOT NULL,
  "description" text,
  "created_at" timestamp with time zone DEFAULT now()
);

CREATE TABLE public."role_permissions" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "role_id" uuid NOT NULL,
  "permission_id" uuid NOT NULL,
  "granted_at" timestamp with time zone DEFAULT now()
);

CREATE TABLE public."roles" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "role_code" text NOT NULL,
  "role_name" text NOT NULL,
  "description" text,
  "is_active" boolean DEFAULT true,
  "created_at" timestamp with time zone DEFAULT now()
);

CREATE TABLE public."test_table" (
  "id" integer
);

CREATE TABLE public."user_accounts" (
  "id" uuid NOT NULL,
  "member_id" uuid,
  "account_status" text DEFAULT 'pending'::text NOT NULL,
  "created_at" timestamp with time zone DEFAULT now(),
  "updated_at" timestamp with time zone DEFAULT now(),
  "approved_by" uuid,
  "approved_at" timestamp with time zone,
  "status_reason" text
);

CREATE TABLE public."vdc_bank_accounts" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "vdc_id" uuid NOT NULL,
  "account_name" text NOT NULL,
  "bank_name" text NOT NULL,
  "account_name_on_bank" text,
  "account_number" text,
  "currency" text DEFAULT 'GMD'::text NOT NULL,
  "opening_balance" numeric(15,2) DEFAULT 0 NOT NULL,
  "opening_date" date,
  "is_active" boolean DEFAULT true NOT NULL,
  "created_by" uuid,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public."vdc_cashbooks" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "vdc_id" uuid NOT NULL,
  "cashbook_name" text NOT NULL,
  "purpose" text,
  "opening_balance" numeric(15,2) DEFAULT 0 NOT NULL,
  "opening_date" date,
  "is_active" boolean DEFAULT true NOT NULL,
  "created_by" uuid,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public."vdc_documents" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "vdc_id" uuid NOT NULL,
  "payment_request_id" uuid,
  "financial_transaction_id" uuid,
  "document_category" text NOT NULL,
  "original_file_name" text NOT NULL,
  "storage_path" text NOT NULL,
  "mime_type" text NOT NULL,
  "file_size_bytes" bigint NOT NULL,
  "description" text,
  "document_date" date,
  "uploaded_by" uuid DEFAULT auth.uid() NOT NULL,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public."vdc_group_members" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "vdc_id" uuid NOT NULL,
  "group_id" uuid NOT NULL,
  "member_id" uuid,
  "external_member_name" text,
  "position" text DEFAULT 'Member'::text NOT NULL,
  "start_date" date DEFAULT CURRENT_DATE NOT NULL,
  "end_date" date,
  "is_active" boolean DEFAULT true NOT NULL,
  "appointed_by" uuid DEFAULT auth.uid(),
  "notes" text,
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL,
  "approval_status" text DEFAULT 'pending'::text NOT NULL,
  "approved_by" uuid,
  "approved_at" timestamp with time zone,
  "approval_notes" text
);

CREATE TABLE public."vdc_groups" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "vdc_id" uuid NOT NULL,
  "group_name" text NOT NULL,
  "group_category" text NOT NULL,
  "description" text,
  "mandate" text,
  "date_established" date,
  "status" text DEFAULT 'active'::text NOT NULL,
  "created_by" uuid DEFAULT auth.uid(),
  "created_at" timestamp with time zone DEFAULT now() NOT NULL,
  "updated_at" timestamp with time zone DEFAULT now() NOT NULL
);

CREATE TABLE public."vdcs" (
  "id" uuid DEFAULT gen_random_uuid() NOT NULL,
  "vdc_code" text NOT NULL,
  "vdc_name" text NOT NULL,
  "district" text,
  "region" text,
  "country" text DEFAULT 'The Gambia'::text,
  "status" text DEFAULT 'active'::text,
  "created_at" timestamp with time zone DEFAULT now()
);
