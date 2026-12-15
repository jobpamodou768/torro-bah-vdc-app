-- Bind each private VDC document upload path to the authenticated uploader.
-- The app path format is: <vdc_id>/<category>/<auth.uid()>/<unique-file-name>.
-- This aligns INSERT with the existing unregistered-object DELETE policy.

BEGIN;

DROP POLICY IF EXISTS vdc_documents_storage_insert ON storage.objects;

CREATE POLICY vdc_documents_storage_insert
ON storage.objects
FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'vdc-documents'
  AND array_length(storage.foldername(name), 1) >= 3
  AND (storage.foldername(name))[3] = (select auth.uid())::text
  AND (
    has_vdc_financial_permission(
      ((storage.foldername(name))[1])::uuid,
      'manage_documents'
    )
    OR (
      (storage.foldername(name))[2] = ANY (
        ARRAY[
          'invoice','quotation','payment_voucher','receipt',
          'delivery_note','completion_certificate','bank_deposit_slip',
          'withdrawal_evidence','transfer_confirmation','approval_evidence'
        ]::text[]
      )
      AND (
        has_vdc_financial_permission(
          ((storage.foldername(name))[1])::uuid,
          'manage_finances'
        )
        OR has_vdc_financial_permission(
          ((storage.foldername(name))[1])::uuid,
          'create_payment_requests'
        )
      )
    )
  )
);

DO $verify$
DECLARE
  policy_check text;
BEGIN
  SELECT with_check INTO policy_check
  FROM pg_policies
  WHERE schemaname='storage'
    AND tablename='objects'
    AND policyname='vdc_documents_storage_insert';

  IF policy_check IS NULL
     OR policy_check NOT LIKE '%foldername(name))[3]%'
     OR policy_check NOT LIKE '%auth.uid()%'
     OR policy_check NOT LIKE '%manage_documents%'
     OR policy_check NOT LIKE '%create_payment_requests%' THEN
    RAISE EXCEPTION 'Document storage upload policy verification failed';
  END IF;
END
$verify$;

COMMIT;
