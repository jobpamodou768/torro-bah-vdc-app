BEGIN;

CREATE OR REPLACE FUNCTION public.validate_vdc_document_links()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
    path_parts text[];
BEGIN
    path_parts := string_to_array(NEW.storage_path, '/');

    IF array_length(path_parts, 1) < 4
       OR path_parts[1] <> NEW.vdc_id::text
       OR path_parts[2] <> NEW.document_category
       OR path_parts[3] <> NEW.uploaded_by::text THEN
        RAISE EXCEPTION 'Document storage path must match its VDC, category, and uploader';
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM storage.objects o
        WHERE o.bucket_id = 'vdc-documents'
          AND o.name = NEW.storage_path
          AND o.owner_id = NEW.uploaded_by::text
    ) THEN
        RAISE EXCEPTION 'Document storage object must exist and belong to the registered uploader';
    END IF;

    IF NEW.payment_request_id IS NOT NULL
       AND NOT EXISTS (
           SELECT 1
           FROM public.financial_payment_requests p
           WHERE p.id = NEW.payment_request_id
             AND p.vdc_id = NEW.vdc_id
       ) THEN
        RAISE EXCEPTION 'Payment request must belong to the same VDC';
    END IF;

    IF NEW.financial_transaction_id IS NOT NULL
       AND NOT EXISTS (
           SELECT 1
           FROM public.financial_transactions t
           WHERE t.id = NEW.financial_transaction_id
             AND t.vdc_id = NEW.vdc_id
       ) THEN
        RAISE EXCEPTION 'Financial transaction must belong to the same VDC';
    END IF;

    RETURN NEW;
END;
$function$;

COMMIT;
