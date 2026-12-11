-- RECOVERED MIGRATION STATEMENT SNAPSHOT
-- Project: preview (vnzqwjzqbijilppzanod)
-- Ledger version: 20261130113022
-- Ledger name: preview_create_public_functions_batch_4
-- Retrieved from supabase_migrations.schema_migrations.statements[1] on 2026-12-07.
-- ARCHIVAL REFERENCE ONLY: not a canonical CLI migration; do not apply or replay.
CREATE OR REPLACE FUNCTION public.protect_financial_ledger_entry()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
    RAISE EXCEPTION
            'Ledger entries are permanent and cannot be changed or deleted.';
            END;
            $function$;
CREATE OR REPLACE FUNCTION public.protect_financial_transaction()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
DECLARE
    table_owner name;
    BEGIN
        SELECT pg_get_userbyid(relowner)
            INTO table_owner
                FROM pg_class
                    WHERE oid = 'public.financial_transactions'::regclass;
                        IF TG_OP = 'DELETE' THEN
                                RAISE EXCEPTION 'Financial transactions cannot be deleted. Use a documented reversal.';
                                    END IF;
                                        IF TG_OP = 'INSERT' THEN
                                                IF NEW.status <> 'draft' OR NEW.created_by IS DISTINCT FROM auth.uid() THEN
                                                            RAISE EXCEPTION 'New transactions must be created by the authenticated user as drafts.';
                                                                    END IF;
                                                                            RETURN NEW;
                                                                                END IF;
                                                                                    IF NEW.vdc_id IS DISTINCT FROM OLD.vdc_id
                                                                                           OR NEW.created_by IS DISTINCT FROM OLD.created_by THEN
                                                                                                   RAISE EXCEPTION 'Transaction ownership and VDC cannot be changed.';
                                                                                                       END IF;
                                                                                                           IF NEW.status IS DISTINCT FROM OLD.status
                                                                                                                  AND current_user <> table_owner THEN
                                                                                                                          RAISE EXCEPTION 'Status changes require an authorised workflow.';
                                                                                                                              END IF;
                                                                                                                                  IF OLD.status <> 'draft'
                                                                                                                                         AND (
                                                                                                                                                    to_jsonb(NEW) - 'status' - 'updated_at'
                                                                                                                                                               IS DISTINCT FROM
                                                                                                                                                                          to_jsonb(OLD) - 'status' - 'updated_at'
                                                                                                                                                                                 ) THEN
                                                                                                                                                                                         RAISE EXCEPTION 'Only draft transactions may be edited.';
                                                                                                                                                                                             END IF;
                                                                                                                                                                                                 RETURN NEW;
                                                                                                                                                                                                 END;
                                                                                                                                                                                                 $function$;
CREATE OR REPLACE FUNCTION public.protect_membership_id()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
BEGIN
    IF OLD.membership_id IS NOT NULL
           AND NEW.membership_id IS DISTINCT FROM OLD.membership_id THEN
                   RAISE EXCEPTION 'A permanent membership ID cannot be changed';
                       END IF;
                           RETURN NEW;
                           END;
                           $function$;
CREATE OR REPLACE FUNCTION public.protect_new_payment_request()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
BEGIN
    IF NEW.status NOT IN ('draft', 'pending_verification') THEN
            RAISE EXCEPTION
                        'New payment requests must start as draft or pending verification.';
                            END IF;
                                IF NEW.verified_by IS NOT NULL
                                       OR NEW.approved_by IS NOT NULL
                                              OR NEW.rejected_by IS NOT NULL
                                                     OR NEW.paid_by IS NOT NULL
                                                            OR NEW.financial_transaction_id IS NOT NULL THEN
                                                                    RAISE EXCEPTION
                                                                                'New requests cannot contain prior approval or payment records.';
                                                                                    END IF;
                                                                                        RETURN NEW;
                                                                                        END;
                                                                                        $function$;
CREATE OR REPLACE FUNCTION public.protect_vdc_document()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
BEGIN
    RAISE EXCEPTION
            'Documents are immutable. Upload a new document instead.';
            END;
            $function$;
CREATE OR REPLACE FUNCTION public.protect_verification_decision()
 RETURNS trigger
 LANGUAGE plpgsql
AS $function$
  BEGIN
      IF OLD.decision IS DISTINCT FROM NEW.decision THEN
                  RAISE EXCEPTION
                                      'Verification decisions cannot be changed directly';
                                                              END IF;
                                                                                          RETURN NEW;
                                                                                                                      END;
                                                                                                                                                  $function$;
